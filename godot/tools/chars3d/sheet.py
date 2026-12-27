# Arkusz klatek animacji (Cycles, emisja tekstury): python3 sheet.py <kto> <anim,anim> [view: side|top|front] [n]
import bpy, sys, math, os
from PIL import Image, ImageDraw
kto = sys.argv[1]; anims = sys.argv[2].split(","); view = sys.argv[3] if len(sys.argv) > 3 else "side"
N = int(sys.argv[4]) if len(sys.argv) > 4 else 8
bpy.ops.wm.open_mainfile(filepath=f"/tmp/chars3d/{kto}_anim.blend")
sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.samples = 2; sc.cycles.device = 'CPU'
W, Hh = 260, 320
sc.render.resolution_x = W; sc.render.resolution_y = Hh
w = bpy.data.worlds.new("W"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.4, 0.42, 0.46, 1)
for m in bpy.data.materials:
    if not m.use_nodes: continue
    nt = m.node_tree; tex = next((n for n in nt.nodes if n.type == 'TEX_IMAGE'), None)
    if not tex: continue
    em = nt.nodes.new("ShaderNodeEmission"); nt.links.new(tex.outputs[0], em.inputs[0])
    outn = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL'); nt.links.new(em.outputs[0], outn.inputs[0])
ao = bpy.data.objects["rig"]
H = ao.data.bones["Head"].tail_local.z if "Head" in ao.data.bones else 1.0
# podłoga
bpy.ops.mesh.primitive_plane_add(size=6); fl = bpy.context.object
fm = bpy.data.materials.new("floor"); fm.use_nodes = True
em = fm.node_tree.nodes.new("ShaderNodeEmission"); em.inputs[0].default_value = (0.25, 0.22, 0.2, 1)
fm.node_tree.links.new(em.outputs[0], fm.node_tree.nodes["Material Output"].inputs[0]); fl.data.materials.append(fm)
cd = bpy.data.cameras.new("C"); cd.type = 'ORTHO'; cd.ortho_scale = max(2.6, H * 1.6)
cam = bpy.data.objects.new("C", cd); sc.collection.objects.link(cam); sc.camera = cam
if view == "side":
    cam.location = (7, 0, H * 0.55); cam.rotation_euler = (math.radians(90), 0, math.radians(90))
elif view == "front":
    cam.location = (0, -7, H * 0.55); cam.rotation_euler = (math.radians(90), 0, 0)
else:  # gra: ~45° z góry, z przodu-boku
    cam.location = (4.2, -4.2, H * 0.4 + 5.9); cam.rotation_euler = (math.radians(45), 0, math.radians(45))
rows = []
for an in anims:
    act = bpy.data.actions[an]
    ao.animation_data_create(); ao.animation_data.action = act
    try:
        ao.animation_data.action_slot = act.slots[0]
    except Exception:
        pass
    f0, f1 = act.frame_range
    frames = [round(f0 + (f1 - f0) * i / (N - 1)) for i in range(N)]
    row = Image.new("RGB", (W * N, Hh))
    for i, f in enumerate(frames):
        sc.frame_set(int(f)); sc.render.filepath = "/tmp/_f.png"; bpy.ops.render.render(write_still=True)
        im = Image.open("/tmp/_f.png").convert("RGB"); d = ImageDraw.Draw(im); d.text((4, 4), f"{an} {int(f)}", fill=(255, 255, 255))
        row.paste(im, (W * i, 0))
    rows.append(row)
S = Image.new("RGB", (W * N, Hh * len(rows)))
for i, r in enumerate(rows): S.paste(r, (0, Hh * i))
out = f"/tmp/chars3d/sheet_{kto}_{view}.jpg"; S.save(out, quality=85); print("SHEET", out)

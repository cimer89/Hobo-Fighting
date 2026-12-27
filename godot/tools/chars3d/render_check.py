# Szybki podgląd: emisja tekstury (bez światła) + widok z przodu/45°. python3 render_check.py <kto> [out]
import bpy, sys, math, mathutils
kto = sys.argv[1]; out = sys.argv[2] if len(sys.argv) > 2 else f"/tmp/chars3d/{kto}_check.png"
bpy.ops.wm.open_mainfile(filepath=f"/tmp/chars3d/{kto}_base.blend")
sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.samples = 4; sc.cycles.device = 'CPU'
sc.render.resolution_x = 900; sc.render.resolution_y = 700; sc.render.film_transparent = False
w = bpy.data.worlds.new("W"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.36, 0.4, 1)
for m in bpy.data.materials:
    if not m.use_nodes: continue
    nt = m.node_tree; tex = next((n for n in nt.nodes if n.type == 'TEX_IMAGE'), None)
    if not tex: continue
    em = nt.nodes.new("ShaderNodeEmission"); nt.links.new(tex.outputs[0], em.inputs[0])
    outn = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL'); nt.links.new(em.outputs[0], outn.inputs[0])
H = max(o.dimensions.z for o in bpy.data.objects if o.type == 'MESH')
shots = [((0, -6, H * 0.5), (90, 0, 0), -0.0), ((3.5, -3.5, H * 0.45 + 4.95), (45, 0, 45), 0)]
cd = bpy.data.cameras.new("C"); cd.type = 'ORTHO'; cd.ortho_scale = H * 1.35
cam = bpy.data.objects.new("C", cd); sc.collection.objects.link(cam); sc.camera = cam
from PIL import Image
ims = []
for i, (loc, rot, _) in enumerate(shots + [((0, 6, H * 0.5), (90, 0, 180), 0)]):
    cam.location = loc; cam.rotation_euler = [math.radians(a) for a in rot]
    sc.render.filepath = f"/tmp/_r{i}.png"; bpy.ops.render.render(write_still=True); ims.append(Image.open(sc.render.filepath))
W = Image.new("RGB", (900 * len(ims), 700))
for i, im in enumerate(ims): W.paste(im.convert("RGB"), (900 * i, 0))
W.save(out)

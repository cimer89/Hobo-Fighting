# Rekwizyty osobne: dron Przema (wirniki jako osobne węzły rotor_0..3) i fiolka Truchla (pocisk).
# python3 extras.py <out_dir>
import bpy, sys, os, numpy as np
sys.path.insert(0, os.path.dirname(__file__))
import props as P
out = sys.argv[1]
TW, TH = 256, 64


def palette_img():
    img = np.zeros((TH, TW, 3), np.float32); w = TW // len(P.SW)
    rng = np.random.default_rng(5)
    for i, col in enumerate(P.SW.values()):
        c = np.array(col, np.float32) / 255
        for y in range(TH):
            t = y / (TH - 1)
            tint = np.array([1.04, 1.0, 0.92]) * (1 - t) + np.array([0.85, 0.9, 1.05]) * t
            img[y, i * w:(i + 1) * w] = np.clip(c * (1.18 - 0.5 * t) * tint, 0, 1)
    img = np.clip(img + rng.normal(0, 0.02, img.shape), 0, 1)
    from PIL import Image
    p = "/tmp/chars3d/props_palette.png"; Image.fromarray((img * 255).astype(np.uint8)).save(p); return p


def mat():
    m = bpy.data.materials.new("props"); m.use_nodes = True
    im = bpy.data.images.load(palette_img()); im.pack()
    tn = m.node_tree.nodes.new("ShaderNodeTexImage"); tn.image = im; tn.interpolation = 'Closest'
    m.node_tree.links.new(tn.outputs[0], m.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    return m


def export(name, objs):
    for x in bpy.context.scene.objects: x.select_set(False)
    for o in objs: o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format='GLB', use_selection=True,
                              export_image_format='WEBP', export_animations=False, export_yup=True)


bpy.ops.wm.read_homefile(use_empty=True)
M = mat()
d = P.build_extra("dron", M, body=0.0); d.name = "dron"
rots = []
for i, (sx, sy) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
    r = P.build_extra("rotor", M, body=0.0); r.name = f"rotor_{i}"; r.location = (0.17 * sx, 0.17 * sy, 0.045); r.parent = d
    rots.append(r)
export("dron", [d] + rots)
bpy.ops.wm.read_homefile(use_empty=True)
M = mat()
f = P.build_extra("fiolka", M, body=0.0); f.name = "fiolka"
export("fiolka", [f])
print("EXTRAS ok")

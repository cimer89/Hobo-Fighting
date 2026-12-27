# Rekwizyty low-poly (broń, fiolka, dron) – UV w pasie palety na dole tekstury postaci.
# Układ lokalny rekwizytu: chwyt w (0,0,0), oś trzonka +Z („góra”, gdy przedramię wskazuje do przodu),
# przód/ostrze −Y. Do pozy spoczynkowej (ręka w dół): obrót X +90° (oś trzonka -> −Y armatury).
import bpy, bmesh, math, numpy as np, mathutils
V = mathutils.Vector


def activate(o):
    if bpy.context.object and bpy.context.object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    for x in bpy.context.scene.objects: x.select_set(False)
    o.select_set(True); bpy.context.view_layer.objects.active = o

SW = {  # próbki palety (sRGB)
    "wood": (122, 78, 44), "wood_dark": (78, 48, 28), "steel": (170, 176, 182), "steel_dark": (62, 64, 70),
    "red": (178, 40, 36), "blue": (52, 92, 168), "yellow": (226, 178, 40), "green": (86, 120, 52),
    "glass": (120, 230, 70), "brass": (196, 148, 52), "olive": (88, 96, 58), "black": (34, 32, 34),
    "leather": (96, 60, 36), "smile": (250, 214, 60), "purple": (140, 60, 190), "white": (226, 220, 206),
}
NAMES = list(SW.keys())
TEX = 1024


class MB:
    """Prosty budowniczy siatki: prymitywy z przypisaną próbką palety."""
    def __init__(self, body=0.875):
        self.bm = bmesh.new(); self.uv = self.bm.loops.layers.uv.new("UVMap"); self.body = body
        self.faces = []  # (face, swatch)

    def _add(self, verts, faces, sw):
        vs = [self.bm.verts.new(v) for v in verts]
        for f in faces:
            try:
                fc = self.bm.faces.new([vs[i] for i in f]); self.faces.append((fc, sw))
            except ValueError:
                pass

    def cyl(self, p0, p1, r0, r1=None, seg=8, sw="wood", cap=True):
        r1 = r0 if r1 is None else r1
        p0, p1 = V(p0), V(p1); ax = (p1 - p0).normalized()
        t = ax.orthogonal().normalized(); b = ax.cross(t)
        verts = []
        for (p, r) in ((p0, r0), (p1, r1)):
            for i in range(seg):
                a = 2 * math.pi * i / seg; verts.append(p + (t * math.cos(a) + b * math.sin(a)) * r)
        faces = [(i, (i + 1) % seg, seg + (i + 1) % seg, seg + i) for i in range(seg)]
        if cap:
            faces.append(tuple(reversed(range(seg)))); faces.append(tuple(range(seg, 2 * seg)))
        self._add(verts, faces, sw)

    def box(self, c, size, sw="steel", rot=None):
        c = V(c); sx, sy, sz = [s / 2 for s in size]
        pts = [V((x, y, z)) for x in (-sx, sx) for y in (-sy, sy) for z in (-sz, sz)]
        if rot: pts = [rot @ p for p in pts]
        verts = [c + p for p in pts]
        faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        self._add(verts, faces, sw)

    def prism(self, pts_yz, x0, x1, sw="steel"):
        """Płaski kształt w płaszczyźnie YZ wyciągnięty w osi X (ostrze)."""
        n = len(pts_yz)
        verts = [V((x0, y, z)) for y, z in pts_yz] + [V((x1, y, z)) for y, z in pts_yz]
        faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
        faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        self._add(verts, faces, sw)

    def cone(self, p0, p1, r, seg=6, sw="steel"):
        p0, p1 = V(p0), V(p1); ax = (p1 - p0).normalized(); t = ax.orthogonal().normalized(); b = ax.cross(t)
        verts = [p0 + (t * math.cos(2 * math.pi * i / seg) + b * math.sin(2 * math.pi * i / seg)) * r for i in range(seg)] + [p1]
        faces = [(i, (i + 1) % seg, seg) for i in range(seg)] + [tuple(reversed(range(seg)))]
        self._add(verts, faces, sw)

    def to_object(self, name, up=V((0, 0, 1))):
        bm = self.bm; bm.normal_update()
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        h = 1 - self.body; w = 1.0 / len(NAMES)
        for f, sw in self.faces:
            i = NAMES.index(sw); u0 = (i + 0.2) * w; u1 = (i + 0.8) * w
            d = f.normal.dot(up) * 0.5 + 0.5
            for k, l in enumerate(f.loops):
                lit = 0.85 * d + 0.15 * (0.5 + 0.5 * math.sin(l.vert.co.x * 40 + l.vert.co.z * 23))
                v = h * (0.12 + 0.78 * lit)
                l[self.uv].uv = (u0 + (u1 - u0) * (k % 2), v)
        me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
        for p in me.polygons: p.use_smooth = False
        o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
        return o


# ---------- kształty (układ lokalny) ----------
def axe(m):
    m.cyl((0, 0, -0.3), (0, 0, 1.0), 0.032, 0.028, 8, "wood")
    m.cyl((0, 0, 0.5), (0, 0, 0.64), 0.04, None, 8, "red")
    m.cyl((0, 0, -0.06), (0, 0, 0.08), 0.036, None, 8, "leather")
    m.box((0, 0, 0.86), (0.09, 0.12, 0.3), "steel_dark")
    m.cyl((0, 0, 1.0), (0, 0, 1.08), 0.03, 0.0, 6, "steel_dark")
    # podwójne ostrze (przód duże, tył mniejsze), poszarpana krawędź
    m.prism([(-0.05, 0.74), (-0.26, 0.60), (-0.42, 0.66), (-0.50, 0.86), (-0.44, 1.06), (-0.28, 1.14), (-0.05, 0.99)], -0.018, 0.018, "steel")
    m.prism([(-0.42, 0.66), (-0.47, 0.62), (-0.56, 0.86), (-0.49, 1.11), (-0.44, 1.06), (-0.50, 0.86)], -0.01, 0.01, "white")
    m.prism([(0.05, 0.76), (0.2, 0.68), (0.3, 0.86), (0.2, 1.04), (0.05, 0.97)], -0.016, 0.016, "steel")
    m.prism([(-0.2, 0.92), (-0.36, 0.95), (-0.32, 1.06), (-0.2, 1.02)], -0.02, 0.02, "red")
    m.cyl((0.022, -0.26, 0.86), (-0.022, -0.26, 0.86), 0.085, None, 10, "blue")
    m.cyl((0.03, -0.26, 0.86), (-0.03, -0.26, 0.86), 0.045, None, 8, "smile")
    return {"muzzle": (0, -0.4, 0.86), "two_hand": (0, 0, 0.42)}


def spear(m):
    m.cyl((0, 0, -0.62), (0, 0, 1.2), 0.022, 0.02, 7, "wood")
    m.cyl((0, 0, 0.95), (0, 0, 1.08), 0.03, None, 7, "green")
    m.cyl((0, 0, 1.18), (0, 0, 1.24), 0.03, None, 6, "steel_dark")
    m.prism([(0, 1.22), (-0.07, 1.34), (0, 1.62), (0.07, 1.34)], -0.012, 0.012, "steel")
    m.cone((0, 0, -0.6), (0, 0, -0.72), 0.025, 6, "steel_dark")
    return {"muzzle": (0, 0, 1.58), "two_hand": (0, 0, 0.45)}


def rifle(m):
    m.box((0, 0.01, 0.04), (0.035, 0.05, 0.14), "black", mathutils.Matrix.Rotation(math.radians(-15), 3, 'X'))
    m.box((0, -0.12, 0.14), (0.06, 0.46, 0.09), "yellow")
    m.box((0, 0.23, 0.1), (0.05, 0.28, 0.12), "yellow", mathutils.Matrix.Rotation(math.radians(8), 3, 'X'))
    m.box((0, 0.38, 0.08), (0.055, 0.03, 0.15), "black")
    m.cyl((0, -0.34, 0.15), (0, -0.82, 0.15), 0.016, 0.014, 6, "steel_dark")
    m.cyl((0, -0.78, 0.15), (0, -0.88, 0.15), 0.024, None, 6, "black")
    m.cyl((0, 0.02, 0.235), (0, -0.26, 0.235), 0.024, None, 8, "black")
    m.cyl((0, -0.26, 0.235), (0, -0.3, 0.235), 0.032, None, 8, "steel_dark")
    m.box((0, -0.22, 0.07), (0.04, 0.1, 0.07), "black")
    m.cyl((0.034, -0.12, 0.15), (0.034, -0.12, 0.15 + 0.001), 0.03, None, 8, "smile", cap=True)
    return {"muzzle": (0, -0.89, 0.15), "two_hand": (0, -0.4, 0.12)}


def pistol(m):
    m.box((0, 0.01, 0.0), (0.03, 0.04, 0.1), "black", mathutils.Matrix.Rotation(math.radians(-12), 3, 'X'))
    m.box((0, -0.06, 0.07), (0.034, 0.2, 0.045), "steel_dark")
    return {"muzzle": (0, -0.17, 0.075)}


def crook(m):
    m.cyl((0, 0, -0.95), (0, 0, 0.82), 0.026, 0.024, 7, "wood")
    m.cyl((0, 0, 0.1), (0, 0, 0.22), 0.032, None, 7, "white")
    c = V((0, -0.11, 0.82)); r = 0.11; pts = []
    for i in range(9):
        a = math.radians(-180 + 240 * i / 8)  # łuk haka
        pts.append(c + V((0, math.cos(a) * r * -1, math.sin(a) * r + 0)))
    pts[0] = V((0, 0, 0.82))
    for a, b in zip(pts, pts[1:]): m.cyl(a, b, 0.024, None, 6, "wood")
    m.cone((0, -0.2, 0.86), (0, -0.2, 0.74), 0.045, 7, "brass")
    m.cyl((0, -0.2, 0.86), (0, -0.2, 0.9), 0.012, None, 5, "brass")
    return {"muzzle": (0, -0.11, 0.95)}


def flask(m):
    m.cyl((0, 0, -0.04), (0, 0, 0.08), 0.045, 0.045, 8, "glass")
    m.cyl((0, 0, 0.08), (0, 0, 0.13), 0.045, 0.016, 8, "glass")
    m.cyl((0, 0, 0.13), (0, 0, 0.17), 0.018, 0.018, 6, "wood")
    m.box((0.046, 0, 0.02), (0.004, 0.04, 0.04), "black")
    return {"muzzle": (0, 0, 0.17)}


def drone(m):
    m.box((0, 0, 0), (0.14, 0.2, 0.06), "olive")
    m.box((0, -0.11, -0.01), (0.05, 0.04, 0.04), "black")
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.cyl((0, 0, 0.01), (0.17 * sx, 0.17 * sy, 0.02), 0.012, None, 5, "olive", cap=False)
            m.cyl((0.17 * sx, 0.17 * sy, 0.0), (0.17 * sx, 0.17 * sy, 0.04), 0.02, None, 6, "black")
    return {}


def rotor(m):
    m.cyl((0, 0, 0), (0, 0, 0.004), 0.1, None, 10, "steel")
    return {}


SHAPES = {"wiatrak": axe, "dlugi": spear, "zyleta": rifle, "przemo": pistol, "pasterz": crook, "truchel": flask}


def grip_matrix(arm_o, side, H):
    b = arm_o.data.bones[side + "Hand"]; la = arm_o.data.bones[side + "LowerArm"]
    d = (la.tail_local - la.head_local).normalized()
    g = b.head_local + d * 0.075 * H / 1.8
    inward = V((1 if side == "Right" else -1, 0, 0)) * 0.012
    return mathutils.Matrix.Translation(g + inward) @ mathutils.Matrix.Rotation(math.radians(90), 4, 'X')


def add_bone(arm_o, name, parent, head):
    activate(arm_o)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm_o.data.edit_bones
    b = eb.new(name); b.head = head; b.tail = head + V((0, 0, 0.05)); b.parent = eb[parent]
    bpy.ops.object.mode_set(mode='OBJECT')


def join_skinned(lo, o, bone):
    vg = o.vertex_groups.new(name=bone); vg.add(list(range(len(o.data.vertices))), 1.0, 'REPLACE')
    o.data.materials.append(lo.data.materials[0])
    for x in bpy.context.scene.objects: x.select_set(False)
    o.select_set(True); lo.select_set(True); bpy.context.view_layer.objects.active = lo
    with bpy.context.temp_override(active_object=lo, object=lo, selected_objects=[lo, o], selected_editable_objects=[lo, o]):
        bpy.ops.object.join()


def build(kto, lo, arm_o, H, mat):
    out = {"props": []}
    if arm_o is None or "RightHand" not in arm_o.data.bones:
        return out
    G = grip_matrix(arm_o, "Right", H)
    muzzle = None
    if kto in SHAPES:
        m = MB(); info = SHAPES[kto](m)
        o = m.to_object("prop_" + kto)
        o.data.transform(G)
        muzzle = G @ V(info["muzzle"])
        out["props"].append(o.name); out["tris_prop"] = sum(len(p.vertices) - 2 for p in o.data.polygons)
        if "two_hand" in info: out["two_hand_local"] = info["two_hand"]
        if kto == "truchel":
            # fiolka osobno (do ukrycia przy rzucie), skórowana do prawej dłoni
            vg = o.vertex_groups.new(name="RightHand"); vg.add(list(range(len(o.data.vertices))), 1.0, 'REPLACE')
            o.data.materials.append(mat); o.name = "prop_flask"; o.parent = arm_o
            am = o.modifiers.new("Armature", 'ARMATURE'); am.object = arm_o
        else:
            join_skinned(lo, o, "RightHand")
    if muzzle is None:
        hb = arm_o.data.bones["RightHand"]
        muzzle = hb.head_local + (hb.tail_local - hb.head_local) * 0.6
    add_bone(arm_o, "Muzzle", "RightHand", muzzle)
    return out


def build_extra(kind, mat, body=0.0):
    m = MB(body=body)
    {"dron": drone, "fiolka": flask, "rotor": rotor}[kind](m)
    o = m.to_object(kind)
    o.data.materials.append(mat)
    return o

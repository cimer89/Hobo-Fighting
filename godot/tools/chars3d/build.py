# BLIND INSTINCT – postacie 3D, etap 1: siatka + tekstura malowana + rekwizyty.
# Wejście: modele Hunyuan3D z rigiem (HY3D/eksport/<Postać>/<Postać>.fbx + _BaseColor.png, 30k tr., atlas 2K).
# Wyjście: /tmp/chars3d/<kto>_base.blend (low-poly ~6k tr., nowe UV, tekstura 1024 malowana, rekwizyty, punkty).
# Uruchom: python3 build.py <kto> [src_dir]
import bpy, bmesh, sys, os, math, json, numpy as np, mathutils
V = mathutils.Vector


def activate(o):
    if bpy.context.object and bpy.context.object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    for x in bpy.context.scene.objects: x.select_set(False)
    o.select_set(True); bpy.context.view_layer.objects.active = o
sys.path.insert(0, os.path.dirname(__file__))
import props as P

SRC = sys.argv[2] if len(sys.argv) > 2 else "/mnt/user-data/uploads/HoboFighting3D/HY3D/eksport"
WORK = "/tmp/chars3d"; os.makedirs(WORK, exist_ok=True)
TEX = 1024
BODY = 0.875
VOXEL = 0.008
HEAD_Z = 0.83  # część tekstury na ciało (reszta: paleta rekwizytów)

# kto: (nazwa źródła, wysokość [m], poszerzenie XY, budżet trójkątów ciała)
CH = {
    "wiatrak": ("Wiatrak", 1.80, 1.00, 5400),
    "dlugi":   ("Dlugi",   1.92, 0.95, 5600),
    "zyleta":  ("Zyleta",  1.70, 1.00, 5500),
    "byku":    ("Byku",    2.05, 1.12, 5900),
    "ciotka":  ("Ciotka",  1.72, 1.04, 5900),
    "pasterz": ("Pasterz", 1.78, 1.08, 5500),
    "truchel": ("Truchel", 1.66, 1.16, 5700),
    "przemo":  ("Przemo",  1.84, 1.04, 5700),
    "owca":    ("Owca",    0.95, 1.00, 2600),
}


def ctx(o, sel=None):
    return bpy.context.temp_override(active_object=o, object=o, selected_objects=sel or [o],
                                     selected_editable_objects=sel or [o])


def norm_source(path):
    """Surowy GLB z Hunyuan3D -> ten sam układ co w hobo_hy3d.proc_import (1,8 m, stopy w 0)."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    o = [x for x in bpy.data.objects if x not in before and x.type == 'MESH'][0]
    me = o.data; me.transform(o.matrix_world.copy()); o.parent = None; o.matrix_world = mathutils.Matrix.Identity(4)
    for x in [x for x in bpy.data.objects if x not in before and x is not o]: bpy.data.objects.remove(x, do_unlink=True)
    co = np.empty(len(me.vertices) * 3, dtype=np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    zmin, zmax = float(co[:, 2].min()), float(co[:, 2].max()); s = 1.8 / (zmax - zmin)
    foot = co[co[:, 2] < zmin + 0.05 * (zmax - zmin)]
    cx, cy = float(foot[:, 0].mean()), float(foot[:, 1].mean())
    me.transform(mathutils.Matrix.Scale(s, 4) @ mathutils.Matrix.Translation((-cx, -cy, -zmin)))
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5); bm.to_mesh(me); bm.free()
    for p in me.polygons: p.use_smooth = True
    return o


def load(kto):
    src, H, wide, budget = CH[kto]
    bpy.ops.wm.read_homefile(use_empty=True)
    hi = norm_source(os.path.join(SRC, "..", "zrodlo", src + ".glb")); hi.name = "body_hi"
    wsrc = arm_o = None
    if kto != "owca":
        bpy.ops.import_scene.fbx(filepath=os.path.join(SRC, src, src + ".fbx"))
        wsrc = [o for o in bpy.data.objects if o.type == 'MESH' and o is not hi][0]
        arm_o = next((o for o in bpy.data.objects if o.type == 'ARMATURE'), None)
        wsrc.name = "wsrc"
        M = wsrc.matrix_world.copy(); wsrc.data.transform(M); wsrc.parent = None; wsrc.matrix_world = mathutils.Matrix.Identity(4)
        for m in list(wsrc.modifiers): wsrc.modifiers.remove(m)
    co = np.empty(len(hi.data.vertices) * 3, dtype=np.float32); hi.data.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    zmin, zmax = co[:, 2].min(), co[:, 2].max()
    s = H / (zmax - zmin)
    S = mathutils.Matrix.Diagonal((s * wide, s * wide, s, 1)) @ mathutils.Matrix.Translation((0, 0, -zmin))
    hi.data.transform(S)
    if wsrc: wsrc.data.transform(S)
    if arm_o:
        activate(arm_o)
        bpy.ops.object.mode_set(mode='EDIT')
        for b in arm_o.data.edit_bones:
            hw = arm_o.matrix_world @ b.head; tw = arm_o.matrix_world @ b.tail
            r = b.roll
            b.head = S @ hw; b.tail = S @ tw; b.roll = r
        bpy.ops.object.mode_set(mode='OBJECT')
        arm_o.matrix_world = mathutils.Matrix.Identity(4)
        arm_o.name = "rig"; arm_o.data.name = "rig"
    return hi, arm_o, wsrc, H


def fix_rig(arm_o, hi, H):
    """Porządkuje końce kości liści (FBX ich nie zapisuje) i dodaje punkty efektów."""
    co = np.array([v.co[:] for v in hi.data.vertices])
    activate(arm_o)
    if True:
        bpy.ops.object.mode_set(mode='EDIT')
        eb = arm_o.data.edit_bones
        for side in ("Left", "Right"):
            la = eb[side + "LowerArm"]; h = eb[side + "Hand"]
            d = (la.tail - la.head).normalized(); h.tail = h.head + d * 0.09 * H
            t = eb[side + "Toes"]; f = eb[side + "Foot"]
            if (t.tail - t.head).length < 0.02: t.tail = t.head + V((0, -0.06 * H, 0))
        hd = eb["Head"]
        hd.tail = V((hd.head.x, hd.head.y, co[:, 2].max()))
        ht = eb.new("HeadTop"); ht.head = hd.tail.copy(); ht.tail = ht.head + V((0, 0, 0.08)); ht.parent = hd
        bpy.ops.object.mode_set(mode='OBJECT')


def decimate(hi, budget):
    lo = hi.copy(); lo.data = hi.data.copy(); lo.name = "body"; bpy.context.scene.collection.objects.link(lo)
    rm = lo.modifiers.new("R", 'REMESH'); rm.mode = 'VOXEL'; rm.voxel_size = VOXEL; rm.use_smooth_shade = True
    with ctx(lo): bpy.ops.object.modifier_apply(modifier="R")
    n0 = len(lo.data.polygons)
    m = lo.modifiers.new("Dec", 'DECIMATE'); ntri = sum(len(p.vertices) - 2 for p in lo.data.polygons); m.ratio = min(1.0, budget / ntri); m.use_collapse_triangulate = True
    with ctx(lo): bpy.ops.object.modifier_apply(modifier="Dec")
    for p in lo.data.polygons: p.use_smooth = True
    lo.data.materials.clear()
    return lo


def transfer_weights(src, dst):
    for vg in src.vertex_groups: dst.vertex_groups.new(name=vg.name)
    dt = dst.modifiers.new("DT", 'DATA_TRANSFER'); dt.object = src; dt.use_vert_data = True
    dt.data_types_verts = {'VGROUP_WEIGHTS'}; dt.vert_mapping = 'POLYINTERP_NEAREST'
    dt.layers_vgroup_select_src = 'ALL'; dt.layers_vgroup_select_dst = 'NAME'
    activate(dst); bpy.ops.object.modifier_apply(modifier="DT")
    activate(dst)
    bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL', limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)


def new_uv(lo):
    """UV przez xatlas (duże wyspy, ciasne pakowanie) – Smart UV na szumnej siatce Hunyuan daje sieczkę."""
    import xatlas
    me = lo.data
    me.calc_loop_triangles()
    V3 = np.array([v.co[:] for v in me.vertices], dtype=np.float32)
    # większa gęstość tekseli na głowie (twarz czytelna z góry): w danych dla xatlas głowa ×1.8
    H = V3[:, 2].max(); head = V3[:, 2] > HEAD_Z * H
    if head.any() and HEAD_Z < 1:
        c = V3[head].mean(0); V3[head] = c + (V3[head] - c) * 1.8
    F = np.array([[l for l in p.vertices] for p in me.polygons], dtype=np.uint32)
    atlas = xatlas.Atlas(); atlas.add_mesh(V3, F)
    co = xatlas.ChartOptions(); co.max_iterations = 4; co.normal_deviation_weight = 1.0; co.max_cost = 4.0
    po = xatlas.PackOptions(); po.resolution = int(TEX * BODY); po.padding = 4; po.bilinear = True; po.rotate_charts = True
    atlas.generate(co, po)
    vmap, idx, uvs = atlas[0]
    while me.uv_layers: me.uv_layers.remove(me.uv_layers[0])
    uvl = me.uv_layers.new(name="UVMap")
    # xatlas może rozdzielić wierzchołki; UV przypisujemy per-loop wg kolejności trójkątów
    a = np.zeros((len(me.loops), 2), dtype=np.float32)
    for fi, p in enumerate(me.polygons):
        for k, li in enumerate(p.loop_indices):
            a[li] = uvs[idx[fi][k]]
    a *= BODY; a[:, 1] += 1 - BODY
    uvl.data.foreach_set("uv", a.ravel())
    print("UV charts", atlas.chart_count, "util", atlas.utilization)


def bake(lo, hi, kind, samples=4, margin=12):
    sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.samples = samples; sc.cycles.device = 'CPU'
    img = bpy.data.images.new("bake_" + kind, TEX, TEX, alpha=False, float_buffer=False)
    if kind == "NORMAL": img.colorspace_settings.name = 'Non-Color'
    mat = bpy.data.materials.get("lo") or bpy.data.materials.new("lo")
    mat.use_nodes = True
    if not lo.data.materials: lo.data.materials.append(mat)
    nt = mat.node_tree
    for n in [n for n in nt.nodes if n.type == 'TEX_IMAGE']: nt.nodes.remove(n)
    tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = img; nt.nodes.active = tn
    bk = sc.render.bake; bk.margin = margin; bk.margin_type = 'EXTEND'
    for o in bpy.context.scene.objects: o.select_set(False)
    if kind == "DIFFUSE":
        hi.hide_render = False
        hi.select_set(True); lo.select_set(True); bpy.context.view_layer.objects.active = lo
        bk.use_selected_to_active = True; bk.cage_extrusion = 0.03; bk.max_ray_distance = 0.08
        with ctx(lo, [hi, lo]):
            bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'}, use_selected_to_active=True,
                                cage_extrusion=0.03, max_ray_distance=0.08, margin=margin)
    else:
        lo.select_set(True); bpy.context.view_layer.objects.active = lo
        hi.hide_render = True
        with ctx(lo):
            if kind == "AO":
                bpy.ops.object.bake(type='AO', use_selected_to_active=False, margin=margin)
            else:
                bpy.ops.object.bake(type='NORMAL', normal_space='OBJECT', use_selected_to_active=False, margin=margin)
        hi.hide_render = False
    a = np.empty(TEX * TEX * 4, dtype=np.float32); img.pixels.foreach_get(a)
    return a.reshape(TEX, TEX, 4)[::-1, :, :3].copy()  # góra-dół jak w PIL


def paint(alb, ao, nrm, kto):
    """Styl 6: płaskie plamy koloru (filtr olejny), wmalowane światło z góry, ciepłe światła / chłodne cienie."""
    import cv2
    a8 = (np.clip(alb, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8) if alb.max() <= 1.0 and False else (np.clip(alb, 0, 1) * 255).astype(np.uint8)
    bgr = cv2.cvtColor(a8, cv2.COLOR_RGB2BGR)
    bgr = cv2.bilateralFilter(bgr, 5, 30, 4)
    bgr = cv2.xphoto.oilPainting(bgr, 3, 1)
    hsv = cv2.cvtColor(bgr, cv2.COLOR_BGR2HSV).astype(np.float32)
    hsv[..., 1] = np.clip(hsv[..., 1] * 1.28, 0, 255)
    hsv[..., 2] = np.clip((hsv[..., 2] - 128) * 1.12 + 136, 0, 255)
    c = cv2.cvtColor(hsv.astype(np.uint8), cv2.COLOR_HSV2RGB).astype(np.float32) / 255
    ao = cv2.GaussianBlur(ao[..., 0].astype(np.float32), (0, 0), 2.0)
    nz = nrm[..., 2] * 2 - 1  # obiekt: Z w górę
    top = np.clip(nz * 0.5 + 0.5, 0, 1)
    shade = (0.7 + 0.3 * np.clip(ao, 0, 1)) * (0.88 + 0.24 * top)
    shade = np.round(shade * 6) / 6 * 0.5 + shade * 0.5  # lekka posteryzacja światła -> „plamy”
    warm = np.array([1.05, 1.0, 0.9]); cool = np.array([0.82, 0.88, 1.06])
    k = np.clip((shade - 0.7) / 0.4, 0, 1)[..., None]
    tint = cool * (1 - k) + warm * k
    out = np.clip(c * shade[..., None] * tint, 0, 1)
    return out


def palette_strip(img):
    """Dolny pas tekstury: próbki kolorów rekwizytów (malowany gradient: jasna góra, ciemny dół)."""
    rng = np.random.default_rng(3)
    y0 = int(TEX * BODY); h = TEX - y0; w = TEX // len(P.SW)
    for i, (nm, col) in enumerate(P.SW.items()):
        c = np.array(col, dtype=np.float32) / 255
        for y in range(h):
            t = y / (h - 1)
            f = 1.18 - 0.5 * t
            tint = np.array([1.04, 1.0, 0.92]) * (1 - t) + np.array([0.85, 0.9, 1.05]) * t
            row = np.clip(c * f * tint, 0, 1)
            img[y0 + y, i * w:(i + 1) * w] = row
        # pociągnięcia pędzla
        noise = rng.normal(0, 0.025, (h, w, 1))
        img[y0:, i * w:(i + 1) * w] = np.clip(img[y0:, i * w:(i + 1) * w] + noise, 0, 1)
    return img


def quad_rig(lo):
    """Baran: szkielet czworonoga z kształtu siatki (głowa w −Y) + wagi automatyczne."""
    co = np.array([v.co[:] for v in lo.data.vertices])
    H = co[:, 2].max()
    top = co[co[:, 2] > 0.85 * H]; f = -1.0 if top[:, 1].mean() < co[:, 1].mean() else 1.0  # kierunek głowy
    ymin, ymax = co[:, 1].min(), co[:, 1].max(); L = ymax - ymin
    yf = ymin if f < 0 else ymax; yb = ymax if f < 0 else ymin
    at = lambda k: yb + (yf - yb) * k  # 0 = tył, 1 = przód
    feet = co[co[:, 2] < 0.07 * H]
    arm = bpy.data.armatures.new("rig"); ao = bpy.data.objects.new("rig", arm)
    bpy.context.scene.collection.objects.link(ao); activate(ao)
    bpy.ops.object.mode_set(mode='EDIT'); eb = arm.edit_bones

    def B(n, h, t, p=None, conn=False):
        b = eb.new(n); b.head = V(h); b.tail = V(t)
        if p: b.parent = eb[p]; b.use_connect = conn
        return b
    zb = 0.62 * H
    B("Hips", (0, at(0.18), zb), (0, at(0.40), zb + 0.01))
    B("Spine", (0, at(0.40), zb + 0.01), (0, at(0.62), zb + 0.02), "Hips", True)
    B("Chest", (0, at(0.62), zb + 0.02), (0, at(0.74), zb + 0.03), "Spine", True)
    B("Neck", (0, at(0.74), zb + 0.03), (0, at(0.84), 0.80 * H), "Chest", True)
    B("Head", (0, at(0.84), 0.80 * H), (0, at(1.0), 0.66 * H), "Neck", True)
    B("HeadTop", (0, at(0.86), H), (0, at(0.86), H + 0.06), "Head")
    B("Muzzle", (0, at(1.0), 0.62 * H), (0, at(1.0) + 0.05 * f, 0.62 * H), "Head")
    B("Tail", (0, at(0.02), 0.62 * H), (0, at(0.02) - 0.12 * f, 0.45 * H), "Hips")
    for side, sx in (("Left", 1), ("Right", -1)):
        for part, k0, par in (("Front", 0.72, "Chest"), ("Back", 0.22, "Hips")):
            yc = at(k0)
            sel = feet[(feet[:, 0] * sx > 0) & ((feet[:, 1] - (ymin + ymax) / 2) * f * (1 if part == "Front" else -1) > 0)]
            fx = float(np.median(sel[:, 0])) if len(sel) else sx * 0.12; fy = float(np.median(sel[:, 1])) if len(sel) else yc
            n = part + side
            B(n + "Upper", (fx * 0.9, fy, 0.55 * H), (fx, fy - 0.02 * f * (1 if part == "Back" else -1), 0.3 * H), par)
            B(n + "Lower", (fx, fy - 0.02 * f * (1 if part == "Back" else -1), 0.3 * H), (fx, fy, 0.08 * H), n + "Upper", True)
            B(n + "Foot", (fx, fy, 0.08 * H), (fx, fy + 0.05 * f, 0.0), n + "Lower", True)
    for b in eb: b.roll = 0
    bpy.ops.object.mode_set(mode='OBJECT')
    for vg in list(lo.vertex_groups): lo.vertex_groups.remove(vg)
    for x in bpy.context.scene.objects: x.select_set(False)
    lo.select_set(True); ao.select_set(True); bpy.context.view_layer.objects.active = ao
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    for m in list(lo.modifiers): lo.modifiers.remove(m)
    for nm in ("HeadTop", "Muzzle"):
        if nm in lo.vertex_groups: lo.vertex_groups.remove(lo.vertex_groups[nm])
    activate(lo)
    bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL', limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
    return ao, f


def main(kto):
    src, H, wide, budget = CH[kto]
    hi, arm, wsrc, H = load(kto)
    if arm: fix_rig(arm, hi, H)
    lo = decimate(hi, budget)
    for vg in list(lo.vertex_groups): lo.vertex_groups.remove(vg)
    if wsrc:
        transfer_weights(wsrc, lo)
        bpy.data.objects.remove(wsrc, do_unlink=True)
    new_uv(lo)
    alb = bake(lo, hi, "DIFFUSE")
    ao = bake(lo, hi, "AO", samples=24)
    nrm = bake(lo, hi, "NORMAL", samples=1)
    tex = paint(alb, ao, nrm, kto)
    tex = palette_strip(tex)
    from PIL import Image
    pth = os.path.join(WORK, kto + "_tex.png")
    Image.fromarray((tex * 255).astype(np.uint8)).save(pth)
    Image.fromarray((np.clip(alb, 0, 1) * 255).astype(np.uint8)).save(os.path.join(WORK, kto + "_alb.png"))
    bpy.data.objects.remove(hi, do_unlink=True)
    # materiał końcowy
    mat = bpy.data.materials["lo"]; nt = mat.node_tree
    for n in [n for n in nt.nodes if n.type == 'TEX_IMAGE']: nt.nodes.remove(n)
    im = bpy.data.images.load(pth); im.name = kto + "_tex"; im.pack()
    tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = im
    nt.links.new(tn.outputs[0], nt.nodes["Principled BSDF"].inputs["Base Color"])
    nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    mat.name = kto
    if kto == "owca":
        arm, fdir = quad_rig(lo)
    else:
        import weights
        print("weights cleaned", weights.clean_arm_weights(lo, arm, H), "bridges cut", weights.cut_bridges(lo))
    extra = P.build(kto, lo, arm, H, mat)
    if arm:
        am = lo.modifiers.new("Armature", 'ARMATURE'); am.object = arm; lo.parent = arm
    info = {"kto": kto, "tris_body": sum(len(p.vertices) - 2 for p in lo.data.polygons), "H": H, **extra}
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(WORK, kto + "_base.blend"))
    json.dump(info, open(os.path.join(WORK, kto + "_base.json"), "w"), indent=1)
    print("INFO", json.dumps(info))


if __name__ == "__main__":
    main(sys.argv[1])

# Porządek wag po transferze z modelu Hunyuan (połacie płaszcza ciągnięte przez ręce):
# wierzchołek zachowuje wagi ręki tylko w „rurze” wokół kości ręki; reszta przechodzi na najbliższą kość tułowia/nóg.
import bpy, numpy as np

BODY = ["Hips", "Spine", "Chest", "Neck", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg"]


def _seg_dist(P, a, b):
    ab = b - a; t = np.clip(((P - a) @ ab) / max(1e-9, ab @ ab), 0, 1)
    return np.linalg.norm(P - (a + t[:, None] * ab), axis=1)


def clean_arm_weights(lo, ao, H, palette_v=0.125):
    me = lo.data; n = len(me.vertices)
    P = np.array([v.co[:] for v in me.vertices])
    # wierzchołki rekwizytów (UV w pasie palety) pomijamy
    skip = np.zeros(n, bool)
    uv = me.uv_layers[0].data if me.uv_layers else None
    if uv:
        for p in me.polygons:
            for li in p.loop_indices:
                if uv[li].uv[1] < palette_v: skip[me.loops[li].vertex_index] = True
    bones = {b.name: (np.array(b.head_local[:]), np.array(b.tail_local[:])) for b in ao.data.bones}
    gi = {g.name: g.index for g in lo.vertex_groups}
    dbody = np.stack([_seg_dist(P, *bones[b]) for b in BODY if b in bones], 1)
    body_names = [b for b in BODY if b in bones]
    changed = 0
    for side in ("Left", "Right"):
        groups = [side + s for s in ("Shoulder", "UpperArm", "LowerArm", "Hand")]
        da_up = _seg_dist(P, *bones[side + "UpperArm"]); d_up = da_up / (0.085 * H)
        da_lo = np.minimum(_seg_dist(P, *bones[side + "LowerArm"]), _seg_dist(P, *bones[side + "Hand"])); d_lo = da_lo / (0.065 * H)
        # zostaje w ręce: w rurze wokół kości ALBO bliżej ręki niż tułowia/nóg
        inside = (np.minimum(d_up, d_lo) <= 0.6) | (np.minimum(da_up, da_lo) < dbody.min(1))
        handish = da_lo < 0.5 * dbody.min(1)   # wyraźnie dłoń/przedramię: bez wag nóg i bioder (dłoń stykała się z udem)
        legs = {"Hips", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg"}
        for i, v in enumerate(me.vertices):
            if skip[i]: continue
            if handish[i]:
                rem = [g.group for g in v.groups if lo.vertex_groups[g.group].name in legs]
                if rem and sum(g.weight for g in v.groups if lo.vertex_groups[g.group].name in groups) > 0.05:
                    for gidx in rem: lo.vertex_groups[gidx].remove([i])
                    changed += 1
            if inside[i]: continue
            arm_w = 0.0
            for g in list(v.groups):
                nm = lo.vertex_groups[g.group].name
                if nm in groups and not (nm.endswith("Shoulder") and dbody[i].min() < 0.12 * H):
                    arm_w += g.weight; lo.vertex_groups[g.group].remove([i])
            if arm_w > 0:
                changed += 1
                rest = sum(g.weight for g in v.groups)
                if rest < 0.05:
                    b = body_names[int(dbody[i].argmin())]
                    lo.vertex_groups[gi[b]].add([i], 1.0, 'REPLACE')
    # wierzchołki bez wag (w Godot zapadłyby się do (0,0,0)) -> najbliższa kość
    allb = [(b, *bones[b]) for b in bones if b in gi]
    for i, v in enumerate(me.vertices):
        if skip[i] or sum(g.weight for g in v.groups) >= 0.01: continue
        best = min(allb, key=lambda x: _seg_dist(P[i:i + 1], x[1], x[2])[0])
        lo.vertex_groups[gi[best[0]]].add([i], 1.0, 'REPLACE'); changed += 1
    for o in bpy.context.scene.objects: o.select_set(False)
    lo.select_set(True); bpy.context.view_layer.objects.active = lo
    bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
    return changed


if __name__ == "__main__":
    import sys, json
    kto = sys.argv[1]
    bpy.ops.wm.open_mainfile(filepath=f"/tmp/chars3d/{kto}_base.blend")
    lo = bpy.data.objects["body"]; ao = bpy.data.objects["rig"]
    H = json.load(open(f"/tmp/chars3d/{kto}_base.json"))["H"]
    print("WEIGHTS", kto, clean_arm_weights(lo, ao, H))
    bpy.ops.wm.save_as_mainfile(filepath=f"/tmp/chars3d/{kto}_base.blend")


def cut_bridges(lo):
    """Voxel remesh zlepia dłoń z udem/biodrem – usuwamy trójkąty łączące dłoń/przedramię z nogami/tułowiem
    (inaczej przy ruchu ręki rozciągają się w „patyk”)."""
    import bmesh
    me = lo.data
    names = {g.index: g.name for g in lo.vertex_groups}
    arm = lambda n: n.endswith("LowerArm") or n.endswith("Hand")
    body = lambda n: n in ("Hips", "Spine", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg")
    dom = []
    for v in me.vertices:
        g = max(v.groups, key=lambda x: x.weight, default=None)
        n = names.get(g.group, "") if g else ""
        dom.append(1 if arm(n) else (2 if body(n) else 0))
    bm = bmesh.new(); bm.from_mesh(me)
    bad = [f for f in bm.faces if {dom[v.index] for v in f.verts} >= {1, 2}]
    bmesh.ops.delete(bm, geom=bad, context='FACES')
    bm.to_mesh(me); bm.free()
    return len(bad)

# BLIND INSTINCT – postacie 3D, etap 2: animacje (od pozy do pozy + IK nóg + opóźnienia części ciała) i eksport GLB.
# python3 anim.py <kto> [out_dir]   (wejście: /tmp/chars3d/<kto>_base.blend)
#
# Kanały póz (stopnie, osie ARMATURY: X = obrót „do przodu/tyłu”, Y = „na boki”, Z = skręt wokół pionu;
# postać patrzy w −Y; ramię/noga do przodu = −X; pochylenie tułowia do przodu = +X; skręt w lewo postaci = +Z):
#   H, S, C, N, Hd            – biodra, kręgosłup, klatka, szyja, głowa (rx, ry, rz)
#   LSh, RSh, LU, RU, LL, RL, LHa, RHa – barki, ramiona, przedramiona, dłonie
#   hip  = (x, y, z) przesunięcie bioder [m]
#   fL, fR = (dx, dy, dz, pitch) cel kostki względem pozycji spoczynkowej (IK nóg, stopy trzymają ziemię)
#   LUL, RUL, LLL, RLL = FK nóg (dodawane do IK), ik = waga IK (1 = stopy przyklejone)
#   sq   = rozciąganie tułowia (1 = brak; >1 wydłużenie, <1 zgniecenie, objętość zachowana)
import bpy, sys, os, math, json, mathutils
V = mathutils.Vector
Q = mathutils.Quaternion
FPS = 30
sys.path.insert(0, os.path.dirname(__file__))

BONES = {"H": "Hips", "S": "Spine", "C": "Chest", "N": "Neck", "Hd": "Head",
         "LSh": "LeftShoulder", "RSh": "RightShoulder", "LU": "LeftUpperArm", "RU": "RightUpperArm",
         "LL": "LeftLowerArm", "RL": "RightLowerArm", "LHa": "LeftHand", "RHa": "RightHand"}
# opóźnienie (s) części ciała względem prowadzącego ruchu – nakładanie się ruchów / follow-through
LAG = {"Hips": 0.0, "Spine": 0.015, "Chest": 0.03, "Neck": 0.05, "Head": 0.075,
       "LeftShoulder": 0.03, "RightShoulder": 0.03, "LeftUpperArm": 0.045, "RightUpperArm": 0.045,
       "LeftLowerArm": 0.07, "RightLowerArm": 0.07, "LeftHand": 0.095, "RightHand": 0.095}


# ---------------------------------------------------------------- easing
def ease(kind, u):
    u = max(0.0, min(1.0, u))
    if kind == "lin": return u
    if kind == "in": return u ** 2.4                       # rozpędzanie (zamach)
    if kind == "out": return 1 - (1 - u) ** 2.4            # hamowanie
    if kind == "snap": return 1 - (1 - u) ** 5             # gwałtowny cios
    if kind == "hold": return 0.0 if u < 1 else 1.0
    if kind == "back":                                      # przelot i powrót
        c = 1.7; u -= 1; return 1 + (c + 1) * u ** 3 + c * u ** 2
    return u * u * (3 - 2 * u)                              # io


def K(t, e="io", **ch):
    return (t, e, ch)


def vadd(a, b, k=1.0):
    if isinstance(a, (int, float)): return a + b * k
    return tuple(x + y * k for x, y in zip(a, b))


def vlerp(a, b, u):
    if isinstance(a, (int, float)): return a + (b - a) * u
    return tuple(x + (y - x) * u for x, y in zip(a, b))


ZERO = {"hip": (0, 0, 0), "fL": (0, 0, 0, 0), "fR": (0, 0, 0, 0), "ik": 1.0, "sq": 1.0}


def zero_of(name):
    if name in ZERO: return ZERO[name]
    return (0.0, 0.0, 0.0)


class Clip:
    """Klip z póz kluczowych (wartości bezwzględne; brak kanału w kluczu = poza bazowa postaci)."""
    def __init__(self, name, keys, base, loop=False, events=None, lag=1.0, lead=()):
        self.base = base; self.name = name; self.keys = sorted(keys, key=lambda k: k[0]); self.loop = loop
        self.dur = self.keys[-1][0]; self.events = events or {}; self.lag = lag; self.lead = set(lead)
        self.chans = set()
        for _, _, ch in self.keys: self.chans |= set(ch)

    def sample(self, t):
        ks = self.keys
        if self.loop: t = t % self.dur
        t = max(0.0, min(self.dur, t))
        for i in range(len(ks) - 1):
            if ks[i][0] <= t <= ks[i + 1][0]:
                a, b = ks[i], ks[i + 1]
                u = 0 if b[0] == a[0] else (t - a[0]) / (b[0] - a[0])
                u = ease(b[1], u)
                bs = self.base
                return {c: vlerp(a[2].get(c, bs.get(c, zero_of(c))), b[2].get(c, bs.get(c, zero_of(c))), u) for c in self.chans}
        return {c: ks[-1][2].get(c, self.base.get(c, zero_of(c))) for c in self.chans}


class FnClip:
    def __init__(self, name, fn, dur, loop=True, events=None, lag=1.0, lead=()):
        self.name = name; self.fn = fn; self.dur = dur; self.loop = loop; self.events = events or {}
        self.lag = lag; self.lead = set(lead)

    def sample(self, t):
        if self.loop: t = t % self.dur
        return self.fn(max(0.0, min(self.dur, t)))


# ---------------------------------------------------------------- szkielet
class Rig:
    def __init__(self, ao):
        self.ao = ao; self.pb = ao.pose.bones; self.R = {}
        for b in ao.data.bones:
            self.R[b.name] = b.matrix_local.to_3x3().normalized()
        self.legs = {}
        bl = ao.data.bones
        if "LeftUpperLeg" in bl:
            for s in ("Left", "Right"):
                hip = bl[s + "UpperLeg"].head_local; knee = bl[s + "LowerLeg"].head_local; ank = bl[s + "Foot"].head_local
                p = lambda v: V((v.y, v.z))
                a = (p(knee) - p(hip)).length; b = (p(ank) - p(knee)).length
                th1 = math.atan2(-(knee.y - hip.y), -(knee.z - hip.z))   # kąt od pionu w dół, + = do przodu (−Y)
                th2 = math.atan2(-(ank.y - knee.y), -(ank.z - knee.z))
                self.legs[s] = dict(hip=hip.copy(), ank=ank.copy(), a=a, b=b, th1=th1, th2=th2)

    def q(self, bone, rx, ry, rz):
        """Obrót w osiach armatury (kolejność: bok Y, potem X, potem skręt Z) -> kwaternion lokalny kości."""
        Rm = (mathutils.Matrix.Rotation(math.radians(rz), 3, 'Z') @ mathutils.Matrix.Rotation(math.radians(rx), 3, 'X')
              @ mathutils.Matrix.Rotation(math.radians(ry), 3, 'Y'))
        R = self.R[bone]
        return (R.inverted() @ Rm @ R).to_quaternion()

    def leg_ik(self, s, off, hip_off):
        L = self.legs[s]
        tgt = L["ank"] + V(off[:3]) - V(hip_off)
        d = V((tgt.y - L["hip"].y, tgt.z - L["hip"].z))
        a, b = L["a"], L["b"]
        dist = min(d.length, (a + b) * 0.999); dist = max(dist, abs(a - b) + 1e-3)
        phi = math.atan2(-d.x, -d.y)
        beta = math.acos(max(-1, min(1, (a * a + dist * dist - b * b) / (2 * a * dist))))
        gam = math.acos(max(-1, min(1, (b * b + dist * dist - a * a) / (2 * b * dist))))
        th1 = phi + beta; th2 = phi - gam
        d1 = th1 - L["th1"]; d2 = (th2 - L["th2"]) - d1
        # rotacja „do przodu” = −X
        return -math.degrees(d1), -math.degrees(d2), math.degrees(d1 + d2) - off[3]


def apply(rig, ch, base):
    """Ustawia pozę: kanały klipu + poza bazowa postaci."""
    pb = rig.pb
    get = lambda c: ch.get(c, base.get(c, zero_of(c)))
    for k, bn in BONES.items():
        if bn not in pb: continue
        r = get(k)
        p = pb[bn]; p.rotation_mode = 'QUATERNION'; p.rotation_quaternion = rig.q(bn, *r)
    hip = get("hip")
    Rh = rig.R["Hips"]
    pb["Hips"].location = Rh.inverted() @ V(hip)
    sq = get("sq")
    if "Spine" in pb:
        pb["Spine"].scale = (1 / math.sqrt(sq), sq, 1 / math.sqrt(sq))
    ik = get("ik")
    for s, sh in (("Left", "L"), ("Right", "R")):
        if s not in rig.legs: continue
        f = get("f" + sh)
        a1, a2, a3 = rig.leg_ik(s, f, hip)
        fk1 = get(sh + "UL"); fk2 = get(sh + "LL"); fk3 = get(sh + "FT")
        pb[s + "UpperLeg"].rotation_mode = 'QUATERNION'
        pb[s + "UpperLeg"].rotation_quaternion = rig.q(s + "UpperLeg", a1 * ik + fk1[0], fk1[1], fk1[2])
        pb[s + "LowerLeg"].rotation_mode = 'QUATERNION'
        pb[s + "LowerLeg"].rotation_quaternion = rig.q(s + "LowerLeg", a2 * ik + fk2[0], fk2[1], fk2[2])
        pb[s + "Foot"].rotation_mode = 'QUATERNION'
        pb[s + "Foot"].rotation_quaternion = rig.q(s + "Foot", a3 * ik + fk3[0], fk3[1], fk3[2])


def bake_clip(rig, clip, base):
    ao = rig.ao
    act = bpy.data.actions.new(clip.name); act.use_fake_user = True
    ao.animation_data_create(); ao.animation_data.action = act
    n = max(2, int(round(clip.dur * FPS)) + (0 if clip.loop else 1))
    for i in range(n):
        t = i / FPS
        # opóźnienia: każda kość próbkuje klip trochę wcześniej (follow-through), prowadzące kości bez opóźnienia
        full = clip.sample(t)
        ch = dict(full)
        if clip.lag > 0:
            for k, bn in BONES.items():
                if k in clip.lead or bn not in LAG: continue
                lt = t - LAG[bn] * clip.lag
                if not clip.loop: lt = max(0.0, lt)
                s = clip.sample(lt)
                if k in s: ch[k] = s[k]
        apply(rig, ch, base)
        for p in rig.pb:
            p.keyframe_insert("rotation_quaternion", frame=i + 1)
            if p.name == "Hips": p.keyframe_insert("location", frame=i + 1)
            if p.name == "Spine": p.keyframe_insert("scale", frame=i + 1)
    if clip.loop:  # domknięcie pętli = klatka 0
        full = clip.sample(0.0); apply(rig, full, base)
        for p in rig.pb:
            p.keyframe_insert("rotation_quaternion", frame=n + 1)
            if p.name == "Hips": p.keyframe_insert("location", frame=n + 1)
            if p.name == "Spine": p.keyframe_insert("scale", frame=n + 1)
    for fc in _fcurves(act):
        for kp in fc.keyframe_points: kp.interpolation = 'LINEAR'
    ao.animation_data.action = None
    return act


def _fcurves(act):
    try:
        return list(act.fcurves)
    except AttributeError:
        out = []
        for layer in act.layers:
            for strip in layer.strips:
                for cb in strip.channelbags: out += list(cb.fcurves)
        return out


def export(kto, rig, out_dir, clips, extra_objs=()):
    ao = rig.ao
    for p in rig.pb:
        p.rotation_mode = 'QUATERNION'; p.rotation_quaternion = (1, 0, 0, 0); p.location = (0, 0, 0); p.scale = (1, 1, 1)
    # NLA: jedna ścieżka na klip (eksporter glTF bierze nazwy ścieżek)
    ad = ao.animation_data_create(); ad.action = None
    for t in list(ad.nla_tracks): ad.nla_tracks.remove(t)
    for act in clips:
        tr = ad.nla_tracks.new(); tr.name = act.name
        st = tr.strips.new(act.name, 1, act); tr.mute = True
    for x in bpy.context.scene.objects: x.select_set(False)
    objs = [ao] + [o for o in bpy.context.scene.objects if o.type == 'MESH' and o.parent == ao] + list(extra_objs)
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = ao
    bpy.context.scene.render.fps = FPS; bpy.context.scene.render.fps_base = 1.0
    path = os.path.join(out_dir, kto + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_animations=True,
                              export_animation_mode='NLA_TRACKS', export_force_sampling=True, export_frame_step=1,
                              export_skins=True, export_def_bones=False, export_optimize_animation_size=True,
                              export_image_format='WEBP', export_image_quality=88, export_texcoords=True,
                              export_normals=True, export_tangents=False, export_materials='EXPORT',
                              export_apply=False, export_yup=True, export_all_influences=False,
                              export_anim_single_armature=True, export_reset_pose_bones=True, export_rest_position_armature=True)
    return path


def run(kto, out_dir):
    import clips as CL
    bpy.ops.wm.open_mainfile(filepath=f"/tmp/chars3d/{kto}_base.blend")
    ao = bpy.data.objects["rig"]
    for a in list(bpy.data.actions): bpy.data.actions.remove(a)
    rig = Rig(ao)
    if kto == "owca":
        import clips_owca as CO
        clips, meta = CO.all_clips(rig)
        base = {}
    else:
        clips, meta = CL.all_clips(kto, rig)
        base = CL.STANCE[kto]
    acts = []
    info = {"anims": {}, **meta}
    for c in clips:
        b = getattr(c, "base", base)
        if kto == "owca":
            act = CO.bake(rig, c)
        else:
            act = bake_clip(rig, c, b)
        acts.append(act)
        info["anims"][c.name] = {"len": round(c.dur, 3), "loop": c.loop, "events": {k: round(v, 3) for k, v in c.events.items()}}
    path = export(kto, rig, out_dir, acts)
    info["file"] = os.path.basename(path); info["bytes"] = os.path.getsize(path)
    info["tris"] = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
    info["bones"] = len(ao.data.bones)
    info["height"] = round(max(o.dimensions.z for o in bpy.data.objects if o.type == 'MESH' and not o.name.startswith("prop")), 3)
    bpy.ops.wm.save_as_mainfile(filepath=f"/tmp/chars3d/{kto}_anim.blend")
    json.dump(info, open(f"/tmp/chars3d/{kto}_anim.json", "w"), indent=1)
    json.dump(info, open(os.path.join(os.path.dirname(__file__), "meta", kto + "_anim.json"), "w"), indent=1)
    print("ANIM", kto, json.dumps(info))


if __name__ == "__main__":
    run(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "/tmp/chars3d/out")

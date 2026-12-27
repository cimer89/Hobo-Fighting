# Baran (czworonóg): klipy FK. Kanały = nazwy kości (rx, ry, rz) w osiach armatury + "hip" (x, y, z) + "sq".
# Przód = −Y; noga do przodu = −X; głowa w dół = +X.
import math, bpy, mathutils
from anim import K, Clip, FnClip, ease, FPS, _fcurves
V = mathutils.Vector
LEGS = ["FrontLeft", "FrontRight", "BackLeft", "BackRight"]
LAG = {"Neck": 0.04, "Head": 0.07, "Tail": 0.12, "Chest": 0.02}


def apply(rig, ch):
    pb = rig.pb
    for p in pb:
        if p.name in ("HeadTop", "Muzzle"): continue
        r = ch.get(p.name, (0, 0, 0))
        p.rotation_mode = 'QUATERNION'; p.rotation_quaternion = rig.q(p.name, *r)
    pb["Hips"].location = rig.R["Hips"].inverted() @ V(ch.get("hip", (0, 0, 0)))
    sq = ch.get("sq", 1.0)
    pb["Spine"].scale = (1 / math.sqrt(sq), sq, 1 / math.sqrt(sq))


def bake(rig, clip):
    ao = rig.ao
    act = bpy.data.actions.new(clip.name); act.use_fake_user = True
    ao.animation_data_create(); ao.animation_data.action = act
    n = max(2, int(round(clip.dur * FPS)) + (0 if clip.loop else 1))
    for i in range(n + (1 if clip.loop else 0)):
        t = (i if i < n else 0) / FPS
        ch = dict(clip.sample(t))
        for bn, lg in LAG.items():
            lt = t - lg if clip.loop else max(0.0, t - lg)
            s = clip.sample(lt)
            if bn in s: ch[bn] = s[bn]
        apply(rig, ch)
        for p in rig.pb:
            p.keyframe_insert("rotation_quaternion", frame=i + 1)
            if p.name == "Hips": p.keyframe_insert("location", frame=i + 1)
            if p.name == "Spine": p.keyframe_insert("scale", frame=i + 1)
    for fc in _fcurves(act):
        for kp in fc.keyframe_points: kp.interpolation = 'LINEAR'
    ao.animation_data.action = None
    return act


def legs(**kw):
    """Skrót: legs(F=(rx_upper, rx_lower), B=...) dla wszystkich nóg przodu/tyłu."""
    out = {}
    for L in LEGS:
        k = "F" if L.startswith("Front") else "B"
        if k in kw:
            u, l = kw[k]; out[L + "Upper"] = (u, 0, 0); out[L + "Lower"] = (l, 0, 0); out[L + "Foot"] = (-(u + l), 0, 0)
    return out


def all_clips(rig):
    T = 0.85
    B = {}
    cl = []
    # idle: oddech, ogon, rzut głową
    cl.append(Clip("idle", [
        K(0, "io", Chest=(0, 0, 0), Neck=(0, 0, 0), Head=(0, 0, 0), Tail=(0, 0, -10), sq=1.0),
        K(1.1, "io", Chest=(-2, 0, 0), Neck=(-3, 0, 4), Head=(2, 0, 6), Tail=(4, 0, 12), sq=1.02, hip=(0, 0, 0.006)),
        K(2.2, "io", Chest=(0, 0, 0), Neck=(0, 0, 0), Head=(0, 0, 0), Tail=(0, 0, -10), sq=1.0),
    ], B, loop=True))

    # walk (kłus: pary po przekątnej)
    dur = 0.7 * T

    def walk(t):
        p = t / dur; ch = {}
        for L, ph in (("FrontLeft", 0), ("BackRight", 0), ("FrontRight", 0.5), ("BackLeft", 0.5)):
            a = 2 * math.pi * (p + ph)
            sw = 24 * math.cos(a)                 # + = do tyłu
            lift = max(0, math.sin(a))            # faza przenoszenia
            u = sw
            ch[L + "Upper"] = (u, 0, 0); ch[L + "Lower"] = (34 * lift, 0, 0)
            ch[L + "Foot"] = (-(u + ch[L + "Lower"][0]) * 0.6, 0, 0)
        ch["hip"] = (0, 0, -0.012 * (0.5 + 0.5 * math.cos(4 * math.pi * p)))
        ch["Spine"] = (0, 0, 3 * math.cos(2 * math.pi * p)); ch["Chest"] = (0, 0, -3 * math.cos(2 * math.pi * p))
        ch["Neck"] = (2 * math.cos(4 * math.pi * p), 0, 0); ch["Head"] = (-2 * math.cos(4 * math.pi * p), 0, 0)
        ch["Tail"] = (0, 0, 14 * math.sin(2 * math.pi * p)); ch["sq"] = 1.0
        return ch
    stride = 2 * 0.5 * math.sin(math.radians(24)) * 2
    cl.append(FnClip("walk", walk, dur, loop=True))

    # attack: szarża/uderzenie rogami
    cl.append(Clip("attack", [
        K(0),
        K(0.3 * T, "io", hip=(0, 0.08, -0.06), Chest=(-6, 0, 0), Neck=(-20, 0, 0), Head=(-14, 0, 0), Tail=(-30, 0, 0), sq=0.9,
          **legs(F=(-14, 10), B=(16, 20))),
        K(0.42 * T, "snap", hip=(0, -0.28, -0.02), Chest=(8, 0, 0), Neck=(26, 0, 0), Head=(30, 0, 0), Tail=(30, 0, 0), sq=1.12,
          **legs(F=(-30, 10), B=(30, 10))),
        K(0.56 * T, "out", hip=(0, -0.3, -0.03), Chest=(10, 0, 0), Neck=(30, 0, 0), Head=(34, 0, 0), Tail=(24, 0, 0), sq=0.94,
          **legs(F=(-26, 12), B=(26, 12))),
        K(0.95 * T, "io"),
    ], B, events={"hit": 0.42 * T}))
    # bleat: beczenie (głowa w górę, drżenie)
    keys = [K(0), K(0.25, "out", Neck=(-34, 0, 0), Head=(-26, 0, 0), Chest=(-6, 0, 0), sq=1.04)]
    for i in range(5):
        keys.append(K(0.3 + i * 0.08, "lin", Neck=(-34, 0, 3 * (-1) ** i), Head=(-28, 0, -5 * (-1) ** i), Chest=(-6, 0, 0), sq=1.04))
    keys += [K(0.9, "io", Neck=(-30, 0, 0), Head=(-22, 0, 0)), K(1.2, "io")]
    cl.append(Clip("bleat", keys, B, events={"sound": 0.28}))
    cl.append(Clip("hit", [
        K(0), K(0.06, "snap", hip=(0, 0.08, -0.02), Neck=(-22, 0, 14), Head=(-14, 0, 10), Chest=(-6, 0, 6), Tail=(-30, 0, 0), sq=0.92),
        K(0.2, "out", hip=(0, 0.05, -0.02), Neck=(-8, 0, 6), Head=(-6, 0, 4), sq=0.98), K(0.45, "io"),
    ], B, events={"impact": 0.06}))
    cl.append(Clip("ko", [
        K(0), K(0.08, "snap", hip=(0, 0.06, -0.02), Neck=(-20, 0, 10), Head=(-14, 0, 0)),
        K(0.5, "in", Hips=(0, -88, 0), hip=(0.12, 0, -0.33), Neck=(10, 20, 0), Head=(10, 10, 0), Tail=(0, 0, 20),
          **legs(F=(-20, 30), B=(20, 30))),
        K(0.62, "out", Hips=(0, -84, 0), hip=(0.12, 0, -0.3), Neck=(14, 24, 0), Head=(12, 10, 0), **legs(F=(-30, 40), B=(30, 40))),
        K(1.0, "io", Hips=(0, -90, 0), hip=(0.12, 0, -0.34), Neck=(12, 26, 0), Head=(16, 14, 0), Tail=(0, 0, 10),
          **legs(F=(-12, 20), B=(12, 20))),
    ], B, events={"impact": 0.08, "ground": 0.5}))
    cl.append(Clip("dodge", [
        K(0), K(0.08, "out", hip=(0, 0, -0.04), sq=0.94),
        K(0.2, "snap", hip=(-0.22, 0, 0.1), Spine=(0, 10, 0), Neck=(0, 0, 14), Head=(0, 0, 8), sq=1.06, **legs(F=(-20, 30), B=(20, 30))),
        K(0.34, "in", hip=(-0.24, 0, -0.03), sq=0.92), K(0.5, "io"),
    ], B, events={"evade": 0.2}))
    cl.append(Clip("victory", [
        K(0, "io", Neck=(-24, 0, 0), Head=(-18, 0, 0), Tail=(0, 0, -20)),
        K(0.3, "out", hip=(0, 0, 0.12), Neck=(-30, 0, 0), Head=(-22, 0, 0), sq=1.06, Tail=(0, 0, 20), **legs(F=(-16, 26), B=(16, 26))),
        K(0.55, "in", hip=(0, 0, -0.03), Neck=(-20, 0, 0), Head=(-16, 0, 0), sq=0.92, Tail=(0, 0, -20)),
        K(0.9, "io", Neck=(-24, 0, 0), Head=(-18, 0, 0), Tail=(0, 0, -20)),
    ], B, loop=True))
    return cl, {"walk_speed": round(0.6 / dur, 3)}

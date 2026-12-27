# Biblioteka klipów: pozy bazowe (sposób trzymania broni), tempo postaci i ataki.
# Wszystkie wartości kluczy są bezwzględne (patrz anim.py). Brak kanału = poza bazowa.
import math
from anim import K, Clip, FnClip, ease, vadd

# ---------------------------------------------------------------- pozy bazowe i charakter
STANCE = {
    "wiatrak": dict(S=(3, 0, -5), C=(2, 0, -4), Hd=(-4, 0, 6), RU=(-25, -14, 0), RL=(-122, 0, 0), RHa=(0, 0, 0),
                    LU=(-8, 14, 0), LL=(-22, 0, 0), hip=(0, 0, -0.02)),
    "dlugi": dict(S=(7, 0, 0), C=(3, 0, 0), N=(4, 0, 0), Hd=(-10, 0, -4), RU=(-14, -14, 0), RL=(-76, 0, 0),
                  LU=(-4, 12, 0), LL=(-14, 0, 0), hip=(0, 0, -0.02)),
    "zyleta": dict(S=(4, 0, -8), C=(2, 0, -6), Hd=(-3, 0, 10), RU=(-22, -10, 0), RL=(-68, 0, 0),
                   LU=(-42, 22, 0), LL=(-62, 0, 0), LHa=(10, 0, 0), hip=(0.02, 0, -0.03), fL=(0, -0.08, 0, 0), fR=(0, 0.06, 0, 0)),
    "byku": dict(S=(12, 0, 0), C=(8, 0, 0), N=(-6, 0, 0), Hd=(-12, 0, 0), RU=(-14, -6, 0), RL=(-50, 0, 0),
                 LU=(-14, 6, 0), LL=(-50, 0, 0), hip=(0, 0, -0.06), fL=(0, -0.04, 0, 0), fR=(0, 0.04, 0, 0)),
    "ciotka": dict(H=(0, 0, 6), S=(0, 4, -4), C=(-2, -3, -4), Hd=(-2, 4, 8), RU=(-18, -20, 0), RL=(-72, 0, 0),
                   RHa=(30, 0, 0), LU=(-14, 20, 0), LL=(-64, 0, 0), LHa=(30, 0, 0), hip=(0.035, 0, -0.01)),
    "pasterz": dict(S=(9, 0, 0), C=(4, 0, 0), Hd=(-10, 0, 0), RU=(-14, -14, 0), RL=(-76, 0, 0),
                    LU=(-6, 12, 0), LL=(-12, 0, 0), hip=(0, 0, -0.03)),
    "truchel": dict(S=(-4, 0, 0), C=(-2, 0, 0), Hd=(4, 0, 0), RU=(-22, -10, 0), RL=(-96, 0, 0),
                    LU=(-6, 14, 0), LL=(-26, 0, 0), hip=(0, 0, -0.02)),
    "przemo": dict(S=(1, 0, 0), C=(0, 0, 0), RU=(-10, -12, 0), RL=(-46, 0, 0), LU=(-8, 12, 0), LL=(-22, 0, 0),
                   hip=(0, 0, -0.01)),
}
TEMPO = {"wiatrak": 1.0, "dlugi": 1.05, "zyleta": 0.85, "byku": 1.25, "ciotka": 0.95, "pasterz": 1.15,
         "truchel": 0.95, "przemo": 0.9, "owca": 0.85}
ARM_SWING = {"wiatrak": (22, 0), "dlugi": (26, 4), "zyleta": (6, 4), "byku": (16, 16), "ciotka": (12, 12),
             "pasterz": (20, 4), "truchel": (24, 6), "przemo": (18, 6)}  # (lewa, prawa) amplituda [°]


def A(base, c, d):
    return vadd(base.get(c, (0, 0, 0)), d)


# ---------------------------------------------------------------- wspólne
def idle(st, T, kto):
    d = 2.6 * T
    br = {"byku": 1.6, "truchel": 1.3}.get(kto, 1.0)
    keys = [
        K(0, "io", C=A(st, "C", (-2 * br, 0, 0)), S=A(st, "S", (-1, 0, 0)), sq=1.0, hip=A(st, "hip", (0, 0, 0)),
          Hd=A(st, "Hd", (1, 0, 0)), LU=A(st, "LU", (0, 2, 0)), RU=A(st, "RU", (0, -1, 0))),
        K(d * 0.5, "io", C=A(st, "C", (2 * br, 0, 1.5)), S=A(st, "S", (1.5, 0, 2)), sq=1 - 0.012 * br,
          hip=A(st, "hip", (0.012, 0, -0.012 * br)), Hd=A(st, "Hd", (-1.5, 0, -2)), LU=A(st, "LU", (-2, -1, 0)),
          RU=A(st, "RU", (-1, 1, 0))),
        K(d, "io", C=A(st, "C", (-2 * br, 0, 0)), S=A(st, "S", (-1, 0, 0)), sq=1.0, hip=A(st, "hip", (0, 0, 0)),
          Hd=A(st, "Hd", (1, 0, 0)), LU=A(st, "LU", (0, 2, 0)), RU=A(st, "RU", (0, -1, 0))),
    ]
    if kto == "ciotka":  # magia: dłonie krążą
        keys[1][2].update(RL=A(st, "RL", (-10, 0, 0)), LL=A(st, "LL", (-8, 0, 0)), RHa=A(st, "RHa", (-15, 0, 10)), LHa=A(st, "LHa", (-15, 0, -10)))
    if kto == "dlugi":
        keys[1][2].update(hip=A(st, "hip", (0.03, 0, -0.012)), S=A(st, "S", (1.5, -3, 2)))
    return Clip("idle", keys, st, loop=True)


def gait(st, T, kto, rig, run=False):
    legL = rig.legs["Left"]["a"] + rig.legs["Left"]["b"]
    stride = (0.75 if run else 0.56) * legL
    dur = (0.56 if run else 1.0) * T * (1.0 if kto != "byku" else 0.9)
    stance_f = 0.4 if run else 0.6
    lift = (0.16 if run else 0.09) * legL
    bob = (0.05 if run else 0.025) * legL
    sw_l, sw_r = ARM_SWING.get(kto, (18, 18))
    if run: sw_l, sw_r = sw_l * 1.8 + 10, sw_r * 1.8 + 10
    lean = 22 if run else 4

    def foot(ph):
        ph %= 1.0
        if ph < stance_f:
            u = ph / stance_f
            dy = -stride / 2 + stride * u
            pitch = 15 * max(0, 1 - u / 0.15) - 22 * max(0, (u - 0.75) / 0.25)
            return (0, dy, 0.0, pitch)
        u = (ph - stance_f) / (1 - stance_f)
        dy = stride / 2 - stride * ease("io", u)
        dz = lift * math.sin(math.pi * u) ** 0.8
        pitch = -22 * (1 - u) + 15 * ease("in", u)
        return (0, dy, dz, pitch)

    def fn(t):
        p = t / dur
        c2 = math.cos(2 * math.pi * p)
        ch = {}
        ch["fL"] = vadd(st.get("fL", (0, 0, 0, 0)), foot(p)) if False else foot(p)
        ch["fR"] = foot(p + 0.5)
        bz = -bob * (0.5 + 0.5 * math.cos(4 * math.pi * (p - 0.06))) - 0.03 * legL - (0.06 * legL if run else 0)
        ch["hip"] = (0.018 * legL * c2, 0.0, bz + st.get("hip", (0, 0, 0))[2] * 0.5)
        ch["H"] = (0, 0, 6 * c2)
        ch["S"] = A(st, "S", (lean, 0, -3 * c2))
        ch["C"] = A(st, "C", (lean * 0.3, 0, -6 * c2))
        ch["Hd"] = A(st, "Hd", (-lean * 0.9 + (25 if run and kto == "byku" else 0), 0, 3 * c2))
        ch["LU"] = A(st, "LU", (sw_l * c2, 0, 0))
        ch["RU"] = A(st, "RU", (-sw_r * c2, 0, 0))
        ch["LL"] = A(st, "LL", (-6 - 6 * max(0, -c2) - (40 if run else 0), 0, 0))
        ch["RL"] = A(st, "RL", (-6 * max(0, c2) - (25 if run and sw_r > 20 else 0), 0, 0))
        ch["sq"] = 1.0 + (0.03 if run else 0.012) * math.cos(4 * math.pi * (p - 0.15))
        return ch
    name = "charge" if run else "walk"
    # prędkość, przy której stopy nie ślizgają się: cykl (2 kroki) = stride / stance_f
    return FnClip(name, fn, dur, loop=True, lead=("LU", "RU", "LL", "RL")), (stride / stance_f) / dur


def hit(st, T):
    d = 0.5 * T
    return Clip("hit", [
        K(0),
        K(0.06, "snap", C=A(st, "C", (-24, 0, 10)), S=A(st, "S", (-10, 0, 5)), Hd=A(st, "Hd", (-28, 0, -12)),
          hip=A(st, "hip", (0, 0.12, -0.04)), LU=A(st, "LU", (8, -14, 0)), RU=A(st, "RU", (6, 12, 0)), sq=0.93),
        K(0.2, "out", C=A(st, "C", (-9, 0, 4)), S=A(st, "S", (-4, 0, 2)), Hd=A(st, "Hd", (-6, 0, -4)),
          hip=A(st, "hip", (0, 0.05, -0.04)), sq=0.98),
        K(d, "io"),
    ], st, lag=0.6, events={"impact": 0.06})


def ko(st, T, rig):
    hz = rig.R and rig.ao.data.bones["Hips"].head_local.z
    lie = -(hz - 0.13 * hz / 0.9)
    d = 1.4 * T
    return Clip("ko", [
        K(0),
        K(0.08 * T, "snap", C=A(st, "C", (-18, 0, 10)), Hd=A(st, "Hd", (-24, 0, -10)), hip=A(st, "hip", (0, 0.08, -0.03)),
          LU=A(st, "LU", (10, -30, 0)), RU=A(st, "RU", (10, 30, 0)), sq=0.92),
        K(0.42 * T, "out", S=(-6, 0, 6), C=(-12, 0, 8), Hd=(-18, 0, 10), hip=(0, 0.12, -0.28 * hz), sq=0.95,
          LU=(-30, -55, 0), RU=(-40, 55, 0), LL=(-40, 0, 0), RL=(-30, 0, 0), fL=(0, -0.05, 0, 0), fR=(0, 0.04, 0, 0)),
        K(0.8 * T, "in", H=(-84, 0, 6), S=(-4, 0, 0), C=(-4, 0, 0), Hd=(-10, 0, 0), hip=(0, 0.42 * hz, lie + 0.02),
          ik=0.0, LUL=(-6, 4, 0), RUL=(-18, -4, 0), LLL=(18, 0, 0), RLL=(30, 0, 0),
          LU=(-100, -70, 0), RU=(-110, 70, 0), LL=(-20, 0, 0), RL=(-30, 0, 0), sq=0.9),
        K(0.95 * T, "out", H=(-88, 0, 6), hip=(0, 0.44 * hz, lie + 0.06), ik=0.0, LUL=(-12, 4, 0), RUL=(-26, -4, 0),
          LLL=(24, 0, 0), RLL=(36, 0, 0), LU=(-120, -75, 0), RU=(-125, 75, 0), Hd=(-14, 0, 6), sq=1.02),
        K(d, "io", H=(-90, 0, 5), hip=(0, 0.45 * hz, lie), ik=0.0, LUL=(-4, 6, 0), RUL=(-14, -6, 0),
          LLL=(10, 0, 0), RLL=(26, 0, 0), LU=(-115, -80, 0), RU=(-120, 80, 0), LL=(-15, 0, 0), RL=(-20, 0, 0),
          Hd=(-6, 0, 18), sq=1.0),
    ], st, lag=0.8, events={"impact": 0.08 * T, "ground": 0.8 * T})


def dodge(st, T):
    d = 0.55 * T
    return Clip("dodge", [
        K(0),
        K(0.07 * T, "out", hip=A(st, "hip", (0.03, 0, -0.05)), S=A(st, "S", (4, 4, 0))),
        K(0.2 * T, "snap", hip=A(st, "hip", (-0.3, 0.04, -0.13)), S=A(st, "S", (6, -22, -10)), C=A(st, "C", (2, -10, -6)),
          Hd=A(st, "Hd", (-4, 12, 6)), LU=A(st, "LU", (-10, -35, 0)), LL=A(st, "LL", (-20, 0, 0)),
          fR=(-0.2, 0.02, 0, 0), sq=0.95),
        K(0.34 * T, "out", hip=A(st, "hip", (-0.26, 0.03, -0.11)), S=A(st, "S", (4, -17, -8)), C=A(st, "C", (2, -7, -4)),
          Hd=A(st, "Hd", (-2, 8, 4)), LU=A(st, "LU", (-6, -25, 0)), fR=(-0.2, 0.02, 0, 0)),
        K(d, "io"),
    ], st, events={"evade": 0.2 * T})


def block(st, T):
    d = 0.5 * T
    g = dict(LU=(-70, 30, -40), LL=(-110, 0, 0), RU=A(st, "RU", (-20, 0, 10)), S=A(st, "S", (8, 0, 8)),
             C=A(st, "C", (6, 0, 6)), Hd=A(st, "Hd", (10, 0, -6)), hip=A(st, "hip", (0, 0.04, -0.06)), sq=0.95)
    return Clip("block", [K(0), K(0.08 * T, "snap", **g), K(0.3 * T, "out", **g), K(d, "io")], st,
                events={"impact": 0.08 * T}, lead=("LU", "LL"))


def victory(st, T, arm="R"):
    d = 1.3 * T
    U, L = (arm + "U", arm + "L")
    up = dict(RU=(-168, -8, 0), RL=(-12, 0, 0), LU=(-20, 30, 0), LL=(-110, 0, 0)) if arm == "R" else \
        dict(LU=(-168, 8, 0), LL=(-12, 0, 0), RU=(-20, -30, 0), RL=(-110, 0, 0))
    keys = [
        K(0, "io", S=A(st, "S", (-8, 0, 0)), C=A(st, "C", (-6, 0, 0)), Hd=A(st, "Hd", (-14, 0, 0)), hip=A(st, "hip", (0, 0, -0.02)), sq=1.0, **up),
        K(d * 0.35, "out", S=A(st, "S", (-12, 0, 4)), C=A(st, "C", (-9, 0, 3)), Hd=A(st, "Hd", (-18, 0, 6)),
          hip=A(st, "hip", (0, 0, 0.05)), sq=1.05, **{k: vadd(v, (-8, 0, 0)) for k, v in up.items()}),
        K(d * 0.7, "in", S=A(st, "S", (-6, 0, -2)), C=A(st, "C", (-4, 0, -2)), Hd=A(st, "Hd", (-12, 0, -4)),
          hip=A(st, "hip", (0, 0, -0.04)), sq=0.96, **up),
        K(d, "io", S=A(st, "S", (-8, 0, 0)), C=A(st, "C", (-6, 0, 0)), Hd=A(st, "Hd", (-14, 0, 0)), hip=A(st, "hip", (0, 0, -0.02)), sq=1.0, **up),
    ]
    return Clip("victory", keys, st, loop=True)


# ---------------------------------------------------------------- ataki
def attack(kto, st, T):
    if kto == "wiatrak":  # zamach toporem znad głowy
        return Clip("attack", [
            K(0),
            K(0.34 * T, "io", RU=(-150, -38, 0), RL=(-62, 0, 0), RHa=(0, 0, 0), LU=(-140, 38, 0), LL=(-40, 0, 0),
              S=(-10, 0, 12), C=(-10, 0, 8), Hd=(-6, 0, -6), hip=(0, 0.06, -0.05), sq=1.05),
            K(0.4 * T, "lin", RU=(-158, -40, 0), RL=(-60, 0, 0), LU=(-145, 40, 0), S=(-12, 0, 13), C=(-11, 0, 9), sq=1.06,
              hip=(0, 0.06, -0.05)),
            K(0.5 * T, "snap", RU=(-58, -28, 24), RL=(-12, 0, 0), RHa=(45, 0, 0), LU=(-62, 36, -24), LL=(-18, 0, 0),
              S=(20, 0, -10), C=(14, 0, -8), Hd=(-10, 0, 6), hip=(0, -0.14, -0.14), fL=(0, -0.3, 0, 0), fR=(0, 0.05, 0, 0), sq=0.92),
            K(0.66 * T, "out", RU=(-52, -28, 24), RL=(-10, 0, 0), RHa=(50, 0, 0), LU=(-56, 36, -24), LL=(-16, 0, 0),
              S=(24, 0, -12), C=(16, 0, -9), Hd=(-12, 0, 6), hip=(0, -0.15, -0.16), fL=(0, -0.3, 0, 0), fR=(0, 0.05, 0, 0), sq=0.95),
            K(1.15 * T, "io"),
        ], st, events={"hit": 0.5 * T}, lead=("RU", "RL", "RHa"))
    if kto == "dlugi":  # pchnięcie włócznią
        return Clip("attack", [
            K(0),
            K(0.3 * T, "io", RU=(12, -12, 0), RL=(-82, 0, 0), RHa=(70, 0, 0), LU=(-50, 30, 0), LL=(-60, 0, 0),
              S=(0, 0, -24), C=(0, 0, -14), Hd=(-6, 0, 30), hip=(0, 0.08, -0.06), sq=0.97),
            K(0.4 * T, "snap", RU=(-82, -14, 0), RL=(-4, 0, 0), RHa=(58, 0, 0), LU=(-30, 40, 0), LL=(-20, 0, 0),
              S=(16, 0, 8), C=(8, 0, 4), Hd=(-18, 0, -22), hip=(0, -0.2, -0.12), fL=(0, -0.36, 0, 0), fR=(0, 0.06, 0, 0), sq=1.06),
            K(0.56 * T, "out", RU=(-80, -14, 0), RL=(-6, 0, 0), RHa=(56, 0, 0), LU=(-28, 40, 0), LL=(-22, 0, 0),
              S=(18, 0, 10), C=(9, 0, 5), Hd=(-20, 0, -24), hip=(0, -0.21, -0.13), fL=(0, -0.36, 0, 0), fR=(0, 0.06, 0, 0)),
            K(0.95 * T, "io"),
        ], st, events={"hit": 0.4 * T}, lead=("RU", "RL", "RHa"))
    if kto == "zyleta":  # przyłożenie i strzał z karabinu
        aim = dict(RU=(-78, -26, 15), RL=(-12, 0, 0), RHa=(0, 0, 0), LU=(-84, 40, -25), LL=(-16, 0, 0), Hd=(10, 0, 4),
                   S=(2, 0, -14), C=(0, 0, -10), hip=(0.02, 0, -0.04))
        return Clip("attack", [
            K(0),
            K(0.2 * T, "out", **aim),
            K(0.36 * T, "lin", **aim),
            K(0.39 * T, "snap", **{**aim, "RU": (-96, -26, 15), "RL": (-18, 0, 0), "RHa": (-12, 0, 0), "LU": (-96, 40, -25),
                                   "C": (-8, 0, -10), "Hd": (2, 0, 4), "hip": (0.02, 0.05, -0.04)}),
            K(0.56 * T, "out", **aim),
            K(0.85 * T, "io"),
        ], st, events={"hit": 0.39 * T}, lead=("RU", "RL", "RHa", "LU", "LL"))
    if kto == "byku":  # cios pięścią
        return Clip("attack", [
            K(0),
            K(0.24 * T, "io", RU=(28, -12, 0), RL=(-112, 0, 0), LU=(-52, 10, 0), LL=(-80, 0, 0), S=(14, 0, -30),
              C=(8, 0, -14), Hd=(-14, 0, 26), hip=(0, 0.07, -0.12), sq=0.95),
            K(0.33 * T, "snap", RU=(-86, -20, 20), RL=(-4, 0, 0), RHa=(0, 0, 0), LU=(-20, 10, 0), LL=(-70, 0, 0),
              S=(22, 0, 32), C=(12, 0, 16), Hd=(-22, 0, -28), hip=(0, -0.18, -0.12), fL=(0, -0.3, 0, 0), fR=(0, 0.05, 0, 0), sq=1.05),
            K(0.48 * T, "out", RU=(-84, -20, 20), RL=(-8, 0, 0), LU=(-18, 10, 0), LL=(-70, 0, 0), S=(24, 0, 34),
              C=(13, 0, 17), Hd=(-23, 0, -30), hip=(0, -0.19, -0.13), fL=(0, -0.3, 0, 0), fR=(0, 0.05, 0, 0)),
            K(0.8 * T, "io"),
        ], st, events={"hit": 0.33 * T}, lead=("RU", "RL"))
    if kto == "ciotka":  # czar oburącz
        return Clip("attack", [
            K(0),
            K(0.36 * T, "io", RU=(14, -34, 0), RL=(-110, 0, 0), RHa=(-30, 0, 0), LU=(10, 34, 0), LL=(-110, 0, 0),
              LHa=(-30, 0, 0), S=(-12, 0, -16), C=(-8, 0, -10), Hd=(-10, 0, 10), hip=(0, 0.06, -0.03), sq=1.04),
            K(0.48 * T, "snap", RU=(-88, -22, 18), RL=(-4, 0, 0), RHa=(62, 0, 0), LU=(-88, 22, -18), LL=(-4, 0, 0),
              LHa=(62, 0, 0), S=(14, 0, 6), C=(8, 0, 4), Hd=(-14, 0, -4), hip=(0, -0.1, -0.03), fL=(0, -0.2, 0, 0), sq=1.06),
            K(0.68 * T, "out", RU=(-84, -22, 18), RL=(-8, 0, 0), RHa=(56, 0, 0), LU=(-84, 22, -18), LL=(-8, 0, 0),
              LHa=(56, 0, 0), S=(16, 0, 6), C=(9, 0, 4), Hd=(-15, 0, -4), hip=(0, -0.11, -0.04), fL=(0, -0.2, 0, 0)),
            K(1.0 * T, "io"),
        ], st, events={"hit": 0.48 * T}, lead=("RU", "RL", "LU", "LL"))
    if kto == "pasterz":  # cios kijem z ukosa
        return Clip("attack", [
            K(0),
            K(0.34 * T, "io", RU=(-140, -26, 0), RL=(-48, 0, 0), RHa=(0, 0, 0), LU=(-40, 20, 0), LL=(-60, 0, 0),
              S=(-8, 0, -22), C=(-6, 0, -12), Hd=(-6, 0, 20), hip=(0, 0.06, -0.06), sq=1.04),
            K(0.46 * T, "snap", RU=(-56, -18, 20), RL=(-10, 0, 0), RHa=(58, 0, 0), LU=(-20, 30, 0), LL=(-30, 0, 0),
              S=(18, 0, 18), C=(10, 0, 10), Hd=(-16, 0, -16), hip=(0, -0.12, -0.1), fL=(0, -0.26, 0, 0), sq=0.93),
            K(0.62 * T, "out", RU=(-52, -18, 20), RL=(-10, 0, 0), RHa=(62, 0, 0), S=(20, 0, 20), C=(11, 0, 11),
              Hd=(-17, 0, -17), hip=(0, -0.13, -0.11), fL=(0, -0.26, 0, 0), LU=(-20, 30, 0), LL=(-30, 0, 0), sq=0.96),
            K(1.05 * T, "io"),
        ], st, events={"hit": 0.46 * T}, lead=("RU", "RL", "RHa"))
    if kto == "truchel":  # rzut fiolką
        return Clip("attack", [
            K(0),
            K(0.3 * T, "io", RU=(-150, -24, 0), RL=(-96, 0, 0), RHa=(-20, 0, 0), LU=(-70, 26, 0), LL=(-10, 0, 0),
              S=(-12, 0, -22), C=(-8, 0, -12), Hd=(-6, 0, 16), hip=(0, 0.07, -0.02), sq=1.04),
            K(0.42 * T, "snap", RU=(-74, -20, 15), RL=(-8, 0, 0), RHa=(30, 0, 0), LU=(-10, 20, 0), LL=(-40, 0, 0),
              S=(18, 0, 18), C=(10, 0, 10), Hd=(-16, 0, -14), hip=(0, -0.12, -0.06), fL=(0, -0.24, 0, 0), sq=0.95),
            K(0.58 * T, "out", RU=(-60, -8, 0), RL=(-10, 0, 0), RHa=(40, 0, 0), LU=(-10, 20, 0), LL=(-40, 0, 0),
              S=(22, 0, 20), C=(12, 0, 11), Hd=(-18, 0, -15), hip=(0, -0.13, -0.07), fL=(0, -0.24, 0, 0)),
            K(0.95 * T, "io"),
        ], st, events={"release": 0.42 * T, "hit": 0.42 * T, "flask_back": 0.8 * T}, lead=("RU", "RL", "RHa"))
    if kto == "przemo":  # strzał z pistoletu
        aim = dict(RU=(-86, -22, 16), RL=(-4, 0, 0), RHa=(0, 0, 0), LU=(-72, 40, -35), LL=(-34, 0, 0), Hd=(6, 0, 0),
                   S=(2, 0, -6), C=(0, 0, -4))
        return Clip("attack", [
            K(0),
            K(0.16 * T, "out", **aim),
            K(0.3 * T, "lin", **aim),
            K(0.33 * T, "snap", **{**aim, "RU": (-102, -22, 16), "RL": (-10, 0, 0), "RHa": (-14, 0, 0), "LU": (-84, 40, -35),
                                   "C": (-5, 0, -4)}),
            K(0.48 * T, "out", **aim),
            K(0.75 * T, "io"),
        ], st, events={"hit": 0.33 * T}, lead=("RU", "RL", "RHa", "LU", "LL"))
    raise KeyError(kto)


def extras(kto, st, T, rig):
    out = []
    if kto == "byku":
        out.append(Clip("jump", [
            K(0),
            K(0.24 * T, "out", hip=(0, 0.02, -0.24), S=(26, 0, 0), C=(12, 0, 0), Hd=(-24, 0, 0), RU=(34, -10, 0),
              LU=(34, 10, 0), RL=(-30, 0, 0), LL=(-30, 0, 0), sq=0.88),
            K(0.36 * T, "snap", hip=(0, -0.05, 0.5), S=(-4, 0, 0), C=(-4, 0, 0), Hd=(-6, 0, 0), RU=(-130, -10, 0),
              LU=(-130, 10, 0), RL=(-20, 0, 0), LL=(-20, 0, 0), fL=(0, 0.04, 0.42, -30), fR=(0, 0.1, 0.44, -30), sq=1.1),
            K(0.58 * T, "out", hip=(0, -0.05, 0.72), S=(14, 0, 0), C=(6, 0, 0), Hd=(-16, 0, 0), RU=(-90, -16, 0),
              LU=(-90, 16, 0), RL=(-60, 0, 0), LL=(-60, 0, 0), fL=(0, -0.02, 0.52, 0), fR=(0, 0.02, 0.52, 0), sq=1.0),
            K(0.8 * T, "in", hip=(0, 0, -0.24), S=(26, 0, 0), C=(12, 0, 0), Hd=(-22, 0, 0), RU=(10, -24, 0),
              LU=(10, 24, 0), RL=(-40, 0, 0), LL=(-40, 0, 0), fL=(0, -0.04, 0, 0), fR=(0, 0.04, 0, 0), sq=0.86),
            K(0.92 * T, "out", hip=(0, 0, -0.16), S=(20, 0, 0), C=(10, 0, 0), Hd=(-18, 0, 0), sq=0.95),
            K(1.2 * T, "io"),
        ], st, events={"takeoff": 0.36 * T, "land": 0.8 * T}))
    if kto == "truchel":
        out.append(Clip("teleport", [
            K(0),
            K(0.2 * T, "out", hip=(0, 0, -0.12), S=(18, 0, 0), C=(10, 0, 0), RU=(-40, 30, 0), RL=(-110, 0, 0),
              LU=(-40, -30, 0), LL=(-110, 0, 0), Hd=(10, 0, 0), sq=0.9),
            K(0.42 * T, "snap", H=(0, 0, 120), hip=(0, 0, 0.06), S=(-8, 0, 0), C=(-6, 0, 0), RU=(-170, -14, 0), RL=(-10, 0, 0),
              LU=(-170, 14, 0), LL=(-10, 0, 0), Hd=(-14, 0, 0), fL=(0, 0, 0.04, -35), fR=(0, 0, 0.04, -35), sq=1.14),
            K(0.75 * T, "out", H=(0, 0, 300), hip=(0, 0, 0.1), S=(-10, 0, 0), C=(-8, 0, 0), RU=(-176, -10, 0), RL=(-6, 0, 0),
              LU=(-176, 10, 0), LL=(-6, 0, 0), Hd=(-16, 0, 0), fL=(0, 0, 0.06, -40), fR=(0, 0, 0.06, -40), sq=1.18),
        ], st, events={"vanish": 0.5 * T}))
    if kto == "przemo":
        out.append(Clip("drone", [
            K(0),
            K(0.25 * T, "out", LU=(-110, 24, 0), LL=(-40, 0, 0), LHa=(-10, 0, 0), Hd=(-18, 0, 8), S=(-4, 0, 6), C=(-4, 0, 4)),
            K(0.42 * T, "snap", LU=(-140, 20, 0), LL=(-8, 0, 0), LHa=(30, 0, 0), Hd=(-24, 0, 8), S=(-6, 0, 6), C=(-6, 0, 4), sq=1.03),
            K(0.62 * T, "out", LU=(-136, 20, 0), LL=(-12, 0, 0), LHa=(26, 0, 0), Hd=(-22, 0, 8), S=(-5, 0, 6), C=(-5, 0, 4)),
            K(1.0 * T, "io"),
        ], st, events={"launch": 0.42 * T}, lead=("LU", "LL", "LHa")))
    return out


def all_clips(kto, rig):
    st = STANCE[kto]; T = TEMPO[kto]
    walk, wspeed = gait(st, T, kto, rig)
    cl = [idle(st, T, kto), walk, attack(kto, st, T), hit(st, T), ko(st, T, rig), dodge(st, T), block(st, T),
          victory(st, T, "L" if kto in ("ciotka",) else "R")]
    meta = {"walk_speed": round(wspeed, 3)}
    if kto == "byku":
        ch, cs = gait(st, T, kto, rig, run=True); cl.append(ch); meta["charge_speed"] = round(cs, 3)
    cl += extras(kto, st, T, rig)
    return cl, meta

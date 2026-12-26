# Dekoracje i gagi (sprite'y z przezroczystością). Każdy sprite = osobny PNG w src/sprites/ (źródło atlasu).
# Kotwica (punkt postawienia) zapisywana w PROPS -> manifest.json.
import math, random
import cairocffi as cairo
from common import *

PROPS = {}     # nazwa -> {"anchor": [x, y], "note": "..."}


def reg(a, name, anchor, note):
    a.save(name)
    PROPS[name] = {"anchor": [round(anchor[0], 1), round(anchor[1], 1)], "size": [a.w, a.h], "note": note}


SKIN = '#f0bf90'
IRON = '#34403a'


# ——— latarnia ———
def lamp():
    a = Art(70, 252)
    cx = 35
    # podstawa
    a.shape(poly([(cx - 16, 248), (cx + 16, 248), (cx + 11, 226), (cx - 11, 226)]), IRON, lw=3)
    a.shape(rrect(cx - 13, 220, 26, 8, 3), light(IRON, 0.1), lw=2.6)
    # słup (lekko zwężany) z ozdobnymi pierścieniami
    a.shape(poly([(cx - 6, 222), (cx + 6, 222), (cx + 4, 64), (cx - 4, 64)]), IRON, lw=3, d1=3, d2=1.2)
    for y in (180, 120):
        a.shape(rrect(cx - 8, y, 16, 7, 3), light(IRON, 0.12), lw=2.4, d1=2, d2=1)
    # ramię ozdobne
    a.stroke(smooth([(cx, 78), (cx - 14, 70), (cx - 12, 58), (cx - 4, 60)], closed=False), INK, 5)
    a.stroke(smooth([(cx, 78), (cx - 14, 70), (cx - 12, 58), (cx - 4, 60)], closed=False), IRON, 2.4)
    a.stroke(smooth([(cx, 78), (cx + 14, 70), (cx + 12, 58), (cx + 4, 60)], closed=False), INK, 5)
    a.stroke(smooth([(cx, 78), (cx + 14, 70), (cx + 12, 58), (cx + 4, 60)], closed=False), IRON, 2.4)
    # klosz
    a.shape(poly([(cx - 18, 22), (cx + 18, 22), (cx + 12, 58), (cx - 12, 58)]), '#ffd27a', lw=3, d1=6, d2=2.5, shade=0.12, deep=0.22)
    a.fill(poly([(cx - 12, 26), (cx - 6, 26), (cx - 4, 52), (cx - 8, 52)]), '#fff3c4', 0.85)
    a.stroke(lambda c: (c.move_to(cx, 22), c.line_to(cx, 58)), IRON, 2.2)
    a.shape(poly([(cx - 22, 24), (cx, 6), (cx + 22, 24)]), IRON, lw=3, d1=3, d2=1)
    a.shape(circle(cx, 6, 4), IRON, lw=2.2)
    a.shape(rrect(cx - 13, 56, 26, 7, 2), IRON, lw=2.4)
    reg(a, 'lamp', (cx, 248), 'latarnia uliczna (stoi na chodniku)')


def glow(name, size, col, a0=0.55):
    a = Art(size, size)
    g = cairo.RadialGradient(size / 2, size / 2, 0, size / 2, size / 2, size / 2)
    r, gg, b, _ = rgb(col)
    g.add_color_stop_rgba(0, r, gg, b, a0)
    g.add_color_stop_rgba(0.35, r, gg, b, a0 * 0.45)
    g.add_color_stop_rgba(1, r, gg, b, 0)
    a.c.set_source(g); a.c.paint()
    reg(a, name, (size / 2, size / 2), 'łuna addytywna (blend add)')


# ——— postacie gagów ———
def face(a, cx, cy, r, mood='angry', glasses=False, mustache=False):
    a.shape(circle(cx, cy, r), SKIN, lw=2.6)
    ex = r * 0.38
    if mood == 'angry':
        for sx in (-1, 1):
            a.fill(circle(cx + sx * ex, cy - r * 0.05, r * 0.13), INK)
            a.stroke(lambda c, sx=sx: (c.move_to(cx + sx * ex * 1.6, cy - r * 0.42), c.line_to(cx + sx * ex * 0.4, cy - r * 0.22)), INK, 2.4)
        a.flat(ellipse(cx, cy + r * 0.48, r * 0.3, r * 0.2), '#7a1f1f', lw=2)
        a.fill(rect(cx - r * 0.22, cy + r * 0.32, r * 0.44, r * 0.08), '#ffffff')
    elif mood == 'sleep':
        for sx in (-1, 1):
            a.stroke(lambda c, sx=sx: (c.move_to(cx + sx * ex - r * 0.16, cy), c.curve_to(cx + sx * ex - r * 0.05, cy + r * 0.12, cx + sx * ex + r * 0.05, cy + r * 0.12, cx + sx * ex + r * 0.16, cy)), INK, 2)
        a.flat(ellipse(cx, cy + r * 0.45, r * 0.13, r * 0.11), '#7a3030', lw=1.6)
    else:   # happy
        for sx in (-1, 1):
            a.fill(circle(cx + sx * ex, cy - r * 0.05, r * 0.12), INK)
        a.stroke(lambda c: c.arc(cx, cy + r * 0.2, r * 0.38, 0.15 * math.pi, 0.85 * math.pi), INK, 2.4)
    a.fill(ellipse(cx + r * 0.05, cy + r * 0.18, r * 0.16, r * 0.12), dark(SKIN, 0.15))
    a.fill(circle(cx - r * 0.55, cy + r * 0.3, r * 0.14), '#e88a7a', 0.6)
    a.fill(circle(cx + r * 0.55, cy + r * 0.3, r * 0.14), '#e88a7a', 0.6)
    if glasses:
        for sx in (-1, 1):
            a.stroke(circle(cx + sx * ex, cy - r * 0.05, r * 0.26), INK, 2)
        a.stroke(lambda c: (c.move_to(cx - ex + r * 0.26, cy - r * 0.05), c.line_to(cx + ex - r * 0.26, cy - r * 0.05)), INK, 1.6)
    if mustache:
        a.shape(lambda c: (c.move_to(cx, cy + r * 0.28), c.curve_to(cx - r * 0.3, cy + r * 0.2, cx - r * 0.6, cy + r * 0.45, cx - r * 0.7, cy + r * 0.3), c.curve_to(cx - r * 0.5, cy + r * 0.6, cx - r * 0.1, cy + r * 0.5, cx, cy + r * 0.4), c.curve_to(cx + r * 0.1, cy + r * 0.5, cx + r * 0.5, cy + r * 0.6, cx + r * 0.7, cy + r * 0.3), c.curve_to(cx + r * 0.6, cy + r * 0.45, cx + r * 0.3, cy + r * 0.2, cx, cy + r * 0.28)), '#4a2a18', lw=1.8, d1=2, d2=1)


def grandma():
    a = Art(64, 62)
    cx = 30
    # ramiona i sweter
    a.shape(lambda c: (c.move_to(cx - 24, 62), c.curve_to(cx - 24, 42, cx - 14, 38, cx, 38), c.curve_to(cx + 14, 38, cx + 24, 42, cx + 24, 62), c.close_path()), '#7a5aa8', lw=2.8)
    # chustka (tył)
    a.shape(lambda c: (c.move_to(cx - 18, 40), c.curve_to(cx - 22, 10, cx + 22, 10, cx + 18, 40), c.line_to(cx + 8, 46), c.line_to(cx - 8, 46), c.close_path()), '#d6453a', lw=2.8)
    face(a, cx, 30, 12, 'angry', glasses=True)
    # chustka (przód nad czołem) + kropki
    a.shape(lambda c: (c.move_to(cx - 15, 28), c.curve_to(cx - 14, 10, cx + 14, 10, cx + 15, 28), c.curve_to(cx + 8, 20, cx - 8, 20, cx - 15, 28)), '#d6453a', lw=2.6, d1=3, d2=1)
    for dx, dy in ((-8, 18), (0, 15), (8, 18), (-13, 34), (13, 34)):
        a.fill(circle(cx + dx, dy, 1.6), '#ffffff')
    # węzeł pod brodą
    a.shape(lambda c: (c.move_to(cx - 4, 42), c.line_to(cx + 4, 42), c.line_to(cx + 9, 50), c.line_to(cx - 1, 47), c.close_path()), '#d6453a', lw=2)
    # pięść w górze (wygraża)
    a.shape(poly([(cx + 18, 50), (cx + 26, 50), (cx + 30, 26), (cx + 24, 24)]), '#7a5aa8', lw=2.4, d1=3, d2=1)
    a.shape(circle(cx + 28, 20, 6.5), SKIN, lw=2.4)
    a.stroke(lambda c: (c.move_to(cx + 24, 18), c.line_to(cx + 32, 18), c.move_to(cx + 24, 21), c.line_to(cx + 32, 21)), INK, 1.2)
    reg(a, 'grandma', (cx, 62), 'babcia w oknie (do pasa) – wysuwa się zza parapetu')


def casement(name, flip):
    a = Art(30, 58)
    a.flat(rect(1.5, 1.5, 27, 55), '#efe3c8', lw=2.6)
    a.shape(rect(5, 5, 20, 47), '#3a4a78', lw=1.6, d1=4, d2=2)
    # firanka z ząbkami
    pts = [(5, 5), (25, 5), (25, 40)]
    for k in range(5):
        pts.append((25 - k * 4 - 2, 44 if k % 2 == 0 else 40))
    pts.append((5, 40))
    a.fill(poly(pts), '#f4ecd8', 0.92)
    for k in range(4):
        a.stroke(lambda c, k=k: (c.move_to(8 + k * 5, 7), c.line_to(8 + k * 5, 38)), '#d8ccb0', 1)
    a.fill(poly([(7, 10), (12, 10), (8, 30)]), '#ffffff', 0.5)
    a.stroke(lambda c: (c.move_to(15, 5), c.line_to(15, 52)), '#efe3c8', 2)
    if flip:
        b = Art(30, 58)
        b.c.translate(30, 0); b.c.scale(-1, 1); b.c.set_source_surface(a.surf); b.c.paint()
        a = b
    reg(a, name, (0 if not flip else 30, 0), 'skrzydło okna babci (zawias przy krawędzi)')


def sill():
    a = Art(74, 26)
    a.shape(rect(2, 2, 70, 7), '#d8ccb0', lw=2.4, d1=2, d2=1)
    a.shape(rrect(8, 9, 58, 14, 3), '#8a4a2a', lw=2.4, d1=3, d2=1)
    rnd = random.Random(5)
    for k in range(7):
        x = 12 + k * 8.5
        a.shape(circle(x, 7 + rnd.uniform(-2, 2), 4.2), '#4f9a3a', lw=1.6, d1=1.5, d2=0.6)
    for k in range(5):
        x = 14 + k * 11 + rnd.uniform(-2, 2)
        a.shape(circle(x, 4 + rnd.uniform(-1, 2), 3.4), '#e53b4a', lw=1.6, d1=1.2, d2=0.5)
    reg(a, 'sill', (37, 2), 'parapet z doniczką pelargonii (przed babcią)')


def slipper():
    a = Art(34, 18)
    a.shape(lambda c: (c.move_to(3, 10), c.curve_to(3, 3, 22, 2, 30, 7), c.curve_to(33, 10, 30, 15, 22, 15), c.line_to(6, 15), c.curve_to(3, 15, 3, 13, 3, 10)), '#f08aa8', lw=2.4)
    a.shape(lambda c: (c.move_to(14, 6), c.curve_to(18, 1, 28, 3, 30, 8), c.curve_to(24, 10, 18, 10, 14, 6)), '#d8608a', lw=2)
    a.shape(circle(24, 5, 3.5), '#ffffff', lw=1.8)
    reg(a, 'slipper', (17, 15), 'kapeć babci')


def barman(name, tray=False):
    a = Art(64, 86 if tray else 74)
    cx = 30
    if tray:
        a.c.translate(0, 12)
    # tułów w koszuli + fartuch
    a.shape(lambda c: (c.move_to(cx - 18, 74), c.curve_to(cx - 20, 44, cx - 14, 36, cx, 36), c.curve_to(cx + 14, 36, cx + 20, 44, cx + 18, 74), c.close_path()), '#f2ead8', lw=2.8)
    a.shape(lambda c: (c.move_to(cx - 12, 74), c.line_to(cx - 11, 48), c.line_to(cx + 11, 48), c.line_to(cx + 12, 74), c.close_path()), '#2f2a26', lw=2.4, d1=3, d2=1)
    a.shape(lambda c: (c.move_to(cx - 6, 37), c.line_to(cx, 44), c.line_to(cx + 6, 37), c.close_path()), '#b02a2a', lw=1.8)   # mucha
    face(a, cx, 25, 13, 'happy', mustache=True)
    a.stroke(lambda c: c.arc(cx, 25, 13, math.pi * 1.1, math.pi * 1.9), '#f8d4b0', 2)    # łysina z połyskiem
    a.fill(ellipse(cx - 4, 16, 4, 2), '#ffffff', 0.6)
    if not tray:
        # ręka z kuflem w górze
        a.shape(poly([(cx + 14, 46), (cx + 22, 46), (cx + 28, 24), (cx + 21, 22)]), '#f2ead8', lw=2.4, d1=3, d2=1)
        mug(a, cx + 27, 6, 1.0)
    else:
        # taca z kuflami nad głową
        a.shape(rrect(4, 4, 56, 6, 3), '#b8bcc4', lw=2.2, d1=2, d2=1)
        for k in range(3):
            mug(a, 10 + k * 18, -10, 0.85)
        a.shape(poly([(cx - 16, 46), (cx - 9, 46), (cx - 18, 10), (cx - 24, 12)]), '#f2ead8', lw=2.2, d1=2, d2=1)
        a.shape(poly([(cx + 9, 46), (cx + 16, 46), (cx + 24, 12), (cx + 18, 10)]), '#f2ead8', lw=2.2, d1=2, d2=1)
    reg(a, name, (cx, 86 if tray else 74), 'barman w drzwiach pubu' + (' z tacą (koniec gry)' if tray else ' z kuflem (KO)'))


def mug(a, x, y, k=1.0):
    w, h = 12 * k, 15 * k
    a.shape(rrect(x, y + 4 * k, w, h, 2), '#f0a828', lw=2.2, d1=3 * k, d2=1)
    a.stroke(lambda c: c.arc(x + w, y + 4 * k + h / 2, 4 * k, -math.pi / 2, math.pi / 2), INK, 2.2)
    a.shape(lambda c: (c.move_to(x - 1, y + 6 * k), c.curve_to(x - 2, y, x + w * 0.4, y - 2 * k, x + w * 0.6, y + 1), c.curve_to(x + w, y - 1, x + w + 2, y + 3, x + w + 1, y + 6 * k), c.close_path()), '#fffaf0', lw=2, d1=1.5, d2=0.6)
    a.fill(rect(x + 2.5 * k, y + 8 * k, 2 * k, h - 6 * k), '#fff3c4', 0.6)


def mug_sprite():
    a = Art(22, 24)
    mug(a, 3, 3, 1.0)
    reg(a, 'mug', (9, 22), 'kufel na stoliku')
    b = Art(30, 16)
    b.shape(rrect(2, 3, 18, 11, 2), '#f0a828', lw=2.2, d1=2, d2=1)
    b.shape(ellipse(22, 9, 6, 5), '#fffaf0', lw=2)
    reg(b, 'mug_tipped', (12, 14), 'kufel przewrócony')
    c = Art(46, 14)
    c.shape(smooth([(2, 8), (10, 3), (24, 4), (40, 3), (44, 8), (34, 12), (14, 12)]), '#f6d98a', lw=2, d1=2, d2=1)
    c.fill(ellipse(16, 7, 6, 2), '#fffaf0', 0.8)
    reg(c, 'foam_spill', (23, 8), 'rozlane piwo')


def pigeon(name, pose):
    a = Art(38, 32)
    body = '#8e94a8'
    if pose in ('fly_a', 'fly_b'):
        up = pose == 'fly_a'
        # skrzydła
        if up:
            a.shape(lambda c: (c.move_to(16, 16), c.curve_to(8, 2, 2, 0, 4, 4), c.curve_to(6, 10, 10, 16, 16, 18)), light(body, 0.1), lw=2.2, d1=2, d2=1)
            a.shape(lambda c: (c.move_to(20, 16), c.curve_to(26, 2, 32, 0, 32, 4), c.curve_to(30, 10, 26, 16, 20, 18)), body, lw=2.2, d1=2, d2=1)
        a.shape(ellipse(19, 19, 11, 6.5), body, lw=2.4, d1=3, d2=1)
        a.shape(poly([(8, 18), (2, 15), (3, 22)]), dark(body, 0.2), lw=2)
        a.shape(circle(29, 15, 5), '#6f7790', lw=2.2)
        a.fill(ellipse(26, 19, 4, 3), '#5aa08a', 0.8)
        a.fill(circle(30.5, 14, 1.3), INK)
        a.shape(poly([(33, 15), (37, 16), (33, 17)]), '#e0a040', lw=1.2)
        if not up:
            a.shape(lambda c: (c.move_to(14, 20), c.curve_to(8, 28, 4, 31, 6, 26), c.curve_to(8, 22, 12, 20, 16, 20)), light(body, 0.1), lw=2.2, d1=2, d2=1)
            a.shape(lambda c: (c.move_to(22, 21), c.curve_to(28, 30, 32, 31, 30, 27), c.curve_to(28, 23, 25, 21, 21, 21)), body, lw=2.2, d1=2, d2=1)
        reg(a, name, (19, 22), 'gołąb w locie (2 klatki)')
        return
    peck = pose == 'peck'
    # nogi
    a.stroke(lambda c: (c.move_to(17, 24), c.line_to(16, 30), c.move_to(21, 24), c.line_to(22, 30)), '#e06a50', 2)
    a.shape(lambda c: (c.move_to(6, 16), c.curve_to(6, 8, 22, 8, 26, 14), c.curve_to(28, 22, 20, 26, 14, 25), c.curve_to(8, 24, 6, 20, 6, 16)), body, lw=2.4, d1=4, d2=1.5)
    a.shape(poly([(7, 16), (1, 13), (2, 19)]), dark(body, 0.25), lw=2)
    a.fill(lambda c: (c.move_to(10, 14), c.curve_to(14, 12, 18, 13, 20, 16), c.curve_to(16, 17, 12, 17, 10, 14)), dark(body, 0.18))
    a.stroke(lambda c: (c.move_to(12, 15), c.line_to(18, 17)), '#3a3e4c', 1.2)
    hx, hy = (29, 22) if peck else (26, 7)
    a.shape(lambda c: (c.move_to(22, 13), c.line_to(hx - 2, hy + 2), c.line_to(hx + 2, hy + 4), c.line_to(26, 16)), '#6f7790', lw=2)
    a.fill(ellipse(23, 14, 4, 3), '#5aa08a', 0.85)
    a.fill(ellipse(24, 16, 3, 2), '#9a6ab0', 0.7)
    a.shape(circle(hx, hy, 4.6), '#6f7790', lw=2.2)
    a.fill(circle(hx + 1, hy - 1, 1.3), '#e8a030')
    a.fill(circle(hx + 1, hy - 1, 0.6), INK)
    a.shape(poly([(hx + 4, hy), (hx + 8, hy + (3 if peck else 1)), (hx + 4, hy + 2)]), '#e0a040', lw=1.2)
    reg(a, name, (18, 30), 'gołąb ' + ('dziobie' if peck else 'stoi'))


def feather():
    a = Art(16, 8)
    a.shape(lambda c: (c.move_to(1, 4), c.curve_to(5, 0, 12, 0, 15, 3), c.curve_to(12, 7, 5, 7, 1, 4)), '#c8ccd8', lw=1.4, d1=1, d2=0.4)
    a.stroke(lambda c: (c.move_to(1, 4), c.line_to(14, 3.5)), '#8e94a8', 1)
    reg(a, 'feather', (8, 4), 'piórko')


def bin_parts():
    a = Art(66, 66)
    col = '#3f7a4a'
    a.shape(poly([(6, 4), (60, 4), (55, 62), (11, 62)]), col, lw=3, d1=7, d2=3)
    for x in (18, 33, 48):
        a.stroke(lambda c, x=x: (c.move_to(x, 10), c.line_to(x - (x - 33) * 0.1, 56)), dark(col, 0.25), 2.2)
    a.shape(rrect(22, 18, 22, 12, 3), '#efe3c8', lw=1.8, d1=2, d2=1)
    a.fill(lambda c: (c.move_to(26, 26), c.line_to(30, 22), c.line_to(34, 26), c.line_to(38, 22)), INK)
    a.stroke(lambda c: (c.move_to(26, 26), c.line_to(30, 22), c.line_to(34, 26), c.line_to(38, 22)), INK, 1.4)
    for x in (14, 52):
        a.shape(circle(x, 62, 4), '#2a2a2e', lw=2)
    reg(a, 'bin', (33, 64), 'śmietnik (korpus)')
    b = Art(74, 20)
    b.shape(rrect(2, 6, 70, 11, 4), '#4a8a56', lw=2.8, d1=3, d2=1)
    b.shape(rrect(26, 1, 22, 7, 3), '#4a8a56', lw=2.2)
    reg(b, 'bin_lid', (37, 17), 'pokrywa śmietnika (podskakuje)')
    # kot: uszy + oczy spod pokrywy
    c = Art(40, 22)
    cat = '#3c3a44'
    c.shape(lambda cc: (cc.move_to(4, 22), cc.line_to(6, 2), cc.line_to(14, 12), cc.line_to(26, 12), cc.line_to(34, 2), cc.line_to(36, 22), cc.close_path()), cat, lw=2.4, d1=3, d2=1)
    for x in (14, 26):
        c.fill(ellipse(x, 17, 3.4, 3), '#d8e85a')
        c.fill(ellipse(x, 17, 1, 2.6), INK)
    c.fill(poly([(7, 6), (8, 14), (12, 12)]), '#e8a0a8')
    c.fill(poly([(33, 6), (32, 14), (28, 12)]), '#e8a0a8')
    reg(c, 'cat_peek', (20, 22), 'kot wygląda ze śmietnika')
    d = Art(60, 58)
    d.shape(lambda cc: (cc.move_to(14, 58), cc.curve_to(8, 36, 14, 26, 30, 26), cc.curve_to(46, 26, 52, 36, 46, 58), cc.close_path()), cat, lw=2.6, d1=4, d2=1.5)
    d.shape(lambda cc: (cc.move_to(12, 30), cc.line_to(14, 6), cc.line_to(24, 16), cc.line_to(36, 16), cc.line_to(46, 6), cc.line_to(48, 30), cc.curve_to(44, 40, 16, 40, 12, 30)), cat, lw=2.6, d1=3, d2=1)
    for x in (22, 38):
        d.fill(ellipse(x, 23, 4.5, 4), '#d8e85a')
        d.fill(ellipse(x, 23, 1.2, 3.4), INK)
    d.flat(lambda cc: (cc.move_to(24, 30), cc.curve_to(26, 37, 34, 37, 36, 30), cc.close_path()), '#c03a4a', lw=1.8)
    d.fill(poly([(26, 30), (27.5, 34), (29, 30)]), '#ffffff')
    d.fill(poly([(31, 30), (32.5, 34), (34, 30)]), '#ffffff')
    for sx, x in ((-1, 6), (1, 54)):   # łapy w górze z pazurkami
        d.shape(ellipse(x, 30, 6, 5), cat, lw=2.2)
        for k in (-3, 0, 3):
            d.stroke(lambda cc, x=x, k=k: (cc.move_to(x + k, 25), cc.line_to(x + k * 1.4, 21)), '#ffffff', 1.4)
    for sx in (-1, 1):   # wąsy
        for k in (-1, 1):
            d.stroke(lambda cc, sx=sx, k=k: (cc.move_to(30 + sx * 6, 28), cc.line_to(30 + sx * 18, 26 + k * 4)), '#ffffff', 1)
    reg(d, 'cat_jump', (30, 58), 'kot wyskakuje z sykiem')
    e = Art(14, 36)
    e.shape(smooth([(7, 35), (5, 24), (3, 12), (6, 3), (11, 4), (10, 14), (11, 24), (11, 35)]), cat, lw=2.2, d1=2, d2=1)
    reg(e, 'cat_tail', (8, 35), 'ogon kota (macha)')
    f = Art(40, 34)   # kot zatyka nos
    f.shape(lambda cc: (cc.move_to(4, 34), cc.line_to(6, 4), cc.line_to(14, 14), cc.line_to(26, 14), cc.line_to(34, 4), cc.line_to(36, 34), cc.close_path()), cat, lw=2.4, d1=3, d2=1)
    for x in (14, 26):
        f.stroke(lambda cc, x=x: (cc.move_to(x - 3, 20), cc.line_to(x + 3, 21)), '#d8e85a', 2.2)
    f.shape(ellipse(20, 27, 7, 5), '#5a5864', lw=2)
    reg(f, 'cat_nose', (20, 34), 'kot zatyka nos łapą (kałuża)')


def bench_parts():
    a = Art(150, 64)
    wood = '#a0643a'
    for x in (14, 128):
        a.shape(poly([(x, 36), (x + 8, 36), (x + 6, 62), (x - 2, 62)]), IRON, lw=2.4, d1=2, d2=1)
    a.shape(rrect(4, 34, 142, 9, 2), wood, lw=2.6, d1=3, d2=1)
    a.shape(rrect(8, 44, 134, 7, 2), dark(wood, 0.1), lw=2.4, d1=2, d2=1)
    a.shape(rrect(6, 6, 138, 9, 2), wood, lw=2.6, d1=3, d2=1)
    a.shape(rrect(6, 18, 138, 9, 2), wood, lw=2.6, d1=3, d2=1)
    for x in (16, 132):
        a.shape(rect(x - 2, 4, 6, 34), IRON, lw=2.2, d1=2, d2=1)
    reg(a, 'bench', (75, 62), 'ławka')
    # śpiący gość (leży na boku)
    b = Art(136, 50)
    coat = '#6a6e4a'
    b.shape(lambda c: (c.move_to(22, 40), c.curve_to(30, 20, 70, 16, 98, 22), c.curve_to(110, 26, 112, 40, 104, 44), c.line_to(26, 46), c.close_path()), coat, lw=2.8)
    b.shape(lambda c: (c.move_to(98, 26), c.curve_to(118, 26, 128, 30, 130, 38), c.curve_to(128, 44, 116, 44, 104, 42)), '#3a4a6a', lw=2.6, d1=3, d2=1)   # nogi
    b.shape(rrect(122, 30, 12, 14, 4), '#3a2a20', lw=2.2)   # but
    b.shape(circle(18, 32, 12), SKIN, lw=2.6)
    b.shape(lambda c: (c.move_to(6, 30), c.curve_to(6, 16, 26, 14, 30, 24), c.line_to(8, 32)), '#6a3a2a', lw=2.4, d1=2, d2=1)   # czapka
    b.shape(ellipse(18, 42, 8, 5), '#8a5a3a', lw=1.8)   # broda
    b.shape(lambda c: (c.move_to(40, 30), c.curve_to(52, 34, 62, 34, 70, 30)), coat, lw=2, d1=1, d2=0.5)
    b.stroke(lambda c: (c.move_to(40, 30), c.curve_to(52, 34, 62, 34, 70, 30)), dark(coat, 0.3), 1.6)
    b.fill(rect(60, 22, 8, 5), '#c8a050', 0.8)   # łata
    reg(b, 'sleeper', (68, 46), 'śpiący gość (leży)')
    c = Art(42, 28)
    c.shape(poly([(2, 6), (38, 2), (40, 24), (4, 26)]), '#ece6d6', lw=2.2, d1=3, d2=1)
    for y in (9, 13, 17, 21):
        c.stroke(lambda cc, y=y: (cc.move_to(8, y), cc.line_to(34, y - 2)), '#9a948a', 1.2)
    c.fill(rect(8, 6, 12, 4), '#c84040', 0.8)
    reg(c, 'newspaper', (21, 14), 'gazeta na twarzy')
    d = Art(64, 74)   # siedzi i klaszcze (koniec gry)
    d.shape(lambda cc: (cc.move_to(12, 70), cc.curve_to(8, 40, 18, 34, 32, 34), cc.curve_to(46, 34, 56, 40, 52, 70), cc.close_path()), coat, lw=2.8)
    face(d, 32, 22, 12, 'happy')
    d.shape(lambda cc: (cc.move_to(20, 20), cc.curve_to(20, 6, 44, 6, 44, 20), cc.line_to(20, 20)), '#6a3a2a', lw=2.4, d1=2, d2=1)
    d.shape(ellipse(32, 34, 9, 5), '#8a5a3a', lw=1.8)
    d.shape(ellipse(26, 46, 6, 5), SKIN, lw=2)
    d.shape(ellipse(38, 46, 6, 5), SKIN, lw=2)
    reg(d, 'sleeper_sit', (32, 72), 'gość siedzi i klaszcze (koniec gry)')


def cart():
    a = Art(84, 66)
    m = '#a8b0bc'
    basket = [(10, 10), (70, 10), (62, 44), (16, 44)]
    a.fill(poly(basket), '#c8d0dc', 0.25)
    for k in range(1, 8):
        x = 10 + k * 7.5
        a.stroke(lambda c, x=x: (c.move_to(x, 10), c.line_to(16 + (x - 10) * 0.77, 44)), INK, 2.6)
        a.stroke(lambda c, x=x: (c.move_to(x, 10), c.line_to(16 + (x - 10) * 0.77, 44)), m, 1.2)
    for k in range(1, 4):
        y = 10 + k * 8.5
        a.stroke(lambda c, y=y: (c.move_to(10 + (y - 10) * 0.18, y), c.line_to(70 - (y - 10) * 0.24, y)), INK, 2.6)
        a.stroke(lambda c, y=y: (c.move_to(10 + (y - 10) * 0.18, y), c.line_to(70 - (y - 10) * 0.24, y)), m, 1.2)
    # karton i butelka w środku
    a.shape(poly([(24, 4), (46, 2), (48, 22), (26, 24)]), '#c89a5a', lw=2.4, d1=3, d2=1)
    a.shape(rrect(50, -2, 8, 22, 3), '#3e8a4a', lw=2)
    a.stroke(poly(basket), INK, 4.4)
    a.stroke(poly(basket), m, 2)
    # rączka i podwozie
    a.stroke(lambda c: (c.move_to(70, 10), c.line_to(80, 4)), INK, 4.4)
    a.stroke(lambda c: (c.move_to(70, 10), c.line_to(80, 4)), '#d8403a', 2.4)
    a.stroke(lambda c: (c.move_to(16, 44), c.line_to(18, 56), c.line_to(62, 56), c.line_to(62, 44)), INK, 4.4)
    a.stroke(lambda c: (c.move_to(16, 44), c.line_to(18, 56), c.line_to(62, 56), c.line_to(62, 44)), m, 2)
    for x in (20, 60):
        a.shape(circle(x, 60, 4.5), '#2a2a2e', lw=2)
    reg(a, 'cart', (40, 64), 'wózek z marketu')


def cone():
    a = Art(34, 46)
    a.shape(poly([(13, 4), (21, 4), (28, 38), (6, 38)]), '#f07a1a', lw=2.8, d1=4, d2=1.5)
    a.fill(poly([(10.8, 15), (23.2, 15), (24.6, 22), (9.4, 22)]), '#f7f0e4')
    a.fill(poly([(8.6, 28), (25.4, 28), (26.4, 33), (7.6, 33)]), '#f7f0e4')
    a.stroke(poly([(13, 4), (21, 4), (28, 38), (6, 38)]), INK, 2.8)
    a.shape(rrect(2, 37, 30, 7, 2), '#d8601a', lw=2.6, d1=2, d2=1)
    reg(a, 'cone', (17, 43), 'pachołek drogowy')


def umbrella():
    a = Art(140, 56)
    cols = ['#d6453a', '#f7eedc']
    n = 8
    for k in range(n):
        x0 = 6 + k * 128 / n; x1 = 6 + (k + 1) * 128 / n
        a.shape(lambda c, x0=x0, x1=x1: (c.move_to(70, 4), c.line_to(x0, 38), c.curve_to(x0 + 4, 44, x1 - 4, 44, x1, 38), c.close_path()), cols[k % 2], lw=0, d1=3, d2=1)
    pts = [(70, 4)]
    a.stroke(lambda c: (c.move_to(70, 4), c.line_to(6, 38), c.line_to(134, 38), c.close_path()), INK, 0.1)
    path = lambda c: (c.move_to(70, 4), c.line_to(6, 38), *[(c.curve_to(6 + k * 16 + 4, 44, 6 + (k + 1) * 16 - 4, 44, 6 + (k + 1) * 16, 38)) for k in range(8)], c.close_path())
    a.stroke(path, INK, 3)
    a.shape(circle(70, 4, 3.5), '#efe3c8', lw=2)
    a.stroke(lambda c: (c.move_to(70, 8), c.line_to(70, 56)), INK, 5)
    a.stroke(lambda c: (c.move_to(70, 8), c.line_to(70, 56)), '#efe3c8', 2.4)
    reg(a, 'umbrella', (70, 56), 'parasol ogródka (faluje)')
    b = Art(110, 72)
    wood = '#9a5a30'
    for x, flip in ((14, 1), (96, -1)):   # krzesła
        b.shape(rect(x - 8, 30, 16, 6), wood, lw=2.2, d1=2, d2=1)
        b.shape(rect(x - 8 if flip > 0 else x + 2, 6, 6, 30), wood, lw=2.2, d1=2, d2=1)
        b.stroke(lambda c, x=x: (c.move_to(x - 7, 36), c.line_to(x - 8, 60), c.move_to(x + 7, 36), c.line_to(x + 8, 60)), INK, 3)
    b.stroke(lambda c: (c.move_to(55, 22), c.line_to(55, 64)), INK, 5)
    b.stroke(lambda c: (c.move_to(55, 22), c.line_to(55, 64)), '#efe3c8', 2.2)
    b.shape(ellipse(55, 66, 16, 4), '#5a5a60', lw=2.2)
    b.shape(ellipse(55, 22, 34, 8), '#e8dcc0', lw=2.8, d1=4, d2=1.5)
    reg(b, 'garden_table', (55, 68), 'stolik ogródka z krzesłami (kufle osobno)')


def bottles():
    for name, col in (('bottle_g', '#3e8a4a'), ('bottle_b', '#8a5a2a')):
        a = Art(30, 12)
        a.shape(lambda c: (c.move_to(2, 6), c.curve_to(2, 1, 18, 1, 20, 3), c.line_to(26, 4), c.line_to(28, 4), c.line_to(28, 8), c.line_to(26, 8), c.line_to(20, 9), c.curve_to(18, 11, 2, 11, 2, 6)), col, lw=2, d1=2, d2=0.8)
        a.fill(rect(6, 3.5, 9, 1.6), '#ffffff', 0.55)
        a.fill(rect(7, 5, 6, 4), '#efe3c8', 0.8)
        reg(a, name, (15, 6), 'butelka (leży, turla się)')


def manhole():
    a = Art(68, 32)
    a.shape(ellipse(34, 16, 31, 13), '#55585e', lw=2.8, d1=4, d2=1.5)
    a.stroke(ellipse(34, 16, 24, 10), '#3a3c42', 2)
    for k in range(-3, 4):
        a.stroke(lambda c, k=k: (c.move_to(34 + k * 6 - 4, 9), c.line_to(34 + k * 6 + 4, 23)), '#3a3c42', 1.8)
    a.fill(ellipse(28, 12, 8, 2), '#8a8e96', 0.5)
    reg(a, 'manhole', (34, 16), 'pokrywa studzienki (podskakuje)')
    b = Art(56, 46)
    for (x, y, r) in ((20, 30, 12), (34, 26, 14), (28, 14, 11), (42, 16, 9)):
        b.fill(circle(x, y, r + 1.6), INK, 0.25)
    for (x, y, r) in ((20, 30, 12), (34, 26, 14), (28, 14, 11), (42, 16, 9)):
        b.fill(circle(x, y, r), '#f4f0ea', 0.95)
    b.fill(circle(24, 12, 4), '#ffffff')
    for (x, y, r) in ((24, 32, 7), (38, 30, 8)):
        b.fill(circle(x + 2, y + 2, r), '#c8c4cc', 0.7)
    reg(b, 'puff', (28, 40), 'kłąb pary / dymu')


def tape():
    a = Art(64, 16)
    a.fill(rect(0, 1, 64, 14), '#f7f3ea')
    for k in range(-1, 5):
        x = k * 16
        a.fill(poly([(x, 1), (x + 8, 1), (x + 16, 15), (x + 8, 15)]), '#e0342b')
    a.fill(rect(0, 0, 64, 2), INK, 0.8)
    a.fill(rect(0, 14, 64, 2), INK, 0.8)
    a.fill(rect(0, 2, 64, 2), '#ffffff', 0.4)
    a.save('tape', OUT)   # osobna tekstura (powtarzana wzdłuż linii)
    PROPS['tape'] = {"anchor": [0, 8], "size": [64, 16], "note": "taśma straży miejskiej – osobny plik, tekstura powtarzana (Line2D)", "file": "tape.png"}


def beacon():
    a = Art(28, 30)
    a.shape(rrect(3, 20, 22, 8, 2), '#2a2a30', lw=2.4, d1=2, d2=1)
    a.shape(lambda c: (c.move_to(5, 21), c.curve_to(5, 2, 23, 2, 23, 21), c.close_path()), '#dfe6f2', lw=2.6, d1=4, d2=1.5, shade=0.12)
    a.fill(poly([(8, 18), (10, 8), (13, 7), (11, 18)]), '#ffffff', 0.8)
    reg(a, 'beacon', (14, 28), 'kogut (klosz – kolor światła z modulacji)')
    b = Art(28, 30)
    b.shape(rrect(3, 20, 22, 8, 2), '#2a2a30', lw=2.4, d1=2, d2=1)
    b.shape(lambda c: (c.move_to(5, 21), c.curve_to(5, 2, 23, 2, 23, 21), c.close_path()), '#ff5a4f', lw=2.6, d1=4, d2=1.5, shade=0.12)
    b.fill(poly([(8, 18), (10, 8), (13, 7), (11, 18)]), '#ffffff', 0.8)
    reg(b, 'beacon_red', (14, 28), 'kogut czerwony (zapalony)')
    c = Art(28, 30)
    c.shape(rrect(3, 20, 22, 8, 2), '#2a2a30', lw=2.4, d1=2, d2=1)
    c.shape(lambda cc: (cc.move_to(5, 21), cc.curve_to(5, 2, 23, 2, 23, 21), cc.close_path()), '#4a8ef7', lw=2.6, d1=4, d2=1.5, shade=0.12)
    c.fill(poly([(8, 18), (10, 8), (13, 7), (11, 18)]), '#ffffff', 0.8)
    reg(c, 'beacon_blue', (14, 28), 'kogut niebieski (zapalony)')


def guard():
    a = Art(92, 100)
    navy = '#2a3a5a'
    # hulajnoga
    a.stroke(lambda c: (c.move_to(14, 92), c.line_to(70, 92)), INK, 6)
    a.stroke(lambda c: (c.move_to(14, 92), c.line_to(70, 92)), '#9aa0aa', 3)
    a.stroke(lambda c: (c.move_to(70, 92), c.line_to(78, 30)), INK, 6)
    a.stroke(lambda c: (c.move_to(70, 92), c.line_to(78, 30)), '#9aa0aa', 3)
    a.stroke(lambda c: (c.move_to(70, 30), c.line_to(86, 30)), INK, 6)
    for x in (16, 72):
        a.shape(circle(x, 94, 5), '#2a2a2e', lw=2)
    # nogi
    a.shape(poly([(32, 60), (44, 60), (44, 90), (34, 90)]), navy, lw=2.6, d1=3, d2=1)
    a.shape(poly([(44, 60), (54, 60), (60, 84), (52, 86)]), dark(navy, 0.15), lw=2.6, d1=3, d2=1)
    a.shape(rrect(30, 86, 16, 6, 2), '#1a1a1e', lw=2)
    # tułów
    a.shape(lambda c: (c.move_to(30, 64), c.curve_to(26, 40, 34, 32, 44, 32), c.curve_to(56, 32, 62, 40, 58, 64), c.close_path()), navy, lw=2.8)
    a.fill(rect(30, 48, 28, 6), '#e8e04a', 0.9)    # odblaskowy pas
    a.shape(lambda c: (c.move_to(54, 40), c.line_to(76, 30), c.line_to(78, 36), c.line_to(58, 48)), navy, lw=2.4, d1=2, d2=1)   # ręka do kierownicy
    face(a, 44, 22, 11, 'angry')
    a.shape(lambda c: (c.move_to(31, 18), c.curve_to(32, 6, 56, 6, 57, 18), c.close_path()), navy, lw=2.4, d1=2, d2=1)    # czapka
    a.shape(lambda c: (c.move_to(30, 18), c.line_to(60, 18), c.line_to(64, 21), c.line_to(30, 21), c.close_path()), '#1a2238', lw=2)
    a.fill(circle(44, 12, 2.4), '#e8c040')
    a.shape(rrect(47, 26, 10, 4, 2), '#c8c8d0', lw=1.4)   # gwizdek
    reg(a, 'guard', (44, 98), 'strażnik miejski na hulajnodze')


def ticket():
    a = Art(96, 46)
    a.shape(poly([(4, 6), (92, 2), (94, 40), (6, 44)]), '#fdf6e0', lw=2.6, d1=3, d2=1.2)
    a.fill(rect(10, 8, 78, 6), '#3e6bd0', 0.75)
    for y in (30, 35):
        a.stroke(lambda c, y=y: (c.move_to(12, y), c.line_to(70, y - 1)), '#b8b0a0', 1.4)
    reg(a, 'ticket', (48, 44), 'mandat (napis MANDAT −1 w Godot)')


def shoes():
    a = Art(46, 44)
    a.stroke(lambda c: (c.move_to(23, 0), c.line_to(14, 18), c.move_to(23, 0), c.line_to(32, 20)), '#e8e0d0', 1.6)
    for x, y, rot, col in ((12, 26, 0.3, '#e0e4ec'), (32, 28, -0.25, '#e04a4a')):
        a.c.save(); a.c.translate(x, y); a.c.rotate(rot)
        a.shape(lambda c: (c.move_to(-6, -10), c.line_to(4, -10), c.line_to(5, 4), c.curve_to(12, 6, 12, 14, 6, 14), c.line_to(-7, 14), c.close_path()), col, lw=2.4, d1=3, d2=1)
        a.fill(rect(-7, 10, 18, 4), '#ffffff', 0.9)
        a.stroke(lambda c: (c.move_to(-7, 12), c.line_to(11, 12)), INK, 1.2)
        a.c.restore()
    reg(a, 'shoes', (23, 0), 'buty na kablu (kołyszą się)')
    b = Art(28, 18)
    b.shape(lambda c: (c.move_to(2, 4), c.line_to(14, 3), c.curve_to(20, 6, 26, 8, 26, 13), c.line_to(2, 14), c.close_path()), '#e04a4a', lw=2.2, d1=2, d2=1)
    b.fill(rect(2, 11, 24, 3), '#ffffff', 0.9)
    reg(b, 'shoe', (14, 14), 'but na bruku (spadł z kabla)')


def fans():
    for name, scarf in (('fan_a', '#e5484d'), ('fan_b', '#3e8ef7')):
        a = Art(30, 40)
        a.fill(lambda c: (c.move_to(2, 40), c.curve_to(2, 24, 8, 22, 15, 22), c.curve_to(22, 22, 28, 24, 28, 40), c.close_path()), '#3a2218')
        a.fill(circle(15, 15, 8), '#3a2218')
        # szalik uniesiony
        a.shape(lambda c: (c.move_to(4, 24), c.line_to(2, 2), c.line_to(8, 1), c.line_to(10, 22)), scarf, lw=1.8, d1=2, d2=1)
        a.shape(lambda c: (c.move_to(26, 24), c.line_to(28, 2), c.line_to(22, 1), c.line_to(20, 22)), scarf, lw=1.8, d1=2, d2=1)
        a.fill(rect(3, 9, 6, 3), '#ffffff', 0.9)
        a.fill(rect(21, 9, 6, 3), '#ffffff', 0.9)
        reg(a, name, (15, 40), 'kibic w oknie (sylwetka z szalikiem)')


def dog():
    a = Art(54, 34)
    col = '#9a5a2a'
    a.stroke(lambda c: (c.move_to(10, 22), c.line_to(10, 32), c.move_to(18, 22), c.line_to(18, 32), c.move_to(36, 22), c.line_to(36, 32), c.move_to(42, 22), c.line_to(42, 32)), INK, 5)
    a.stroke(lambda c: (c.move_to(10, 22), c.line_to(10, 31), c.move_to(18, 22), c.line_to(18, 31), c.move_to(36, 22), c.line_to(36, 31), c.move_to(42, 22), c.line_to(42, 31)), col, 2.6)
    a.shape(rrect(4, 12, 42, 14, 7), col, lw=2.6, d1=3, d2=1)   # jamnik
    a.shape(poly([(5, 16), (0, 8), (6, 12)]), col, lw=2)
    a.shape(circle(46, 12, 7), col, lw=2.4)
    a.shape(ellipse(52, 15, 4, 3), dark(col, 0.1), lw=2)
    a.fill(circle(53.5, 13.5, 1.4), INK)
    a.fill(circle(47, 10, 1.4), INK)
    a.shape(lambda c: (c.move_to(42, 8), c.curve_to(38, 10, 38, 18, 41, 20), c.line_to(44, 12)), dark(col, 0.3), lw=1.8)
    a.fill(rect(36, 14, 4, 10), '#d6453a')
    reg(a, 'dog', (26, 32), 'jamnik (szczeka na owcę)')


def bubble():
    a = Art(176, 84)
    p = lambda c: (rrect(4, 4, 168, 56, 24)(c),)
    a.fill(poly([(36, 54), (24, 80), (60, 56)]), INK)
    a.shape(rrect(4, 4, 168, 56, 24), '#ffffff', lw=3.4, d1=4, d2=1.5, shade=0.06, deep=0.14)
    a.fill(poly([(38, 52), (28, 74), (56, 54)]), '#ffffff')
    a.stroke(lambda c: (c.move_to(38, 58), c.line_to(26, 78), c.line_to(56, 58)), INK, 3.2)
    reg(a, 'bubble', (26, 80), 'dymek (napis w Godot)')


def zletter():
    a = Art(22, 24)
    a.shape(poly([(3, 3), (19, 3), (19, 7), (9, 17), (19, 17), (19, 21), (3, 21), (3, 17), (13, 7), (3, 7)]), '#ffffff', lw=2.6, d1=2, d2=1, shade=0.1, deep=0.2)
    reg(a, 'zzz', (11, 21), 'litera „z” śpiącego (unosi się)')


def small_lights():
    for name, col, hot in (('bulb_on', '#fff3c4', True), ('bulb_off', '#a8782a', False)):
        a = Art(14, 14)
        if hot:
            a.fill(circle(7, 7, 6.5), '#ffe080', 0.3)
        a.fill(circle(7, 7, 3.8), INK)
        a.fill(circle(7, 7, 2.6), col)
        reg(a, name, (7, 7), 'żarówka szyldu kebabu')
    m = Art(64, 64)
    m.fill(circle(32, 32, 30), '#fff3d8', 0.15)
    m.fill(circle(32, 32, 20), '#f7eedc')
    m.fill(circle(39, 28, 17), '#2e2f5e')
    reg(m, 'moon', (32, 32), 'księżyc')


def moth():
    a = Art(12, 10)
    a.fill(ellipse(4, 4, 4, 3), '#e8dcc0', 0.9)
    a.fill(ellipse(8, 4, 4, 3), '#e8dcc0', 0.9)
    a.fill(ellipse(6, 6, 1.4, 3), '#5a4a3a')
    reg(a, 'moth', (6, 5), 'ćma przy latarni')


if __name__ == '__main__':
    lamp(); glow('glow_warm', 256, '#ffc060', 0.5); glow('glow_dot', 64, '#ffffff', 0.9); glow('glow_red', 64, '#ff4030', 0.9); glow('glow_blue', 64, '#4c80ff', 0.9)
    grandma(); casement('casement_l', False); casement('casement_r', True); sill(); slipper()
    barman('barman', False); barman('barman_tray', True); mug_sprite()
    for p in ('stand', 'peck', 'fly_a', 'fly_b'):
        pigeon('pigeon_' + p, p)
    feather(); bin_parts(); bench_parts(); cart(); cone(); umbrella(); bottles(); manhole(); tape(); beacon()
    guard(); ticket(); shoes(); fans(); dog(); bubble(); moth(); zletter(); small_lights()
    import json
    json.dump(PROPS, open(os.path.join(HERE, 'props.json'), 'w'), indent=1, ensure_ascii=False)
    print(len(PROPS), 'sprite\'ów')

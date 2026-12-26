# Pierzeja starówki (tło nad planszą): kamienice + pub „Pod Kuflem” + kebab. 720×512, linia chodnika = dół obrazka.
# Elementy animowane (neon, babcia, skrzydła okna, barman, żarówki, napisy) są osobnymi sprite'ami / rysowane w Godot –
# tu zostawiamy na nie miejsce. Współrzędne kotwic -> manifest.json („anchors”).
import math, random
from common import *

W, H = 720, 512
GF = 84            # wysokość parteru
FL = 84            # wysokość piętra
BASE = H

ANCHORS = {}


def window(a, x, y, w, h, lit=False, rnd=None, curtain=None, sill=True, arch=False, glass=None):
    frame = '#efe3c8'
    if arch:
        p = lambda c: (c.move_to(x, y + h), c.line_to(x, y + w / 2), c.arc(x + w / 2, y + w / 2, w / 2, math.pi, 0), c.line_to(x + w, y + h), c.close_path())
    else:
        p = rect(x, y, w, h)
    a.flat(p, frame, lw=2.6)
    m = 4
    if arch:
        ip = lambda c: (c.move_to(x + m, y + h - m), c.line_to(x + m, y + w / 2), c.arc(x + w / 2, y + w / 2, w / 2 - m, math.pi, 0), c.line_to(x + w - m, y + h - m), c.close_path())
    else:
        ip = rect(x + m, y + m, w - 2 * m, h - 2 * m)
    g = glass or ('#ffc060' if lit else '#2c3157')
    a.shape(ip, g, lw=1.6, d1=5, d2=2, shade=0.15, deep=0.3)
    if not lit:   # odbicie nieba
        a.fill(poly([(x + m, y + h * 0.55), (x + w * 0.55, y + m), (x + w * 0.75, y + m), (x + m, y + h * 0.8)]), '#4a5285', 0.7)
    else:
        a.fill(rect(x + m, y + h - m - 6, w - 2 * m, 6), '#e09a3a', 0.6)
    if curtain:
        a.shape(lambda c: (c.move_to(x + m, y + m), c.line_to(x + m + (w - 2 * m) * 0.38, y + m), c.curve_to(x + w * 0.3, y + h * 0.5, x + w * 0.42, y + h * 0.7, x + m, y + h - m), c.close_path()), curtain, lw=1.4, d1=3, d2=1.2)
        a.shape(lambda c: (c.move_to(x + w - m, y + m), c.line_to(x + w - m - (w - 2 * m) * 0.38, y + m), c.curve_to(x + w * 0.7, y + h * 0.5, x + w * 0.58, y + h * 0.7, x + w - m, y + h - m), c.close_path()), curtain, lw=1.4, d1=3, d2=1.2)
    a.stroke(lambda c: (c.move_to(x + w / 2, y + (w / 2 if arch else m)), c.line_to(x + w / 2, y + h - m)), frame, 2.4)
    a.stroke(lambda c: (c.move_to(x + m, y + h * 0.42), c.line_to(x + w - m, y + h * 0.42)), frame, 2.0)
    if sill:
        a.shape(rect(x - 4, y + h, w + 8, 5), '#d8ccb0', lw=2.2, d1=2, d2=1)


def building(a, x0, x1, col, top, roof='#7a3b2a', floors=4, rnd=None, kind='gable'):
    """Kamienica: elewacja z dwoma tonami cienia (prawa krawędź ciemniejsza), gzymsy, dach."""
    w = x1 - x0
    # dach / szczyt
    if kind == 'gable':
        a.shape(poly([(x0 - 4, top), (x0 + w / 2, top - 70), (x1 + 4, top)]), roof, lw=3, d1=10, d2=4)
        a.shape(poly([(x0 + w * 0.2, top), (x0 + w / 2, top - 52), (x0 + w * 0.8, top)]), col, lw=2.6, d1=6, d2=2)
        window(a, x0 + w / 2 - 9, top - 34, 18, 24, lit=rnd.random() < 0.4, arch=True, sill=False)
    elif kind == 'attic':
        a.shape(poly([(x0 - 4, top), (x0 + 12, top - 34), (x1 - 12, top - 34), (x1 + 4, top)]), roof, lw=3, d1=8, d2=3)
        for k in range(3):
            xx = x0 + w * (0.25 + 0.25 * k)
            a.shape(rect(xx - 10, top - 52, 20, 26), roof, lw=2.4, d1=4, d2=2)
            a.shape(poly([(xx - 14, top - 50), (xx, top - 64), (xx + 14, top - 50)]), dark(roof, 0.1), lw=2.4, d1=3, d2=1)
            window(a, xx - 6, top - 46, 12, 16, lit=rnd.random() < 0.35, sill=False)
    else:   # attyka z grzebieniem (renesans)
        pts = [(x0 - 2, top)]
        n = 5
        for k in range(n):
            xa = x0 + w * k / n; xb = x0 + w * (k + 0.5) / n
            pts += [(xa, top - 22), (xb, top - 40), (x0 + w * (k + 1) / n, top - 22)]
        pts.append((x1 + 2, top))
        a.shape(poly(pts), light(col, 0.12), lw=2.8, d1=6, d2=2)
    # komin
    cx = x0 + w * (0.22 if rnd.random() < 0.5 else 0.72) if kind != 'attic' else x0 + w * 0.88
    a.shape(rect(cx, top - 96 if kind == 'gable' else top - 70, 16, 40), '#8a4a36', lw=2.6, d1=4, d2=2)
    a.shape(rect(cx - 3, top - 100 if kind == 'gable' else top - 74, 22, 7), '#6a3626', lw=2.4, d1=2, d2=1)
    # elewacja
    a.shape(rect(x0, top, w, BASE - top), col, lw=3, d1=w * 0.07, d2=w * 0.025, shade=0.13, deep=0.26)
    # tynk: drobne plamy
    for _ in range(int(w * 0.3)):
        a.fill(circle(rnd.uniform(x0 + 3, x1 - 3), rnd.uniform(top + 3, BASE - 3), rnd.uniform(0.8, 2.2)), dark(col, 0.18), 0.35)
    # gzymsy międzypiętrowe
    y = BASE - GF
    while y > top + 20:
        a.shape(rect(x0 - 3, y - 6, w + 6, 8), light(col, 0.18), lw=2.2, d1=2, d2=1)
        y -= FL


def pub(a, x0, x1, top, rnd):
    w = x1 - x0
    col = '#e2c06a'
    building(a, x0, x1, col, top, roof='#5d3a2a', rnd=rnd, kind='attic')
    # okna pięter (część zapalona – ludzie w pubie na górze)
    for fl in range(1, 4):
        y = BASE - GF - fl * FL + 18
        for k in range(4):
            if fl == 1 and k in (1, 2):
                continue   # za deską neonu
            window(a, x0 + 16 + k * (w - 32) / 4 + 6, y, 34, 48, lit=rnd.random() < 0.45, rnd=rnd)
    # parter: drewniany front pubu
    gy = BASE - GF
    a.shape(rect(x0 + 4, gy + 4, w - 8, GF - 4), '#6b3a1f', lw=3, d1=8, d2=3)
    # deska nad wejściem (miejsce na neon: rysowany w Godot)
    ANCHORS['neon'] = [x0 + w / 2, gy - 22]
    # witryny
    ANCHORS['pub_windows'] = []
    for xx in (x0 + 14, x1 - 14 - 64):
        ANCHORS['pub_windows'].append([xx + 4, gy + 26, 56, GF - 42])
        a.shape(rect(xx, gy + 22, 64, GF - 34), '#3a1d0e', lw=2.6, d1=3, d2=1)
        a.shape(rect(xx + 4, gy + 26, 56, GF - 42), '#ffc060', lw=1.8, d1=8, d2=3, shade=0.12, deep=0.25)
        # sylwetki gości przy barze (ciepłe okno)
        for k in range(3):
            hx = xx + 12 + k * 18 + rnd.uniform(-3, 3)
            a.fill(lambda c, hx=hx: (circle(hx, gy + GF - 34, 6)(c), rrect(hx - 8, gy + GF - 28, 16, 14, 5)(c)), '#b8702c', 0.8)
        a.fill(rect(xx + 4, gy + GF - 22, 56, 6), '#7a4520')
        a.stroke(lambda c, xx=xx: (c.move_to(xx + 32, gy + 26), c.line_to(xx + 32, gy + GF - 16)), '#3a1d0e', 2.4)
    # drzwi: ciemny otwór (barman wychyla się jako sprite)
    dx, dw = x0 + w / 2 - 22, 44
    a.shape(rect(dx - 5, gy + 14, dw + 10, GF - 14), '#4a2412', lw=2.8, d1=3, d2=1)
    a.fill(rect(dx, gy + 19, dw, GF - 19), '#1e0f08')
    a.fill(lambda c: (c.move_to(dx, BASE), c.line_to(dx + dw, BASE), c.line_to(dx + dw - 6, gy + 50), c.line_to(dx + 6, gy + 50), c.close_path()), '#ffb050', 0.25)
    ANCHORS['pub_door'] = [dx + dw / 2, BASE]
    # markiza w pasy (zielono-kremowa)
    ay = gy + 1
    for k in range(10):
        xa = x0 + 2 + k * (w - 4) / 10
        colk = '#2f7a46' if k % 2 == 0 else '#efe3c8'
        a.shape(poly([(xa, ay), (xa + (w - 4) / 10, ay), (xa + (w - 4) / 10 + 2, ay + 18), (xa + 2, ay + 18)]), colk, lw=0, d1=3, d2=1)
    for k in range(10):   # falbanka
        xa = x0 + 2 + k * (w - 4) / 10
        a.shape(lambda c, xa=xa, k=k: (c.move_to(xa + 2, ay + 18), c.line_to(xa + (w - 4) / 10 + 2, ay + 18), c.arc(xa + (w - 4) / 20 + 2, ay + 18, (w - 4) / 20, 0, math.pi)), '#2f7a46' if k % 2 == 0 else '#efe3c8', lw=2, d1=2, d2=1)
    a.stroke(poly([(x0 + 2, ay), (x1 - 2, ay), (x1, ay + 18), (x0 + 4, ay + 18)]), INK, 2.8)
    # deska pod neon
    a.shape(rrect(x0 + w / 2 - 96, gy - 44, 192, 42, 8), '#2a1a12', lw=3, d1=5, d2=2)
    for bx in (x0 + w / 2 - 80, x0 + w / 2 + 80):   # wsporniki
        a.stroke(lambda c, bx=bx: (c.move_to(bx, gy - 44), c.line_to(bx, gy - 52)), INK, 3)
    # beczki przy wejściu
    for bx in (dx - 26, dx + dw + 8):
        a.shape(rrect(bx, BASE - 30, 18, 28, 6), '#8a5528', lw=2.4, d1=4, d2=2)
        a.stroke(lambda c, bx=bx: (c.move_to(bx, BASE - 22), c.line_to(bx + 18, BASE - 22), c.move_to(bx, BASE - 10), c.line_to(bx + 18, BASE - 10)), '#4a4a50', 2)


def kebab(a, x0, x1, top, rnd):
    w = x1 - x0
    col = '#a9c49a'
    building(a, x0, x1, col, top, roof='#6b3a2a', rnd=rnd, kind='crest')
    for fl in range(1, 4):
        y = BASE - GF - fl * FL + 18
        for k in range(2):
            window(a, x0 + 20 + k * (w - 40) / 2 + 8, y, 32, 46, lit=rnd.random() < 0.35, rnd=rnd, curtain='#d26a6a' if rnd.random() < 0.4 else None)
    gy = BASE - GF
    # witryna kebabu
    a.shape(rect(x0 + 6, gy + 6, w - 12, GF - 6), '#c84a2a', lw=3, d1=6, d2=2)
    a.shape(rect(x0 + 14, gy + 40, w - 52, GF - 48), '#ffd890', lw=2.4, d1=6, d2=2, shade=0.12)
    # rożen z kebabem w oknie
    kx = x0 + 34
    a.shape(lambda c: (c.move_to(kx - 9, gy + 48), c.line_to(kx + 9, gy + 48), c.line_to(kx + 6, gy + GF - 14), c.line_to(kx - 6, gy + GF - 14), c.close_path()), '#a8622a', lw=2, d1=3, d2=1)
    a.stroke(lambda c: (c.move_to(kx, gy + 42), c.line_to(kx, gy + GF - 10)), '#7c7c84', 2)
    a.fill(rect(x0 + 14, gy + GF - 14, w - 52, 6), '#8a5a2a')
    # drzwi
    a.shape(rect(x1 - 36, gy + 30, 26, GF - 30), '#5a2a18', lw=2.6, d1=3, d2=1)
    a.fill(circle(x1 - 14, gy + 62, 2), '#e0c060')
    # szyld (napis i żarówki w Godot)
    ANCHORS['kebab_sign'] = [x0 + w / 2, gy + 20]
    a.shape(rrect(x0 + 6, gy + 4, w - 12, 30, 5), '#f2b632', lw=3, d1=4, d2=2)


def tenement(a, x0, x1, col, top, rnd, kind, curtain=None, grandma=False, shutter=False):
    w = x1 - x0
    building(a, x0, x1, col, top, rnd=rnd, kind=kind)
    nwin = max(2, int(w // 62))
    for fl in range(1, 4):
        y = BASE - GF - fl * FL + 18
        for k in range(nwin):
            xx = x0 + (k + 0.5) * w / nwin - 17
            window(a, xx, y, 34, 48, lit=rnd.random() < 0.3, rnd=rnd, curtain=curtain if rnd.random() < 0.5 else None)
    gy = BASE - GF
    if grandma:
        # okno babci na parterze: wnętrze ciemne, ciepłe (babcia i skrzydła okna to sprite'y)
        wx, wy, ww, wh = x0 + 70, gy + 12, 58, 56
        a.flat(rect(wx - 3, wy - 3, ww + 6, wh + 6), '#efe3c8', lw=2.8)
        a.shape(rect(wx, wy, ww, wh), '#5b3a2c', lw=1.6, d1=10, d2=4)
        a.fill(rect(wx, wy, ww, 10), '#3a2218')
        # obrazek na ścianie pokoju i lampka
        a.flat(rect(wx + 34, wy + 14, 14, 11), '#d8b060', lw=1.4)
        ANCHORS['grandma_window'] = [wx, wy, ww, wh]
        # drzwi klatki schodowej
        a.shape(rect(x1 - 52, gy + 18, 36, GF - 18), '#4b6a7a', lw=2.8, d1=4, d2=2)
        a.stroke(lambda c: (c.move_to(x1 - 34, gy + 22), c.line_to(x1 - 34, BASE)), '#2b3f4a', 2)
        a.shape(rect(x1 - 50, gy + 4, 32, 12), '#efe3c8', lw=2, d1=2, d2=1)
        # tabliczka z numerem
        a.flat(rrect(x1 - 64, gy + 28, 10, 8, 2), '#3e6bd0', lw=1.4)
    elif shutter:
        # zamknięty sklep z roletą i graffiti
        sx, sw = x0 + 14, w - 28
        a.shape(rect(sx, gy + 12, sw, GF - 12), '#9aa0a8', lw=3, d1=6, d2=2)
        for k in range(1, 14):
            yy = gy + 12 + k * (GF - 12) / 14
            a.stroke(lambda c, yy=yy: (c.move_to(sx + 2, yy), c.line_to(sx + sw - 2, yy)), '#6e747c', 1.4)
        # graffiti (bazgroły)
        for col2, off in (('#3e8ef7', 0), ('#ff4f9a', 6)):
            a.stroke(smooth([(sx + 14 + off, gy + 60), (sx + 30 + off, gy + 34), (sx + 44 + off, gy + 64), (sx + 62 + off, gy + 36), (sx + 80 + off, gy + 62), (sx + 96 + off, gy + 40)], closed=False), col2, 4.2)
        a.stroke(smooth([(sx + 20, gy + 74), (sx + 70, gy + 70), (sx + 110, gy + 76)], closed=False), '#f2b632', 3)
        a.shape(rect(sx - 4, gy + 4, sw + 8, 10), '#5a4632', lw=2.4, d1=2, d2=1)
    # cokół
    a.shape(rect(x0, BASE - 10, w, 10), dark(col, 0.35), lw=2.4, d1=2, d2=1)


def build():
    rnd = random.Random(42)
    a = Art(W, H)
    top_l = BASE - GF - 3 * FL - 6
    tenement(a, -6, 196, '#d9a066', top_l + 10, rnd, 'gable', curtain='#f2e0b0', grandma=True)
    kebab(a, 196, 330, top_l - 18, rnd)
    pub(a, 330, 566, top_l - 4, rnd)
    tenement(a, 566, 726, '#c98a8a', top_l + 22, rnd, 'gable', curtain='#e8d0a0', shutter=True)
    # cień na dole elewacji (wieczór: światło z ulicy)
    a.c.save()
    a.fill(rect(0, BASE - 6, W, 6), INK, 0.4)
    a.c.restore()
    a.save('facades', OUT)
    return ANCHORS


if __name__ == '__main__':
    import json
    an = build()
    json.dump(an, open(os.path.join(HERE, 'facades_anchors.json'), 'w'), indent=1)
    print(an)

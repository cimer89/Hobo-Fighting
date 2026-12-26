# Podłoże: kostka brukowa (kafel bezszwowy), chodnik (płyty), płyty pól gry (heksy flat-top, rzut 0,80).
import math, random
from common import *

SQ = 0.80          # spłaszczenie osi Y – musi się zgadzać z BoardView.SQ
S_REF = 80.0       # promień heksa, przy którym rysujemy płyty (w grze skalowane do s)
PLATE_W, PLATE_H = 176, 136
PLATE_C = (86.0, 62.0)   # środek górnej ściany płyty w pikselach tekstury
PLATE_D = 11.0           # grubość płyty (bok)


def cobble_tile(name, size=256, base='#7a7268', var=14, grout='#3f3a35', seed=1, rows=16, w0=26, warm=False):
    rnd = random.Random(seed)
    a = Art(size, size)
    a.fill(rect(0, 0, size, size), grout)
    rh = size / rows
    for row in range(rows):
        y = row * rh
        # szerokości kamieni w rzędzie sumujące się do size (kafel bezszwowy)
        ws = []
        while sum(ws) < size - w0 * 1.4:
            ws.append(w0 + rnd.randint(-6, 8))
        ws.append(size - sum(ws))
        x = rnd.uniform(0, size)
        for w in ws:
            t = rnd.randint(-var, var)
            b = mix(base, '#c9b48e' if warm else '#9aa0b0', rnd.uniform(0, 0.18))
            col = mix(b, '#ffffff' if t > 0 else '#000000', abs(t) / 100)
            for ox in (-size, 0, size):
                px = x + ox
                if px > size or px + w < 0:
                    continue
                g = 1.6
                p = rrect(px + g, y + g, w - 2 * g, rh - 2 * g, 4.5)
                a.shape(p, col, lw=0, d1=2.2, d2=1.0, shade=0.18, deep=0.42)
                # odblask górnej krawędzi
                a.stroke(lambda c, px=px, y=y, w=w: (c.move_to(px + 4, y + g + 1.6), c.line_to(px + w - 6, y + g + 1.6)), light(col, 0.35), 1.2, 0.55)
            x += w
    # drobne kamyki i plamy (detal z daleka)
    for _ in range(70):
        x, y = rnd.uniform(0, size), rnd.uniform(0, size)
        a.fill(circle(x, y, rnd.uniform(0.6, 1.4)), '#2a2420', 0.35)
    a.save(name, OUT)


def sidewalk_tile(name, w=256, h=64):
    rnd = random.Random(7)
    a = Art(w, h)
    a.fill(rect(0, 0, w, h), '#6d655b')
    sw, sh = 64, 32
    for j in range(h // sh):
        for i in range(w // sw):
            col = mix('#b9ae9a', '#9b917f', rnd.uniform(0, 0.45))
            p = rrect(i * sw + 1.5, j * sh + 1.5, sw - 3, sh - 3, 3)
            a.shape(p, col, lw=0, d1=3, d2=1.3, shade=0.14, deep=0.3)
            for _ in range(6):
                a.fill(circle(i * sw + rnd.uniform(6, sw - 6), j * sh + rnd.uniform(5, sh - 5), rnd.uniform(0.7, 1.5)), dark(col, 0.35), 0.5)
    a.save(name, OUT)


def plate(name, top, seed, crack=0, red=False):
    rnd = random.Random(seed)
    a = Art(PLATE_W, PLATE_H)
    cx, cy = PLATE_C
    s, d = S_REF * 0.965, PLATE_D
    top_pts = hexpts(cx, cy, s, SQ)
    # cień rzucany (twardy, półprzezroczysty)
    a.fill(poly(hexpts(cx + 5, cy + d + 4, s, SQ)), INK, 0.35)
    # bok płyty: ściany dla krawędzi dolnych (wierzchołki 0→1→2→3)
    side = [top_pts[0], top_pts[1], top_pts[2], top_pts[3], (top_pts[3][0], top_pts[3][1] + d), (top_pts[2][0], top_pts[2][1] + d), (top_pts[1][0], top_pts[1][1] + d), (top_pts[0][0], top_pts[0][1] + d)]
    sc = dark(top, 0.32)
    a.flat(poly(side), sc, lw=0)
    # druga tonacja boku: prawa ściana ciemniejsza (światło z lewej)
    a.fill(poly([top_pts[0], top_pts[1], (top_pts[1][0], top_pts[1][1] + d), (top_pts[0][0], top_pts[0][1] + d)]), dark(top, 0.5))
    a.fill(poly([top_pts[1], top_pts[2], (top_pts[2][0], top_pts[2][1] + d), (top_pts[1][0], top_pts[1][1] + d)]), dark(top, 0.4))
    # górna ściana z 2 tonami cienia (twarde krawędzie) i odblaskiem
    a.shape(poly(top_pts), top, lw=0, d1=7, d2=3, shade=0.12, deep=0.26, hi=light(top, 0.35), hid=3.2)
    # faza: jaśniejsza wewnętrzna linia u góry-z lewej, ciemniejsza u dołu-z prawej
    inner = hexpts(cx, cy, s * 0.86, SQ)
    a.stroke(poly([inner[3], inner[4], inner[5], inner[0]], closed=False), light(top, 0.45), 2.0, 0.7)
    a.stroke(poly([inner[0], inner[1], inner[2], inner[3]], closed=False), dark(top, 0.25), 2.0, 0.55)
    # faktura: drobne ziarno + plamki
    a.c.save(); a.c.new_path(); poly(inner)(a.c); a.c.clip()
    for _ in range(55):
        x, y = cx + rnd.uniform(-s, s), cy + rnd.uniform(-s * SQ, s * SQ)
        a.fill(circle(x, y, rnd.uniform(0.6, 1.6)), dark(top, 0.4) if rnd.random() < 0.7 else light(top, 0.5), 0.45)
    for _ in range(2):
        x, y = cx + rnd.uniform(-s * 0.5, s * 0.5), cy + rnd.uniform(-s * 0.4 * SQ, s * 0.4 * SQ)
        a.fill(ellipse(x, y, rnd.uniform(6, 12), rnd.uniform(3, 6)), dark(top, 0.12), 0.5)
    if crack:
        x, y = cx + rnd.uniform(-s * 0.6, -s * 0.1), cy + rnd.uniform(-s * 0.4 * SQ, s * 0.2 * SQ)
        pts = [(x, y)]
        for _ in range(4 + crack):
            x += rnd.uniform(6, 14); y += rnd.uniform(-5, 6)
            pts.append((x, y))
        a.stroke(poly(pts, closed=False), dark(top, 0.55), 1.6, 0.8)
        a.stroke(poly([(p[0] + 1, p[1] + 1.2) for p in pts], closed=False), light(top, 0.4), 1.0, 0.5)
    if red:   # ukośne pasy ostrzegawcze (wyblakłe) – czytelne „niebezpieczne pole” bez polegania na samym kolorze
        a.c.set_line_width(7)
        for k in range(-8, 9):
            x = cx + k * 22
            a.stroke(lambda c, x=x: (c.move_to(x - 40, cy + 50), c.line_to(x + 40, cy - 50)), '#f4e6c8', 7, 0.13)
    a.c.restore()
    # kontur: cała sylwetka + krawędź górnej ściany
    outline = [top_pts[3], top_pts[4], top_pts[5], top_pts[0], (top_pts[0][0], top_pts[0][1] + d), (top_pts[1][0], top_pts[1][1] + d), (top_pts[2][0], top_pts[2][1] + d), (top_pts[3][0], top_pts[3][1] + d)]
    a.stroke(poly(outline), INK, 3.2)
    a.stroke(poly([top_pts[3], top_pts[2], top_pts[1], top_pts[0]], closed=False), INK, 2.4)
    a.save(name)


if __name__ == '__main__':
    cobble_tile('street_cobble', base='#6f685f', seed=3)
    sidewalk_tile('sidewalk')
    tones = ['#bdb4a2', '#b0a796', '#c6bda9']
    for i, t in enumerate(tones):
        plate('plate_%d' % i, t, 10 + i, crack=(i == 1) * 2 + (i == 2))
    reds = [mix(t, '#d8473a', 0.42) for t in tones]
    for i, t in enumerate(reds):
        plate('plate_red_%d' % i, t, 20 + i, crack=(i == 0) * 2, red=True)
    print('ok ground')

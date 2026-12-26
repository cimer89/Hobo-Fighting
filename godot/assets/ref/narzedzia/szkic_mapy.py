# Szkic koncepcyjny planszy "Starówka – pub Pod Kuflem" dla pionowego telefonu 720x1440
# python3 godot/assets/ref/narzedzia/szkic_mapy.py  ->  godot/assets/ref/mapa_starowka_r2.png, _r3.png
import os, random, math
from PIL import Image, ImageDraw
from szkic_wspolne import *
OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
W, H = 720, 1440
SY = 0.80          # spłaszczenie (kamera ~53° od poziomu)
CX, CY = 360, 770  # środek planszy

ELEM = [  # nr, nazwa, (x,y), kolor
 (1, 'Pub „Pod Kuflem” + neon', (470, 330), (255, 80, 150)),
 (2, 'Babcia w oknie („CISZEJ!”)', (140, 245), (255, 230, 120)),
 (3, 'Gołębie', (230, 488), (150, 150, 170)),
 (4, 'Śmietnik z kotem', (668, 560), (60, 120, 70)),
 (5, 'Śpiący gość na ławce', (78, 1030), (120, 80, 50)),
 (6, 'Latarnia (mruga)', (42, 520), (255, 210, 90)),
 (7, 'Latarnia', (678, 1000), (255, 210, 90)),
 (8, 'Wózek z marketu', (128, 470), (180, 180, 190)),
 (9, 'Pachołek', (690, 800), (255, 120, 20)),
 (10, 'Ogródek piwny (parasole)', (600, 440), (40, 110, 60)),
 (11, 'Butelki (turlają się)', (585, 1062), (60, 140, 60)),
 (12, 'Studzienka / kratka', (215, 1068), (90, 90, 90)),
 (13, 'Taśma straży miejskiej + koguty (strefa)', (552, 572), (230, 40, 40)),
 (14, 'Bilbord „Kebab u Zbycha”', (300, 205), (240, 170, 60)),
 (15, 'Kable z butami nad ulicą', (360, 140), (60, 60, 60)),
]

def cobble(d, box, seed=3):
    rnd = random.Random(seed)
    x0, y0, x1, y1 = box
    d.rectangle(box, fill=(150, 140, 128))
    y = y0; row = 0
    while y < y1:
        h = 16 + rnd.randint(-2, 2); x = x0 - (row % 2) * 12
        while x < x1:
            w = 22 + rnd.randint(-4, 6)
            c = 128 + rnd.randint(-18, 18)
            d.rounded_rectangle([x+1, y+1, x+w-1, y+h-1], 5, fill=(c+8, c, c-10), outline=(95, 88, 80))
            x += w
        y += h; row += 1

def facades(d):
    # niebo wieczorne
    for y in range(80, 200):
        k = (y-80)/120; d.line([(0,y),(W,y)], fill=(int(40+60*k), int(40+40*k), int(90+30*k)))
    # kamienice
    B = [(0, 150, 200, (214, 160, 110)), (200, 120, 370, (196, 210, 170)), (370, 140, 600, (226, 196, 120)), (600, 110, 720, (200, 140, 150))]
    for x0, top, x1, col in B:
        d.rectangle([x0, top, x1, 450], fill=col, outline=INK, width=3)
        d.polygon([(x0, top), ((x0+x1)/2, top-40), (x1, top)], fill=tuple(c-30 for c in col), outline=INK)  # attyka/szczyt
        for wy in (top+30, top+100):
            for wx in range(x0+20, x1-30, 55):
                d.rectangle([wx, wy, wx+30, wy+46], fill=(70, 80, 110), outline=INK, width=2)
    # okno babci (otwarte, ciepłe)
    d.rectangle([118, 225, 162, 275], fill=(255, 220, 140), outline=INK, width=3)
    d.ellipse([128, 232, 152, 256], fill=(230, 190, 170), outline=INK)  # głowa
    d.pieslice([124, 226, 156, 250], 180, 360, fill=(200, 40, 40))       # chustka
    # pub Pod Kuflem – parter
    d.rectangle([370, 330, 600, 450], fill=(70, 40, 25), outline=INK, width=3)
    d.rectangle([380, 360, 440, 440], fill=(255, 190, 90), outline=INK, width=2)
    d.rectangle([530, 360, 590, 440], fill=(255, 190, 90), outline=INK, width=2)
    d.rectangle([455, 370, 515, 450], fill=(40, 20, 10), outline=INK, width=2)  # drzwi
    d.rounded_rectangle([385, 300, 585, 345], 10, fill=(30, 15, 25), outline=(255, 80, 150), width=4)
    text_c(d, (485, 322), 'POD KUFLEM', font(24), (255, 120, 190))
    # markiza
    for i in range(8):
        d.polygon([(370+i*29, 330), (370+(i+1)*29, 330), (370+(i+1)*29, 348), (370+i*29, 348)], fill=(30,100,50) if i%2 else (240,230,210))
    # bilbord
    d.rectangle([215, 180, 365, 225], fill=(250, 200, 80), outline=INK, width=3)
    text_c(d, (290, 202), 'KEBAB U ZBYCHA', font(14), INK)
    # kable z butami
    d.arc([-100, 60, 820, 220], 20, 160, fill=(30, 30, 30), width=3)
    d.polygon([(350,142),(372,142),(372,158),(345,158)], fill=(240,240,240), outline=INK)
    # chodnik/krawężnik pod kamienicami
    d.rectangle([0, 450, W, 462], fill=(185, 180, 170), outline=INK, width=2)

def garden(d):
    for x in (540, 640):
        d.ellipse([x-45, 405, x+45, 445], fill=(200, 40, 40), outline=INK, width=2)
        d.line([(x, 440), (x, 470)], fill=INK, width=3)
        d.rectangle([x-25, 465, x+25, 475], fill=(120, 80, 40), outline=INK)

def props(d):
    # latarnie
    for x, y in ((42, 520), (678, 1000)):
        d.line([(x, y), (x, y-110)], fill=(30, 30, 30), width=6)
        d.ellipse([x-16, y-130, x+16, y-100], fill=(255, 220, 110), outline=INK, width=3)
        d.ellipse([x-70, y-20, x+70, y+20], outline=(255, 220, 110), width=2)
    # śmietnik + kot
    d.rounded_rectangle([640, 520, 700, 590], 6, fill=(50, 110, 60), outline=INK, width=3)
    d.polygon([(648, 520), (692, 520), (684, 505), (656, 505)], fill=(40, 90, 50), outline=INK)
    d.ellipse([660, 494, 684, 512], fill=(40, 40, 40)); d.polygon([(662,498),(666,488),(670,497)], fill=(40,40,40)); d.polygon([(674,497),(678,488),(682,498)], fill=(40,40,40))
    # ławka + śpiący
    d.rectangle([20, 1010, 140, 1030], fill=(130, 85, 45), outline=INK, width=3)
    d.line([(30, 1030), (30, 1050)], fill=INK, width=4); d.line([(130, 1030), (130, 1050)], fill=INK, width=4)
    d.ellipse([30, 990, 120, 1015], fill=(110, 110, 90), outline=INK, width=2)
    d.text((105, 960), 'Zzz', font=font(18), fill=(255, 255, 255), stroke_width=2, stroke_fill=INK)
    # wózek
    d.rectangle([104, 466, 154, 501], outline=(200, 200, 210), width=4); d.line([(154, 466), (166, 456)], fill=(200, 200, 210), width=4)
    d.ellipse([106, 501, 116, 511], fill=INK); d.ellipse([142, 501, 152, 511], fill=INK)
    # pachołek
    d.polygon([(690, 770), (675, 820), (705, 820)], fill=(255, 120, 20), outline=INK); d.line([(682, 795), (698, 795)], fill=(255, 255, 255), width=4)
    # gołębie
    for gx, gy in ((215, 486), (240, 494), (258, 482), (440, 1080)):
        d.ellipse([gx-9, gy-6, gx+9, gy+6], fill=(150, 150, 170), outline=INK); d.ellipse([gx+5, gy-10, gx+13, gy-2], fill=(130, 130, 150), outline=INK)
    # butelki
    for bx, by, a in ((560, 1075, 20), (600, 1082, -40)):
        d.rounded_rectangle([bx-12, by-5, bx+12, by+5], 4, fill=(60, 140, 60), outline=INK)
    # studzienka
    d.ellipse([190, 1068, 235, 1091], fill=(90, 90, 90), outline=INK, width=2)
    for i in range(4): d.line([(198+i*9, 1071), (198+i*9, 1089)], fill=INK, width=2)

def draw_board(img, radius, s, zone_r=None):
    d = ImageDraw.Draw(img)
    cells = board(radius)
    cells.sort(key=lambda c: hex_center(c[0], c[1], s, CX, CY, SY)[1])
    for q, r in cells:
        x, y = hex_center(q, r, s, CX, CY, SY)
        pts = hex_corners(x, y, s*0.96, SY)
        side = [(px, py+9) for px, py in pts]
        d.polygon(side, fill=(90, 82, 74))
        out = zone_r is not None and hdist(q, r) > zone_r
        fill = (176, 168, 152) if (q + 2*r) % 3 else (166, 158, 142)
        if out: fill = (200, 140, 130)
        d.polygon(pts, fill=fill, outline=(70, 62, 55))
        d.polygon(hex_corners(x, y, s*0.86, SY), outline=(205, 198, 184))
        d.text((x-12, y-7), f'{q},{r}', font=font(11, False), fill=(90, 80, 70))
    if zone_r is not None:
        # taśma: obrys zewnętrznej krawędzi pól w strefie bezpiecznej
        ring = [c for c in cells if hdist(*c) == zone_r + 1]
        for q, r in ring:
            x, y = hex_center(q, r, s, CX, CY, SY)
            d.line([(x-s*0.5, y), (x+s*0.5, y)], fill=(250, 250, 250), width=6)
            for k in range(-2, 3, 2):
                d.line([(x+k*s*0.12, y), (x+k*s*0.12+s*0.12, y)], fill=(220, 30, 30), width=6)
        for q, r in ring[::3]:
            x, y = hex_center(q, r, s, CX, CY, SY)
            d.ellipse([x-9, y-24, x+9, y-6], fill=(40, 120, 255), outline=INK, width=2)
            d.ellipse([x+6, y-24, x+24, y-6], fill=(255, 40, 40), outline=INK, width=2)

def tokens(img, radius, s):
    d = ImageDraw.Draw(img)
    spots = [((0, -radius), 'Wiatrak'), ((radius, 0), 'Byku'), ((-radius, radius), 'Ciotka'), ((0, radius), 'Truchel')]
    for (q, r), n in spots:
        x, y = hex_center(q, r, s, CX, CY, SY)
        d.ellipse([x-s*0.42, y-s*0.16, x+s*0.42, y+s*0.16], fill=hexrgb(COL[n]), outline=INK, width=3)
        d.rounded_rectangle([x-s*0.22, y-s*1.25, x+s*0.22, y-s*0.05], 10, fill=hexrgb(COL[n]), outline=INK, width=3)
        text_c(d, (x, y-s*1.38), n, font(13), (255,255,255), 2, INK)

def ui_zones(img):
    ov = Image.new('RGBA', img.size, (0,0,0,0)); d = ImageDraw.Draw(ov)
    d.rectangle([0, 80, W, 190], fill=(20, 20, 40, 150))
    d.rectangle([0, 1100, W, 1392], fill=(40, 25, 15, 215))
    img.alpha_composite(ov)
    d = ImageDraw.Draw(img)
    text_c(d, (360, 112), 'HUD: runda · faza · HP graczy (80–190 px)', font(18), (255,255,255))
    text_c(d, (360, 150), 'tło nad HUD-em może prześwitywać (kamienice)', font(14, False), (230,230,230))
    text_c(d, (360, 1130), 'PANEL AKCJI POD KCIUKIEM (1100–1392 px)', font(18), (255, 230, 170))
    text_c(d, (360, 1160), 'plansza nigdy nie chowa się pod panel (środek y≈770)', font(14, False), (240, 220, 200))
    for i, lab in enumerate(['RUCH', 'ATAK', 'SPECJAL', 'CZEKAJ']):
        button(d, (24+i*172, 1200, 24+i*172+156, 1300), lab, (200, 120, 40) if i == 1 else (90, 70, 50), font(24))
    button(d, (24, 1310, 696, 1380), 'ZATWIERDŹ FAZĘ', (230, 180, 40), font(28), INK)

def legend(img, x0):
    d = ImageDraw.Draw(img)
    d.text((x0, 30), 'Legenda elementów (tylko dekoracje)', font=font(20), fill=INK)
    for i, (n, name, xy, col) in enumerate(ELEM):
        y = 75 + i*44
        d.ellipse([x0, y, x0+30, y+30], fill=col, outline=INK, width=2)
        text_c(d, (x0+15, y+15), str(n), font(14), INK if sum(col) > 380 else (255,255,255))
        d.text((x0+42, y+5), name, font=font(16, False), fill=INK)

def make(radius):
    s = 80 if radius == 2 else 64
    img = Image.new('RGBA', (W, H), (150, 140, 128, 255)); d = ImageDraw.Draw(img)
    cobble(d, (0, 460, W, H))
    facades(d); garden(d)
    zr = radius - 1
    draw_board(img, radius, s, zone_r=zr)
    props(ImageDraw.Draw(img))
    tokens(img, radius, s)
    d = ImageDraw.Draw(img)
    for n, name, (x, y), col in ELEM:
        d.ellipse([x-14, y-14, x+14, y+14], fill=(255,255,255), outline=INK, width=3)
        text_c(d, (x, y), str(n), font(14), INK)
    ui_zones(img)
    safe_overlay(img, 80, 48)
    d = ImageDraw.Draw(img)
    bw = (2*radius)*1.5*s + 2*s; bh = math.sqrt(3)*s*(2*radius+1)*SY
    dim(d, (CX+bw/2+8, CY-bh/2), (CX+bw/2+8, CY+bh/2), f'{int(bh)} px', vertical=True)
    # złożenie z legendą
    full = Image.new('RGBA', (W + 520, H), PAPER + (255,))
    full.paste(img, (0, 0))
    dd = ImageDraw.Draw(full)
    dd.rectangle([0, 0, W-1, H-1], outline=INK, width=4)
    legend(full, W + 30)
    y = 75 + len(ELEM)*44 + 30
    notes = [f'Promień {radius}: {len(board(radius))} pól ({"2–3 graczy" if radius==2 else "4 graczy / 2v2"}).',
             f'Taśma = granica strefy (tu przykład: strefa r={zr}).',
             'Pola poza strefą: czerwonawy bruk + migające koguty.',
             f'Wymiary: plansza {int(bw)}×{int(bh)} px, heks s={s} px.',
             'Kamera: rzut z góry pod kątem ~53° (spłaszczenie y 0,80).',
             'Heksy flat-top (wierzchołek w prawo) –',
             'kierunki sprite’ów: (6 - dir_index) % 6.',
             'Wszystkie dekoracje poza polami gry albo',
             'płasko na bruku – nie zasłaniają postaci.',
             'Wysokie obiekty (latarnie, śmietnik)',
             'tylko na bokach, poza obrysem planszy.']
    for i, t in enumerate(notes):
        dd.text((W+30, y + i*28), t, font=font(16, False), fill=INK)
    full.convert('RGB').save(f'{OUT}/mapa_starowka_r{radius}.png')

if __name__ == '__main__':
    make(2); make(3)

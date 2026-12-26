# Makiety ekranów mobilnych 720x1440 (pion). python3 makiety_ui.py -> godot/assets/ref/ui/*.png + ui_przeglad.png
import os, math
from PIL import Image, ImageDraw
from szkic_wspolne import *
HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, '../../../..'))
OUT = os.path.abspath(os.path.join(HERE, '../ui')); os.makedirs(OUT, exist_ok=True)
IMG = os.path.join(REPO, 'assets/img')
W, H = 720, 1440
BG = (43, 27, 16); PANEL = (58, 37, 22); CREAM = (247, 238, 220); YEL = (242, 182, 50); RED = (229, 72, 77); BLUE = (62, 142, 247)
PINK = (255, 79, 154); GREY = (120, 105, 90)
CH = [('Wiatrak','wiatrak','art_wiatrak','Obszar',[4,1,2]),('Długi','dlugi','art_dlugi','Zasięg · 3 fazy',[3,3,2]),
      ('Żyleta','zyleta','art_zyleta','Snajperka',[3,5,2]),('Byku','byku','art_byku','Szarża',[5,2,4]),
      ('Ciotka','ciotka','art_ciotka','Kontrola',[2,3,2]),('Pasterz','pasterz','art_pasterz_2','Przywoływacz',[1,4,3]),
      ('Truchel','truchel','art_truchel_2','Trucizna',[2,1,5]),('Przemo','sierzant_przemo','art_sierzant_przemo_2','Wsparcie',[2,5,2])]
def portrait(name, size):
    for c in CH:
        if c[0] == name:
            im = Image.open(f'{IMG}/{c[2]}.webp').convert('RGBA'); im = im.resize((size, size)); return im
def sprite(f, i, h, flip=False):
    im = Image.open(f'{IMG}/spr2d_{f}_{i}.webp').convert('RGBA')
    if flip: im = im.transpose(Image.FLIP_LEFT_RIGHT)
    return im.resize((int(im.width*h/im.height), h))
def circ_paste(img, im, cx, cy, r, ring):
    m = Image.new('L', im.size, 0); ImageDraw.Draw(m).ellipse([0,0,im.width-1,im.height-1], fill=255)
    d = ImageDraw.Draw(img); d.ellipse([cx-r-5, cy-r-5, cx+r+5, cy+r+5], fill=ring, outline=INK, width=3)
    img.paste(im, (int(cx-r), int(cy-r)), m)
def base(title=None, bgcol=BG):
    img = Image.new('RGBA', (W, H), bgcol + (255,)); d = ImageDraw.Draw(img)
    # tło: delikatny wzór bruku
    for y in range(0, H, 28):
        for x in range(-(y//28 % 2)*20, W, 40):
            d.rounded_rectangle([x+2, y+2, x+38, y+26], 6, outline=tuple(min(255, c+10) for c in bgcol))
    if title:
        d.rectangle([0, 80, W, 180], fill=PANEL); d.line([(0,180),(W,180)], fill=INK, width=4)
        text_c(d, (W/2, 130), title, font(46, title=True), CREAM, 3, INK)
    return img, d
def note(d, xy, t, col=(200, 0, 120)):
    f = font(15); b = d.textbbox((0,0), t, font=f)
    d.rectangle([xy[0]-4, xy[1]-3, xy[0]+b[2]+4, xy[1]+b[3]+4], fill=(255,255,255))
    d.text(xy, t, font=f, fill=col)
def finish(img, name):
    safe_overlay(img, 80, 48)
    img.convert('RGB').save(f'{OUT}/{name}.png'); return img

def hexboard(img, cx, cy, s, radius, sy=0.8, hl=None, out=None):
    d = ImageDraw.Draw(img); hl = hl or {}
    for q, r in sorted(board(radius), key=lambda c: hex_center(c[0], c[1], s, cx, cy, sy)[1]):
        x, y = hex_center(q, r, s, cx, cy, sy)
        d.polygon([(px, py+7) for px, py in hex_corners(x, y, s*0.96, sy)], fill=(80, 72, 64))
        f = (176, 168, 152) if (q+2*r) % 3 else (166, 158, 142)
        if out and hdist(q, r) > out: f = (200, 140, 130)
        if (q, r) in hl: f = hl[(q, r)]
        d.polygon(hex_corners(x, y, s*0.96, sy), fill=f, outline=(70, 62, 55))
    return d
def put(img, f, i, q, r, s, cx, cy, h, flip=False, sy=0.8, ring=None):
    x, y = hex_center(q, r, s, cx, cy, sy); d = ImageDraw.Draw(img)
    d.ellipse([x-s*0.45, y-s*0.17, x+s*0.45, y+s*0.17], fill=(40, 30, 20, 120), outline=ring, width=4 if ring else 0)
    sp = sprite(f, i, h, flip); img.alpha_composite(sp, (int(x-sp.width/2), int(y-sp.height+6)))
    return x, y

def hud(img, d, players, active=0, rnd=4, zone='strefa za 2 rundy'):
    d.rectangle([0, 80, W, 200], fill=PANEL); d.line([(0,200),(W,200)], fill=INK, width=4)
    d.text((20, 92), f'RUNDA {rnd}', font=font(30, title=True), fill=CREAM)
    d.text((20, 140), zone, font=font(16, False), fill=(255, 200, 160))
    button(d, (620, 92, 704, 176), '≡', GREY, font(40), CREAM, r=18)
    for i, (n, hp, mx) in enumerate(players):
        cx = 230 + i*100
        circ_paste(img, portrait(n, 64), cx, 122, 32, YEL if i == active else hexrgb(COL[n]))
        for k in range(mx):
            x = cx - mx*6 + k*12
            d.rectangle([x, 164, x+9, 176], fill=(80, 220, 110) if k < hp else (70, 50, 40), outline=INK)
    note(d, (20, 206), 'HUD 120 px: portret 64 px (dotknij = karta postaci), pipsy HP')

# 1. MENU
def s_menu():
    img, d = base(None)
    bg = Image.open(f'{IMG}/bg_2.jpg').convert('RGBA').resize((W, 760)); img.alpha_composite(bg, (0, 80))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([60, 150, 660, 400], 30, fill=(30, 18, 10, 230), outline=YEL, width=6)
    text_c(d, (360, 230), 'HOBO', font(110, title=True), YEL, 6, INK)
    text_c(d, (360, 330), 'FIGHTING', font(80, title=True), CREAM, 6, INK)
    y = 860
    for lab, col, sub in [('GRAJ NA JEDNYM TELEFONIE', YEL, '2–4 graczy, boty, 2v2'), ('GRA ONLINE', GREY, 'etap 2'), ('SAMOUCZEK', (90, 140, 70), None), ('USTAWIENIA', (90, 70, 50), None)]:
        button(d, (60, y, 660, y+110), lab, col, font(32), INK if col == YEL else CREAM, sub=sub); y += 130
    dim(d, (60, 860), (660, 860), '600 × 110 px', off=0)
    note(d, (60, 1380), 'przyciski 600×110, odstęp 20 px, cała kolumna w dolnych 2/3 ekranu (kciuk)')
    return finish(img, '01_menu')

# 2. USTAWIENIA GRY
def s_setup():
    img, d = base('NOWA GRA')
    d.text((40, 210), 'Liczba graczy', font=font(26), fill=CREAM)
    for i, n in enumerate((2, 3, 4)):
        button(d, (40+i*215, 255, 40+i*215+200, 355), str(n), YEL if n == 4 else PANEL, font(44, title=True), INK if n == 4 else CREAM)
    d.text((40, 380), 'Tryb', font=font(26), fill=CREAM)
    button(d, (40, 425, 350, 525), 'KAŻDY NA KAŻDEGO', PANEL, font(22), CREAM)
    button(d, (370, 425, 680, 525), 'DRUŻYNY 2v2', YEL, font(26), INK)
    note(d, (40, 532), 'tryb 2v2 aktywny tylko przy 4 graczach')
    rows = [('Gracz 1', 'CZŁOWIEK', RED), ('Gracz 2', 'BOT', RED), ('Gracz 3', 'CZŁOWIEK', BLUE), ('Gracz 4', 'BOT', BLUE)]
    for i, (n, kind, team) in enumerate(rows):
        y = 580 + i*130
        d.rounded_rectangle([40, y, 680, y+110], 20, fill=PANEL, outline=team, width=6)
        d.text((70, y+20), n, font=font(30), fill=CREAM)
        d.text((70, y+62), 'drużyna ' + ('A' if team == RED else 'B'), font=font(18, False), fill=team)
        button(d, (330, y+11, 500, y+99), 'CZŁOWIEK', YEL if kind == 'CZŁOWIEK' else (80, 60, 45), font(20), INK if kind == 'CZŁOWIEK' else CREAM, r=16)
        button(d, (510, y+11, 670, y+99), 'BOT', YEL if kind == 'BOT' else (80, 60, 45), font(22), INK if kind == 'BOT' else CREAM, r=16)
    note(d, (40, 1105), 'wiersz 640×110; CZŁOWIEK/BOT = 2 przyciski ≥160×88')
    note(d, (40, 1135), 'dotknij nazwy gracza = edycja imienia')
    button(d, (40, 1250, 680, 1370), 'DALEJ: WYBÓR POSTACI', YEL, font(34), INK)
    dim(d, (40, 1240), (680, 1240), '640 × 120 px')
    return finish(img, '02_ustawienia_gry')

# 3. WYBÓR POSTACI
def s_select():
    img, d = base('GRACZ 1 WYBIERA')
    cw, chh = 160, 210
    for i, (n, f, a, role, stats) in enumerate(CH):
        x = 20 + (i % 4)*172; y = 200 + (i//4)*225
        sel = n == 'Byku'; taken = n == 'Wiatrak'
        d.rounded_rectangle([x, y, x+cw, y+chh], 18, fill=hexrgb(COL[n]), outline=YEL if sel else INK, width=8 if sel else 3)
        p = portrait(n, 130); img.alpha_composite(p, (x+15, y+10)); d = ImageDraw.Draw(img)
        text_c(d, (x+cw/2, y+160), n, font(24, title=True), CREAM, 3, INK)
        text_c(d, (x+cw/2, y+190), role, font(13), CREAM, 2, INK)
        if taken:
            ov = Image.new('RGBA', (cw, chh), (0,0,0,150)); img.alpha_composite(ov, (x, y)); d = ImageDraw.Draw(img)
            text_c(d, (x+cw/2, y+chh/2), 'ZAJĘTY', font(28, title=True), CREAM, 3, INK)
    note(d, (20, 660), 'kafel 160×210 (siatka 4×2), wybrany = żółta ramka 8 px')
    # panel szczegółów
    d.rounded_rectangle([20, 700, 700, 1230], 26, fill=PANEL, outline=hexrgb(COL['Byku']), width=6)
    sp = sprite('byku', 0, 380); img.alpha_composite(sp, (40, 760)); d = ImageDraw.Draw(img)
    d.text((330, 720), 'BYKU', font=font(56, title=True), fill=hexrgb(COL['Byku']))
    d.text((330, 800), 'Szarża · 7 HP', font=font(22), fill=CREAM)
    for k, (lab, v) in enumerate(zip(['Atak', 'Zasięg', 'Wytrzymałość'], [5, 2, 4])):
        y = 850 + k*50; d.text((330, y), lab, font=font(18), fill=CREAM)
        for j in range(5): d.rectangle([500+j*36, y+2, 530+j*36, y+24], fill=hexrgb(COL['Byku']) if j < v else (80, 60, 45), outline=INK)
    tx = ['Skok o 1 pole albo w miejscu:', 'lądowanie na wrogu = 3 DMG.', 'Skok o 2 pola = 1 DMG.', 'Faza II: szarża na wprost,', '1 DMG + odrzut.']
    for k, t in enumerate(tx): d.text((330, 1010+k*36), t, font=font(19, False), fill=CREAM)
    button(d, (40, 1250, 680, 1370), 'WYBIERAM BYKA', YEL, font(36), INK)
    return finish(img, '03_wybor_postaci')

# 4. PLANOWANIE
def s_plan():
    img, d = base(None)
    hud(img, d, [('Byku', 5, 7), ('Ciotka', 3, 5), ('Żyleta', 4, 5), ('Truchel', 6, 7)])
    s, cx, cy = 62, 360, 640
    hl = {(1, -1): (255, 214, 90), (0, -1): (255, 214, 90), (1, 0): (255, 214, 90), (-1, 0): (255, 214, 90), (-1, 1): (255, 214, 90), (0, 1): (255, 214, 90),
          (2, -2): (240, 170, 60), (0, -2): (240, 170, 60), (2, 0): (240, 170, 60), (-2, 2): (240, 170, 60), (0, 2): (240, 170, 60), (-2, 0): (240, 170, 60), (1, -2): (240, 170, 60), (2, -1): (240, 170, 60), (-1, 2): (240, 170, 60), (1, 1): (240, 170, 60), (-1, -1): (240, 170, 60), (-2, 1): (240, 170, 60)}
    hexboard(img, cx, cy, s, 3, hl=hl, out=2)
    put(img, 'ciotka', 0, -2, 1, s, cx, cy, 120)
    put(img, 'zyleta', 1, 2, 1, s, cx, cy, 120, flip=True)
    put(img, 'truchel', 6, 1, -3, s, cx, cy, 120)
    x, y = put(img, 'byku', 1, 0, 0, s, cx, cy, 130, ring=YEL)
    # duch planu
    gx, gy = hex_center(1, -1, s, cx, cy, 0.8)
    gh = sprite('byku', 1, 130); gh.putalpha(gh.getchannel('A').point(lambda a: a*0.45))
    img.alpha_composite(gh, (int(gx-gh.width/2), int(gy-gh.height+6))); d = ImageDraw.Draw(img)
    d.line([(x, y), (gx, gy)], fill=YEL, width=6)
    note(d, (20, 960), 'cel: dotknij pola; heks 124×86 px przy s=62 → w grze s≥64 (r=3), s=80 (r=2)')
    # panel
    d.rectangle([0, 1000, W, 1392], fill=PANEL); d.line([(0,1000),(W,1000)], fill=INK, width=4)
    for i, (lab, sub, on) in enumerate([('FAZA I', 'Skok → 1,-1', True), ('FAZA II', 'wybierz akcję', False)]):
        button(d, (20+i*345, 1015, 20+i*345+335, 1105), lab, YEL if on else (90, 70, 50), font(26), INK if on else CREAM, sub=sub)
    note(d, (20, 1110), 'zakładki faz = podgląd planu (dotknij = popraw); Długi: 3')
    for i, (lab, dis) in enumerate([('SKOK', False), ('SZARŻA', True)]):
        button(d, (20+i*345, 1140, 20+i*345+335, 1250), lab, (70, 60, 55) if dis else (200, 120, 40), font(34), (150, 140, 130) if dis else CREAM)
    note(d, (230, 1255), 'przyciski akcji 335×110; szarża wyszarzona w fazie I')
    button(d, (20, 1280, 700, 1380), 'ZATWIERDŹ PLAN', YEL, font(36), INK)
    return finish(img, '04_plansza_planowanie')

# 5. ODTWARZANIE
def s_play():
    img, d = base(None)
    hud(img, d, [('Byku', 5, 7), ('Ciotka', 2, 5), ('Żyleta', 4, 5), ('Truchel', 6, 7)], active=-1)
    s, cx, cy = 62, 360, 660
    hexboard(img, cx, cy, s, 3, out=2, hl={(-1, 1): (255, 120, 90), (-2, 1): (255, 120, 90)})
    put(img, 'ciotka', 0, -2, 1, s, cx, cy, 120)
    put(img, 'byku', 2, -1, 1, s, cx, cy, 130, flip=True)
    put(img, 'zyleta', 1, 2, 1, s, cx, cy, 120, flip=True)
    put(img, 'truchel', 6, 1, -3, s, cx, cy, 120)
    x, y = hex_center(-2, 1, s, cx, cy, 0.8); d = ImageDraw.Draw(img)
    pts = []
    for k in range(16):
        a = k*math.pi/8; rr = 70 if k % 2 == 0 else 38; pts.append((x+math.cos(a)*rr, y-90+math.sin(a)*rr*0.8))
    d.polygon(pts, fill=YEL, outline=INK); text_c(d, (x, y-90), 'ŁUP!', font(34, title=True), RED, 3, INK)
    text_c(d, (x+80, y-170), '-1', font(54, title=True), RED, 4, CREAM)
    d.rounded_rectangle([160, 230, 560, 300], 20, fill=(30, 18, 10), outline=YEL, width=4)
    text_c(d, (360, 265), 'FAZA II', font(40, title=True), YEL)
    d.rectangle([0, 1080, W, 1392], fill=PANEL); d.line([(0,1080),(W,1080)], fill=INK, width=4)
    for i, t in enumerate(['Byku szarżuje na Ciotkę: −1, odrzut', 'Żyleta: pudło (zasłoniła owca)', 'Truchel: kałuża na 0,-2']):
        d.text((30, 1100+i*40), ('▶ ' if i == 0 else '   ') + t, font=font(22 if i == 0 else 19, i == 0), fill=CREAM if i == 0 else (200, 180, 160))
    button(d, (20, 1250, 230, 1370), 'II', (90, 70, 50), font(44), CREAM)
    button(d, (250, 1250, 460, 1370), '×2', (90, 70, 50), font(40), CREAM)
    button(d, (480, 1250, 700, 1370), 'POMIŃ', YEL, font(32), INK)
    note(d, (20, 1225), 'dziennik zdarzeń: 3 ostatnie linie, dotknij = pełna lista')
    return finish(img, '05_odtwarzanie_rundy')

# 6. KOŁO BONUSÓW
def s_wheel():
    img, d = base('KOŁO BONUSÓW')
    cx, cy, R = 360, 660, 290
    names = ['+1 HP', '+1 DMG', 'Dodatkowy\nruch', 'Tarcza', 'Wybór\n1–4', 'Refleks']
    cols = [(80, 200, 110), (229, 72, 77), (62, 142, 247), (200, 200, 210), (242, 182, 50), (199, 146, 255)]
    d.ellipse([cx-R-14, cy-R-14, cx+R+14, cy+R+14], fill=INK)
    for i in range(6):
        d.pieslice([cx-R, cy-R, cx+R, cy+R], -90+i*60-30, -90+i*60+30, fill=cols[i], outline=INK, width=4)
        a = math.radians(-90+i*60); tx, ty = cx+math.cos(a)*R*0.62, cy+math.sin(a)*R*0.62
        for k, line in enumerate(names[i].split('\n')):
            text_c(d, (tx, ty-12*(names[i].count('\n'))+k*28), line, font(24), INK)
    d.ellipse([cx-50, cy-50, cx+50, cy+50], fill=PANEL, outline=INK, width=4)
    d.polygon([(cx, cy-R+10), (cx-26, cy-R-50), (cx+26, cy-R-50)], fill=RED, outline=INK)
    circ_paste(img, portrait('Ciotka', 90), 360, 1050, 45, hexrgb(COL['Ciotka'])); d = ImageDraw.Draw(img)
    text_c(d, (360, 1130), 'Ciotka kręci kołem', font(28), CREAM)
    button(d, (40, 1250, 680, 1370), 'KRĘĆ! (albo przeciągnij koło)', YEL, font(32), INK)
    note(d, (40, 1180), 'gest: przeciągnięcie po kole = siła obrotu; wynik losuje silnik (apply_roll)')
    return finish(img, '06_kolo_bonusow')

# 7. PODSUMOWANIE
def s_summary():
    img, d = base('KONIEC GRY')
    sp = sprite('byku', 6, 420); img.alpha_composite(sp, (int(360-sp.width/2), 210)); d = ImageDraw.Draw(img)
    text_c(d, (360, 680), 'WYGRYWA BYKU!', font(64, title=True), YEL, 5, INK)
    rows = [('Byku', 'Gracz 1', 14), ('Truchel', 'Bot', 9), ('Żyleta', 'Gracz 3', 7), ('Ciotka', 'Bot', 4)]
    for i, (n, who, pts) in enumerate(rows):
        y = 760 + i*110
        d.rounded_rectangle([40, y, 680, y+96], 18, fill=PANEL, outline=YEL if i == 0 else INK, width=4)
        text_c(d, (80, y+48), str(i+1), font(40, title=True), YEL if i == 0 else CREAM)
        circ_paste(img, portrait(n, 70), 160, y+48, 35, hexrgb(COL[n])); d = ImageDraw.Draw(img)
        d.text((215, y+16), n, font=font(28), fill=CREAM); d.text((215, y+56), who, font=font(17, False), fill=(200, 180, 160))
        d.text((540, y+28), f'{pts} pkt', font=font(30), fill=YEL)
    button(d, (40, 1250, 350, 1370), 'MENU', (90, 70, 50), font(34), CREAM)
    button(d, (370, 1250, 680, 1370), 'REWANŻ', YEL, font(34), INK)
    note(d, (40, 1215), 'punkty: obrażenia + wielokrotne trafienia (pts_d, pts_m z silnika)')
    return finish(img, '07_podsumowanie')

# 8. PRZEKAŻ TELEFON
def s_pass():
    img, d = base(None, bgcol=(25, 15, 10))
    text_c(d, (360, 260), 'PRZEKAŻ TELEFON', font(70, title=True), YEL, 5, INK)
    circ_paste(img, portrait('Ciotka', 300), 360, 600, 150, hexrgb(COL['Ciotka'])); d = ImageDraw.Draw(img)
    text_c(d, (360, 820), 'GRACZ 2 – CIOTKA', font(44, title=True), CREAM, 3, INK)
    text_c(d, (360, 880), 'Reszta niech nie podgląda!', font(24, False), (220, 200, 180))
    d.ellipse([235, 1000, 485, 1250], outline=YEL, width=10)
    d.arc([235, 1000, 485, 1250], -90, 130, fill=(255, 255, 255), width=10)
    text_c(d, (360, 1125), 'PRZYTRZYMAJ', font(30, title=True), YEL)
    note(d, (40, 1290), 'przytrzymaj 0,6 s (pierścień się zapełnia) – bez przypadkowego odsłonięcia')
    note(d, (40, 1320), 'zasłania plany poprzedniego gracza; pomijany, gdy następny to bot')
    return finish(img, '08_przekaz_telefon')

if __name__ == '__main__':
    ims = [s_menu(), s_setup(), s_select(), s_plan(), s_play(), s_wheel(), s_summary(), s_pass()]
    th = [i.convert('RGB').resize((360, 720)) for i in ims]
    sheet = Image.new('RGB', (4*370+10, 2*730+10), (230, 220, 200))
    for k, t in enumerate(th): sheet.paste(t, (10+(k % 4)*370, 10+(k//4)*730))
    sheet.save(f'{OUT}/ui_przeglad.png')

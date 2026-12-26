# Audyt kierunków sprite'ów 2D -> facing.json + facing_check.png
# Uruchom z katalogu repo:  python3 godot/assets/ref/narzedzia/facing_audit.py
# Opis widoków ustalony ręcznie (oglądanie powiększeń); kotwice liczone automatycznie z kanału alfa.
import json, math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), '../../../..'))
IMG = os.path.join(REPO, 'assets/img')
OUT = os.path.join(REPO, 'godot/assets/ref')

CHARS = [('wiatrak','Wiatrak'),('dlugi','Długi'),('zyleta','Żyleta'),('byku','Byku'),('ciotka','Ciotka'),
         ('pasterz','Pasterz'),('truchel','Truchel'),('sierzant_przemo','Sierżant Przemo'),('owca','Owca')]
COL = {'Wiatrak':'#3b6fd4','Długi':'#6b8f3e','Żyleta':'#e0a81c','Byku':'#e07a1a','Ciotka':'#8a4fc7',
       'Pasterz':'#c8a26b','Truchel':'#19b5a5','Sierżant Przemo':'#d9544f','Owca':'#c8a26b'}

# opis bazowy (taki sam u wszystkich – wszystkie sprite'y narysowano "twarzą w prawo")
BASE = {
 '0': dict(widok='przód 3/4', patrzy='prawo',  akcja='stoi', ekran='prawo-dół'),
 '1': dict(widok='tył 3/4',   patrzy='prawo',  akcja='stoi', ekran='prawo-góra'),
 '2': dict(widok='przód 3/4', patrzy='prawo',  akcja='atak', ekran='prawo-dół'),
 '3': dict(widok='przód',     patrzy='środek', akcja='atak', ekran='dół'),
 '4': dict(widok='tył 3/4',   patrzy='prawo',  akcja='atak', ekran='prawo-góra'),
 '5': dict(widok='tył',       patrzy='środek', akcja='atak', ekran='góra'),
 '6': dict(widok='przód',     patrzy='środek', akcja='stoi', ekran='dół'),
 '7': dict(widok='tył',       patrzy='środek', akcja='stoi', ekran='góra'),
}
# odstępstwa zauważone przy oglądaniu
OVR = {
 'Długi':   {'6': dict(widok='przód 3/4', patrzy='prawo', ekran='prawo-dół (prawie kopia nr 0)')},
 'Żyleta':  {'6': dict(widok='przód 3/4', patrzy='prawo', ekran='prawo-dół (lekko, broń w prawo-dół)')},
 'Pasterz': {'6': dict(widok='przód 3/4', patrzy='prawo', ekran='prawo-dół (prawie kopia nr 0)'),
             '5': dict(widok='tył 3/4', patrzy='prawo', ekran='prawo-góra (kij w prawo-górę, nie na wprost)')},
 'Truchel': {'6': dict(widok='przód 3/4', patrzy='prawo', ekran='prawo-dół (prawie kopia nr 0)'),
             '5': dict(widok='tył 3/4', patrzy='prawo', ekran='prawo-góra (rzut w prawo-górę)')},
 'Sierżant Przemo': {'5': dict(widok='tył 3/4', patrzy='prawo', ekran='prawo-góra (strzał w prawo-górę)'),
                     '0': dict(widok='przód 3/4', patrzy='prawo', ekran='prawo-dół (lekko; trzyma pilot drona)')},
 'Byku':    {'2': dict(widok='bok / przód 3/4', ekran='prawo (szarża, lekko w dół)'),
             '4': dict(widok='tył 3/4', ekran='prawo-góra (bieg, kurz za lewą nogą)'),
             '3': dict(ekran='dół (szarża na widza)'), '5': dict(ekran='góra (bieg od widza)')},
 'Owca':    {'1': dict(widok='bok / tył 3/4'), '4': dict(widok='bok', ekran='prawo-góra (skok)'),
             '5': dict(widok='tył 3/4', patrzy='prawo', ekran='prawo-góra (szarża od widza, skos)')},
}
# tabela poprawna: kierunek ekranowy 0..5 (0=prawo-dół 30°, 1=dół 90°, 2=lewo-dół 150°, 3=lewo-góra 210°, 4=góra 270°, 5=prawo-góra 330°)
# -> [indeks sprite'a, odbicie]; odbicie ZAWSZE jawne (1 albo -1), nigdy "zostaw poprzednie"
IDLE = [[0,1],[6,1],[0,-1],[1,-1],[7,1],[1,1]]
ATK  = [[2,1],[3,1],[2,-1],[4,-1],[5,1],[4,1]]
JS_IDLE = [[0,1],[6,0],[0,-1],[1,-1],[7,0],[1,1]]
JS_ATK  = [[2,1],[3,0],[2,-1],[4,-1],[5,0],[4,1]]
DIRNAME = ['prawo-dół','dół','lewo-dół','lewo-góra','góra','prawo-góra']
ANG = [30,90,150,210,270,330]

def anchors(f):
    res = {}
    for i in range(8):
        a = np.array(Image.open(f'{IMG}/spr2d_{f}_{i}.webp').convert('RGBA'))[:,:,3] > 40
        h, w = a.shape; ys, xs = np.nonzero(a); bot = ys.max()
        band = a[int(bot-0.12*h):bot+1]; bx = np.nonzero(band)[1]
        feet = (bx.min()+bx.max())/2/w; mass = xs.mean()/w
        res[str(i)] = dict(stopy=round(float(feet),3), masa=round(float(mass),3),
                           kotwica_x=round(float(0.5*feet+0.5*mass),3), dol_y=round(float((bot+1)/h),3))
    return res

def main():
    import re
    s = open(os.path.join(REPO,'src/js/fx/assets.js'),encoding='utf-8').read()
    SPRA = json.loads(re.search(r'const SPRA=(\{.*?\});', s, re.S).group(1))
    data = {'_opis': {
        'kierunki_ekranu': {str(i): f'{DIRNAME[i]} ({ANG[i]}° w układzie ekranu, y w dół)' for i in range(6)},
        'heks_osiowy_na_ekran': 'Dla planszy flat-top (x=1.5*q, y=sqrt3*(r+q/2)) i kolejności Hexes.DIRS [[1,0],[1,-1],[0,-1],[-1,0],[-1,1],[0,1]]: kierunek_ekranu = (6 - dir_index) % 6',
        'heks_dir_index_na_ekran': [0,5,4,3,2,1],
        'sprite': 'indeks 0..7 pliku spr2d_<postać>_<i>.webp',
        'odbicie': '1 = obrazek jak w pliku (twarz w prawo), -1 = lustro w poziomie (twarz w lewo)',
        'kotwica_x': 'zalecany punkt obrotu/postawienia na heksie (0..1 szerokości): średnia ze środka stóp i środka masy sylwetki; JS używał tylko stopy (często tylnej)',
        'przyblizone': 'kierunek/stan, dla którego brak idealnego obrazka – do dorysowania w nowej oprawie',
    }}
    data['tabela'] = {'stoi': {str(d): IDLE[d] for d in range(6)}, 'atak': {str(d): ATK[d] for d in range(6)}}
    data['tabela_js_stara'] = {'stoi': {str(d): JS_IDLE[d] for d in range(6)}, 'atak': {str(d): JS_ATK[d] for d in range(6)},
                               'uwaga': 'odbicie 0 = "zostaw poprzednie" – źródło losowego kierunku przy celu na wprost w górę/dół'}
    for f, n in CHARS:
        an = anchors(f); e = {}
        for i in range(8):
            k = str(i); d = dict(BASE[k]); d.update(OVR.get(n, {}).get(k, {}))
            d.update(an[k]); d['kotwica_js'] = SPRA[n][i]
            e[k] = d
        prz = []
        if e['6']['widok'] != 'przód': prz.append({'stan':'stoi','kierunek':1,'powod':'nr 6 to przód 3/4 w prawo, a nie przód – postać celująca w dół wygląda jak prawo-dół'})
        if e['5']['widok'] != 'tył': prz.append({'stan':'atak','kierunek':4,'powod':'nr 5 to atak w prawo-górę, a nie na wprost w górę'})
        e['przyblizone'] = prz
        data[n] = e
    json.dump(data, open(f'{OUT}/facing.json','w',encoding='utf-8'), ensure_ascii=False, indent=1)
    sheet(data)

def font(sz, bold=True):
    p = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf' if bold else '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
    return ImageFont.truetype(p, sz)

def arrow(d, cx, cy, ang, L, col, wdt=5):
    a = math.radians(ang); ex, ey = cx+math.cos(a)*L, cy+math.sin(a)*L
    d.line([(cx,cy),(ex,ey)], fill=col, width=wdt)
    for s in (150,-150):
        b = a+math.radians(s); d.line([(ex,ey),(ex+math.cos(b)*L*0.35, ey+math.sin(b)*L*0.35)], fill=col, width=wdt)

def sheet(data):
    CW, CH, LW, HH = 118, 170, 150, 92
    W = LW + 12*CW; H = HH + len(CHARS)*CH + 40
    im = Image.new('RGB', (W, H), (236,229,214)); d = ImageDraw.Draw(im)
    d.text((10,8), 'Hobo Fighting – kontrola kierunków (nowa tabela). Czerwona strzałka = kierunek celu na ekranie. Postać ma patrzeć/atakować w stronę strzałki.', font=font(17), fill=(40,30,20))
    d.text((10,32), 'Ramka pomarańczowa = obrazek przybliżony (brak idealnej klatki – do dorysowania). „L” = lustro.', font=font(15,False), fill=(90,60,30))
    for dd in range(6):
        for s, st in enumerate(('stoi','atak')):
            x = LW + (dd*2+s)*CW
            d.rectangle([x,HH-34,x+CW-1,HH-2], fill=(210,200,180) if s==0 else (225,190,170))
            d.text((x+6,HH-32), DIRNAME[dd], font=font(13), fill=(30,20,10))
            d.text((x+6,HH-16), st, font=font(12,False), fill=(30,20,10))
    for r, (f, n) in enumerate(CHARS):
        y = HH + r*CH
        d.rectangle([0,y,LW-4,y+CH-4], fill=COL[n])
        d.text((8,y+8), n, font=font(15), fill=(255,255,255))
        prz = {(p['stan'],p['kierunek']) for p in data[n]['przyblizone']}
        for dd in range(6):
            for s, st in enumerate(('stoi','atak')):
                x = LW + (dd*2+s)*CW
                idx, fl = data['tabela'][st][str(dd)]
                d.rectangle([x+1,y+1,x+CW-2,y+CH-5], fill=(250,246,238), outline=(255,140,0) if (st,dd) in prz else (200,190,170), width=4 if (st,dd) in prz else 1)
                sp = Image.open(f'{IMG}/spr2d_{f}_{idx}.webp').convert('RGBA')
                if fl == -1: sp = sp.transpose(Image.FLIP_LEFT_RIGHT)
                sp.thumbnail((CW-14, CH-40))
                im.paste(sp, (x+(CW-sp.width)//2, y+CH-10-sp.height), sp)
                arrow(d, x+CW-26, y+24, ANG[dd], 18, (220,30,30), 4)
                d.text((x+5,y+5), f'#{idx}{" L" if fl==-1 else ""}', font=font(13), fill=(30,30,30))
    d.text((10,H-30), 'Źródło: assets/img/spr2d_*.webp, tabela w godot/assets/ref/facing.json (klucz "tabela").', font=font(13,False), fill=(90,60,30))
    im.save(f'{OUT}/facing_check.png')

if __name__ == '__main__':
    main()

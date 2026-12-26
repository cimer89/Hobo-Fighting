# Pakuje sprite'y z src/sprites/ do atlasu deco_atlas.png i zapisuje manifest.json (jedno źródło nazw, rozmiarów,
# regionów i kotwic). Podmiana grafiki: wstaw nowy PNG o tej samej nazwie (najlepiej tym samym rozmiarze i kotwicy)
# do src/sprites/ i uruchom: python3 pack.py  (inny rozmiar też zadziała – kotwica skaluje się proporcjonalnie).
import json, os
from PIL import Image
from common import HERE, OUT, SPR

PAD = 2


def main():
    props = json.load(open(os.path.join(HERE, 'props.json')))
    anchors = json.load(open(os.path.join(HERE, 'facades_anchors.json')))
    from gen_ground import PLATE_C, S_REF, SQ, PLATE_D
    for i in range(3):
        for pre in ('plate_', 'plate_red_'):
            props[pre + str(i)] = {"anchor": list(PLATE_C), "size": [176, 136], "note": "płyta pola gry (heks s=%d, rzut %.2f)" % (S_REF, SQ)}
    items = []
    for name, meta in props.items():
        if meta.get('file'):
            continue
        p = os.path.join(SPR, name + '.png')
        im = Image.open(p).convert('RGBA')
        # kotwica w proporcji do rozmiaru zapisanego przy generowaniu (gdy ktoś podmieni grafikę na inny rozmiar)
        sw, sh = meta.get('size', im.size)
        ax, ay = meta['anchor']
        meta['anchor'] = [round(ax * im.width / sw, 1), round(ay * im.height / sh, 1)]
        meta['size'] = [im.width, im.height]
        items.append((name, im, meta))
    items.sort(key=lambda t: -t[1].height)
    size = 1024
    while True:
        x = y = PAD; rowh = 0; ok = True; place = {}
        for name, im, meta in items:
            if x + im.width + PAD > size:
                x = PAD; y += rowh + PAD; rowh = 0
            if y + im.height + PAD > size:
                ok = False; break
            place[name] = (x, y)
            x += im.width + PAD; rowh = max(rowh, im.height)
        if ok:
            break
        size *= 2
        assert size <= 2048, 'atlas > 2048'
    atlas = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    sprites = {}
    for name, im, meta in items:
        x, y = place[name]
        atlas.paste(im, (x, y))
        sprites[name] = {"src": "src/sprites/%s.png" % name, "region": [x, y, im.width, im.height], "anchor": meta['anchor'], "note": meta.get('note', '')}
    # przytnij wysokość atlasu do potęgi 2
    used = max(v["region"][1] + v["region"][3] for v in sprites.values()) + PAD
    h = 64
    while h < used:
        h *= 2
    atlas = atlas.crop((0, 0, size, h))
    atlas.save(os.path.join(OUT, 'deco_atlas.png'), optimize=True)
    man = {
        "_info": "Grafiki planszy (starówka). Generatory: src/*.py (cairo). Podmiana: patrz src/pack.py. Kotwica = punkt postawienia w px sprite'a.",
        "sq": SQ,
        "plate": {"ref_s": S_REF, "anchor": list(PLATE_C), "depth": PLATE_D},
        "files": {
            "facades": {"file": "facades.png", "size": list(Image.open(os.path.join(OUT, 'facades.png')).size), "note": "pierzeja kamienic; dół obrazka = linia chodnika", "anchors": anchors},
            "street_cobble": {"file": "street_cobble.png", "size": [256, 256], "note": "kostka brukowa – kafel bezszwowy (repeat)"},
            "sidewalk": {"file": "sidewalk.png", "size": [256, 64], "note": "płyty chodnika – kafel bezszwowy (repeat)"},
            "tape": {"file": "tape.png", "size": [64, 16], "note": "taśma straży miejskiej – kafel (repeat wzdłuż linii)"},
        },
        "atlas": {"file": "deco_atlas.png", "size": [size, h]},
        "sprites": sprites,
    }
    json.dump(man, open(os.path.join(OUT, 'manifest.json'), 'w'), indent=1, ensure_ascii=False)
    print('atlas %dx%d, %d sprite\'ów' % (size, h, len(sprites)))


if __name__ == '__main__':
    main()

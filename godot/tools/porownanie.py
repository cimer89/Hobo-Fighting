#!/usr/bin/env python3
"""Zestawienia stara (JS) / nowa (Godot 3D) dla każdego momentu z docs/PORÓWNANIE_PRZEBIEGU.md.
Wejście: docs/screens/stara/*.png i docs/screens/plan3d_*.png (game/dev_plan_shots.gd), plan3d_b_* (wariant pasterz).
Wyjście: docs/screens/porownanie_<moment>.jpg (u góry stara, na dole nowa, podpisy)."""
import glob, os, sys
from PIL import Image, ImageDraw, ImageFont

D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs", "screens")
FONT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "fonts", "Anton-Regular.ttf")
W, H = 300, 600

def new(tag):
    f = sorted(glob.glob(os.path.join(D, "plan3d_[0-9][0-9]_%s.png" % tag)))
    return f[0] if f else None

def newb(tag):
    f = sorted(glob.glob(os.path.join(D, "plan3d_b_[0-9][0-9]_%s.png" % tag)))
    return f[0] if f else None

def old(n):
    p = os.path.join(D, "stara", n + ".png")
    return p if os.path.exists(p) else None

MOMENTS = [
    ("menu", "Menu", [(old("m1"), "tryb gry"), (old("s1"), "rodzaj walki"), (old("s3"), "ilu graczy")],
        [(new("menu"), "krok 1: tryb"), (new("menu_fight"), "krok 2: walka"), (new("menu_how"), "krok 3: jak gracie"), (new("setup"), "gracze")]),
    ("wybor", "Wybór postaci i VS", [(old("s4"), "wybór postaci"), (old("s6"), "VS")],
        [(new("select"), "wybór postaci"), (new("select4") or new("select3"), "gracz 2 (ZAJĘTA, P2)"), (new("vs"), "VS")]),
    ("rozstawienie", "Rozstawienie", [(old("s7"), "przekaż telefon"), (old("s8"), "dotknij pola"), (old("s9"), "podgląd + Zatwierdź"), (old("s11"), "Pozycje startowe")],
        [(new("handover3"), "przekaż telefon"), (new("place"), "dotknij pola"), (new("place_confirm"), "podgląd + Zatwierdź"), (new("reveal"), "Pozycje startowe")]),
    ("planowanie_ruch", "Planowanie – ruch", [(old("s13"), "wybierz akcję"), (old("s14"), "Ruch"), (old("s15"), "cel →"), (old("s16"), "po zatwierdzeniu fazy I")],
        [(new("plan"), "wybierz akcję"), (new("plan2"), "Ruch"), (new("plan3"), "cel →"), (new("plan4"), "po zatwierdzeniu fazy I")]),
    ("planowanie_atak", "Planowanie – atak", [(old("s17"), "Atak"), (old("s18"), "kierunek + obrażenia"), (old("s19"), "plan gotowy")],
        [(new("plan5"), "Atak"), (new("plan6"), "kierunek + obrażenia"), (new("plan_review"), "plan gotowy")]),
    ("przekazanie", "Przekazanie i plan 2. gracza", [(old("s20"), "przekaż telefon"), (old("s23"), "plan Długiego")],
        [(new("handover6") or new("handover5"), "przekaż telefon"), (new("plan_review2"), "plan Długiego")]),
    ("specjalne", "Akcje specjalne (Pasterz, Byku)", [],
        [(newb("plan3"), "owca w podglądzie"), (newb("plan6"), "szarża owcy »"), (newb("plan10"), "Byku: skok 3 / 1"), (newb("plan_review2"), "Byku: plan")]),
    ("rozegranie", "Rozegranie", [(old("s24"), "podpis akcji"), (old("s25"), "FAZA II"), (old("s26"), "atak")],
        [(new("anim_move"), "podpis akcji"), (new("anim_phase"), "FAZA I"), (new("anim_atk"), "atak")]),
    ("koniec_rundy", "Koniec rundy", [(old("s27"), "podsumowanie")],
        [(new("summary"), "podsumowanie + dziennik"), (new("results"), "Runda 1: wyniki")]),
]

def tile(path, label, font):
    im = Image.new("RGB", (W, H + 34), (24, 16, 10))
    if path:
        a = Image.open(path).convert("RGB")
        a = a.resize((W, int(a.height * W / a.width)))
        im.paste(a.crop((0, 0, W, min(H, a.height))), (0, 0))
    d = ImageDraw.Draw(im)
    d.text((8, H + 2), label, font=font, fill=(245, 187, 54))
    return im

def main():
    font = ImageFont.truetype(FONT, 22)
    big = ImageFont.truetype(FONT, 34)
    out_files = []
    for key, title, olds, news in MOMENTS:
        cols = max(len(olds), len(news), 1)
        rows = [("STARA WERSJA", olds), ("BLIND INSTINCT (GODOT 3D)", news)] if olds else [("BLIND INSTINCT (GODOT 3D)", news)]
        img = Image.new("RGB", (cols * (W + 10) + 10, 60 + len(rows) * (H + 34 + 50)), (24, 16, 10))
        d = ImageDraw.Draw(img)
        d.text((12, 8), title, font=big, fill=(241, 235, 221))
        y = 60
        for rt, lst in rows:
            d.text((12, y), rt, font=font, fill=(184, 165, 142))
            y += 34
            for i, (p, lab) in enumerate(lst):
                img.paste(tile(p, lab, font), (10 + i * (W + 10), y))
            y += H + 34 + 16
        fn = os.path.join(D, "porownanie_%s.jpg" % key)
        img.save(fn, quality=86)
        out_files.append(fn)
    print("\n".join(out_files))

if __name__ == "__main__":
    main()

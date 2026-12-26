# Makieta UI – telefon w pionie 720×1440

Makiety PNG: `godot/assets/ref/ui/01_menu.png … 08_przekaz_telefon.png`, przegląd `ui/ui_przeglad.png`,
generator `godot/assets/ref/narzedzia/makiety_ui.py`. Na makietach różowe notki = wymiary i uwagi, kreskowane pasy = safe area.

## 1. Siatka i zasady ogólne

- Rozdzielczość bazowa **720×1440**, `stretch = canvas_items`, `aspect = expand` (telefony 20:9 dostają więcej wysokości –
  dodatkowe miejsce idzie na planszę, nie na UI).
- **Safe area:** góra 80 px, dół 48 px (wartości minimalne). W Godot czytać `DisplayServer.get_display_safe_area()` i przesuwać
  kontenery `HUD` i `Panel` (MarginContainer). Nic klikalnego w safe area.
- Marginesy boczne 20–40 px, odstępy między przyciskami ≥ 16 px.
- **Strefa dotyku min. 88×88 px** (≈ 8 mm na Redmi 9C: 6,53″, ok. 270 ppi). Przyciski główne 110–120 px wysokości.
- **Strefa kciuka:** wszystko, co klika się w trakcie partii, w dolnych 40% ekranu (y > 860). Na górze tylko informacje i menu ≡.
- Kolory i fonty wg `BIBLIA_STYLU.md`: panele `#3A2516`, akcja główna złota `#F2B632` z ciemnym tekstem, akcje drugorzędne
  `#5A4632` z jasnym tekstem, nieaktywne `#46403A` z tekstem `#968C82`.
- Przyciski: zaokrąglenie 22 px, kontur 4 px `#2B1B10`, przy naciśnięciu skala 0,95 + przesunięcie cienia (60 ms), dźwięk `select`.
- Każda zmiana ekranu: wjazd z dołu/boku 200–250 ms z hamowaniem (ease-out), bez długich animacji blokujących.
- Długie teksty (opisy postaci, dziennik) przewijane w `ScrollContainer` – przeciągnięcie palcem, bez pasków przewijania.
- Klawiatura ekranowa (imię gracza, kod pokoju w etapie 2): pole tekstowe w górnej połowie ekranu, ekran przesuwa się nad
  klawiaturę (`DisplayServer.virtual_keyboard_get_height()`), pole **nie traci fokusu przy przewijaniu** (znany błąd z Redmi 9C
  w wersji przeglądarkowej – klawiatura się chowała).

## 2. Ekrany

### 01 Menu
- Logo „HOBO FIGHTING” w ramce (y 150–400), tło: ilustracja starówki (docelowo nowy obraz, teraz `bg_2.jpg`).
- Kolumna przycisków 600×110 px od y = 860, odstęp 20 px: **GRAJ NA JEDNYM TELEFONIE** (złoty, podpis „2–4 graczy, boty, 2v2”),
  **GRA ONLINE** (wyszarzony – etap 2), **SAMOUCZEK**, **USTAWIENIA** (dźwięk, muzyka, efekty, dekoracje animowane, 30/60 kl./s).

### 02 Ustawienia gry (hotseat)
- Liczba graczy: 3 przyciski 200×100 (2 / 3 / 4).
- Tryb: KAŻDY NA KAŻDEGO / DRUŻYNY 2v2 (310×100) – 2v2 aktywne tylko przy 4 graczach.
- Wiersze graczy 640×110: imię (dotknij = edycja), drużyna (kolor ramki A `#E5484D` / B `#3E8EF7`), przełącznik
  CZŁOWIEK / BOT (dwa przyciski 160–170×88). Domyślnie: Gracz 1 człowiek, reszta boty.
- Na dole **DALEJ: WYBÓR POSTACI** 640×120.

### 03 Wybór postaci
- Nagłówek „GRACZ N WYBIERA” (przy botach wybór bota animowany 0,5 s i od razu dalej).
- Siatka 4×2 kafli 160×210 px: portret, imię (Anton), rola. Wybrany = złota ramka 8 px + lekkie powiększenie 1,05.
  Zajęty = przyciemniony z napisem „ZAJĘTY”.
- Panel szczegółów 680×530: sprite w pozie „stoi – przód 3/4” (żywy oddech), imię w kolorze postaci, rola i HP, 3 paski
  statystyk (atak / zasięg / wytrzymałość z `ROLE`), opis zdolności (Poppins 19–20 px).
- **WYBIERAM <POSTAĆ>** 640×120. Po ostatnim graczu: ekran „VS” (portrety w rzędzie, 1,2 s, dotknięcie pomija).

### 04 Plansza – planowanie faz
- **HUD (80–200):** „RUNDA N”, informacja o strefie („strefa za 2 rundy” / „STREFA −1 HP”), portrety graczy 64 px z pipsami HP,
  aktywny gracz w złotym pierścieniu. Dotknięcie portretu = karta postaci (opis zdolności) jako dymek. Przycisk ≡ 84×84 (pauza, wyjście).
- **Plansza (200–1000):** środek y ≈ 640 przy promieniu 3. Pole wybranej postaci podświetlone pierścieniem, dozwolone cele:
  jasnożółte (zasięg 1) / pomarańczowe (dalej), pola poza strefą czerwonawe. Zaplanowany ruch: półprzezroczysty „duch” postaci
  na polu docelowym + linia/strzałka. Zaplanowany atak: obrys trafianych pól (`Combat.shape`) w kolorze postaci.
  Postać w planowaniu patrzy w stronę wybranego pola (`facing.json`).
- **Panel (1000–1392):**
  - zakładki faz 335×90 (FAZA I / FAZA II / FAZA III u Długiego – wtedy 3×220): napis + podgląd akcji („Skok → 1,-1”),
    aktywna złota; dotknięcie = edycja tej fazy;
  - przyciski akcji z `Rules.actions()` (2–4 sztuki: 335×110 przy dwóch, 2×2 siatka przy czterech, np. Pasterz), nieaktywne wyszarzone
    z krótkim powodem pod spodem (np. „szarża od fazy II”);
  - **ZATWIERDŹ PLAN** 680×100 – aktywny, gdy wszystkie fazy mają akcję (pusta faza = „stoi”, pytanie potwierdzające).
- Przepływ: akcja → dotknij pole → faza wypełniona → automatycznie następna faza. Akcja bez celu (dron: aktywuj) – od razu wypełnia fazę.
- Wybory poza planem (decyzje `dec`): przesunięcie przez Ciotkę, unik „Refleks”, dodatkowy ruch – ten sam panel z nagłówkiem
  „CIOTKA: dokąd przesunąć?” i podświetlonymi polami, przycisk „POMIŃ”.

### 05 Odtwarzanie rundy
- HUD jak wyżej, HP zmienia się na żywo (pips miga przy utracie).
- Baner fazy „FAZA II” (400×70) u góry planszy na 0,6 s.
- Efekty i onomatopeje na planszy (patrz biblia, rozdz. 6).
- Panel dolny: dziennik zdarzeń – 3 ostatnie linie, bieżąca pogrubiona; dotknięcie = pełna lista rundy.
- Przyciski 210×120: **II** (pauza), **×2** (prędkość 1× / 2×), **POMIŃ** (złoty – skok do końca rundy, stan końcowy od razu).

### 06 Koło bonusów
- Koło Ø 580 px, 6 pól: +1 HP, +1 DMG, Dodatkowy ruch, Tarcza, Wybór 1–4, Refleks (`BONUS_NAMES`), wskaźnik na górze.
- Portret gracza, który kręci, + podpis.
- **KRĘĆ!** 640×120 albo przeciągnięcie palcem po kole (siła = szybkość obrotu). **Wynik wybiera silnik** (`apply_roll`), animacja
  tylko dojeżdża do wyniku (rozpędzanie, 3–4 obroty, hamowanie z „klik-klik” na przegródkach, ostatnie drgnięcie).
- Bot: koło kręci się samo, 1,5 s.

### 07 Podsumowanie
- Zwycięzca (sprite „stoi – przód”, animacja radości – podskoki), napis „WYGRYWA <POSTAĆ>!” / „WYGRYWA DRUŻYNA A!”.
- Ranking: wiersze 640×96 (miejsce, portret 70 px, imię, gracz/bot, punkty).
- **MENU** i **REWANŻ** (310×120; rewanż = te same ustawienia, nowy wybór postaci opcjonalny).

### 08 Przekaż telefon (hotseat)
- Pełny ekran, ciemne tło, zasłania planszę i plan poprzedniego gracza.
- „PRZEKAŻ TELEFON”, portret następnego gracza Ø 300, „GRACZ 2 – CIOTKA”.
- Przycisk-pierścień Ø 250: **PRZYTRZYMAJ 0,6 s** (pierścień się zapełnia) – chroni przed przypadkowym odsłonięciem.
- Pomijany, gdy następny jest bot albo gdy gra ma tylko jednego człowieka.

## 3. Komponenty do zbudowania (Godot, `ui/`)

`PrzyciskHobo` (StyleBoxFlat + LabelSettings, stany normal/pressed/disabled, dźwięk), `ZakladkaFazy`, `PortretHP`, `PanelAkcji`,
`Dymek` (onomatopeje i komunikaty), `KoloBonusow`, `PrzytrzymajPrzycisk`, `DziennikZdarzen`. Motyw (`Theme`) w jednym pliku:
`ui/hobo_theme.tres` – kolory i fonty z biblii.

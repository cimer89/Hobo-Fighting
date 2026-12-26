# Hobo Fighting (mobile) – biblia stylu

Dotyczy wersji Godot 4.7, pion 720×1440, renderer GL Compatibility, docelowo słabe telefony (Redmi 9C: PowerVR GE8320, 2–3 GB RAM, ekran 720×1600).

## 1. Kierunek: „Mobilny cartoon z komiksowym akcentem”

**Główny styl = B „mobilny cartoon”** (`/mnt/user-data/outputs/style/B_mobilny_cartoon.png`, `gra_styl_B.png`), czyli styl obecnych
sprite'ów `spr2d_*`. Do tego **efekty, napisy i UI w duchu D „komiks/street-art”** (`D_komiks_streetart.png`): onomatopeje „ŁUP!”,
plamy farby, taśma, wlepki.

Dlaczego:
- **Postacie już istnieją w tym stylu.** 72 sprite'y, portrety i karty są spójne, gracze je znają. Przejście na A, C albo 3D znaczy
  rysowanie wszystkiego od nowa. Biblia ma pomóc dorysować brakujące klatki, nie wymyślać postaci na nowo.
- **Czytelność na 5–6″:** gruby ciemny kontur + płaskie plamy koloru + 2 tony cienia dają czytelną sylwetkę przy wysokości postaci
  ~120 px. Styl C (malarski, miękkie krawędzie) rozmywa się przy tej skali, a D w całości (gęste kreskowanie) daje szum.
- **Wydajność:** 2D, sprite'y w atlasach, bez dynamicznych świateł i cieni. GL Compatibility na PowerVR GE8320 trzyma 60 kl./s
  przy ~30–60 sprite'ach z przezroczystością. Modele 3D z Hunyuan3D (~30 tys. trójkątów, tekstury 2K) to dla tego telefonu za dużo
  i są w innym, realistycznym stylu (decyzja Piotra: 3D „nie zda roli”, postacie zostają do innego użytku).
- **Komiksowe akcenty z D tylko w efektach i UI**, bo tam krótko krzyczą i nie męczą wzroku przez całą partię.

Nastrój: wieczór na polskiej starówce, ciepłe światło pubu i latarni, zimne niebo. Humor sytuacyjny, bez obrzydliwości i bez
wyśmiewania bezdomności – „menele” to łobuzerscy bohaterowie z charakterem, jak w kreskówce.

## 2. Paleta

### Bazowa (świat i UI)
| rola | kolor | użycie |
|---|---|---|
| Atrament (kontur) | `#2B1B10` | wszystkie kontury, cienie UI, tekst na jasnym |
| Papier | `#F7EEDC` | tekst na ciemnym, karty, dymki |
| Panel ciemny | `#3A2516` | panele UI, pasek HUD |
| Panel średni | `#5A4632` | przyciski nieaktywne |
| Bruk jasny / ciemny | `#B0A898` / `#8E8578` | pola planszy (szachownica 3 tonów) |
| Fuga bruku | `#5F5850` | linie między kostkami, boki heksów |
| Złoto akcji | `#F2B632` | ZATWIERDŹ, wybrane elementy, aktywny gracz |
| Pomarańcz akcji | `#C8782A` | wybrana akcja w panelu |
| Światło pubu | `#FFC060` | okna, latarnie, łuna |
| Neon pubu | `#FF4F9A` | szyld „Pod Kuflem”, akcenty specjalne |
| Niebo wieczorne | `#2E2F5E` → `#6A5A80` | tło nad kamienicami |
| Drużyna A / B | `#E5484D` / `#3E8EF7` | obwódka postaci, wiersz gracza (jak w JS `TCOL`) |
| Obrażenia / strefa | `#E0342B` | liczby −N, czerwony bruk poza strefą |
| Leczenie / HP | `#5CDC6E` | pipsy HP, +1 HP |
| Trucizna | `#8CE63C` | kałuża Truchla (zgodna z fiolkami na sprite'ach) |

### Kolory postaci (zweryfikowane w `src/js/characters/data.js` i `new_chars_init.js`)
| postać | kolor | uwaga o czytelności |
|---|---|---|
| Wiatrak | `#3b6fd4` | niebieski – blisko drużyny B; w 2v2 obwódka drużyny + ikona tarczy, nie sam kolor |
| Długi | `#6b8f3e` | oliwkowy – blisko Truchla (zielenie). Rozróżnia sylwetka (włócznia vs plecak z fiolkami) |
| Żyleta | `#e0a81c` | żółty – blisko złota akcji. Złoto UI zawsze z konturem i błyskiem, postać bez |
| Byku | `#e07a1a` | pomarańcz – blisko Żylety. Inna sylwetka (rogi, masa) |
| Ciotka | `#8a4fc7` | fiolet – unikalny |
| Pasterz | `#c8a26b` | beż – blisko bruku! Na planszy wymaga obwódki/podstawki w kolorze 100% nasycenia |
| Truchel | `#19b5a5` | morski – unikalny |
| Przemo | `#d9544f` | czerwony – blisko drużyny A i obrażeń. W HUD zawsze z portretem |

Zasada: **kolor postaci nigdy nie jest jedynym nośnikiem informacji.** Zawsze idzie razem z portretem, imieniem albo ikoną.
Podstawka (elipsa pod stopami) w kolorze postaci, przy 2v2 dodatkowo pierścień w kolorze drużyny. Sprawdzić symulacją
daltonizmu (deuteranopia: Długi/Truchel/Byku/Żyleta) – w razie kolizji dodać wzór na podstawce (kropki, paski).

## 3. Kontur, cień, światło

- **Kontur:** atrament `#2B1B10`, grubość ≈ 2,5% wysokości postaci (w źródle 400 px ≈ 9–10 px, w grze ~3 px). Kontur zewnętrzny
  grubszy niż wewnętrzne linie (1 : 0,5). Rekwizyty planszy: ten sam kolor i grubość w przeliczeniu na ekran.
- **Cień na obiektach:** 2 tony (cień + mocny cień), twarde krawędzie, bez gradientów. Światło padające **z lewej-góry, ciepłe**;
  dodatkowy zimny odblask z prawej (niebo) jako cienka krawędź na postaciach – opcjonalny.
- **Cień rzucany:** jedna miękka elipsa pod stopami (`rgba(30,20,10,0.3)`), skaluje się przy skoku. Bez dynamicznych świateł Godot.
- **Łuna latarni i pubu:** gotowy sprite addytywny (radialny gradient) położony na bruku – tanie „oświetlenie”.
  Dzień/noc niepotrzebne – zawsze wieczór.

## 4. Proporcje postaci

- Chibi-cartoon: **głowa ≈ 1/3,5 wysokości** (jak obecne sprite'y), duże dłonie, buty i broń (czytelność ataku).
- Wysokość na planszy: 1,9–2,2 × szerokość heksa (tabela `SZ` z JS: Byku 2,2, Owca 1,5, reszta 1,9–2,1). Przy heksie s=64 px
  (szer. 128 px) postać ma ~230–260 px w 720×1440 – po 1/6 ekranu, czytelnie, ale nie zasłania sąsiednich pól więcej niż do połowy.
- Klatki źródłowe: **wysokość 512 px** (z marginesem 8%), w grze skala ~0,5 – ostre na ekranach 720p i 1080p.
- Stopy (punkt postawienia) na środku heksa; kotwica X wg `assets/ref/facing.json`.
- Unikać bliźniaczych, symetrycznych póz (zasada 11) – stojące pozy zawsze z ciężarem na jednej nodze.

## 5. Typografia (darmowe, licencja SIL Open Font License 1.1)

| rola | font | uwagi |
|---|---|---|
| Tytuły, onomatopeje, liczby obrażeń | **Bangers** (Vernon Adams, OFL) | komiksowy, już używany w wersji JS („BÓJKA!”, nagłówki). Przed wdrożeniem sprawdzić polskie znaki ĄĆĘŁŃÓŚŹŻ (`fontTools`, jak niżej); w razie braku – Anton |
| Nagłówki ekranów, przyciski główne | **Anton** (OFL) | już w `godot/assets/fonts/`, polskie znaki potwierdzone |
| Tekst, opisy, dziennik | **Poppins** Medium/Bold (OFL) | już w `godot/assets/fonts/`, polskie znaki potwierdzone |

Rozmiary (720×1440): tytuł 56–72 px, przycisk 28–36 px, tekst 20–24 px, minimum 16 px (tylko pomocnicze).
Tekst na planszy zawsze z obrysem (outline 4–6 px atramentem) – Godot `LabelSettings.outline_size`.
Licencja OFL: font można osadzić w grze i sprzedawać grę; nie wolno sprzedawać samego pliku fontu. Plik `OFL.txt` dołączyć do `assets/fonts/`.
Sprawdzenie znaków: `python3 -c "from fontTools.ttLib import TTFont;cm=TTFont('Bangers-Regular.ttf').getBestCmap();print(all(ord(c) in cm for c in 'ąćęłńóśźżĄĆĘŁŃÓŚŹŻ'))"`.

## 6. Efekty walki (VFX)

Zasada: **efekt mówi, co się stało, w 0,3–0,6 s**, potem znika. Jeden główny efekt na zdarzenie (inscenizacja).
Wszystko proceduralnie albo z małych sprite'ów (`GPUParticles2D` działa w GL Compatibility, ale na PowerVR GE8320 bezpieczniej i przewidywalniej **`CPUParticles2D`**,
maks. ~40 cząstek na efekt, pula obiektów).

| zdarzenie silnika | efekt | czas |
|---|---|---|
| `atk` (zamach) | smuga łuku w kolorze postaci (Line2D z gradientem alfa) wzdłuż `cells`; Żyleta/Przemo – błysk lufy + kreska pocisku | 0,25 s |
| `hit` + `dmg` | **zatrzymanie 60–80 ms** (hit-stop) na obu postaciach, gwiazdka „ŁUP!/BAM!/CHLAST!” (Bangers, losowo z listy), liczba −N skacze po łuku do góry, biały błysk sylwetki 1 klatka, lekki wstrząs kamery 4 px | 0,5 s |
| `shield` | niebieski półokrąg „DZYŃ!” + iskry | 0,4 s |
| `charge` (Byku, owca) | linie pędu za postacią, kurz spod nóg co krok, na końcu `crash` – gwiazdki nad głową | długość szarży |
| `knock`/`push` | przesunięcie po łuku z lekkim podskokiem, kurz przy lądowaniu | 0,3 s |
| `move` jump (Byku) | przysiad → wybicie (rozciągnięcie) → lądowanie (zgniecenie) + pierścień kurzu | 0,5 s |
| `move` tele (Truchel) | zielony „puf” dymu w miejscu startu i celu | 0,35 s |
| `puddle` | fiolka leci po łuku, rozbija się, plama rośnie z „bulgotem”; plama żyje 3 rundy z bąbelkami (2–3 bąble/s) | 0,6 s |
| `droneon`/`drone` | dron podlatuje z warkotem, przy ataku – laserowa kropka na celu 0,3 s, potem wybuch kartonowy „BUM” | 0,8 s |
| `summon`/`sheephit` | owca wyskakuje z obłoczka wełny / przy trafieniu leci wełna | 0,4 s |
| `out` (KO) | postać obraca się i pada, gwiazdki krążą nad głową, potem zamienia się w kartonowy znaczek „K.O.” na polu | 0,9 s |
| `phase` | baner „FAZA I/II/III” wjeżdża z góry z odbiciem | 0,6 s |
| strefa | pola poza strefą: czerwony bruk + taśma; wejście strefy – koguty migają czerwono-niebiesko | stałe |

Tempo zgodne z 12 zasadami: zamach (zapowiedź) 100–150 ms, cios 60–90 ms, zatrzymanie 60–80 ms, reakcja 200 ms, powrót 250 ms.
Byku i Owca wolniejsze i cięższe, Żyleta i Truchel szybkie i nerwowe – różny rytm postaci (zasada 9).
Obraz, dźwięk i wstrząs na tej samej klatce trafienia. Ustawienie „Ogranicz efekty” (wyłącza wstrząs i błyski).

## 7. Animacja postaci (zasady techniczne)

- Klatki kluczowe rysowane + ruch proceduralny w Godot (tween): oddech (skala Y ±1,8%, 2,4 s), chód (podskok + przechył ±3°),
  zgniatanie przy lądowaniu, przesada przy trafieniu.
- **Zmiana kierunku bez efektu „karty”** – patrz `assets/ref/facing.md`.
- Żywy bezruch: każda postać ma idle z 2 klatek albo proceduralny oddech + ruch luźnego elementu (szalik Wiatraka, kucyk Żylety, ogon Byka).

## 8. Budżet wydajności (Redmi 9C)

- Atlas postaci ≤ 2048×2048 na postać, kompresja VRAM **ETC2** (Godot: *Import → Compress → VRAM Compressed*, Android ETC2/ASTC),
  mipmapy wyłączone dla UI, włączone dla planszy.
- Tło planszy: jeden obraz 1440×2880 (×2 dla ostrości na 1080p) podzielony na 2–3 warstwy (tło kamienic, bruk, przód) → paralaksa 0–6 px.
- Draw calls < 80, cząstki < 150 naraz, brak shaderów pełnoekranowych (wyjątek: winieta jako sprite).
- 60 kl./s w menu i planowaniu, w odtwarzaniu dopuszczalne 30 przy dużej bójce (ustawienie „Oszczędzanie baterii” = 30 kl./s).

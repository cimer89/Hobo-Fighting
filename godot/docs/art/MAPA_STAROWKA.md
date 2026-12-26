# Mapa: „Starówka – przed pubem Pod Kuflem”

Szkice: `godot/assets/ref/mapa_starowka_r2.png` (promień 2, 19 pól) i `mapa_starowka_r3.png` (promień 3, 37 pól),
generator `godot/assets/ref/narzedzia/szkic_mapy.py`. **Wszystkie elementy to dekoracje – zero wpływu na zasady, pola i ruch.**

## 1. Kompozycja ekranu (720×1440, pion)

| strefa | y [px] | zawartość |
|---|---|---|
| Safe area góra | 0–80 | pasek stanu / notch – tylko niebo |
| HUD | 80–200 | runda, strefa, portrety + HP; pod spodem prześwitują dachy kamienic |
| Tło | 200–460 | pierzeja kamienic: kamienica z oknem babci, bilbord „Kebab u Zbycha”, pub „Pod Kuflem” (neon, markiza w pasy, ciepłe okna), ogródek piwny z parasolami |
| Plansza | ~460–1090 | bruk (kostka), heksy płaskie (flat-top), środek (360, 770) |
| Panel akcji | 1100–1392 | UI pod kciukiem (patrz `UI_MOBILE.md`) |
| Safe area dół | 1392–1440 | pasek gestów |

- Kamera: rzut z góry pod kątem ~53° → spłaszczenie osi Y **0,80**. Heksy flat-top: `x = 1,5·s·q`, `y = √3·s·(r + q/2)·0,8`.
- **Promień 3:** s = 64 px → plansza 704×621 px (pole 128×89 px – spełnia min. 88 px dotyku). Margines boczny 8 px – dekoracje boczne
  wchodzą pod pola tylko płasko (bruk, kratka).
- **Promień 2:** s = 80 px → plansza 640×554 px (pole 160×111 px). Więcej miejsca na boczne gagi.
- Pola: kamienne płyty z jaśniejszą fugą, lekko wyniesione (bok 8 px ciemniejszy) – czytelne na tle drobnego bruku.
  Bruk wokół planszy drobniejszy i ciemniejszy, żeby plansza „wychodziła” do przodu.
- Wysokie obiekty (latarnie, śmietnik, ławka) tylko **na bokach, poza obrysem planszy**. Nic wysokiego przed planszą (dół ekranu),
  bo zasłaniałoby postacie.

## 2. Warstwy (Godot)

1. `Tlo` – niebo + kamienice + pub (jeden obraz, paralaksa 0).
2. `Bruk` – kostka + łuny latarni (addytywne sprite'y).
3. `Pola` – heksy (TileMap albo `Polygon2D`/sprite na pole; podświetlenia jako osobna warstwa).
4. `Dekoracje_tyl` – obiekty nad planszą (gołębie, ogródek).
5. `Postacie` – sortowane po Y (`y_sort_enabled`).
6. `Dekoracje_przod` – boczne latarnie, ławka, wózek (sortowane po Y razem z postaciami).
7. `Efekty` i `UI`.

## 3. Śmieszne elementy i ich reakcje

Triggery to zdarzenia `ev` z odtwarzacza rundy (`Combat.run` → `ev`), plus stany meczu. Każdy gag ma **czas odnowienia**
(nie częściej niż co ~8 s) i ograniczenie „maks. 1 gag naraz”, żeby nie zagłuszać walki (inscenizacja).

| # | element | spoczynek (pętla) | reakcja | trigger |
|---|---|---|---|---|
| 1 | **Pub „Pod Kuflem”** – neon | neon mruga, litera „K” czasem gaśnie (co 6–12 s) | przy KO neon przeskakuje na „POD KUFLEM – OSTATNIA RUNDA!”, z drzwi wychyla się barman z kuflem i kiwa głową | `out`; koniec gry → barman wynosi tacę z kuflami dla zwycięzcy |
| 2 | **Babcia w oknie** | zasłonka faluje, czasem widać sylwetkę | okno otwiera się z trzaskiem, babcia w chustce: dymek **„CISZEJ!”** (Bangers), czasem rzuca kapciem, który ląduje na bruku i znika po rundzie | `out` (pierwsze KO w rundzie), też `crash` (szarża w ścianę) z 30% szansą |
| 3 | **Gołębie** (3–5 szt.) | dziobią bruk, chodzą w kółko | zrywają się do lotu (trzepot, 3 pióra spadają), siadają na kablu nad ulicą, po 2 rundach wracają | `charge`, `scharge`, `drone` (wybuch), `move` jump Byka obok ich pola |
| 4 | **Śmietnik z kotem** | z pokrywy wystają uszy, ogon macha | pokrywa podskakuje, kot wyskakuje z sykiem „PSSST!”, chowa się z powrotem; przy kałuży trucizny kot zatyka nos łapą | `dmg` z `n ≥ 2` obok śmietnika (boczna kolumna), `puddle` |
| 5 | **Śpiący gość na ławce** | chrapie, „Zzz” unosi się dymkami, gazeta na twarzy faluje | podskakuje, gazeta spada, mamrocze „…już idę, mamo…”, przewraca się na drugi bok; przy wygranej siada i klaszcze sennie | `out`, `drone`; koniec gry |
| 6, 7 | **Latarnie** | łuna pulsuje lekko, ćma krąży | lewa latarnia mruga i na chwilę gaśnie, po czym zapala się z „bzzt” | `drone` (wybuch), `crash` |
| 8 | **Wózek z marketu** | stoi krzywo, kółko się kręci na wietrze | odjeżdża sam 1 m, obraca się i staje | `knock`/`push` postaci na skraju planszy po jego stronie |
| 9 | **Pachołek** | stoi | przewraca się, turla w półkolu, ktoś (ręka zza kadru) go stawia w następnej rundzie | `charge` kończący się przy krawędzi, `knock` |
| 10 | **Ogródek piwny** | parasole lekko falują, kufle na stolikach parują | kufel na stoliku przewraca się, piana się rozlewa | `dmg` z `n ≥ 3` (skok Byka), `drone` |
| 11 | **Butelki** | leżą przy krawężniku | turlają się przez bruk z brzękiem (fizyka „na niby”, tween po łuku), zatrzymują się o krawężnik | `knock`, `push`, `charge` w pobliżu dolnej krawędzi |
| 12 | **Studzienka / kratka** | para unosi się z kratki | buch pary + pokrywa podskakuje | `move` tele (Truchel – „wychodzi z kanałów”), `puddle` |
| 13 | **Strefa = taśma straży miejskiej** | taśma biało-czerwona „STRAŻ MIEJSKA – NIE PRZEKRACZAĆ” owija pola poza strefą, na rogach migające koguty (czerwony/niebieski) | gdy strefa się zmniejsza (`Rules.zone_r` maleje w nowej rundzie): wjeżdża po bruku strażnik na hulajnodze, rozwija taśmę o pierścień do środka, gwizdek; postać, która dostaje `dmg` w=`strefa` – nad głową mandat „MANDAT −1” | `next_round` (zmiana `zone_r`), `dmg` z `w == 'strefa'` |
| 14 | **Bilbord „Kebab u Zbycha”** | żarówki wokół napisu migają po kolei | przy pierwszym trafieniu w grze jedna litera odpada („Kebab u Zbych_”), w kolejnych meczach losowy stan | `hit` (pierwszy w meczu) |
| 15 | **Kable z butami nad ulicą** | buty kołyszą się | jeden but spada przy dużym wybuchu i ląduje obok planszy (bez wpływu) | `drone` |
| 16 | **Pies na smyczy** (opcjonalny) | na skraju kadru, przechodzi raz na kilka rund z panią | szczeka na owcę, pani go odciąga | `summon` (owca na planszy) |
| 17 | **Kibice w oknach** (opcjonalnie) | puste okna | w oknach zapalają się światła i pojawiają się sylwetki z szalikami – tym więcej, im mniej graczy zostało | liczba żywych graczy |

Zasady realizacji:
- Gag nie może zasłaniać postaci ani pól. Dymki i lecące obiekty nad planszą maks. 0,8 s, przezroczystość 85%.
- Dźwięk gagu cichszy o 6 dB od dźwięków walki (bus „Otoczenie”).
- Ustawienie „Dekoracje animowane: wł./wył.” (oszczędzanie baterii).
- Każdy gag = osobna scena `Gag*.tscn` z metodą `reaguj(ev: Dictionary)`; menedżer `Otoczenie.gd` słucha zdarzeń z odtwarzacza
  i losuje jeden gag z pasujących (z odnowieniem). Silnik nie wie o gagach.

## 4. Ambient (pętla tła)

Gwar z pubu (stłumiony), daleka muzyka z szafy grającej, szum miasta, kroki przechodniów, od czasu do czasu tramwaj w oddali,
gruchanie gołębi. Głośność −18 dB pod muzyką. Prompty – `ASSETY_I_PROMPTY.md`.

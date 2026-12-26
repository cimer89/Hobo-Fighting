# Audyt kierunków sprite'ów 2D (spr2d_*)

Pliki: `facing.json` (dane), `facing_check.png` (arkusz do sprawdzenia wzrokiem), generator `narzedzia/facing_audit.py`
(`python3 godot/assets/ref/narzedzia/facing_audit.py` z katalogu repo – odtwarza oba pliki).

## 1. Co jest na obrazkach (stan faktyczny)

Obejrzałem wszystkie 72 sprite'y (8 postaci + owca, po 8 plików) w powiększeniu. **Każdy plik jest narysowany „twarzą w prawo”.**
Nie znalazłem obrazka odwróconego w lewo. Układ jest u wszystkich ten sam:

| nr | widok | stan | gdzie patrzy na ekranie |
|---|---|---|---|
| 0 | przód 3/4 | stoi | prawo-dół |
| 1 | tył 3/4 | stoi | prawo-góra |
| 2 | przód 3/4 | atak | prawo-dół |
| 3 | przód (na widza) | atak | dół |
| 4 | tył 3/4 | atak | prawo-góra |
| 5 | tył (od widza) | atak | góra |
| 6 | przód | stoi | dół |
| 7 | tył | stoi | góra |

Odstępstwa (zapisane w `facing.json` → `przyblizone`, na arkuszu pomarańczowa ramka):
- **nr 6 („stoi – dół”) to w praktyce przód 3/4 w prawo** (prawie kopia nr 0) u: Długiego, Żylety, Pasterza, Truchla.
  Postać zwrócona w dół wygląda jak zwrócona w prawo-dół.
- **nr 5 („atak – góra”) atakuje w prawo-górę, a nie na wprost** u: Pasterza (kij), Truchla (rzut fiolką), Przema (strzał), Owcy (szarża).
  Przy celu dokładnie u góry atak idzie 60° obok.
- Byku nr 2 i 4 to bieg/szarża bokiem (kurz za nogą) – kierunek dobry.
- Manekin (tryb treningowy) ma tylko 4 pliki – pominięty, nie występuje w wersji mobilnej.

## 2. Poprawna tabela (Godot)

Kierunek ekranowy `d` (y w dół): 0 = prawo-dół (30°), 1 = dół (90°), 2 = lewo-dół (150°), 3 = lewo-góra (210°),
4 = góra (270°), 5 = prawo-góra (330°). Wpis = `[indeks sprite'a, odbicie]`, odbicie 1 = jak w pliku, −1 = lustro.

| d | kierunek | stoi | atak |
|---|---|---|---|
| 0 | prawo-dół | [0, 1] | [2, 1] |
| 1 | dół | [6, 1] | [3, 1] |
| 2 | lewo-dół | [0, −1] | [2, −1] |
| 3 | lewo-góra | [1, −1] | [4, −1] |
| 4 | góra | [7, 1] | [5, 1] |
| 5 | prawo-góra | [1, 1] | [4, 1] |

Tabela jest wspólna dla wszystkich postaci, bo wszystkie pliki mają ten sam układ. **Odbicie jest zawsze jawne.**

### Z heksa na kierunek ekranowy
Silnik (`Hexes.DIRS = [[1,0],[1,-1],[0,-1],[-1,0],[-1,1],[0,1]]`) i plansza flat-top (`x = 1.5·s·q`, `y = √3·s·(r + q/2)·spłaszczenie`)
dają **`d = (6 − dir_index) % 6`**, czyli `dir_index 0..5 → d [0, 5, 4, 3, 2, 1]`.
Uwaga: nazwy w JS (`DN`: „wschód”, „płn.-wschód”…) nie odpowiadają temu, co widać na ekranie – `[1,0]` „wschód” jest na planszy
w prawo-dół. W Godot liczyć kierunek z heksów, nie z pikseli.

Kierunek w stronę celu, który nie leży na prostej heksowej (np. kałuża, dron, środek wachlarza): policzyć kąt na ekranie
`atan2(dy, dx)` z pozycji **nie spłaszczonych** (w układzie planszy) i zaokrąglić do sektora: `d = round((kąt − 30°) / 60°) mod 6`.

## 3. Co było źle w wersji JS (`src/js/fx/sprites2d.js`)

1. **Odbicie „0 = zostaw poprzednie” dla kierunków dół i góra.** `IDLE=[[0,1],[6,0],…,[7,0],…]`, `ATK=[[2,1],[3,0],…,[5,0],…]`.
   Postać zwrócona w dół/górę dziedziczy lustro z poprzedniej pozy. Przy nr 6 „przód 3/4” (Długi, Żyleta, Pasterz, Truchel) i nr 5
   „atak w prawo-górę” (Pasterz, Truchel, Przemo, Owca) ten sam ruch raz wygląda dobrze, a raz w złą stronę. Stąd „raz działa, raz nie”.
2. **Trzy mechanizmy obrotu walczą ze sobą:**
   (a) w czasie ruchu `faceTo` według prędkości na ekranie,
   (b) w spoczynku zwrot do najbliższego wroga („albo między dwóch podobnie bliskich”),
   (c) zdarzenia `atk/charge/drone/dmg…` (`faceP`) z blokadą `lock`.
   Po wygaśnięciu blokady (b) od razu obraca postać do innego wroga. To jest „obraca się do celu, a potem jeszcze w inną stronę”.
   Dodatkowo (a) reaguje na drgania i skoki (hop, odrzut), bo liczy prędkość z pozycji DOM.
3. **Efekt „karty” przy obrocie.** `turn = |ft − 0.085| / 0.085` mnoży skalę X (`g.scale(fx*sx*turn…)`): sprite zwęża się do zera
   i rozwija z nowym ujęciem. Przy każdej zmianie kierunku, także o 60°, postać „przewraca się jak karta”.
4. **`dirOf` liczy z pikseli z poprawkami** (`dy/SE + 0.03·|dx|`), więc przy celach prawie pionowych wynik skacze między sektorami.
5. **Kotwice (SPRA) na tylnej stopie przy wykrocznych pozach:** Wiatrak nr 4 (0,07 zamiast ~0,39), Długi nr 4 (0,08 / ~0,35),
   Długi nr 2 (0,30 / ~0,42), Pasterz nr 5 (0,24 / ~0,45), Truchel nr 5 (0,27 / ~0,39). Przy lustrze (lewo-góra) sprite przeskakuje
   o ~⅓ szerokości na drugą stronę żetonu. Wygląda to jak „atak od tyłu nr 4 u Wiatraka idzie w lewo / obok”. To prawdopodobnie
   źródło znanego błędu z PLAN.md: obrazki są dobre, zła była kotwica i dziedziczone lustro. `facing.json` ma dla każdego sprite'a
   `kotwica_x` (średnia środka stóp i środka masy), `stopy`, `masa` i starą `kotwica_js`.
6. Zdarzenie `dmg` obraca ofiarę do atakującego tylko przez 4,5 s od ostatniego `atk` i nie dotyczy strefy ani ścisku.
   To dobra zasada, ale zależna od kolejności zdarzeń – w Godot przekazywać atakującego jawnie (`by` z dziennika albo z `atk`).

## 4. Zasady dla Godot (rekomendacja dla agenta Interfejs)

- **Jedno źródło kierunku:** postać ma pole `facing` (0..5), które ustawia TYLKO odtwarzacz zdarzeń:
  `move` → kierunek ruchu (dla skoku/teleportu – kierunek celu), `atk/charge/scharge/drone/puddle/summon/push` → kierunek celu,
  `dmg/knock` → twarzą do sprawcy. W planowaniu: twarzą do pola wybranego w aktualnej fazie (podgląd).
  **Bez automatycznego zwrotu do najbliższego wroga.** Opcjonalnie tylko na starcie rundy: zwrot do środka planszy.
- **Zmiana kierunku = natychmiastowa podmiana klatki** (lustro bez animacji skali), a „życie” dać przez krótkie przykucnięcie
  (squash 0,92 → 1,0 w 80 ms, zgodnie z zasadą zapowiedzi). Żadnego zwężania do zera.
- Lustro przez `Sprite2D.flip_h` (albo `scale.x = −1` na węźle-dziecku z pivotem w `kotwica_x`), pozycja stóp na środku heksa.
- Tabela i kotwice z `facing.json` (`tabela.stoi`, `tabela.atak`, `<postać>.<nr>.kotwica_x`, `dol_y`).
- W nowej oprawie dorysować brakujące klatki: „stoi – przód” dla Długiego, Żylety, Pasterza, Truchla i „atak – góra na wprost”
  dla Pasterza, Truchla, Przema, Owcy (patrz `docs/art/ASSETY_I_PROMPTY.md`).

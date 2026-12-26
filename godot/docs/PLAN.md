# Hobo Fighting – wersja mobilna w Godot 4.7 (plan i kontrakt prac)

Wersja przeglądarkowa (`/index.html`, `src/`) zostaje bez zmian – Godot żyje wyłącznie w `godot/`.
Silnik: Godot 4.7.1 (`godot` w PATH, tryb headless do testów). Renderer: GL Compatibility (słabe telefony, np. Redmi 9C).
Ekran: pion 720×1440 (stretch canvas_items, aspect expand), dotyk.

## Zasady nadrzędne
- Zasady gry i balans = 1:1 z `src/js/engine/combat.js` i logiką wersji przeglądarkowej. Nic nie zmieniamy bez decyzji Piotra.
- Każdy moduł testowalny headless: `godot --headless --path godot --script res://tests/<test>.gd`.
- Teksty w grze po polsku. Komentarze w kodzie po polsku.
- Agenci NIE commitują – commit robi koordynator. Każdy agent pisze tylko w swoich katalogach.

## Podział prac (etap 1)
| Agent | Katalogi (wyłącznie) | Wynik |
|---|---|---|
| Silnik | `godot/core/`, `godot/tests/` | port GDScript silnika walki + zasad + partii + botów; test zgodności z JS (wektory) = 100% |
| Referencje | `godot/docs/art/`, `godot/assets/ref/` | biblia stylu, makieta mobilnego UI, koncept mapy „starówka przy pubie”, audyt kierunków sprite'ów (`facing.json`), lista assetów + prompty (ChatGPT / ElevenLabs / Trellis) |
| Interfejs | `godot/ui/`, `godot/game/`, `godot/assets/` (poza `ref/`) | ekrany: menu → ustawienia hotseat → wybór postaci → plansza (heksy, rozstawienie, planowanie faz) → odtwarzanie zdarzeń → koło bonusów → koniec |

Etap 2 (po etapie 1): nowa oprawa planszy (starówka/pub, śmieszne elementy), animacje postaci z poprawnymi kierunkami, efekty walki, dźwięk (ElevenLabs + obecne), online (Firebase REST), wydajność, eksport Android.

## Kontrakt silnika (GDScript) – używa go Interfejs
Model danych identyczny jak w JS: słowniki i tablice o tych samych kluczach (heks = `[q, r]`), żeby wektory testowe i
logika animacji z wersji przeglądarkowej przenosiły się 1:1.

```
core/hexes.gd   class_name Hexes   (static)
  DIRS := [[1,0],[1,-1],[0,-1],[-1,0],[-1,1],[0,1]]   # wschód, płn.-wschód, płn.-zachód, zachód, płd.-zachód, płd.-wschód
  add(a,b), len(h), dist(a,b), key(h)->"q,r", board(radius)->Array, dir_index(a,b)
core/combat.gd  class_name Combat  (static)
  rng(seed:String) -> Callable     # FNV-1a + mulberry32, wynik identyczny z JS
  shape(ch, p, d, ph, rules) -> Array   # pola ataku jak Combat.shape w JS
  run(input:Dictionary) -> Dictionary   # wejście/wyjście jak combat.js (fighters, ev, pend, sheep, droneOn, pudNew, pudAll)
core/rules.gd   class_name Rules   (static) – odpowiednik GameRules.cs
  CHARS (nazwa, krótka nazwa, rola, kolor hex, statystyki [atak, zasięg, wytrzymałość], opis), MAX_HP=5
  phases(ch), board_radius(players, teams), zone_r(round, br), rules(round, br),
  actions(ch, ph, sheep_now, drone_now) -> [{t,label,disabled}], targets(ch, t, from, ph, sheep, drone, br) -> [hex],
  make_action(ch, t, from, target, sheep_now) -> plan action dict, action_text(...), trigger_why(ch), BONUS_NAMES,
  pos_at(pos, plan, ph), sheep_at(...), drone_at(...)
core/match.gd   class_name Match extends RefCounted – odpowiednik Match.cs
  static create(cfg:Array[{ch,bot,team,name}], seed) -> Match
  players[{id,ch,team,name,is_bot,strat,pos,hp,alive,sheep,drone,bonus,bonus_round,pts_d,pts_m}], round, br, teams, plans
  zone(), active_puddles(), build_input(dec), resolve(dec)->result, dodge_candidates(res, dec), dodge_from(id),
  apply(res, dec)->{res,hp_before,rollers,eliminated}, apply_roll(id, v), can_extra_move(id), extra_move(id, to),
  next_round(), over(), winner_text()
  dec = {pushes:{ciotka_id: hex}, dodges:{id: hex|null}}
core/bot.gd     class_name Bot (static) – plan(match, me, rnd), push_choice, dodge_choice, wheel_choice, extra_move_choice, start_choice
```

Zdarzenia `ev` (kolejność i pola jak w JS): `phase, move(jump/far/tele/dodge/stay), smove, summon, droneon, drone, atk(cells,end,hit,line,snipe), hit, dmg(n,w), shield, charge(steps,to,hit,crash), knock, scharge, puddle, push, pending, sheephit, out, cancel, trig(why)`.

## Referencje źródłowe
- Silnik JS: `src/js/engine/combat.js`, zasady/UI: `src/js/**`, boty: `src/js/dev/bots.js` (lub odpowiednik).
- Port C# (sprawdzony 1500/1500 wektorów): `godot/ref_cs/*.cs` – najlepsza ściąga do GDScript.
- Wektory: `godot/tests/vectors/combat_vectors.jsonl` (+ generator `gen_vectors.js` – wygeneruj na nowo z aktualnego combat.js).
- Grafiki: `assets/img/` (spr2d_<postać>_0..7.webp – sprite'y 2D, art_*.webp – portrety), dźwięki `assets/audio/`.
- Biblioteka: `/mnt/user-data/outputs/Game_Assets/`, style: `/mnt/user-data/outputs/style/`, karty postaci: `/mnt/user-data/outputs/ref/`.
- Znany błąd do naprawy w nowej wersji: sprite'y patrzą w różne strony u różnych postaci (np. „atak od tyłu” nr 4 u Wiatraka/Byka w lewo, u reszty w prawo) + trzy mechanizmy obrotu walczą ze sobą + efekt „karty” przy obrocie.

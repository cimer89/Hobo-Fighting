# core/ – silnik gry w GDScript

Port 1:1 silnika walki z wersji przeglądarkowej (`src/js/engine/combat.js`) oraz zasad, stanu partii i botów.
Model danych jest taki sam jak w JS: słowniki i tablice o tych samych kluczach, heks = `[q, r]` (int).

| Plik | Klasa | Co robi |
|---|---|---|
| `hexes.gd` | `Hexes` (static) | `DIRS`, `DIR_NAMES`, `add`, `len`, `dist`, `key`, `board(r)`, `neighbors(h, r)`, `dir_index(a, b)`, `eq` |
| `combat.gd` | `Combat` (static) | `rng(seed)`, `shape(ch, p, d, ph, rules)`, `run(input)` – identyczne z JS |
| `rules.gd` | `Rules` (static) | `CHARS`, `MAX_HP`, `phases`, `board_radius`, `zone_r`, `rules`, `actions`, `targets`, `make_action`, `plan_ok`, `action_text`, `plan_text`, `trigger_why`, `BONUS_NAMES`, `pos_at`, `sheep_at`, `drone_at`, `new_plan` |
| `match.gd` | `Match` (RefCounted) | stan partii: gracze, runda, kałuże, owce, drony, bonusy z koła, punkty |
| `bot.gd` | `Bot` (static) | `plan`, `push_choice`, `dodge_choice`, `wheel_choice`, `extra_move_choice`, `start_choice` |

## Przykład: jedna runda hotseat / z botami

```gdscript
var m := Match.create([
	{"ch": "Byku", "bot": false, "team": null, "name": "Piotr"},
	{"ch": "Żyleta", "bot": true, "team": null, "name": "Bot", "strat": "przewidujący"},
], "kod-partii")
m.place("p0", [-2, 0])                 # rozstawienie gracza (albo m.auto_place(rnd))
var rnd := Combat.rng("boty")
m.auto_place(rnd)                       # reszta (boty) na krawędzi

# planowanie – UI: Rules.actions(...) daje przyciski, Rules.targets(...) podświetlane pola,
# Rules.make_action(...) zamienia dotknięte pole na akcję {t, m, d}
m.plans["p0"] = [{"t": "move", "m": [-1, 0], "d": null}, {"t": "atk", "m": null, "d": 0}]
m.plans["p1"] = Bot.plan(m, m.player("p1"), rnd)

var dec := Match.new_decisions()        # {pushes:{ciotka_id: hex}, dodges:{id: hex|null}}
var res := m.resolve(dec)               # = Combat.run(m.build_input(dec))
while not m.open_decisions(res, dec).is_empty():
	for d in m.open_decisions(res, dec):
		if d.kind == "push":  dec.pushes[d.by] = d.targets[0]   # gracz Ciotki wybiera pole (d.targets)
		else:                 dec.dodges[d.id] = d.targets[0]   # Refleks: pole uniku albo null = zostaje
	res = m.resolve(dec)
# res.ev – zdarzenia do animacji (kolejność i pola jak w JS), res.journal – dziennik rundy
var out := m.apply(res, dec)            # {res, hp_before, rollers, lost, eliminated}
for id in out.rollers:
	m.apply_roll(id, wynik_kola)        # 1 +1HP, 2 +1DMG, 3 dodatkowy ruch, 4 tarcza, 6 Refleks; przy 5 podaj wybraną wartość 1–4
for p in m.players:
	if m.can_extra_move(p.id):
		m.extra_move(p.id, wybrane_pole)   # pola: m.extra_move_targets(p.id) (albo zostaje)
m.next_round()
if m.over(): print(m.winner_text())
```

Ważne zasady (jak w JS):
- bonus z koła działa od następnej rundy (`bonus_round < round`); tarcza i +1 DMG znikają po zużyciu, Refleks po uniku,
  dodatkowy ruch po wykonaniu; gracz, który ma już bonus, traci kolejny rzut (`out.lost`);
- przesunięcie przez Ciotkę (faza II) – `res.pend` / decyzja `push`; Refleks – unik po trafieniu w fazie II i ponowne rozpatrzenie;
- strefa: `Rules.zone_r(round, br)` – 3/2/1/0 od rund 1/4/7/10 (na planszy 2-osobowej promień 2 = bez strefy do rundy 6);
- kałuże działają 2 rundy po postawieniu (`Match.active_puddles`), owca i dron przechodzą między rundami (`res.sheep`, `res.droneOn`);
- `input.journal = false` w `Combat.run` wyłącza dziennik (nieco szybciej, np. dla botów).

## Testy

Najpierw raz (rejestracja `class_name`):

```
godot --headless --path /home/claude/hobo-fighting/godot --import
```

Zgodność z JS (wektory + generator RNG):

```
godot --headless --path /home/claude/hobo-fighting/godot --script res://tests/test_combat.gd
```

Partie botów (domyślnie 300; liczbę można podać po `--`):

```
godot --headless --path /home/claude/hobo-fighting/godot --script res://tests/test_match.gd [-- 1000]
```

Wektory generuje się z aktualnego `combat.js` (gdy JS się zmieni – wygeneruj ponownie):

```
cd godot/tests/vectors
node gen_vectors.js ../../../src/js/engine/combat.js combat_vectors.jsonl 2000
JOURNAL=1 node gen_vectors.js ../../../src/js/engine/combat.js combat_vectors_journal.jsonl 500
```

## Wyniki (Godot 4.7.1, headless, ta maszyna)

- `test_combat.gd`: RNG zgodny z JS; **2000/2000** wektorów zgodnych (`combat_vectors.jsonl`) + **500/500** z dziennikiem
  (`combat_vectors_journal.jsonl`); dodatkowo 1500/1500 starszych wektorów. Średni czas `Combat.run` ≈ **0,18 ms**
  (z dziennikiem i bez – różnica znikoma).
- `test_match.gd`: **300 partii** (po 100 dla 2, 3 i 4 graczy, w tym 50 w 2v2), ~1700 rund, 0 błędów niezmienników,
  0 przekroczeń limitu rund; ok. 4,4 ms na całą partię z botami.

## Znane różnice / uwagi

- W aktualnym JS (`ui/screens.js`, `revCore`) lista wyzwalaczy rzutu kołem jest pusta (`const trig=[]`, `if(false)`),
  więc koło praktycznie się nie pojawia. Tu `Match.apply` zwraca rzuty z wyzwalaczy postaci (`ev` typu `trig`) – tak jak opisuje
  plan i port C#. Jeśli koło ma być wyłączone, interfejs może po prostu pominąć `out.rollers`.
- `Rules.rules()` używa `zyl2: 3` jak `TBP` w JS (ma znaczenie tylko w trybie Testy, którego tu nie ma).
- Boty nie są porównywane wektorami z JS (losowanie innej kolejności); logika = `dev/bots.js` + rozszerzenia z C#
  (drużyny, śledzenie owcy i drona w planie, unik Refleksem, wybór przesunięcia).

## Mgła (`fog.gd` – `Fog`, `bot_fog.gd` – `BotFog`)

Tryb „Mgła” (`docs/TRYB_MGLA.md`) nie zmienia `Combat.run` – czyta jego wynik i mówi, co widz widzi.
Klucze widocznych obiektów: id gracza, `"sheep:<id Pasterza>"`, `"drone:<id Przemo>"` (dron tylko w chwili ataku).
`viewer_ids` = `Fog.viewers(m, id)` (on + partner w 2v2); wspólny ekran odtwarzania w hotseat = `[]`.

```gdscript
var res := m.resolve(dec)                              # … decyzje jak zwykle
var tl := Fog.timeline(res, m, viewer_ids)             # PRZED m.apply(): stan sprzed rundy
for t in tl:                                           # po jednym wpisie na res.ev[t.i]
	# t.mode: Fog.SHOW (animuj), Fog.HUD (tylko HP/eliminacja na pasku), Fog.VANISH (zgaś postać na polu from), Fog.SKIP
	# t.units {klucz: hex} – widoczne po zdarzeniu; t.cells – pola ujawnione błyskiem; t.revealed / t.hidden; t.ph (3 = strefa)
	pass
m.apply(res, dec)
var last_res := res
# planowanie następnej rundy (dla każdego gracza w hotseat osobno):
var view := Fog.planning_view(m, last_res, Fog.viewers(m, "p0"))   # 1. runda: planning_view(m, null, …)
```

- `Fog.visible_after_round(res, viewer_ids)` – swoi + kto zaatakował (atak, strzał, kij, szarża Byka, kałuża) i potem nie wykonał
  własnego ruchu (ruch / skok / teleport; ruch owcy chowa owcę). Odrzut, przesunięcie Ciotki, unik i skok w miejscu nie chowają.
- Przypadki brzegowe = stałe na górze `fog.gd` (`FORCED_MOVE_HIDES`, `DRONE_REVEALS_TARGET`, `POISON_REVEALS`, `EXTEND_LINES_TO_EDGE`, …).
- Boty: osobna pamięć na bota – `mem = Fog.new_memory()`; po każdej rundzie (przed `apply`) `Fog.observe(mem, res, m, Fog.viewers(m, id), m.round)`;
  plan `BotFog.plan(m, me, mem, rnd)`, decyzje `BotFog.push_choice / dodge_choice`, rozstawienie `BotFog.start_choice`.
  `Fog.known_for_bot(mem, m, viewers)` daje rozkład pól każdego przeciwnika (ostatnio widziany + zasięg ruchu, nigdy niewidziany – od krawędzi);
  `BotFog` losuje z niego pozycje do kopii partii i woła zwykły `Bot.plan` – prawdziwych pozycji przeciwników nie czyta.
- Test: `godot --headless --path godot --script res://tests/test_fog.gd [-- liczba_partii]` (scenariusze + 200 partii botów w mgle
  + test braku wycieku: zmiana ukrytych pozycji przeciwników nie zmienia planu bota przy tym samym ziarnie).

# Char3D – postacie 3D „ręcznie malowane” (BLIND INSTINCT)

Plik: `res://ui/three/char3d.gd` (`class_name Char3D extends Node3D`). Modele: `res://assets/chars3d/<kto>.glb`,
dane: `res://assets/chars3d/manifest.json`. Shader: `painted_toon.gdshader` (obrys „tuszem” w tym samym przebiegu; `painted_outline.gdshader` = opcjonalny inverted hull, `Char3D.outline = true`).
Podgląd: `res://ui/three/char_preview.tscn` (←/→ klipy, 1–9 zbliżenie, 0 wszyscy).

## Układ
- Jednostki: metry. Stopy w (0,0,0). **Przód modelu = +Z** (kąt 0 = patrzy w +Z, `atan2(dir.x, dir.z)`).
- Wysokość (bez broni): `height()` – wiatrak 1,80 · dlugi 1,92 · zyleta 1,70 · byku 2,05 · ciotka 1,72 · pasterz 1,78 ·
  truchel 1,66 · przemo 1,84 · owca 0,95. Skalę do heksu ustawia rodzic (np. `scale = Vector3.ONE * k`).
- Hierarchia GLB: `<kto>/rig/Skeleton3D/{body, prop_flask (tylko truchel)}` + `AnimationPlayer`.
- Każda instancja ma własne kopie materiałów (błysk, mgła, drużyna niezależne).

## Wczytanie
```gdscript
var c := Char3D.new()
parent.add_child(c)
c.load_char("wiatrak")          # klucze: wiatrak dlugi zyleta byku ciotka pasterz truchel przemo owca
c.setup("Sierżant Przemo")      # albo nazwa z gry (Char3D.key_of("Żyleta") -> "zyleta")
```
`load` jest funkcją wbudowaną GDScript, dlatego metoda nazywa się `load_char()`.

## Animacje
`play(anim, speed := 1.0, blend := 0.14)` – przenikanie bez przeskoku pozy. `speed < 0` = od końca.

| klip | pętla | uwagi / zdarzenia (`anim_event`) |
|---|---|---|
| idle | tak | oddech, przenoszenie ciężaru (start w losowej fazie) |
| walk | tak | w miejscu; stopy nie ślizgają się przy prędkości `manifest.chars[k].walk_speed` m/s (× speed) |
| attack | nie | wg broni; `hit` = chwila trafienia; truchel: `release` (fiolka znika z dłoni), `flask_back` |
| hit | nie | `impact` |
| ko | nie | kończy leżąc (zostaje), `impact`, `ground` |
| dodge | nie | unik w bok + przysiad, `evade` |
| block | nie | gardą (ludzie) |
| victory | tak | broń/pięść w górę, podskoki |
| jump | nie | **byku**: `takeoff`, `land` (poziomy przelot robi rodzic między tymi chwilami) |
| charge | tak | **byku**: bieg z głową w dół, `charge_speed` w manifeście |
| teleport | nie | **truchel**: piruet w górę, `vanish`; pojawienie się: `play("teleport", -1)` |
| drone | nie | **przemo**: wyrzut/sterowanie dronem lewą ręką, `launch` |
| bleat | nie | **owca**: beczenie, `sound`; attack owcy = szarża rogami |

Zamienniki (gdy klip nie istnieje): `cast/spell/shoot/throw -> attack`, `run/move -> walk`, `stun/dmg -> hit`,
`out/die -> ko`, `jump -> dodge`, `charge -> walk`, `teleport -> dodge`, `block -> hit` (owca). Klipy jednorazowe same
wracają do idle (poza `ko`, `victory`). Sygnały: `anim_event(anim, event)`, `anim_finished(anim)`.
Pomocnicze: `has_anim(a)`, `resolve(a)`, `anim_length(a)`, `event_time(a, ev)`, `pose_at(a, t)` (zatrzymana poza).

Tempo jest różne dla postaci (Byku ×1,25 ciężko, Żyleta ×0,85 szybko …). Czasy trafień są w manifeście
(`chars[k].anims.attack.events.hit`) – synchronizuj z nimi efekty, dźwięk i wstrząs kamery.

## Obrót
`face_dir(Vector3 | kąt_rad, instant := false)` – płynny (wykładniczy, stała 0,09 s), najkrótszą drogą, bez „karcianego”
odwracania i bez obrotów po akcji (obraca się tylko, gdy ktoś zawoła). `face_point(Vector3)`. Obraca węzeł Char3D;
jeśli rodzic sam obraca (Board3DFigure.turn), po prostu nie wołaj `face_dir`.

## Wygląd / rozgrywka
- `set_team_color(color, k := 0.35, ring := false)` – kolor drużyny w obrysie i rimie; `ring = true` dodaje własny
  pierścień pod stopami (domyślnie wyłączony – Board3D rysuje swoje).
- `flash_hit(color := WHITE, dur := 0.2)` – błysk trafienia (biały / `Color(1,0.2,0.15)` czerwony), zanika z hamowaniem.
- `set_flash(Color)` – zgodność z Board3DFigure (modulacja sprite'a: >1 biały błysk, czerwonawy = czerwony).
- `set_fog_hidden(hidden, dur := 0.25)` – rozpuszczenie ditherem (bez sortowania przezroczystości) i `visible = false`.
- `set_alpha(a)` – to samo natychmiast (dither).
- `set_prop_visible(v)` – fiolka w dłoni Truchla (chowana automatycznie na `release`).

## Punkty efektów
`get_attach(name) -> Node3D` (BoneAttachment3D tworzony przy pierwszym użyciu):
- `hand_r`, `hand_l` – dłonie (owca: pysk),
- `muzzle` – wylot karabinu/pistoletu, ostrze topora, grot włóczni, hak kija, szyjka fiolki, prawa dłoń (Ciotka/Byku),
  pysk (owca),
- `head_top` – czubek głowy (pasek HP, ikonki stanów).
Pozycje spoczynkowe są w manifeście (`chars[k].points`).

## Rekwizyty osobne
`Char3D.make_prop("dron")` – dron Przema (4 wirniki kręcą się same, lekkie unoszenie), `Char3D.make_prop("fiolka")` –
pocisk Truchla. Zwraca nowy Node3D (dodaj go sam, np. do świata w pozycji `get_attach("muzzle").global_position`).

## Koszt (GL Compatibility)
Na postać: 1 siatka ≈ 5,6–5,9 tys. trójkątów (owca 2,6 tys.), tekstura 1024² (ETC2/ASTC po imporcie), 23 kości
(owca 20), 1 draw call (truchel 2 – osobna fiolka). Obrys to ciemna krawędź sylwetki z N·V w tym samym shaderze
(inverted hull przebijał cienkie płaty płaszczy, a na GLES3 skórowanie działa po vertex(), więc nie da się go tanio
odsunąć). Materiał jest dwustronny (`cull_disabled`): spód płaszczy malowany ciemno zamiast dziur. Ambient sceny jest w shaderze wyłączony –
kolor cienia daje `shadow_col`, więc postać wygląda tak samo w każdym Environment; reaguje na DirectionalLight
(rampa 3 tonów) i słabiej na światła punktowe.

## Pipeline (powtarzalny)
`tools/chars3d/` (Python + `pip install bpy xatlas opencv-python`):
1. `build.py <kto>` – surowy GLB Hunyuan3D (500 tys. tr., tekstura 4K) → voxel remesh 8 mm → decymacja do ~5,5 tys. →
   UV xatlas (głowa ×1,8 gęstości) → bake albedo + AO + normalne → malowanie (filtr olejny, wmalowane światło z góry,
   ciepłe światła/chłodne cienie) → wagi z rigu Hunyuan (FBX) + porządek wag rąk (`weights.py`) → rekwizyty low-poly
   (`props.py`, UV w pasie palety tekstury) → punkty `Muzzle`, `HeadTop`.
2. `anim.py <kto> <out>` – klipy z póz kluczowych (`clips.py`, owca: `clips_owca.py`): easing, IK nóg (stopy trzymają
   ziemię), opóźnienia części ciała (follow-through), rozciąganie/zgniatanie tułowia → GLB (NLA, 30 fps).
3. `extras.py <out>` – dron i fiolka. 4. `godot --headless --path godot --script res://tools/chars3d/manifest.gd`.
Podgląd w Blenderze: `render_check.py <kto>`, `sheet.py <kto> attack,walk top 8`.

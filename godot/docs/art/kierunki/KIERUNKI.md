# Blind Instinct – 7 kierunków graficznych (referencje)

Wygenerowane 2026-12-26 w ElevenLabs (Obraz i wideo), model **Seedream 5.5**, rozdzielczość 1.5K (ekran 1152×2048 → 1080×1920, arkusz 2048×1152 → 1920×1080), po 4 warianty na zlecenie, wybrany najlepszy. Referencja obrazu: arkusz 8 ilustracji z ekranu wyboru postaci (`assets/img/bgart_*.jpg`), w prompcie użyty tylko do wyglądu postaci, nie do stylu. Koszt: 14 zleceń × 679 = **9 506 kredytów** (licznik 35 797 → 26 291).

Pliki: `<nn_styl>/ekran.jpg` (rynek + hex + logo + panel akcji) i `<nn_styl>/postacie.jpg` (8 postaci + baran). Tablice: `porownanie.jpg`, `porownanie_postacie.jpg`. Surowe PNG (56 szt.) są w `C:\Users\pasti\Downloads\ElevenLabs_image_seedream-5-5_*` (2026-12-26, 21:00–21:14).

Uwaga ogólna: to obrazy koncepcyjne z AI. Logo, panel UI i napisy na szyldach trzeba zrobić od nowa. Stylizację low poly i voxel model trochę „wygładził” (zwłaszcza na ekranie), więc w realizacji trzeba ją mocniej podkreślić. Plansza zawsze jest heksagonalna (sprawdzone w wybranych wariantach).

Budżet docelowy dla Redmi 9C (Helio G35, PowerVR GE8320, GL Compatibility): ≤ 50–80 tys. trójkątów na scenę, ≤ 60 draw calli, tekstury ≤ 1024 px w atlasach (ETC2), bez dynamicznych cieni w czasie rzeczywistym (cienie wypalone albo blob), mgła = shader/tekstura, nie volumetric.

---

## 1. Low poly 3D (flat shading)
- **Pipeline:** modele w Blenderze (ręcznie albo baza z Trellis/Hunyuan3D → decimate + ręczny retopo), 1,5–3 tys. tris na postać, kolory z jednej palety 64×64 px (UV do pól koloru), flat shading = wyłączone wygładzanie normalnych. Rynek z modułowych kamienic (kit 6–8 fasad).
- **Animacja:** szkielet (Rigify / Mixamo + korekty), ~8 klipów na postać, retarget możliwy, bo sylwetki są podobne. Koszt średni.
- **Wydajność:** bardzo dobra – 1 materiał na scenę, unshaded/vertex lighting, wypalone AO w kolorach wierzchołków.
- **Ryzyka:** wygląda „tanio”, jeśli paleta i światło nie są dopracowane; przy małych postaciach (~120 px wysokości na ekranie) twarze i rekwizyty (wiatraczek, dzwonek) słabo czytelne – trzeba je przeskalować.

## 2. Pixel art HD (2D, 48–64 px postacie)
- **Pipeline:** Aseprite; postać 48–64 px, izometryczne heksy jako TileMap (Godot 4 ma TileMap hex), render 360×720 i skalowanie ×2 (nearest, integer scaling, `snap_2d`). Szkice z AI tylko jako wzór – piksele trzeba narysować ręcznie (AI nie trzyma siatki pikseli).
- **Animacja:** klatka po klatce: 4–6 klatek × 6 akcji × 2–4 kierunki ≈ 150–300 klatek na postać. Najdroższa ręczna praca, ale tania dla CPU/GPU.
- **Wydajność:** najlepsza ze wszystkich (atlas 1–2 × 1024 px, jeden CanvasItem batch).
- **Ryzyka:** czas rysowania kierunków (heksy = 6 kierunków, można zredukować do 3 + odbicie lustrzane); efekty (mgła, magia) muszą też być pikselowe, inaczej styl się rozjeżdża.

## 3. Toon / cel-shaded 3D (styl Brawl Stars)
- **Pipeline:** modele z Blendera (baza z Hunyuan3D/Trellis z arkusza postaci → retopo 3–5 tys. tris), tekstura ręczna 512 px z płaskimi kolorami; shader toon w Godot: `diffuse_toon` + rampa 2–3 tonów (kod w `shader_type spatial`, light() z krokiem), kontur metodą odwróconej skorupy (druga powierzchnia z `cull_front`, grow 1–2 mm) – działa w GL Compatibility.
- **Animacja:** szkielet, przesadzona sprężystość (squash & stretch w kościach skali), ~10 klipów, Mixamo jako baza. Koszt średni.
- **Wydajność:** dobra – kontur podwaja trójkąty postaci (tylko na 2–4 postaciach, OK); bez cieni w czasie rzeczywistym (blob shadow pod heksem).
- **Ryzyka:** shader konturu na PowerVR może migać przy dużym zoomie – trzeba dobrać grubość zależną od odległości. Najbardziej „sprzedawalny” wygląd mobilny.

## 4. HD-2D (pikselowe sprite'y w 3D dioramie)
- **Pipeline:** postacie jako pixel-art sprite'y (Sprite3D, billboard Y) w 3D rynku low poly z teksturami pikselowymi; głębia ostrości i bloom to efekty postprocessingu.
- **Animacja:** jak w pixel art (klatki), ale wystarczą 2–3 kierunki + odbicie, bo kamera jest stała.
- **Wydajność:** **ryzykowna** na Redmi 9C – DOF, bloom i glow w GL Compatibility są ograniczone albo drogie; trzeba je zastąpić tanio: wypalone rozmycie tła (warstwy tekstur), sztuczny bloom (sprite'y z addytywnym blaskiem), ciepłe światło w lightmapie.
- **Ryzyka:** podwójny koszt (piksele + 3D) i efekt „wow” zależy od postprocessu, którego słaby telefon nie uciągnie. Pięknie na zrzutach, trudno w realnym telefonie.

## 5. Voxel 3D
- **Pipeline:** MagicaVoxel (postać ~32×32×48 wokseli) → eksport OBJ z optymalizacją ścian (lub plugin VoxelGI-free mesher) → Blender (rig) → Godot. Rynek z wokselowych modułów.
- **Animacja:** sztywne części na kościach (głowa, tułów, ręce, nogi osobno) – szybkie i pasuje do stylu; koszt niski–średni.
- **Wydajność:** dobra, jeśli mesh jest zoptymalizowany (greedy meshing); jeden materiał z paletą 256 kolorów.
- **Ryzyka:** łatwo wpaść w „Minecraft” klimat; drobne cechy postaci (okulary Ciotki, wiatraczek, dzwonek) trudne przy niskiej rozdzielczości wokseli.

## 6. Ręcznie malowane 2D (Darkest Dungeon / Hades), szkieletowo
- **Pipeline:** postać malowana w Krita/Photoshop w rozdzielonych częściach (głowa, tułów, ramiona, przedramiona, dłonie, nogi, broń, płaszcz) ~1024 px wysokości, atlas 2048 → animacja w Godot (Skeleton2D + Polygon2D z wagami) albo Spine/DragonBones. To nie są wycinanki: części są malowane od zera do riga, z zakładkami i deformacją siatki.
- **Animacja:** szkieletowa 2D, ~8 klipów; tańsza niż klatki, ale wymaga dobrego rigu i malowania „pod rig”. Koszt grafiki najwyższy z 2D (malowanie 9 postaci w częściach).
- **Wydajność:** dobra (2D, atlasy), uważać na pamięć tekstur (9 postaci × 2048 px → ETC2, max 4 postacie naraz w walce).
- **Ryzyka:** spójność ręcznego malowania między postaciami; rynek musi być namalowany jako warstwowe tło (parallax), heksy jako osobna warstwa. Klimat najmroczniejszy – pasuje do trybu mgły.

## 7. Clay / figurki 3D (chibi, tilt-shift)
- **Pipeline:** modele z Blendera (świetnie nadaje się baza z Hunyuan3D/Trellis – miękkie kształty wybaczają błędy), 3–6 tys. tris, materiał matowy z lekką „glinianą” teksturą normal 256 px; tilt-shift podrobiony gradientem rozmycia na tle (wypalonym), a nie DOF.
- **Animacja:** szkielet, chibi proporcje = krótkie kończyny, łatwe klipy, można dodać „stop-motion” (animacja 12 fps). Koszt średni.
- **Wydajność:** dobra bez SSS i bez prawdziwego DOF (zastąpić wypalonym światłem i rimem w shaderze).
- **Ryzyka:** bez miękkiego światła i AO wygląda jak zwykłe 3D; ciepły, przyjazny klimat słabiej oddaje „ślepy instynkt” i mgłę.

---

## Rekomendacja (top 2)
1. **Toon / cel-shaded 3D (nr 3)** – najlepsza czytelność na małym ekranie (kontur + płaskie tony), najbardziej „mobilny” wygląd, prosty shader działający w GL Compatibility, modele mogą wyjść z Hunyuan3D/Trellis z arkusza postaci, animacje szkieletowe z Mixamo. Mgła i podświetlone heksy wyglądają w tym stylu naturalnie.
2. **Ręcznie malowane 2D ze szkieletem (nr 6)** – najmocniejszy klimat i charakter (zachowuje DNA obecnych ilustracji z ekranu wyboru), mroczna mgła pasuje do nazwy Blind Instinct, bardzo lekkie dla telefonu. Wada: najwięcej ręcznego malowania.

Alternatywa niskobudżetowa: **Pixel art HD (nr 2)** – najlżejszy dla telefonu, ale kosztowny w ręcznym rysowaniu klatek. **HD-2D** odradzam na Redmi 9C (efekt zależy od postprocessu).

Prompty (angielskie) do odtworzenia: `prompts.json` obok tego pliku.

## DECYZJA Piotra (2026-12-26)
- Plansza, rynek i otoczenie: **styl 3 – toon / cel-shading 3D**.
- Postacie: wygląd **stylu 6 – ręcznie malowane**, wykonane jako **modele 3D z malowanym wyglądem** (szkielet, animacje, płynne obroty; bez wycinanek).
- Nazwa gry w wersji Godot: **BLIND INSTINCT** (stara wersja webowa zostaje jako Hobo Fighting).

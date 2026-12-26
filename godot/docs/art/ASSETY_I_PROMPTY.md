# Lista assetów i gotowe prompty

Oznaczenia źródła: **[MAMY]** – już jest (w repo `assets/`, `godot/assets/` albo `/mnt/user-data/outputs/Game_Assets/`),
**[CC0]** – darmowa biblioteka bez wymogu podpisu, **[GPT]** – ChatGPT (obrazy), **[11L]** – ElevenLabs, **[3D]** – Hunyuan3D/Trellis + Blender,
**[KOD]** – rysowane proceduralnie w Godot (zero plików).

Zasada budżetu: zero płatnych usług poza posiadanymi planami (ChatGPT, ElevenLabs). Licencję każdego pliku zapisywać
w `Game_Assets/INDEKS_ASSETOW.md` (nazwa, źródło, licencja, data, użycie komercyjne).

---

## 1. Postacie – technika produkcji sprite'ów

### Rekomendacja: 2D rysowane w ChatGPT na „szkielecie” z 3D

1. **Styl i projekt postaci = obecne sprite'y `spr2d_*`** (referencja do każdego promptu). Postacie się nie zmieniają.
2. **Kąty z modeli Hunyuan3D [3D]:** w Blenderze ustawić model (lub prosty manekin z Mixamo w danej pozie) i wyrenderować
   **szarą „glinianą” sylwetkę** z 4 stałych kamer: przód 3/4 (kamera z prawej-przodu, 35° w bok), tył 3/4, przód, tył;
   elewacja kamery 30° nad poziomem, rzut ortograficzny, ta sama ogniskowa i wysokość dla wszystkich postaci.
   To gwarantuje identyczne kąty u wszystkich postaci, czyli koniec z „różnymi stronami”.
3. **ChatGPT przerysowuje** szkic z kroku 2 w stylu obecnego sprite'a (2 obrazy referencyjne: glina + oryginalny sprite).
4. **Wszystko twarzą w prawo** (strona lewa = lustro w Godot), stopy na dole kadru, ten sam margines.
5. Usuwanie tła: jeśli ChatGPT nie da przezroczystości – `rembg` (darmowe, lokalnie) albo GIMP. Kontrola: skrypt
   `godot/assets/ref/narzedzia/facing_audit.py` (arkusz kontrolny + kotwice) po każdej partii klatek.
6. Animacja: **klatki kluczowe rysowane + ruch proceduralny** (tween w Godot: oddech, podskok, zgniatanie, przechył).
   Nie robimy pełnych cykli po 12 klatek – za drogo w pamięci i w czasie generowania, a przy widoku z góry na 5-6″ i tak
   nie widać różnicy.

Odrzucone: **render 3D jako finalna grafika** – modele HY3D mają realistyczne tekstury (inny styl), ~30 tys. trójkątów,
nieidealne rigi. Toon-shader + kontur w Blenderze dałby spójne kąty, ale wygląd odbiega od lubianych sprite'ów i wymaga
dopracowania każdej animacji. Zostaje jako opcja B, gdyby ChatGPT nie trzymał spójności postaci między klatkami.

### Klatki na postać (4 unikalne widoki × stany; lewa strona = lustro)

Widoki: **P34** przód 3/4 (prawo-dół), **T34** tył 3/4 (prawo-góra), **P** przód (dół), **T** tył (góra).

| stan | klatki na widok | uwagi |
|---|---|---|
| stoi (idle) | 2 (neutralna + wdech/ruch luźnego elementu) | **[MAMY]** 1 klatkę: 0/1/6/7. Brak prawdziwego „P” u Długiego, Żylety, Pasterza, Truchla |
| ruch | 2 (krok lewą, krok prawą) | brak |
| atak | 3 (zamach, cios, wybrzmienie) | **[MAMY]** klatkę „cios”: 2/4/3/5. Brak „T” na wprost u Pasterza, Truchla, Przema, Owcy |
| trafienie | 1 | brak (dziś: biały błysk + odrzut proceduralny) |
| KO | 2 (padanie, leży z gwiazdkami) | brak |
| radość | 1 (tylko P) | brak |

Razem ~41 klatek na postać (8 dziś). Format źródła: PNG RGBA, postać ~470 px wysokości w kadrze 512×512 (stopy 16 px nad dołem),
po eksporcie atlas 2048×2048 na postać (kafel 256×256 po skali 0,5), kompresja ETC2.
Owca: P34/T34/P/T × (stoi 2, szarża 2, trafienie 1, KO 1) = 24 klatki. Dron Przema: 1 klatka × 2 (śmigła rozmyte) + cień.

### Prompt ChatGPT – nowa klatka postaci (szablon)

Załącz: (1) oryginalny sprite postaci `spr2d_<postać>_0.webp`, (2) szary render pozy z Blendera (jeśli jest).

```
Narysuj JEDNĄ postać do gry mobilnej – [IMIĘ]: [krótki opis wyglądu, np. „wąsaty menel w niebieskim kapeluszu z gwiazdami,
długie kręcone włosy, czerwona chusta, podarty niebieski płaszcz, topór z naklejką uśmiechniętej buźki”].
Zachowaj DOKŁADNIE wygląd, proporcje, kolory i strój z obrazka 1 (to ta sama postać).
Poza i kąt kamery jak na obrazku 2: [WIDOK, np. „przód 3/4 – postać zwrócona w prawo-dół do widza”],
kamera lekko z góry (ok. 30°), rzut bez perspektywy.
Akcja: [STAN, np. „zamach toporem przed ciosem – ciężar na tylnej nodze, topór uniesiony za głową”].
Postać patrzy i atakuje W PRAWO strony obrazka.
Styl: kolorowy cartoon jak w grach mobilnych, gruby ciemnobrązowy kontur (#2B1B10), płaskie kolory z 2 tonami cienia,
światło z lewej-góry, bez gradientów tła.
Format: kwadrat 1024×1024, PRZEZROCZYSTE TŁO (PNG), cała postać w kadrze ze stopami 30 px nad dolną krawędzią,
bez cienia pod stopami, bez napisów, bez ramki.
```

Warianty `[STAN]` do kopiowania:
- stoi, wdech: „swobodna postawa, ciężar na jednej nodze, klatka piersiowa lekko uniesiona, [luźny element] lekko w ruchu”
- ruch: „krok – lewa noga w przód, ramiona w kontrze, ciało lekko pochylone w kierunku marszu”
- atak – zamach: „zapowiedź ciosu, broń cofnięta maksymalnie, ciało skręcone”
- atak – wybrzmienie: „po ciosie, broń wychylona za linię celu, ciało rozciągnięte, luźne elementy jeszcze lecą do przodu”
- trafienie: „dostał cios od przodu – głowa odrzucona do tyłu, oczy zaciśnięte, ciało wygięte, jedna noga w powietrzu”
- KO – padanie: „przewraca się do tyłu, ręce rozrzucone”; KO – leży: „leży na plecach, nad głową krążą gwiazdki i ptaszki, język na wierzchu”
- radość: „podskakuje z pięścią w górze, szeroki uśmiech”

Jak trzymać spójność: jedna rozmowa ChatGPT na postać, w pierwszej wiadomości załączyć sprite i opis; kolejne klatki
„ta sama postać, teraz [stan]”. Jeśli kolor stroju „ucieka” – załączyć ponownie oryginał.
Opcjonalnie arkusz: „4 klatki w poziomym pasie 2048×512, każda w swojej ćwiartce, te same proporcje” – szybciej, ale trudniej o równe kadry.

### Brakujące klatki – priorytet 1 (naprawa kierunków)
- „stoi – przód (na widza)”: Długi, Żyleta, Pasterz, Truchel.
- „atak – tył, na wprost do góry”: Pasterz (kij uniesiony prosto od widza), Truchel (rzut fiolką prosto w górę ekranu),
  Przemo (strzał prosto od widza), Owca (szarża prosto od widza).

### Trellis / Hunyuan3D (obraz → 3D) [3D]
Do czego warto: (a) manekiny pozowe do renderu szkiców, (b) owca i dron jako małe modele do kąta referencyjnego,
(c) rekwizyty starówki do renderu z góry (pachołek, wózek, śmietnik, ławka) – render w stylu toon jako baza dla ChatGPT.
Prompt (obraz wejściowy: czysta ilustracja obiektu na białym tle, widok 3/4):
```
Single object, centered, full view, clean white background, cartoon style, simple shapes, bold colors: [obiekt, np. „zielony
plastikowy kosz na śmieci z pokrywą, na kółkach”]. No shadow on background.
```
Ustawienia: Trellis – *mesh simplify* 0,95, tekstura 1024; Hunyuan3D – tryb „low poly / smart topology”, ≤ 10 tys. trójkątów.
Modele postaci HY3D **[MAMY]** (Wiatrak, Byku, Żyleta, Długi, Truchel, Ciotka, Owca, Przemo, Pasterz – GLB/FBX na komputerze
Piotra w `Documents/HoboFighting3D/HY3D`) – tylko jako referencja kątów, nie do gry.

---

## 2. Plansza i otoczenie

| asset | źródło | uwagi |
|---|---|---|
| Tło: pierzeja kamienic + pub „Pod Kuflem” + ogródek | [GPT] | 1440×1000 (×2), osobno warstwa nieba |
| Bruk wokół planszy | [GPT] lub [CC0] tekstura Poly Haven/ambientCG („cobblestone”) przerobiona na rysunek (posteryzacja + kontur) | kafelkowalny 512×512 |
| Płyty pól (heksy) | [GPT] 3 warianty + wersja „poza strefą” | 256×224, przezroczyste |
| Podświetlenia pól, cele, duch postaci | [KOD] | Polygon2D + shader koloru |
| Taśma straży miejskiej, koguty | [GPT] taśma (pasek kafelkowalny 512×48), kogut 2 klatki | koguty migają w [KOD] |
| Dekoracje 1–17 z `MAPA_STAROWKA.md` | [GPT] każda osobno, 2–4 klatki dla gagów | 256–512 px |
| Beczka, skrzynia | [MAMY] `Game_Assets/02_Plansza/Rekwizyty/beczka.webp`, `skrzynia.webp` (styl pasuje – przy pubie) | krzaki/kwiaty/kamienie/opony z wyspy – nie pasują |
| Łuny latarni/neonu | [KOD] radialny gradient (GradientTexture2D) | addytywnie |

### Prompt – tło
```
Ilustracja tła do pionowej gry mobilnej (widok z góry pod kątem ok. 50°, rzut bez perspektywy zbieżnej).
Wieczór na polskiej starówce: rząd 4 kolorowych kamienic z attykami (ceglasta, pistacjowa, musztardowa, różowa),
na parterze musztardowej kamienicy pub „POD KUFLEM” – drewniany front, ciepło świecące okna, zielono-kremowa markiza w pasy,
różowy neonowy szyld z napisem POD KUFLEM. Przed pubem mały ogródek: 2 czerwone parasole, drewniane stoliki z kuflami.
W lewej kamienicy na 1. piętrze otwarte okno z firanką (puste – babcię dorysujemy osobno). Na pistacjowej kamienicy bilbord
„KEBAB U ZBYCHA” z żarówkami. Nad ulicą przewieszony kabel z parą trampek. Niebo granatowo-fioletowe, pierwsze gwiazdy.
Dół obrazu: pas chodnika i krawężnika, dalej BRUK (drobna kostka) – dolne 40% obrazu wypełnione pustym brukiem bez obiektów.
Styl: kolorowy cartoon do gier mobilnych, gruby ciemnobrązowy kontur, płaskie kolory z 2 tonami cienia, ciepłe światło pubu.
Format pionowy 1024×1536, bez postaci, bez napisów poza szyldem i bilbordem.
```

### Prompt – płyta pola (heks)
```
Jedna sześciokątna kamienna płyta chodnikowa (sześciokąt z wierzchołkiem po lewej i prawej – „flat-top”), widziana z góry
pod kątem (spłaszczona w pionie do 80%), z widocznym grubym bokiem 8% wysokości. Szaro-beżowy piaskowiec, lekkie pęknięcia,
drobny mech w szczelinie, wytarte krawędzie. Styl cartoon, gruby ciemnobrązowy kontur, płaskie kolory, światło z lewej-góry.
PRZEZROCZYSTE TŁO, 512×448, płyta wypełnia kadr. Zrób 3 warianty obok siebie (różne pęknięcia) na jednym obrazie 1536×448.
```

### Prompt – dekoracja (szablon)
```
Jeden obiekt do gry mobilnej, widok z góry pod kątem ok. 50°, rzut bez perspektywy: [OBIEKT + stan, np. „zielony plastikowy
kosz na śmieci z uchyloną pokrywą, spod pokrywy wystają szare kocie uszy i ogon”]. Styl kolorowy cartoon, gruby
ciemnobrązowy kontur (#2B1B10), płaskie kolory z 2 tonami cienia, światło z lewej-góry. PRZEZROCZYSTE TŁO, 1024×1024,
obiekt na środku, podstawa obiektu 40 px nad dolną krawędzią, bez cienia na ziemi, bez napisów.
```
Klatki gagów (dla każdej osobny prompt „ten sam obiekt, teraz …”): kot wyskakuje z syczeniem / babcia w oknie krzyczy z kapciem
w ręce / gołąb: dziobie, zrywa się (skrzydła w górze), leci / śpiący gość: śpi z gazetą, podskakuje zaskoczony / wózek, pachołek
przewrócony / neon z wygasłą literą K / strażnik miejski na hulajnodze z rolką taśmy / barman wychylony z drzwi z kuflem.

---

## 3. UI

| asset | źródło |
|---|---|
| Przyciski, panele, zakładki | [KOD] StyleBoxFlat (kolory z biblii) – zero plików, ostre w każdej skali |
| Logo „HOBO FIGHTING” | [MAMY] `Game_Assets/04_Interfejs_i_tla/ekran_powitalny_logo.jpg` (do wycięcia z tła) lub [GPT] nowe w pionie |
| Portrety | [MAMY] `art_*.webp` (8 postaci) |
| Ikony akcji (ruch, atak, skok, szarża, owca, teleport, kałuża, pistolet, dron) | [GPT] arkusz 3×3 lub [CC0] Kenney „Game Icons” + doklejony kontur |
| Ikony bonusów (6) | [GPT] |
| Koło bonusów | [KOD] |
| Onomatopeje „ŁUP! BAM! CHLAST! DZYŃ! BUM! PSSST!” | [KOD] font Bangers + gwiazdka Polygon2D (lub [GPT] 6 naklejek) |
| Fonty | [MAMY] Anton, Poppins w `godot/assets/fonts/`; Bangers – Google Fonts (OFL) |

### Prompt – ikony akcji
```
Arkusz 9 ikon do gry mobilnej, siatka 3×3 na przezroczystym tle, każda ikona w kwadracie 341×341 px, bez napisów:
1 biegnące buty, 2 pięść w uderzeniu, 3 sylwetka w skoku z łukiem ruchu, 4 głowa byka w szarży z liniami pędu,
5 owca z dzwonkiem, 6 zielony dymek teleportu, 7 rozbita fiolka z zieloną kałużą, 8 pistolet z błyskiem, 9 mały dron quadcopter.
Styl: grube ciemnobrązowe kontury, płaskie kolory, lekki cartoon, czytelne w rozmiarze 64 px, kremowe tło koła pod każdą ikoną.
Format 1024×1024 PNG z przezroczystością.
```

---

## 4. Efekty (VFX)

- **[MAMY]** 15 presetów cząsteczek `Game_Assets/06_Efekty_czasteczkowe/efekty_czasteczkowe.json`
  (hit, shield, dust, land, impact, fan, muzzle, explosion, toxic, wool, teleport, gas, dice, build, ko) – przenieść 1:1 na `CPUParticles2D`
  (parametry: liczba, prędkość, grawitacja, opór, czas życia, rozmiar, kolory od→do).
- **[CC0]** Kenney „Particle Pack” (dym, iskry, gwiazdki, kółka) – tekstury cząstek.
- **[KOD]** smugi ataku (Line2D), hit-stop, wstrząs kamery, błysk sylwetki (shader `COLOR.rgb = mix(…, vec3(1), flash)`).
- [GPT] opcjonalnie: 6 klatek wybuchu „kartonowego” drona, plama trucizny (3 klatki bulgotu), chmura „BÓJKA!”.

---

## 5. Dźwięk

### Już mamy [MAMY] (`godot/assets/audio/`, kopie w `Game_Assets/05_Dzwieki/`)
charge, confirm, crash, drone, heal, hit, jump, knock, ko, levelup, magic, miss, phase, pickup, pistol, poison, punch, select, sheep,
shield, sniper, splash, staff, step, swing, teleport, thrust, win + music_menu, music_battle. To wystarcza na etap 1.

### Do wygenerowania – ElevenLabs Sound Effects [11L]
Ustawienia ogólne: *Duration* jak w tabeli (pole „Set duration”), *Prompt influence* 0,6 (dla gagów 0,4 – więcej humoru),
generować 4 warianty i wybrać 2 (losowanie wariantu w grze = mniej powtarzalności). Eksport MP3 44,1 kHz → w Godot OGG Vorbis (mniejsze).

| plik | czas | prompt (angielski – ElevenLabs SFX rozumie go najlepiej) |
|---|---|---|
| sfx_cios_lekki | 0,5 s | cartoon punch impact, short, punchy, comedic slap with a small thud |
| sfx_cios_ciezki | 0,8 s | heavy cartoon body slam, deep thump with wooden crack, comedic |
| sfx_zamach | 0,4 s | fast whoosh of a swinging axe, cartoon |
| sfx_szarza | 1,5 s | angry bull charging on cobblestones, hooves galloping, snorting, cartoon |
| sfx_zderzenie | 0,8 s | cartoon crash into a wall, cymbal crash and wobbling metal bins |
| sfx_owca_szarza | 1,2 s | sheep running fast on cobblestones with a jingling cow bell, then angry bleat |
| sfx_kaluza | 1,0 s | glass vial shattering followed by bubbling toxic goo, cartoon |
| sfx_dron_bum | 1,2 s | small toy drone diving with a buzzing whine then a comedic cardboard explosion |
| sfx_tarcza | 0,6 s | metal pan blocking a hit, bright clang, cartoon |
| sfx_ko | 1,5 s | cartoon knockout, character falls, birds tweeting and spinning stars chime |
| sfx_golebie | 2,0 s | flock of pigeons suddenly taking off, wings flapping loudly, cooing |
| sfx_okno | 0,8 s | old wooden window slammed open with rattling glass |
| sfx_kot | 1,0 s | angry alley cat hiss and short yowl, trash can lid rattling |
| sfx_butelki | 2,0 s | several empty glass bottles rolling on cobblestones and clinking |
| sfx_kapec | 0,6 s | slipper thrown and hitting cobblestones with a soft slap |
| sfx_wozek | 1,5 s | shopping cart rolling slowly on cobblestones, squeaky wheel |
| sfx_pacholek | 0,8 s | plastic traffic cone falling and rolling, hollow bonk |
| sfx_chrapanie | 3,0 s, pętla | man snoring loudly on a park bench, comedic, loopable |
| sfx_gwizdek | 0,8 s | city guard whistle, two short blasts |
| sfx_kogut | 2,0 s, pętla | small police siren light buzzing with soft electronic blips, loopable |
| sfx_neon | 1,0 s | neon sign buzzing and flickering with electrical zaps |
| sfx_para | 1,0 s | steam bursting from a manhole cover, metal lid clunk |
| sfx_kolo_klik | 0,1 s | single wooden ratchet click of a spinning prize wheel |
| sfx_kolo_koniec | 1,0 s | prize wheel slowing down and stopping, then a happy ding |
| sfx_tlum_hura | 2,5 s | small crowd in a pub cheering and clapping, glasses clinking |
| sfx_tlum_ooo | 1,5 s | small pub crowd going "ooooh" in sympathy after a hard hit |
| amb_starowka | 20 s, pętla | evening old town square ambience, distant muffled pub chatter and laughter, faint jukebox music through walls, pigeons cooing, occasional footsteps on cobblestones, distant tram bell, loopable |

### Głosy – ElevenLabs Text to Speech (model Eleven v3, język polski) [11L]
Głos babci: *Voice Design* – opis: „elderly Polish woman, about 75, shrill, loud, irritated, slight rasp, speaking from an apartment window”.
Ustawienia: Stability 0,3 (więcej ekspresji), Similarity 0,75, Style 0,6. Teksty (osobne pliki, po 3 warianty):
```
[shouting] CISZEJ!
[shouting] CISZEJ TAM! Ludzie śpią!
[angry] Zaraz zadzwonię na straż miejską!
[shouting] Znowu wy?! Ja wam dam!
```
Śpiący gość (głos męski, zachrypnięty, senny): `[sleepy, mumbling] …już idę, mamo…`, `[mumbling] …jeszcze pięć minut…`
Barman: `[cheerful] Kolejka dla zwycięzcy!`
Strażnik miejski: `[stern] Proszę się rozejść! Mandat!`
Okrzyki postaci (opcjonalnie, po 2 na postać, krótkie, max 1 s; głosy z biblioteki lub Voice Design zgodnie z charakterem):
Wiatrak „Na wiatrak!”, Długi „Za daleko? Nie dla mnie!”, Żyleta „Cel namierzony.”, Byku „MUUU-ruuu!”, Ciotka „Spadaj, złotko!”,
Pasterz „Owieczko, bierz go!”, Truchel „Smacznego!”, Przemo „Dron w powietrzu!”.

### Muzyka – ElevenLabs Music [11L]
Ustawienia: długość podana niżej, wersja instrumentalna, eksport MP3 → OGG, pętla przycięta w Audacity (na takcie).
- **Menu (1:30, pętla, 110 BPM):**
  „Instrumental, comedic Polish folk-punk with a small brass band: tuba oom-pah bass, accordion, snare drum, trumpet melody,
  mischievous and cheeky mood like a cartoon about street rascals in an old European town at night. Loopable, no vocals.”
- **Walka (2:00, pętla, 140 BPM):**
  „Instrumental, energetic Balkan-ska brawl music: fast off-beat guitar skank, brass stabs, accordion runs, punchy drums,
  comedic tension, cartoon fight in a pub alley. Builds slightly in the middle, loopable, no vocals.”
- **Wygrana (0:08):** „Short triumphant brass band fanfare, comedic, ends with a cymbal hit.”
- **Przegrana / remis (0:06):** „Short sad trombone wah-wah, comedic, ending.”

### Darmowe biblioteki [CC0]
- **Freesound** – filtr licencji „Creative Commons 0”: kroki na bruku (cobblestone footsteps), gruchanie gołębi, gwar pubu.
- **Kenney** (kenney.nl, CC0): „Impact Sounds”, „Interface Sounds”, „UI Audio” – kliknięcia, przełączniki, krótkie trafienia.
- **Poly Haven / ambientCG** (CC0): tekstury bruku i tynku jako referencja do przerysowania.
- **Quaternius** (CC0): proste modele postaci z animacjami do pozowania szkiców w Blenderze (zamiast Mixamo, jeśli rig HY3D zawiedzie).
- **Mixamo** – darmowe animacje do pozowania manekina (licencja Adobe pozwala na użycie w grach; tylko do szkiców).

---

## 6. Kolejność produkcji (proponowana)

1. Klatki naprawiające kierunki (8 klatek, rozdz. 1 – priorytet 1) → aktualizacja `facing.json`.
2. Tło starówki + płyty pól + taśma strefy (żeby zastąpić wyspę).
3. Idle 2 klatki + trafienie + KO dla 8 postaci i owcy.
4. Dekoracje z gagami: gołębie, babcia, kot, śpiący gość (największy efekt humoru) + ich dźwięki.
5. Ataki 3-klatkowe, ruch, radość.
6. Muzyka i ambient, pozostałe gagi, ikony.

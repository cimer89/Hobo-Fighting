# Porównanie przebiegu: stara wersja webowa (JS) vs Blind Instinct (Godot 3D)

Zrzuty starej wersji: `docs/screens/stara/*.png` (m1 menu, s1–s3 wybór trybu, s4 wybór postaci, s6 VS, s7–s11 rozstawienie, s13–s19 planowanie, s20–s27 przekazanie, rozegranie, podsumowanie; zestawienia plan1.jpg, plan2.jpg, res.jpg).
Zrzuty nowej: `docs/screens/plan3d_*.png`. Zestawienie: `/mnt/user-data/outputs/porownanie_planowania.jpg`.

| Moment | Stara wersja (wzorzec) | Nowa wersja – czego brakuje |
|---|---|---|
| Menu | Ekran tytułowy, wybór trybu (klasyczny / specjalny / testy / bitwa baz / samouczek), profil, ranking, „Dołącz kodem”; potem rodzaj walki (FFA / 2v2 / trening) i „jak gracie” (jeden telefon / pokój online) | Stary wygląd: tekstowe logo w ramce, małe kółka z pixel-artowymi portretami, 3 przyciski. Brak grafiki tytułowej, brak etapów wyboru. |
| Wybór postaci | Pełnoekranowa ilustracja bgart wybranej postaci, odznaka klasy (OBSZAR, ZASIĘG·3 FAZY…), paski Siła/Zasięg/Ruch, opis, „Zobacz akcje”, siatka 8 kafelków z twarzami, „ZAJĘTA”, znacznik P1/P2, przycisk WYBIERAM | Małe kafelki, mała ramka z opisem, tekst o kole bonusów (wyłączone). |
| Po wyborze | Ekran VS z ilustracjami graczy obok siebie, „ROZSTAWIENIE” | Brak. |
| Rozstawienie | Przekaż telefon → dotknij dowolnego pola → postać stoi na polu (podgląd) → „Zatwierdź start” → następny gracz → ekran „Pozycje startowe” z listą i „Zaczynamy planowanie” | Tylko pola na brzegu (stara pozwalała na każde pole – sprawdzić zasadę w JS i przywrócić 1:1), wybór od razu bez zatwierdzenia. |
| Planowanie – panel | Panel gracza: portret + pipsy HP, wskaźnik faz I/II/III (zrobione zielone, bieżąca złota), karteczka z podpowiedzią, duże przyciski Ruch / Atak, „Zatwierdź fazę N”, „← Wróć”, rząd awatarów graczy (bieżący podświetlony) | Zakładki faz z tekstem, małe przyciski, od razu „ZATWIERDŹ PLAN”, brak portretu i HP. |
| Planowanie – plansza | Wybrany cel ruchu ze strzałką „→”, po zatwierdzeniu fazy **postać przesuwa się na planowane pole** i stamtąd planuje się następną fazę; przy ataku postać patrzy w kierunek ataku, pola ataku z liczbami obrażeń; poprzednia faza ataku słabo widoczna | **Nic nie widać**: postać stoi w miejscu, wybrane pole nie jest oznaczone, owca po przywołaniu się nie pojawia, wcześniejsze fazy nie mają znaczników. |
| Plan gotowy | Cały plan na planszy (◉ start, 1/2/3 pozycje, słabe pola ataku z obrażeniami), tekst „Faza I: ruch → … · Faza II: atak płn.-wschód”, „Plan zapisany.”, „Zmień plan” / „Ukryj plan i przekaż telefon” (albo „Podsumowanie” u ostatniego) | Brak ekranu przeglądu planu. |
| Rozegranie | Duży napis „FAZA II” na każdą fazę, podpis bieżącej akcji („Wiatrak rusza się”, „Długi atakuje”), „Pomiń animację” | Lista linii dziennika, ×2 / POMIŃ – brak banera fazy i jednego czytelnego podpisu akcji. |
| Koniec rundy | „KONIEC RUNDY 1”, HP, „zadał 2”, „📜 Dziennik rundy” do rozwinięcia, pasek automatycznego przejścia; ekran „Runda 1: wyniki” z punktami i planem każdego gracza, „Następna runda” | Jest podsumowanie HP, brak dziennika, wyników i planów graczy. |

# Tryb „Mgła” – specyfikacja (decyzja Piotra, 26.12.2026)

Nowy tryb gry. Zasady walki (silnik `Combat.run`) bez zmian – mgła zmienia tylko to, CO gracze widzą
(widok planszy, informacje dla botów). Koło bonusów w wersji mobilnej: WYŁĄCZONE (we wszystkich trybach).

## Zasady widoczności
1. **Start:** po wyborze pól startowych nikt nikogo nie widzi (każdy widzi tylko siebie).
2. **Ujawnienie atakiem:** gdy postać atakuje, w trakcie odtwarzania rundy ujawniane są TYLKO pola, w które
   skierowany był atak (jego pola/zasięg). Kto stoi na tych polach, jest w tym momencie widoczny (np. trafiony).
   Atakujący też jest widoczny w chwili ataku.
3. **Co zostaje widać w planowaniu następnej rundy:** pozycje postaci, które **zaatakowały i potem już się nie ruszyły**
   do końca rundy (stan po ostatniej fazie: po fazie II, u Długiego po fazie III).
   - zaatakował w fazie I, w fazie II się ruszył → **chowa się** (niewidoczny w planowaniu),
   - zaatakował w fazie II (lub I i w II stał/atakował) → **widoczny** na polu, z którego atakował,
   - nikt nie zaatakował → w planowaniu nie widać nikogo (poza sobą).
   Widoczność dotyczy tylko jednej rundy planowania – w kolejnej liczy się znów to, co stało się w ostatniej rundzie.
4. **Każdy zawsze widzi siebie** (i w 2v2 – partnera z drużyny).
5. HP graczy pokazujemy na pasku HUD jak zwykle (bez pozycji).

## Domyślne rozstrzygnięcia przypadków brzegowych (do potwierdzenia przez Piotra)
- „Ruch, który chowa” = własna akcja ruchu (ruch, skok Byka, teleport Truchla). Ruch wymuszony (odrzut, przesunięcie
  Ciotki, unik z Refleksu) NIE chowa – postać widzieli wszyscy; jest widoczna na nowym polu.
- Szarża Byka = atak (ujawnia linię szarży i Byka na końcu szarży).
- Szarża owcy Pasterza / atak drona Przemo: ujawniają pola ataku (i owcę/dron), ale NIE samego Pasterza/Przemo.
- Kałuża Truchla (jego atak): ujawnia pole kałuży i Truchla.
- Trafieni (stojący na ujawnionych polach) widoczni tylko w trakcie odtwarzania, nie w planowaniu (chyba że sami zaatakowali).
- Obrażenia od strefy na końcu rundy: pokazujemy tylko zmianę HP na pasku HUD, nie pozycję.

## Boty w mgle
Boty planują wyłącznie na podstawie tego, co wiedzą: ostatnio widziane pozycje przeciwników (z wiekiem informacji),
a dla niewidocznych – rozkład prawdopodobieństwa pól (np. obszar zasięgu ruchu od ostatniej znanej pozycji).

## Online / hotseat
Hotseat: każdy gracz w swoim planowaniu widzi siebie + to, co ujawnione; odtwarzanie rundy (wspólny ekran) pokazuje tylko
ujawnione informacje. Online: każdy klient widzi tylko swoje + ujawnione (dane przeciwników nie trafiają do widoku).

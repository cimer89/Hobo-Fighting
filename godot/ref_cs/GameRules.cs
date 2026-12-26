// Hobo Fighting – zasady wokół silnika: postacie, strefa, akcje i ich dozwolone pola (jak w wersji przeglądarkowej).
using System.Collections.Generic;
using System.Linq;

namespace Hobo.Core
{
    public class CharInfo
    {
        public string name, shortName, role, desc, hexColor;
        public int[] stats; // atak, zasięg, wytrzymałość (do paska na ekranie wyboru)
    }

    public class ActionDef { public string t, label; public bool disabled; }

    public static class GameRules
    {
        public const int MaxHp = 5;

        public static readonly Dictionary<string, CharInfo> Chars = new Dictionary<string, CharInfo>
        {
            [Ch.Wiatrak] = new CharInfo { name = Ch.Wiatrak, shortName = "Wiatrak", role = "Obszar", hexColor = "#3b6fd4", stats = new[] { 4, 1, 2 }, desc = "Wachlarz 3 pól: środek 2 DMG, boki po 1 DMG." },
            [Ch.Dlugi] = new CharInfo { name = Ch.Dlugi, shortName = "Długi", role = "Zasięg · 3 fazy", hexColor = "#6b8f3e", stats = new[] { 3, 3, 2 }, desc = "Linia 3 pól: 1 – 1 – 2 DMG. Ma 3 fazy w rundzie (trzecia przepada, gdy ktoś go przesunie)." },
            [Ch.Zyleta] = new CharInfo { name = Ch.Zyleta, shortName = "Żyleta", role = "Snajperka", hexColor = "#e0a81c", stats = new[] { 3, 5, 2 }, desc = "Strzał do końca planszy w pierwszą postać: 2 DMG." },
            [Ch.Byku] = new CharInfo { name = Ch.Byku, shortName = "Byku", role = "Szarża", hexColor = "#e07a1a", stats = new[] { 5, 2, 4 }, desc = "Skok o 1 pole albo w miejscu: lądowanie na przeciwniku 3 DMG; dalszy skok (2 pola) 1 DMG. Szarża (faza II): 1 DMG i odrzucenie." },
            [Ch.Ciotka] = new CharInfo { name = Ch.Ciotka, shortName = "Ciotka", role = "Kontrola", hexColor = "#8a4fc7", stats = new[] { 2, 3, 2 }, desc = "Linia 3 pól. Faza I: 2 DMG. Faza II: 1 DMG i przesunięcie trafionego o 1 pole." },
            [Ch.Pasterz] = new CharInfo { name = Ch.Pasterz, shortName = "Pasterz", role = "Przywoływacz", hexColor = "#c8a26b", stats = new[] { 1, 4, 3 }, desc = "Owca: przywołaj, prowadź i szarżuj nią (2 DMG). Owca zasłania przed strzałami." },
            [Ch.Truchel] = new CharInfo { name = Ch.Truchel, shortName = "Truchel", role = "Trucizna", hexColor = "#19b5a5", stats = new[] { 2, 1, 5 }, desc = "Teleport na dowolne pole. Zamiast ataku stawia kałużę trucizny (3 rundy)." },
            [Ch.Przemo] = new CharInfo { name = Ch.Przemo, shortName = "Przemo", role = "Wsparcie", hexColor = "#d9544f", stats = new[] { 2, 5, 2 }, desc = "Pistolet 1 DMG w pierwszą postać. Dron: dwie aktywacje (na raty), trzecia akcja to atak 2 DMG w najbliższą postać." },
        };

        public static readonly string[] DirNames = { "wschód", "płn.-wschód", "płn.-zachód", "zachód", "płd.-zachód", "płd.-wschód" };
        public static readonly string[] PhaseNames = { "I", "II", "III" };

        public static int Phases(string ch) => ch == Ch.Dlugi ? 3 : 2;
        public static int BoardRadius(int players, bool teams) => players == 2 && !teams ? 2 : 3;

        /// Promień strefy w rundzie (−1 HP poza strefą na koniec rundy).
        public static int ZoneR(int round, int br)
        {
            int z = round <= 3 ? 3 : round <= 6 ? 2 : round <= 9 ? 1 : 0;
            return z >= br ? 3 : z;
        }

        public static CombatRules Rules(int round, int br) => new CombatRules { zone = ZoneR(round, br), br = br };

        /// Ile aktywacji drona na początku fazy ph (0–2), licząc wcześniej zaplanowane akcje drona.
        public static int DroneAt(int startCharges, IList<PlanAction> plan, int ph)
        {
            int d = startCharges;
            for (int i = 0; i < ph && i < plan.Count; i++) if (plan[i] != null && plan[i].t == "drone") d = d >= 2 ? 0 : d + 1;
            return d;
        }

        /// Gdzie będzie owca na początku fazy ph (wg planu Pasterza).
        public static Hex? SheepAt(Hex? start, IList<PlanAction> plan, int ph, int br)
        {
            var s = start;
            for (int i = 0; i < ph && i < plan.Count; i++)
            {
                var x = plan[i]; if (x == null) continue;
                if (x.t == "summon" && x.m.HasValue) s = x.m;
                else if (x.t == "smove" && x.m.HasValue && s.HasValue) s = x.m;
                else if (x.t == "atk" && x.d.HasValue && s.HasValue)
                {
                    var cur = s.Value; for (; ; ) { var n = cur + Hex.Dir[x.d.Value]; if (n.Len > br) break; cur = n; }
                    s = cur;
                }
            }
            return s;
        }

        public static Hex PosAt(Hex start, IList<PlanAction> plan, int ph)
        {
            var p = start;
            for (int i = 0; i < ph && i < plan.Count; i++) if (plan[i] != null && plan[i].t == "move" && plan[i].m.HasValue) p = plan[i].m.Value;
            return p;
        }

        public static List<ActionDef> Actions(string ch, int ph, Hex? sheepNow, int droneNow)
        {
            var l = new List<ActionDef>();
            void A(string t, string lab, bool dis = false) => l.Add(new ActionDef { t = t, label = lab, disabled = dis });
            if (ch == Ch.Byku) { A("move", "Skok"); A("atk", "Szarża", ph < 1); }
            else if (ch == Ch.Pasterz) { A("move", "Ruch"); A("smove", "Ruch owcy", !sheepNow.HasValue); A("summon", "Przywołaj owcę", sheepNow.HasValue); A("atk", "Szarża owcy", !sheepNow.HasValue); }
            else if (ch == Ch.Truchel) { A("move", "Teleport"); A("atk", "Kałuża"); }
            else if (ch == Ch.Przemo) { A("move", "Ruch"); A("atk", "Pistolet"); A("drone", droneNow >= 2 ? "Dron: atak (3/3)" : "Dron: aktywuj (" + (droneNow + 1) + "/3)"); }
            else { A("move", "Ruch"); A("atk", "Atak"); }
            return l;
        }

        /// Pola, które gracz może wskazać dla akcji t (puste = akcja bez celu, np. aktywacja drona).
        public static List<Hex> Targets(string ch, string t, Hex from, int ph, Hex? sheepNow, int droneNow, int br)
        {
            var all = Hex.Board(br);
            var nb = Hex.Dir.Select(d => from + d).Where(h => h.Len <= br).ToList();
            switch (t)
            {
                case "move":
                    if (ch == Ch.Truchel) return all;
                    if (ch == Ch.Byku) return all.Where(h => Hex.Dist(h, from) <= 2).ToList();
                    return all.Where(h => Hex.Dist(h, from) <= 1).ToList();
                case "atk":
                    if (ch == Ch.Pasterz) return sheepNow.HasValue ? Hex.Dir.Select(d => sheepNow.Value + d).Where(h => h.Len <= br).ToList() : new List<Hex>();
                    return nb;
                case "smove": return sheepNow.HasValue ? all.Where(h => Hex.Dist(h, sheepNow.Value) <= 1).ToList() : new List<Hex>();
                case "summon": return nb;
                case "drone": return droneNow >= 2 ? all : new List<Hex>();
            }
            return new List<Hex>();
        }

        /// Zamienia wskazane pole na akcję planu.
        public static PlanAction MakeAction(string ch, string t, Hex from, Hex target, Hex? sheepNow)
        {
            if (t == "atk")
            {
                var origin = ch == Ch.Pasterz && sheepNow.HasValue ? sheepNow.Value : from;
                int d = Hex.DirIndex(origin, target);
                return new PlanAction("atk", null, d);
            }
            return new PlanAction(t, target, null);
        }

        public static string ActionText(string ch, PlanAction x, Hex pos)
        {
            if (x == null) return "stoi";
            switch (x.t)
            {
                case "move": return x.m == pos ? (ch == Ch.Byku ? "skok w miejscu" : "zostaje") : (ch == Ch.Byku ? "skok" : ch == Ch.Truchel ? "teleport" : "ruch");
                case "smove": return "ruch owcy";
                case "summon": return "przywołuje owcę";
                case "drone": return x.m.HasValue ? "wysyła drona" : "składa drona";
                case "atk": return (ch == Ch.Byku ? "szarża " : ch == Ch.Pasterz ? "szarża owcy " : ch == Ch.Truchel ? "kałuża " : ch == Ch.Przemo ? "pistolet " : "atak ") + (x.d.HasValue ? DirNames[x.d.Value] : "");
            }
            return x.t;
        }

        public static string TriggerWhy(string w)
        {
            switch (w)
            {
                case Ch.Wiatrak: return "Wiatrak trafił 2+ przeciwników";
                case Ch.Dlugi: return "trafienie na najdalszym polu";
                case Ch.Zyleta: return "trafienie z 4+ heksów";
                case Ch.Byku: return "udana szarża";
                case Ch.Ciotka: return "przesunięcie: kolizja lub strefa";
                case Ch.Pasterz: return "owca trafiła przeciwnika";
                case Ch.Truchel: return "trucizna zraniła przeciwnika";
                case Ch.Przemo: return "trafienie z 4+ heksów lub dronem";
            }
            return w;
        }

        public static readonly string[] BonusNames = { "", "+1 HP", "+1 DMG", "Dodatkowy ruch", "Tarcza", "Wybór 1–4", "Refleks" };
    }
}

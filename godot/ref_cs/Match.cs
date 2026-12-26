// Hobo Fighting – stan partii (tryb klasyczny, FFA lub 2v2): gracze, rundy, bonusy z koła, punktacja.
// Odpowiada logice resolve()/applyRoll()/zapisu stanu na kolejną rundę z wersji przeglądarkowej.
using System;
using System.Collections.Generic;
using System.Linq;

namespace Hobo.Core
{
    public class PlayerState
    {
        public string id, ch, team, name;
        public bool isBot; public string strat = "przewidujący";
        public Hex pos; public int hp = GameRules.MaxHp;
        public bool alive = true;
        public Hex? sheep; public int drone;
        public int bonus; public int bonusRound = -1;   // 0 = brak; 2 +1 DMG, 3 ruch, 4 tarcza, 6 refleks
        public int ptsD, ptsM;
        public int Points => ptsD + ptsM;
        public bool BonusUsable(int round) => bonus != 0 && bonusRound < round;
    }

    /// Decyzje podejmowane po ujawnieniu planów (jak w wersji przeglądarkowej).
    public class Decisions
    {
        public Dictionary<string, Hex> pushes = new Dictionary<string, Hex>(); // Ciotka -> pole przesunięcia
        public Dictionary<string, Hex?> dodges = new Dictionary<string, Hex?>(); // Refleks: pole uniku albo null = zostaje
    }

    public class RoundOutcome
    {
        public CombatResult res;
        public Dictionary<string, int> hpBefore = new Dictionary<string, int>();
        public List<string> rollers = new List<string>();   // kto zdobył rzut kołem (wyzwalacz postaci)
        public List<string> eliminated = new List<string>();
    }

    public class Match
    {
        public List<PlayerState> players = new List<PlayerState>();
        public List<Puddle> puddles = new List<Puddle>();
        public int round = 1, br = 3;
        public bool teams;
        public string seed = "unity";
        public Dictionary<string, PlanAction[]> plans = new Dictionary<string, PlanAction[]>();

        public PlayerState P(string id) => players.Find(p => p.id == id);
        public IEnumerable<PlayerState> Alive => players.Where(p => p.alive);
        public int Zone => GameRules.ZoneR(round, br);

        public static Match Create(IList<(string ch, bool bot, string team, string name)> cfg, string seed)
        {
            var m = new Match { seed = seed };
            m.teams = cfg.Any(c => !string.IsNullOrEmpty(c.team));
            m.br = GameRules.BoardRadius(cfg.Count, m.teams);
            for (int i = 0; i < cfg.Count; i++)
                m.players.Add(new PlayerState { id = "p" + i, ch = cfg[i].ch, isBot = cfg[i].bot, team = string.IsNullOrEmpty(cfg[i].team) ? null : cfg[i].team, name = cfg[i].name });
            return m;
        }

        public List<Puddle> ActivePuddles() => puddles.Where(p => p.r0 < round && round - p.r0 <= 2).ToList();

        public CombatInput BuildInput(Decisions dec)
        {
            var inp = new CombatInput { round = round, seed = seed + ":d:" + round, rules = GameRules.Rules(round, br), puddles = ActivePuddles() };
            foreach (var p in players.Where(p => p.alive))
            {
                bool usable = p.BonusUsable(round);
                Hex? dg = null;
                if (dec != null && dec.dodges.TryGetValue(p.id, out var d)) dg = d;
                inp.fighters.Add(new FighterIn
                {
                    id = p.id, ch = p.ch, pos = p.pos, hp = p.hp, plan = plans.TryGetValue(p.id, out var pl) ? pl : new PlanAction[0],
                    sh = usable && p.bonus == 4, dmgb = usable && p.bonus == 2, dg = dg, sheep = p.sheep, drone = p.drone, tm = teams ? p.team : null
                });
            }
            if (dec != null) foreach (var kv in dec.pushes) inp.pushes[kv.Key] = kv.Value;
            return inp;
        }

        public CombatResult Resolve(Decisions dec) => Combat.Run(BuildInput(dec));

        /// Gracze z Refleksem trafieni w fazie II, którzy mogą uniknąć (decyzja przed ponownym rozpatrzeniem).
        public List<string> DodgeCandidates(CombatResult r, Decisions dec)
        {
            var hitP2 = r.ev.Where(e => e.k == "hit" && e.ph == 1).Select(e => e.id).ToHashSet();
            return players.Where(p => p.alive && p.BonusUsable(round) && p.bonus == 6 && hitP2.Contains(p.id) && !dec.dodges.ContainsKey(p.id)).Select(p => p.id).ToList();
        }

        /// Pole, z którego gracz robi unik (jego pozycja po planowanych ruchach faz I–II).
        public Hex DodgeFrom(string id)
        {
            var p = P(id); var pl = plans.TryGetValue(id, out var x) ? x : new PlanAction[0];
            return GameRules.PosAt(p.pos, pl, Math.Min(2, pl.Length));
        }

        /// Zapisuje wynik rundy w stanie partii i zwraca, kto zdobył rzut.
        public RoundOutcome Apply(CombatResult r, Decisions dec)
        {
            var o = new RoundOutcome { res = r };
            foreach (var p in players) o.hpBefore[p.id] = p.hp;
            foreach (var x in r.fighters)
            {
                var p = P(x.id);
                p.hp = Math.Max(0, x.hp); p.pos = x.pos; p.ptsD += x.pts.d; p.ptsM += x.pts.m;
                if (x.@out || p.hp <= 0) { if (p.alive) o.eliminated.Add(p.id); p.alive = false; }
                p.sheep = r.sheep.TryGetValue(p.id, out var s) ? s : (Hex?)null;
                p.drone = r.droneOn.TryGetValue(p.id, out var d) ? d : 0;
                if (p.BonusUsable(round) && ((p.bonus == 4 && x.shUsed) || (p.bonus == 2 && x.dmgbUsed))) p.bonus = 0;
            }
            if (dec != null) foreach (var kv in dec.dodges) { var p = P(kv.Key); if (kv.Value.HasValue && p.bonus == 6) p.bonus = 0; }
            puddles.AddRange(r.pudNew.Select(q => q.Clone()));
            foreach (var e in r.ev.Where(e => e.k == "trig"))
            {
                var p = P(e.id);
                if (p != null && p.alive && !o.rollers.Contains(p.id)) o.rollers.Add(p.id);
            }
            return o;
        }

        /// Wynik rzutu kołem (1–6; 5 = wybór 1–4 podany jako choice).
        public void ApplyRoll(string id, int v)
        {
            var p = P(id); if (p == null || !p.alive) return;
            if (v == 1) p.hp = Math.Min(GameRules.MaxHp, p.hp + 1);
            else if (v >= 2 && v <= 6 && v != 5) { p.bonus = v; p.bonusRound = round; }
        }

        /// Bonus „Dodatkowy ruch”: przesunięcie o 1 pole po rundzie (zużywa bonus).
        public bool CanExtraMove(string id) { var p = P(id); return p != null && p.alive && p.bonus == 3 && p.bonusRound < round; }
        public void ExtraMove(string id, Hex to) { var p = P(id); p.pos = to; p.bonus = 0; }

        public void NextRound() { round++; plans.Clear(); }

        public bool Over()
        {
            var al = players.Where(p => p.alive).ToList();
            if (teams) return al.Select(p => p.team).Distinct().Count() <= 1;
            return al.Count <= 1 || round > 40;
        }

        public string WinnerText()
        {
            var al = players.Where(p => p.alive).ToList();
            if (teams && al.Count > 0) return "Wygrywa drużyna " + al[0].team;
            if (al.Count == 1) return "Wygrywa " + al[0].name + " (" + al[0].ch + ")";
            return "Remis";
        }
    }
}

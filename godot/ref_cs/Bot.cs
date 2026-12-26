// Hobo Fighting – boty (port dev/bots.js): agresywny, przewidujący, ostrożny, losowy.
using System;
using System.Collections.Generic;
using System.Linq;

namespace Hobo.Core
{
    public static class Bot
    {
        public static readonly string[] Strats = { "agresywny", "przewidujący", "ostrożny", "losowy" };

        static List<(Hex c, double w)> Guess(PlayerState o, string strat, int br)
        {
            if (strat == "agresywny") return new List<(Hex, double)> { (o.pos, 1) };
            var nb = Hex.Dir.Select(d => o.pos + d).Where(h => h.Len <= br).ToList();
            double st = 0.4, each = (1 - st) / Math.Max(1, nb.Count);
            var l = new List<(Hex, double)> { (o.pos, st) }; l.AddRange(nb.Select(c => (c, each))); return l;
        }

        public static PlanAction[] Plan(Match m, PlayerState me, Func<double> rnd)
        {
            int br = m.br; var R = GameRules.Rules(m.round, br); var all = Hex.Board(br);
            var enemies = m.Alive.Where(o => o != me && (!m.teams || o.team != me.team)).ToList();
            T Pick<T>(IList<T> a) => a[(int)Math.Floor(rnd() * a.Count)];
            PlayerState Nearest(Hex from) { PlayerState b = null; int bd = int.MaxValue; foreach (var o in enemies) { int d = Hex.Dist(o.pos, from); if (d < bd) { bd = d; b = o; } } return b; }
            double MoveScore(Hex c, string strat)
            {
                int z = m.Zone; double zp = c.Len > z ? -3 : 0; var e = Nearest(c); int d = e != null ? Hex.Dist(e.pos, c) : 5;
                if (me.ch == Ch.Byku && e != null && e.pos == c) return (strat == "ostrożny" ? 2 : 3.2) + zp;
                if (strat == "ostrożny") return zp + (d >= 2 && d <= 3 ? 0.6 : d < 2 ? -0.8 : 0.2) - c.Len * 0.05;
                return zp - d * 0.35;
            }
            double AtkValue(Hex from, int d, int ph, string strat)
            {
                double v = 0;
                if (me.ch == Ch.Byku)
                {
                    if (ph < 1) return -1; var c = from;
                    for (; ; ) { c = c + Hex.Dir[d]; if (c.Len > br) break; double hit = 0; foreach (var o in enemies) foreach (var (p, w) in Guess(o, strat, br)) if (p == c) hit += w; if (hit > 0) { v += hit; break; } }
                    return v;
                }
                if (me.ch == Ch.Truchel) { var c = from + Hex.Dir[d]; if (c.Len > br) return -1; foreach (var o in enemies) if (Hex.Dist(o.pos, c) <= 1) v += 0.6; return v; }
                var sh = Combat.Shape(me.ch, from, d, ph, R); bool first = me.ch == Ch.Zyleta || me.ch == Ch.Ciotka || me.ch == Ch.Przemo;
                foreach (var o in enemies) foreach (var (p, w) in Guess(o, strat, br))
                    {
                        int k = sh.FindIndex(c => c.c == p);
                        if (k >= 0) { int dm = sh[k].dmg > 0 ? sh[k].dmg : 1; v += w * dm * (first ? Math.Pow(0.85, k) : 1); }
                    }
                return v;
            }

            var pl = new List<PlanAction>(); var from0 = me.pos; var from = from0; string strat0 = me.strat; int dc = me.drone; var sheep = me.sheep;
            for (int ph = 0; ph < GameRules.Phases(me.ch); ph++)
            {
                var opts = new List<(PlanAction a, double v)>();
                var mv = GameRules.Targets(me.ch, "move", from, ph, sheep, dc, br);
                if (strat0 == "losowy")
                {
                    bool atk = rnd() < 0.5 && !(me.ch == Ch.Byku && ph < 1) && me.ch != Ch.Pasterz;
                    if (atk) { pl.Add(new PlanAction("atk", null, (int)Math.Floor(rnd() * 6))); continue; }
                    var m0 = Pick(mv); pl.Add(new PlanAction("move", m0)); from = m0; continue;
                }
                foreach (var c in mv) opts.Add((new PlanAction("move", c), MoveScore(c, strat0)));
                if (me.ch == Ch.Pasterz)
                {
                    if (!sheep.HasValue)
                    {
                        var e = Nearest(from); var nb = Hex.Dir.Select(d => from + d).Where(h => h.Len <= br).ToList();
                        if (nb.Count > 0) { var c = nb.OrderBy(a => e != null ? Hex.Dist(a, e.pos) : 0).First(); opts.Add((new PlanAction("summon", c), 1.2)); }
                    }
                    else for (int d = 0; d < 6; d++)
                        {
                            var c = sheep.Value; double v = 0;
                            for (; ; ) { c = c + Hex.Dir[d]; if (c.Len > br) break; foreach (var o in enemies) foreach (var (p, w) in Guess(o, strat0, br)) if (p == c) v += w; }
                            if (v > 0) opts.Add((new PlanAction("atk", null, d), v));
                        }
                }
                else if (me.ch == Ch.Przemo)
                {
                    if (dc < 2) opts.Add((new PlanAction("drone"), 0.75));
                    else { var e = Nearest(from); if (e != null) opts.Add((new PlanAction("drone", e.pos), 2.2)); }
                }
                if (me.ch != Ch.Pasterz) for (int d = 0; d < 6; d++) { double v = AtkValue(from, d, ph, strat0); if (v > 0) opts.Add((new PlanAction("atk", null, d), v * (strat0 == "ostrożny" ? 0.9 : 1.1))); }
                double top = opts.Max(o => o.v); var best = opts.Where(o => o.v >= top - 1e-9).ToList(); var ch = Pick(best).a;
                if (ch.t == "drone") dc = dc >= 2 ? 0 : dc + 1;
                if (ch.t == "summon") sheep = ch.m;
                pl.Add(ch); if (ch.t == "move") from = ch.m.Value;
            }
            return pl.ToArray();
        }

        /// Ciotka: pole przesunięcia trafionego (najchętniej poza strefę albo na innego gracza).
        public static Hex PushChoice(Match m, Pending pp, CombatResult r, Func<double> rnd)
        {
            int z = m.Zone; var nb = Hex.Dir.Select(d => pp.pos + d).Where(h => h.Len <= m.br).ToList();
            if (nb.Count == 0) return pp.pos;
            double Sc(Hex c) => (c.Len > z ? 2 : 0) + (r.fighters.Any(x => x.id != pp.id && !x.@out && x.pos == c) ? 1.5 : 0) + rnd() * 0.1;
            return nb.OrderByDescending(Sc).First();
        }

        /// Refleks: unik na sąsiednie pole najdalej od przeciwników.
        public static Hex? DodgeChoice(Match m, string id)
        {
            var from = m.DodgeFrom(id); var me = m.P(id);
            var nb = Hex.Dir.Select(d => from + d).Where(h => h.Len <= m.br).ToList();
            if (nb.Count == 0) return null;
            return nb.OrderByDescending(c => m.Alive.Where(o => o != me).Select(o => Hex.Dist(o.pos, c)).DefaultIfEmpty(3).Min() - (c.Len > m.Zone ? 3 : 0)).First();
        }

        /// Wybór na kole przy wyniku 5 (bot bierze +1 DMG, a gdy ma mało HP – +1 HP).
        public static int WheelChoice(PlayerState p) => p.hp <= 2 ? 1 : 2;

        public static Hex ExtraMoveChoice(Match m, string id)
        {
            var p = m.P(id); var nb = Hex.Dir.Select(d => p.pos + d).Where(h => h.Len <= m.br).ToList(); nb.Add(p.pos);
            int z = GameRules.ZoneR(m.round + 1, m.br);
            return nb.OrderBy(c => (c.Len > z ? 10 : 0) + c.Len).First();
        }

        public static Hex StartChoice(Match m, PlayerState p, List<Hex> taken, Func<double> rnd)
        {
            var ring = Hex.Board(m.br).Where(h => h.Len == m.br && !taken.Contains(h)).ToList();
            if (ring.Count == 0) ring = Hex.Board(m.br).Where(h => !taken.Contains(h)).ToList();
            // jak najdalej od już zajętych
            return ring.OrderByDescending(h => (taken.Count == 0 ? 0 : taken.Min(t => Hex.Dist(t, h))) + rnd() * 0.5).First();
        }
    }
}

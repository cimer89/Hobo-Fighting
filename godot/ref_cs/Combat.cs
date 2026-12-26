// Hobo Fighting – silnik walki. Wierny port engine/combat.js (wersja przeglądarkowa, 7.11.2026, zasady D1–D9).
// Funkcja czysta: ten sam stan + plany + ziarno = zawsze identyczny wynik. Zgodność sprawdza test z wektorami z JS.
//
// KOLEJNOŚĆ ROZPATRYWANIA (każda faza I, II, III; faza III tylko gdy działa Długi):
//  1 ruch, 2 przygotowanie (owca, dron), 3 unik (Refleks, faza II), 4 kolizje (lądowanie Byka / ścisk), 5 dron,
//  6 strzał snajperski, 7 kij pasterski, 8 ataki, 9 kałuże, 10 szarża Byka, 11 szarża owcy, 12 manipulacja Ciotki,
//  13 trucizna, 14 eliminacje, 15 anulowanie fazy III Długiego. Na koniec rundy: strefa.
using System;
using System.Collections.Generic;
using System.Linq;

namespace Hobo.Core
{
    public static class Combat
    {
        /// Generator liczb losowych identyczny z JS (FNV-1a + mulberry32).
        public static Func<double> Rng(string str)
        {
            unchecked
            {
                int h = (int)2166136261u;
                foreach (char c in str) { h ^= c; h *= 16777619; }
                uint hu = (uint)h;
                return () =>
                {
                    hu += 0x6D2B79F5u;
                    int t = (int)hu ^ (int)(hu >> 15);
                    t = t * ((int)hu | 1);
                    t ^= t + (t ^ (int)((uint)t >> 7)) * (t | 61);
                    return (uint)(t ^ (int)((uint)t >> 14)) / 4294967296.0;
                };
            }
        }

        public const int SYM = -1; // pole bez liczby obrażeń (szarża Byka, kałuża)

        /// Kształt ataku: pola i obrażenia (tryb Testy ma własne warianty).
        public static List<ShapeCell> Shape(string ch, Hex p, int d, int ph, CombatRules R)
        {
            var o = new List<ShapeCell>();
            var dd = Hex.Dir[d];
            bool IN(Hex h) => h.Len <= R.br;
            void Line(int n, Func<int, int> dm)
            {
                for (int k = 1; k <= n; k++) { var c = p + dd * k; if (!IN(c)) break; o.Add(new ShapeCell(c, dm(k))); }
            }
            void Fan()
            {
                foreach (var (i, v) in new[] { (d, 2), ((d + 1) % 6, 1), ((d + 5) % 6, 1) })
                { var c = p + Hex.Dir[i]; if (IN(c)) o.Add(new ShapeCell(c, v)); }
            }
            if (R.tb)
            {
                if (ch == Ch.Ciotka) { Line(3, k => 2); return o; }
                if (ch == Ch.Wiatrak)
                {
                    Fan();
                    foreach (var c0 in new[] { dd * 2, dd + Hex.Dir[(d + 1) % 6], dd + Hex.Dir[(d + 5) % 6] })
                    { var c = p + c0; if (IN(c)) o.Add(new ShapeCell(c, 1)); }
                    return o;
                }
                if (ch == Ch.Zyleta) { Line(R.zylR, k => k <= R.zyl2 ? 2 : 1); return o; }
                if (ch == Ch.Dlugi) { Line(3, k => k == 1 ? 1 : 2); return o; }
            }
            if (ch == Ch.Wiatrak) Fan();
            else if (ch == Ch.Dlugi) Line(3, k => k == 3 ? 2 : 1);
            else if (ch == Ch.Zyleta) Line(9, k => 2);
            else if (ch == Ch.Ciotka) Line(3, k => ph == 0 ? 2 : 1);
            else if (ch == Ch.Byku) Line(9, k => SYM);
            else if (ch == Ch.Przemo) Line(9, k => 1);
            else if (ch == Ch.Truchel) { var c = p + dd; if (IN(c)) o.Add(new ShapeCell(c, SYM)); }
            return o;
        }

        class SheepS { public int o; public Hex pos; public bool alive = true, doomed, clash; }

        public static CombatResult Run(CombatInput I)
        {
            var R = I.rules; var L = I.fighters; int round = I.round; var pd = I.pushes ?? new Dictionary<string, Hex>(); int zone = R.zone;
            bool IN(Hex h) => h.Len <= R.br;
            var res = new CombatResult();
            var S = L.Select(x => new FighterState
            {
                id = x.id, ch = x.ch, pos = x.pos, hp = x.hp, sh = x.sh, dmgb = x.dmgb, drone = x.drone, tm = string.IsNullOrEmpty(x.tm) ? null : x.tm
            }).ToList();
            res.fighters = S;
            var ev = res.ev; var pend = res.pend;
            var SHP = new List<SheepS>();
            for (int i = 0; i < L.Count; i++) if (L[i].sheep.HasValue) SHP.Add(new SheepS { o = i, pos = L[i].sheep.Value });
            var PU = (I.puddles ?? new List<Puddle>()).Select(p => p.Clone()).ToList(); var pudNew = new List<Puddle>();
            var rnd = Rng(I.seed ?? "");
            bool ally(int i, int j) => i != j && S[i].tm != null && S[i].tm == S[j].tm;
            void trig(string id, string why) => ev.Add(new Ev { k = "trig", id = id, why = why });
            SheepS sheepOf(int i) => SHP.Find(s => s.o == i && s.alive);
            void killSheep(SheepS s) { s.doomed = true; }
            List<int> at(int i, Hex c) { var l = new List<int>(); for (int j = 0; j < S.Count; j++) if (j != i && !ally(i, j) && !S[j].@out && S[j].pos == c) l.Add(j); return l; }
            void useBonus(FighterState x) { if (x.dmgb) { x.dmgb = false; x.dmgbUsed = true; } }

            int ph;
            for (ph = 0; ph < 3; ph++)
            {
                int P = ph;
                PlanAction planOf(int i) => (P == 2 && S[i].ch != Ch.Dlugi) ? null : (L[i].plan != null && L[i].plan.Length > P ? L[i].plan[P] : null);
                var droneAtk = new bool[S.Count]; var act = new bool[S.Count];
                for (int i = 0; i < S.Count; i++)
                {
                    var a = planOf(i);
                    droneAtk[i] = !S[i].@out && a != null && a.t == "drone" && S[i].drone >= 2;
                    act[i] = !S[i].@out && !(P == 2 && S[i].cancel3) && a != null;
                }
                if (P == 2 && !Enumerable.Range(0, S.Count).Any(i => act[i] && S[i].ch == Ch.Dlugi)) break;
                ev.Add(new Ev { k = "phase", ph = P });

                void dmg(int i, int n, string w, int src = -1)
                {
                    if (src >= 0 && ally(src, i)) return;
                    if (S[i].sh && n > 0) { S[i].sh = false; S[i].shUsed = true; n -= 1; S[i].log.Add("F" + (P + 1) + ": tarcza blokuje"); ev.Add(new Ev { k = "shield", id = S[i].id, ph = P }); }
                    if (n <= 0) return;
                    int app = Math.Max(0, Math.Min(n, S[i].hp));
                    S[i].hp -= n; S[i].log.Add("F" + (P + 1) + ": −" + n + " " + w); ev.Add(new Ev { k = "dmg", id = S[i].id, n = n, w = w, ph = P });
                    if (src >= 0 && src != i && app > 0) S[src].pts.d += app;
                }

                // 1 ruch
                var mv = new int[S.Count];
                for (int i = 0; i < S.Count; i++)
                {
                    var x = S[i]; var a = planOf(i);
                    if (x.@out || a == null || a.t != "move" || !a.m.HasValue) continue;
                    var from = x.pos; var to = a.m.Value; bool chg = to != x.pos; bool far = x.ch == Ch.Byku && chg && Hex.Dist(to, from) >= 2; x.pos = to;
                    if (chg || x.ch == Ch.Byku) ev.Add(new Ev { k = "move", id = x.id, from = from, to = to, ph = P, jump = x.ch == Ch.Byku, far = far, tele = x.ch == Ch.Truchel, stay = !chg });
                    mv[i] = far ? 2 : (chg ? 1 : 0);
                }
                // 2 przygotowanie: owca i dron
                for (int i = 0; i < S.Count; i++)
                {
                    var x = S[i]; var a = planOf(i); if (x.@out || a == null) continue;
                    if (a.t == "smove") { var s = sheepOf(i); if (s != null && a.m.HasValue) { var f = s.pos; s.pos = a.m.Value; ev.Add(new Ev { k = "smove", id = x.id, from = f, to = a.m.Value, ph = P }); } }
                    else if (a.t == "summon" && sheepOf(i) == null && a.m.HasValue) { SHP.Add(new SheepS { o = i, pos = a.m.Value }); ev.Add(new Ev { k = "summon", id = x.id, to = a.m.Value, ph = P }); }
                    else if (a.t == "drone" && !droneAtk[i]) { x.drone++; ev.Add(new Ev { k = "droneon", id = x.id, ph = P, n = x.drone }); }
                }
                // 3 unik (Refleks, faza II)
                if (P == 1) for (int i = 0; i < S.Count; i++)
                    {
                        var x = S[i]; var d = L[i].dg;
                        if (!x.@out && d.HasValue) { var from = x.pos; x.pos = d.Value; ev.Add(new Ev { k = "move", id = x.id, from = from, to = d.Value, ph = P, dodge = true }); }
                    }
                // 4 kolizje: lądowanie Byka albo ścisk
                {
                    var keys = new List<Hex>(); var G = new Dictionary<Hex, List<int>>();
                    for (int i = 0; i < S.Count; i++) if (!S[i].@out) { if (!G.ContainsKey(S[i].pos)) { G[S[i].pos] = new List<int>(); keys.Add(S[i].pos); } G[S[i].pos].Add(i); }
                    foreach (var key in keys)
                    {
                        var g = G[key]; if (g.Count < 2) continue;
                        if (P == 2 && !g.Any(i => act[i])) continue;
                        var fj = g.Where(i => S[i].ch == Ch.Byku && (mv[i] >= 1 || (planOf(i) != null && planOf(i).t == "move"))).ToList();
                        if (fj.Count > 0)
                        {
                            int f0 = fj[0];
                            var others = g.Where(i => !fj.Contains(i) && !ally(f0, i)).ToList(); var la = planOf(f0);
                            int lx = ((la != null && la.bd) || S[f0].dmgb) ? 1 : 0;
                            foreach (var i in others) dmg(i, (mv[f0] == 2 ? 1 : 3) + lx, "lądowanie Byka", f0);
                            if (others.Count > 0) useBonus(S[f0]);
                            if (R.tb && R.selfLand && others.Count > 0) foreach (var i in fj) dmg(i, 1, "ścisk");
                            if (others.Count >= 2) S[f0].pts.m += others.Count - 1;
                        }
                        else if (!g.All(i => S[i].tm != null && S[i].tm == S[g[0]].tm)) foreach (var i in g) dmg(i, 1, "ścisk");
                    }
                }
                // 5 dron
                for (int i = 0; i < S.Count; i++)
                {
                    var x = S[i]; var a = planOf(i); if (!droneAtk[i] || x.@out) continue;
                    var to = a.m ?? x.pos; var best = new List<int>(); int bd = int.MaxValue;
                    for (int j = 0; j < S.Count; j++)
                    {
                        if (j == i || S[j].@out || ally(i, j)) continue; int d = Hex.Dist(S[j].pos, to);
                        if (d < bd) { bd = d; best = new List<int> { j }; } else if (d == bd) best.Add(j);
                    }
                    if (best.Count > 1) { int mh = best.Max(j => S[j].hp); best = best.Where(j => S[j].hp == mh).ToList(); }
                    bool draw = best.Count > 1; int tgt = best.Count > 0 ? best[draw ? (int)Math.Floor(rnd() * best.Count) : 0] : -1;
                    x.drone = 0; ev.Add(new Ev { k = "drone", id = x.id, to = to, target = tgt >= 0 ? S[tgt].id : null, targetSet = true, ph = P });
                    if (tgt >= 0) { ev.Add(new Ev { k = "hit", id = S[tgt].id, ph = P }); dmg(tgt, 2 + ((a.bd || x.dmgb) ? 1 : 0), "dron", i); trig(x.id, Ch.Przemo); useBonus(x); }
                }
                // 6 strzał snajperski (faza II, po celowaniu w fazie I)
                for (int i = 0; i < S.Count; i++)
                {
                    var x = S[i]; var a = planOf(i); if (x.@out || a == null || a.t != "snipe" || P != 1) continue;
                    var a0 = L[i].plan.Length > 0 ? L[i].plan[0] : null; if (a0 == null || a0.t != "aim" || !a0.d.HasValue) continue;
                    var dd = Hex.Dir[a0.d.Value]; int extra = (a.bd || x.dmgb) ? 1 : 0; var from = x.pos; var cs = new List<Hex>(); var cur = x.pos; Hex? end = null; var hs = new List<int>();
                    for (; ; )
                    {
                        var n = cur + dd; if (!IN(n)) break; cur = n; cs.Add(cur);
                        var shp = SHP.Find(z => z.alive && !ally(i, z.o) && z.pos == n); if (shp != null) { killSheep(shp); end = cur; break; }
                        var t = at(i, n); if (t.Count > 0) { hs = new List<int> { t[0] }; end = cur; break; }
                    }
                    ev.Add(new Ev { k = "atk", id = x.id, ch = x.ch, ph = P, from = from, cells = cs, end = end ?? cur, hit = hs.Count > 0, line = true, bd = extra > 0, snipe = true });
                    foreach (var j in hs) { ev.Add(new Ev { k = "hit", id = S[j].id, ph = P }); dmg(j, 3 + extra, "strzał snajperski", i); }
                    if (hs.Count > 0) useBonus(x);
                }
                // 7 kij pasterski
                for (int i = 0; i < S.Count; i++)
                {
                    var x = S[i]; var a = planOf(i); if (x.@out || a == null || a.t != "staff" || x.ch != Ch.Pasterz || !a.d.HasValue) continue;
                    var dd = Hex.Dir[a.d.Value]; int extra = (a.bd || x.dmgb) ? 1 : 0; var cs = new List<Hex>(); var hs = new List<int>();
                    for (int k = 1; k <= 2; k++)
                    {
                        var c = x.pos + dd * k; if (!IN(c)) break; cs.Add(c);
                        foreach (var z in SHP) if (z.alive && z.o != i && !ally(i, z.o) && z.pos == c) killSheep(z);
                        for (int j = 0; j < S.Count; j++) if (j != i && !ally(i, j) && !S[j].@out && S[j].pos == c) hs.Add(j);
                    }
                    ev.Add(new Ev { k = "atk", id = x.id, ch = x.ch, ph = P, from = x.pos, cells = cs, end = cs.Count > 0 ? cs[cs.Count - 1] : x.pos, hit = hs.Count > 0, line = false, bd = extra > 0 });
                    foreach (var j in hs) { if (P == 1) ev.Add(new Ev { k = "hit", id = S[j].id, ph = P }); dmg(j, 2 + extra, "kij pasterski", i); }
                    if (hs.Count >= 2) x.pts.m += hs.Count - 1; if (hs.Count > 0) useBonus(x);
                }
                // 8 zwykłe ataki – po kolei wg kolejności graczy
                var pnd = new List<(string by, int t)>();
                for (int i = 0; i < S.Count; i++)
                {
                    var x = S[i]; var a = planOf(i);
                    if (x.@out || a == null || a.t != "atk" || x.ch == Ch.Byku || x.ch == Ch.Pasterz || x.ch == Ch.Truchel || !a.d.HasValue) continue;
                    var cs = Shape(x.ch, x.pos, a.d.Value, P, R);
                    int extra = (a.bd || x.dmgb) ? 1 : 0; var hs = new List<(int j, int v)>(); int hitIdx = -1; bool sheepHit = false;
                    Hex? end = cs.Count > 0 ? cs[x.ch == Ch.Wiatrak ? 0 : cs.Count - 1].c : (Hex?)null;
                    bool first = x.ch == Ch.Zyleta || x.ch == Ch.Ciotka || x.ch == Ch.Przemo;
                    if (first)
                    {
                        for (int k = 0; k < cs.Count; k++)
                        {
                            var shp = SHP.Find(s => s.alive && !ally(i, s.o) && s.pos == cs[k].c);
                            if (shp != null) { killSheep(shp); sheepHit = true; end = cs[k].c; break; }
                            var t = at(i, cs[k].c); if (t.Count > 0) { hs.Add((t[0], cs[k].dmg + extra)); end = cs[k].c; hitIdx = k; break; }
                        }
                    }
                    else
                    {
                        for (int k = 0; k < cs.Count; k++) foreach (var j in at(i, cs[k].c)) { hs.Add((j, cs[k].dmg + extra)); if (hitIdx < 0) hitIdx = k; }
                        foreach (var s in SHP) if (s.alive && !ally(i, s.o) && cs.Any(c => c.c == s.pos)) { killSheep(s); sheepHit = true; }
                    }
                    if (x.ch == Ch.Wiatrak && hs.Count >= 2) trig(x.id, Ch.Wiatrak);
                    if (x.ch == Ch.Dlugi && cs.Count == 3 && at(i, cs[2].c).Count > 0) trig(x.id, Ch.Dlugi);
                    if ((x.ch == Ch.Zyleta || x.ch == Ch.Przemo) && hitIdx >= 3) trig(x.id, x.ch);
                    ev.Add(new Ev { k = "atk", id = x.id, ch = x.ch, ph = P, from = x.pos, cells = cs.Select(c => c.c).ToList(), end = end, hit = hs.Count > 0 || sheepHit, line = x.ch != Ch.Wiatrak, bd = extra > 0 });
                    var uniq = new HashSet<int>(hs.Select(h => h.j));
                    foreach (var (j, v) in hs) { if (P == 1) ev.Add(new Ev { k = "hit", id = S[j].id, ph = P }); dmg(j, v, "atak " + x.ch, i); }
                    if (hs.Count > 0) useBonus(x);
                    if (uniq.Count >= 2) x.pts.m += uniq.Count - 1;
                    if (P == 1 && x.ch == Ch.Ciotka && hs.Count > 0) pnd.Add((x.id, hs[0].j));
                }
                // 9 kałuże Truchla
                for (int i = 0; i < S.Count; i++)
                {
                    var x = S[i]; var a = planOf(i); if (x.@out || a == null || a.t != "atk" || x.ch != Ch.Truchel || !a.d.HasValue) continue;
                    var c = x.pos + Hex.Dir[a.d.Value];
                    if (!IN(c)) { ev.Add(new Ev { k = "puddle", id = x.id, none = true }); continue; }
                    var p = new Puddle { k = c.Key, o = x.id, r0 = round, b = (a.bd || x.dmgb) ? 1 : 0 }; PU.Add(p); pudNew.Add(p); useBonus(x);
                    ev.Add(new Ev { k = "puddle", id = x.id, to = c, b = p.b, ph = P });
                }
                // 10 szarża Byka
                for (int i = 0; i < S.Count; i++)
                {
                    var x = S[i]; var a = planOf(i); if (x.@out || a == null || a.t != "atk" || x.ch != Ch.Byku || !a.d.HasValue) continue;
                    var dd = Hex.Dir[a.d.Value]; int extra = (a.bd || x.dmgb) ? 1 : 0; var from = x.pos; var cur = x.pos; Hex? hitCell = null; int steps = 0; SheepS shCl = null; bool crash = false;
                    for (; ; )
                    {
                        var n = cur + dd; if (!IN(n)) break;
                        if (R.tb && zone < 3 && cur.Len <= zone && n.Len > zone) { crash = true; break; }
                        cur = n; steps++;
                        shCl = SHP.Find(z => z.alive && z.o != i && !ally(i, z.o) && z.pos == n); if (shCl != null) break;
                        if (Enumerable.Range(0, S.Count).Any(j => j != i && !ally(i, j) && !S[j].@out && S[j].pos == n)) { hitCell = cur; break; }
                    }
                    var victims = hitCell.HasValue ? Enumerable.Range(0, S.Count).Where(j => j != i && !ally(i, j) && !S[j].@out && S[j].pos == hitCell.Value).ToList() : new List<int>();
                    ev.Add(new Ev { k = "charge", id = x.id, from = from, to = cur, steps = steps, hit = victims.Count > 0 || shCl != null, dir = a.d, bd = extra > 0, crash = crash });
                    x.pos = cur;
                    if (crash) { ev.Add(new Ev { k = "hit", id = x.id, ph = P }); dmg(i, 1, "ściana strefy"); }
                    if (shCl != null)
                    {
                        killSheep(shCl); var sa = planOf(shCl.o); var po = S[shCl.o];
                        if (sa != null && sa.t == "atk" && po.ch == Ch.Pasterz && sa.d == (a.d + 3) % 6)
                        { shCl.clash = true; int sx = (sa.bd || po.dmgb) ? 1 : 0; ev.Add(new Ev { k = "hit", id = x.id, ph = P }); dmg(i, 2 + sx, "zderzenie z owcą", shCl.o); useBonus(po); }
                    }
                    if (victims.Count > 0)
                    {
                        trig(x.id, Ch.Byku); useBonus(x);
                        foreach (var j in victims) { if (P == 1) ev.Add(new Ev { k = "hit", id = S[j].id, ph = P }); dmg(j, 1 + extra, "szarża Byka", i); }
                        if (victims.Count >= 2) x.pts.m += victims.Count - 1;
                        var n2 = hitCell.Value + dd; var moved = new List<int>();
                        if (IN(n2)) foreach (var j in victims) { var f = S[j].pos; S[j].pos = n2; S[j].moved = true; ev.Add(new Ev { k = "knock", id = S[j].id, from = f, to = n2, ph = P }); moved.Add(j); }
                        if (moved.Count > 0) { var g = Enumerable.Range(0, S.Count).Where(j => !S[j].@out && S[j].pos == n2).ToList(); if (g.Count > 1) foreach (var j in g) dmg(j, 1, "kolizja po odrzuceniu"); }
                    }
                }
                // 11 szarża owcy
                for (int i = 0; i < S.Count; i++)
                {
                    var x = S[i]; var a = planOf(i); if (x.@out || a == null || a.t != "atk" || x.ch != Ch.Pasterz || !a.d.HasValue) continue;
                    var s = sheepOf(i); if (s == null) { ev.Add(new Ev { k = "scharge", id = x.id, none = true }); continue; }
                    if (s.clash) continue;
                    var dd = Hex.Dir[a.d.Value]; int extra = (a.bd || x.dmgb) ? 1 : 0; var from = s.pos; var cur = s.pos; var victims = new List<int>(); int steps = 0;
                    for (; ; )
                    {
                        var n = cur + dd; if (!IN(n)) break;
                        var vs = at(i, n);
                        if (vs.Count > 0) { if (R.pnb) victims.AddRange(vs); else { victims = vs; break; } }
                        cur = n; steps++;
                    }
                    s.pos = cur; ev.Add(new Ev { k = "scharge", id = x.id, from = from, to = cur, steps = steps, hit = victims.Count > 0, dir = a.d });
                    if (victims.Count > 0)
                    {
                        trig(x.id, Ch.Pasterz); useBonus(x);
                        foreach (var j in victims) { if (P == 1) ev.Add(new Ev { k = "hit", id = S[j].id, ph = P }); dmg(j, 2 + extra, "szarża owcy", i); }
                        if (victims.Count >= 2) x.pts.m += victims.Count - 1;
                    }
                }
                // 12 manipulacja Ciotki
                foreach (var p in pnd)
                {
                    var t = S[p.t]; t.moved = true;
                    if (pd.TryGetValue(p.by, out var dest))
                    {
                        var from = t.pos; t.pos = dest; ev.Add(new Ev { k = "push", id = t.id, from = from, to = dest });
                        var g = Enumerable.Range(0, S.Count).Where(j => !S[j].@out && S[j].pos == dest).ToList();
                        if (g.Count > 1) { trig(p.by, Ch.Ciotka); foreach (var j in g) dmg(j, 1, "kolizja po przesunięciu"); }
                        else if (dest.Len > zone) trig(p.by, Ch.Ciotka);
                    }
                    else { pend.Add(new Pending { by = p.by, id = t.id, pos = t.pos }); ev.Add(new Ev { k = "pending", id = t.id, pos = t.pos }); }
                }
                // 13 trucizna z kałuż
                var poisoners = new List<string>();
                foreach (var p in PU)
                {
                    int oi = S.FindIndex(y => y.id == p.o);
                    for (int j = 0; j < S.Count; j++)
                    {
                        var y = S[j]; if (y.@out || y.id == p.o || y.pos.Key != p.k || (oi >= 0 && ally(oi, j))) continue;
                        dmg(j, (p.b != 0 ? 2 : 1) + (R.tb ? 1 : 0), "trucizna", oi);
                        if (!poisoners.Contains(p.o)) poisoners.Add(p.o);
                    }
                }
                foreach (var o in poisoners) trig(o, Ch.Truchel);
                // 14 eliminacje
                foreach (var s in SHP) if (s.alive && s.doomed) { s.alive = false; ev.Add(new Ev { k = "sheephit", id = S[s.o].id, pos = s.pos }); }
                foreach (var x in S) if (!x.@out && x.hp <= 0) { x.@out = true; ev.Add(new Ev { k = "out", id = x.id }); }
                foreach (var s in SHP) if (s.alive && S[s.o].@out) { s.alive = false; ev.Add(new Ev { k = "sheephit", id = S[s.o].id, pos = s.pos }); }
                // 15 anulowanie fazy III Długiego
                if (P == 1) for (int i = 0; i < S.Count; i++)
                    {
                        var x = S[i];
                        if (x.ch == Ch.Dlugi && x.moved && !x.@out && L[i].plan != null && L[i].plan.Length > 2 && L[i].plan[2] != null) { x.cancel3 = true; ev.Add(new Ev { k = "cancel", id = x.id }); }
                    }
            }
            // koniec rundy: strefa
            foreach (var x in S)
            {
                if (x.@out || x.pos.Len <= zone) continue;
                if (x.sh) { x.sh = false; x.shUsed = true; x.log.Add("strefa: tarcza blokuje"); ev.Add(new Ev { k = "shield", id = x.id }); continue; }
                x.hp -= 1; x.log.Add("strefa: −1"); ev.Add(new Ev { k = "dmg", id = x.id, n = 1, w = "strefa", ph = 3 });
                if (x.hp <= 0) { x.@out = true; ev.Add(new Ev { k = "out", id = x.id }); }
            }
            foreach (var s in SHP) if (S[s.o].@out) s.alive = false;
            foreach (var s in SHP) if (s.alive) res.sheep[S[s.o].id] = s.pos;
            foreach (var x in S) if (x.drone != 0 && !x.@out) res.droneOn[x.id] = x.drone;
            res.pudNew = pudNew; res.pudAll = PU;
            return res;
        }
    }
}

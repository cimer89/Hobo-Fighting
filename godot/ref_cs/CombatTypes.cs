// Hobo Fighting – dane wejścia i wyniku silnika walki (odpowiednik obiektów z engine/combat.js).
using System;
using System.Collections.Generic;

namespace Hobo.Core
{
    public static class Ch
    {
        public const string Wiatrak = "Wiatrak", Dlugi = "Długi", Zyleta = "Żyleta", Byku = "Byku", Ciotka = "Ciotka",
            Pasterz = "Pasterz", Truchel = "Truchel", Przemo = "Sierżant Przemo";
        public static readonly string[] All = { Wiatrak, Dlugi, Zyleta, Byku, Ciotka, Pasterz, Truchel, Przemo };
    }

    /// Jedna akcja w fazie: t = move | atk | smove | summon | drone | aim | snipe | staff.
    [Serializable]
    public class PlanAction
    {
        public string t;
        public Hex? m;   // pole docelowe (ruch, owca, dron)
        public int? d;   // kierunek ataku 0..5
        public bool bd;  // zaplanowany bonus +1 DMG
        public PlanAction() { }
        public PlanAction(string t, Hex? m = null, int? d = null) { this.t = t; this.m = m; this.d = d; }
        public PlanAction Clone() => new PlanAction(t, m, d) { bd = bd };
    }

    public class CombatRules
    {
        public bool tb, pnb, selfLand;
        public int zone = 3, br = 3, zylR = 9, zyl2 = 2;
    }

    public class FighterIn
    {
        public string id, ch, tm;
        public Hex pos;
        public int hp = 5;
        public PlanAction[] plan = new PlanAction[0];
        public bool sh, dmgb;
        public int drone;
        public Hex? sheep;
        public Hex? dg;      // unik (Refleks)
    }

    public class Puddle
    {
        public string k, o; public int r0, b;
        public Puddle Clone() => new Puddle { k = k, o = o, r0 = r0, b = b };
    }

    public class CombatInput
    {
        public int round;
        public string seed;
        public CombatRules rules = new CombatRules();
        public List<FighterIn> fighters = new List<FighterIn>();
        public Dictionary<string, Hex> pushes = new Dictionary<string, Hex>();
        public List<Puddle> puddles = new List<Puddle>();
    }

    public class Pts { public int d, m; }

    public class FighterState
    {
        public string id, ch, tm;
        public Hex pos;
        public int hp;
        public List<string> log = new List<string>();
        public bool @out, sh, shUsed, dmgb, dmgbUsed, moved, cancel3;
        public int drone;
        public Pts pts = new Pts();
    }

    /// Zdarzenie dla animacji (pola jak w JS; nieużywane pozostają null).
    public class Ev
    {
        public string k, id, ch, w, why, target;
        public int? ph, n, steps, dir, b;
        public bool? jump, far, tele, stay, dodge, hit, line, bd, snipe, crash, none;
        public Hex? from, to, end, pos;
        public List<Hex> cells;
        public bool targetSet; // dron: target obecny (także null)
    }

    public class Pending { public string by, id; public Hex pos; }

    public class CombatResult
    {
        public List<FighterState> fighters = new List<FighterState>();
        public List<Ev> ev = new List<Ev>();
        public List<Pending> pend = new List<Pending>();
        public Dictionary<string, Hex> sheep = new Dictionary<string, Hex>();
        public Dictionary<string, int> droneOn = new Dictionary<string, int>();
        public List<Puddle> pudNew = new List<Puddle>(), pudAll = new List<Puddle>();
        public FighterState Get(string id) => fighters.Find(f => f.id == id);
    }

    public struct ShapeCell { public Hex c; public int dmg; public ShapeCell(Hex c, int d) { this.c = c; dmg = d; } }
}

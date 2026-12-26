// Hobo Fighting – współrzędne heksagonalne (osiowe q,r), identyczne jak w wersji przeglądarkowej.
using System;
using System.Collections.Generic;

namespace Hobo.Core
{
    [Serializable]
    public struct Hex : IEquatable<Hex>
    {
        public int q, r;
        public Hex(int q, int r) { this.q = q; this.r = r; }

        /// Kierunki: 0 E, 1 NE, 2 NW, 3 W, 4 SW, 5 SE (jak tablica D w JS).
        public static readonly Hex[] Dir = { new Hex(1, 0), new Hex(1, -1), new Hex(0, -1), new Hex(-1, 0), new Hex(-1, 1), new Hex(0, 1) };

        public static Hex operator +(Hex a, Hex b) => new Hex(a.q + b.q, a.r + b.r);
        public static Hex operator -(Hex a, Hex b) => new Hex(a.q - b.q, a.r - b.r);
        public static Hex operator *(Hex a, int k) => new Hex(a.q * k, a.r * k);
        public static bool operator ==(Hex a, Hex b) => a.q == b.q && a.r == b.r;
        public static bool operator !=(Hex a, Hex b) => !(a == b);
        public bool Equals(Hex o) => q == o.q && r == o.r;
        public override bool Equals(object o) => o is Hex h && Equals(h);
        public override int GetHashCode() => q * 397 ^ r;
        public override string ToString() => q + "," + r;
        public string Key => q + "," + r;

        /// Odległość od środka planszy.
        public int Len => Math.Max(Math.Abs(q), Math.Max(Math.Abs(r), Math.Abs(q + r)));
        public static int Dist(Hex a, Hex b) => (a - b).Len;
        public static int DirIndex(Hex from, Hex to)
        {
            var d = to - from;
            for (int i = 0; i < 6; i++) if (Dir[i] == d) return i;
            return -1;
        }

        public static List<Hex> Board(int radius)
        {
            var l = new List<Hex>();
            for (int q = -radius; q <= radius; q++)
                for (int r = -radius; r <= radius; r++)
                    if (new Hex(q, r).Len <= radius) l.Add(new Hex(q, r));
            return l;
        }
    }
}

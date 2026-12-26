# Wspólne narzędzia generatorów grafik planszy (cairo, antyaliasing).
# Styl wg docs/art/BIBLIA_STYLU.md: komiksowy cartoon, gruby brązowy kontur (#2B1B10), płaskie kolory,
# 2 tony cienia z twardą krawędzią, światło z lewej-góry (cień ląduje w prawym-dolnym rogu kształtu).
import math, os, random
import cairocffi as cairo

HERE = os.path.dirname(os.path.abspath(__file__))
SPR = os.path.join(HERE, 'sprites')        # pojedyncze sprite'y (źródło atlasu, do podmiany)
OUT = os.path.abspath(os.path.join(HERE, '..'))   # godot/assets/board/

INK = '#2B1B10'
PAPER = '#F7EEDC'


def rgb(c, a=1.0):
    c = c.lstrip('#')
    return (int(c[0:2], 16) / 255, int(c[2:4], 16) / 255, int(c[4:6], 16) / 255, a)


def mix(c1, c2, k):
    a, b = rgb(c1), rgb(c2)
    return '#%02x%02x%02x' % tuple(int(255 * (a[i] * (1 - k) + b[i] * k)) for i in range(3))


def dark(c, k=0.22):
    return mix(c, '#1a1020', k)


def light(c, k=0.25):
    return mix(c, '#fff6e0', k)


class Art:
    """Płótno cairo z pomocnikami do rysowania kształtów w stylu biblii."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
        self.c = cairo.Context(self.surf)
        self.c.set_line_join(cairo.LINE_JOIN_ROUND)
        self.c.set_line_cap(cairo.LINE_CAP_ROUND)

    # ——— kolor ———
    def src(self, col, a=1.0):
        if isinstance(col, str):
            self.c.set_source_rgba(*rgb(col, a))
        else:
            self.c.set_source_rgba(*col)

    # ——— główny kształt: wypełnienie + 2 tony cienia + kontur ———
    def shape(self, path, fill, sh=None, lw=3.0, shade=0.22, deep=0.38, d1=None, d2=None, outline=True, hi=None, hid=None):
        """path(c) buduje ścieżkę. sh = (dx, dy) przesunięcie światła (domyślnie z lewej-góry, ~12% rozmiaru).
        Cień = kształt minus kształt przesunięty w stronę światła (twarda krawędź, bez gradientu)."""
        c = self.c
        c.save()
        c.new_path(); path(c)
        x0, y0, x1, y1 = c.fill_extents()
        size = max(4.0, min(x1 - x0, y1 - y0))
        if d1 is None:
            d1 = size * 0.16
        if d2 is None:
            d2 = size * 0.06
        c.clip()
        # mocny cień (cała bryła), cień, kolor bazowy – przesunięte w stronę światła
        self.src(dark(fill, deep)); c.paint()
        c.save(); c.translate(-d2, -d2); c.new_path(); path(c); self.src(dark(fill, shade)); c.fill(); c.restore()
        c.save(); c.translate(-d1, -d1 * 0.9); c.new_path(); path(c); self.src(fill); c.fill(); c.restore()
        if hi:  # odblask (wąski, z lewej-góry)
            hd = hid if hid is not None else size * 0.1
            c.save(); c.new_path(); path(c); c.clip()
            c.push_group(); c.new_path(); path(c); self.src(hi); c.fill()
            c.save(); c.set_operator(cairo.OPERATOR_DEST_OUT); c.translate(hd, hd); c.new_path(); path(c); c.set_source_rgba(0, 0, 0, 1); c.fill(); c.restore()
            c.pop_group_to_source(); c.paint(); c.restore()
        c.restore()
        if outline and lw > 0:
            c.save(); c.new_path(); path(c); c.set_line_width(lw); self.src(INK); c.stroke(); c.restore()

    def flat(self, path, fill, lw=3.0, a=1.0):
        c = self.c
        c.save(); c.new_path(); path(c); self.src(fill, a); c.fill_preserve()
        if lw > 0:
            c.set_line_width(lw); self.src(INK); c.stroke()
        else:
            c.new_path()
        c.restore()

    def stroke(self, path, col=INK, lw=2.0, a=1.0):
        c = self.c
        c.save(); c.new_path(); path(c); c.set_line_width(lw); self.src(col, a); c.stroke(); c.restore()

    def fill(self, path, col, a=1.0):
        c = self.c
        c.save(); c.new_path(); path(c); self.src(col, a); c.fill(); c.restore()

    def save(self, name, folder=None):
        folder = folder or SPR
        os.makedirs(folder, exist_ok=True)
        p = os.path.join(folder, name if name.endswith('.png') else name + '.png')
        self.surf.write_to_png(p)
        return p


# ——— ścieżki ———
def rrect(x, y, w, h, r):
    def f(c):
        rr = min(r, w / 2, h / 2)
        c.new_sub_path()
        c.arc(x + w - rr, y + rr, rr, -math.pi / 2, 0)
        c.arc(x + w - rr, y + h - rr, rr, 0, math.pi / 2)
        c.arc(x + rr, y + h - rr, rr, math.pi / 2, math.pi)
        c.arc(x + rr, y + rr, rr, math.pi, 1.5 * math.pi)
        c.close_path()
    return f


def rect(x, y, w, h):
    def f(c):
        c.rectangle(x, y, w, h)
    return f


def ellipse(cx, cy, rx, ry):
    def f(c):
        c.save(); c.translate(cx, cy); c.scale(rx, ry); c.new_sub_path(); c.arc(0, 0, 1, 0, 2 * math.pi); c.restore()
        c.close_path()
    return f


def poly(pts, closed=True):
    def f(c):
        c.move_to(*pts[0])
        for p in pts[1:]:
            c.line_to(*p)
        if closed:
            c.close_path()
    return f


def smooth(pts, closed=True, k=0.5):
    """Gładka krzywa przez punkty (Catmull-Rom → Bézier)."""
    def f(c):
        n = len(pts)
        P = pts + pts[:3] if closed else [pts[0]] + pts + [pts[-1], pts[-1]]
        c.move_to(*P[1] if not closed else P[0])
        rng = range(n) if closed else range(n - 1)
        start = 0 if closed else 1
        if closed:
            c.move_to(*pts[0])
        for i in rng:
            if closed:
                p0, p1, p2, p3 = pts[(i - 1) % n], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
            else:
                p0, p1, p2, p3 = P[i], P[i + 1], P[i + 2], P[i + 3]
            c1 = (p1[0] + (p2[0] - p0[0]) * k / 3, p1[1] + (p2[1] - p0[1]) * k / 3)
            c2 = (p2[0] - (p3[0] - p1[0]) * k / 3, p2[1] - (p3[1] - p1[1]) * k / 3)
            c.curve_to(c1[0], c1[1], c2[0], c2[1], p2[0], p2[1])
        if closed:
            c.close_path()
    return f


def circle(cx, cy, r):
    return ellipse(cx, cy, r, r)


def multi(*paths):
    def f(c):
        for p in paths:
            p(c)
    return f


def hexpts(cx, cy, s, sq, k=1.0, dy=0.0):
    return [(cx + math.cos(i * math.pi / 3) * s * k, cy + math.sin(i * math.pi / 3) * s * k * sq + dy) for i in range(6)]

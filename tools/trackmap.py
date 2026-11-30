"""Makes the track maps: python tools/trackmap.py  ->  src/gen/maps.asm

Reads the five tracks (steps, curve) from src/front.asm and walks each lap:
the heading turns with the curve, straights and bends get a length so that
the lap closes. Each track is turned to lie along the wide map, with room
above and below it. Out comes, per track and for each of the 128 steps, the
position on the map in the panel below the road (in multicolour pixels);
the game draws the map itself from these points."""
import math, os, re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = open(os.path.join(ROOT, "src", "front.asm")).read()
block = src[src.index(".var trackSegs"):src.index(".function curveList")]
tracks = [[int(v) for v in re.findall(r"-?\d+", m)] for m in re.findall(r"List\(\)\.add\((-?\d[^)]*)\)", block)]


def steps(seg):
    used = sum(seg[k] for k in range(0, len(seg) - 2, 2))
    out = []
    for k in range(0, len(seg), 2):
        n = seg[k] if k < len(seg) - 2 else 128 - used
        out += [seg[k + 1]] * n
    return out


def walk(cl, c, sl):
    th = x = y = 0.0
    pts = []
    for k in cl:
        th += k * c
        ln = sl if k == 0 else 1.0
        x += ln * math.cos(th)
        y += ln * math.sin(th)
        pts.append((x, y))
    return pts


def shape(cl):
    c0 = 2 * math.pi / sum(cl)
    best = None
    for i in range(41):
        c = c0 * (0.8 + 0.01 * i)
        for j in range(60):
            sl = 0.3 + 0.05 * j
            p = walk(cl, c, sl)
            e = math.hypot(*p[-1])
            if best is None or e < best[0]:
                best = (e, c, sl)
    pts = walk(cl, best[1], best[2])
    ex, ey = pts[-1]
    n = len(pts)
    # the last point is the start: spread the small gap that is left over the lap
    pts = [(px - ex * (i + 1) / n, py - ey * (i + 1) / n) for i, (px, py) in enumerate(pts)]
    return pts[-1:] + pts[:-1]   # point i = the start of step i


# the map in the panel below the road: MW x MH multicolour pixels (one is
# 2 x 1 screen pixels), a border left for the brush that draws the track
MW, MH = 112, 56
BX, BY = 2, 3                     # brush half width / height (multicolour pixels)
GX, GY = 3, 4                     # empty space left/right and above/below the drawn track
out = ["// made by tools/trackmap.py from the tracks in front.asm: do not edit",
       "// per track and step: the position on the panel map (multicolour pixels)"]
mx_all, my_all = [], []
sw, sh = 2 * (MW - 1 - 2 * (BX + GX)), MH - 1 - 2 * (BY + GY)


def fit(pts):
    """the scale (screen pixels per unit) that fits the box; x counts double"""
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    return min(sw / (max(xs) - min(xs)), sh / (max(ys) - min(ys)))


def turned(pts, a):
    ca, sa = math.cos(a), math.sin(a)
    return [(px * ca - py * sa, px * sa + py * ca) for px, py in pts]


for t, seg in enumerate(tracks):
    pts = shape(steps(seg))
    # turn the track so that it lies along the wide map and fills it best
    best = max(range(0, 180, 2), key=lambda d: fit(turned(pts, math.radians(d))))
    pts = turned(pts, math.radians(best))
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    sc = fit(pts)
    ox = BX + GX + (MW - 1 - 2 * (BX + GX) - (max(xs) - min(xs)) * sc / 2) / 2
    oy = BY + GY + (MH - 1 - 2 * (BY + GY) - (max(ys) - min(ys)) * sc) / 2
    mx_all.append([round(ox + (px - min(xs)) * sc / 2) for px, py in pts])
    my_all.append([round(oy + (py - min(ys)) * sc) for px, py in pts])
    gap = max(max(abs(mx_all[-1][i] - mx_all[-1][i - 1]), abs(my_all[-1][i] - my_all[-1][i - 1])) for i in range(128))
    assert gap <= 2 * BX + 1, f"track {t}: steps {gap} pixels apart"


def rows(name, data):
    out.append(f"{name}:")
    for i in range(0, len(data), 16):
        out.append("        .byte " + ", ".join(str(v) for v in data[i:i + 16]))


rows("mapX", [v for s in mx_all for v in s])
rows("mapY", [v for s in my_all for v in s])
open(os.path.join(ROOT, "src", "gen", "maps.asm"), "w", newline="\n").write("\n".join(out) + "\n")
print("maps for", len(tracks), "tracks")

"""Makes the track maps: python tools/trackmap.py  ->  src/gen/maps.asm

Reads the five tracks (steps, curve) from src/front.asm and walks each lap:
the heading turns with the curve, straights and bends get a length so that
the lap closes. Out come, per track, a hires sprite (24 x 21) with the
outline and for each of the 128 steps the position on the map (in screen
pixels of the map sprite, expanded twice)."""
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


W, H = 22, 19                     # map pixels used (of 24 x 21), 1 pixel border
out = ["// made by tools/trackmap.py from the tracks in front.asm: do not edit",
       "// per track: the map sprite (hires 24 x 21, 63 bytes), then the kart's",
       "// position per step on the map (screen pixels, the sprite expanded twice)"]
spr_all, mx_all, my_all = [], [], []
for t, seg in enumerate(tracks):
    pts = shape(steps(seg))
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    sc = min((W - 1) / (max(xs) - min(xs)), (H - 1) / (max(ys) - min(ys)))
    ox = 1 + (W - 1 - (max(xs) - min(xs)) * sc) / 2
    oy = 1 + (H - 1 - (max(ys) - min(ys)) * sc) / 2
    mp = [(ox + (px - min(xs)) * sc, oy + (py - min(ys)) * sc) for px, py in pts]
    bits = [[0] * 24 for _ in range(21)]
    for i in range(128):
        (x0, y0), (x1, y1) = mp[i], mp[(i + 1) % 128]
        for k in range(9):
            x = round(x0 + (x1 - x0) * k / 8)
            y = round(y0 + (y1 - y0) * k / 8)
            bits[y][x] = 1
    spr = []
    for y in range(21):
        for b in range(3):
            v = 0
            for x in range(8):
                v = v * 2 + bits[y][b * 8 + x]
            spr.append(v)
    spr_all.append(spr)
    mx_all.append([round(2 * x) for x, y in mp])
    my_all.append([round(2 * y) for x, y in mp])


def rows(name, data):
    out.append(f"{name}:")
    for i in range(0, len(data), 16):
        out.append("        .byte " + ", ".join(str(v) for v in data[i:i + 16]))


rows("mapSpr", [v for s in spr_all for v in s])
rows("mapX", [v for s in mx_all for v in s])
rows("mapY", [v for s in my_all for v in s])
open(os.path.join(ROOT, "src", "gen", "maps.asm"), "w", newline="\n").write("\n".join(out) + "\n")
print("maps for", len(tracks), "tracks")

#!/usr/bin/env python3
"""Generate the XX简化归类 icon set (pure Python, no third-party modules)."""
import math, os, struct, zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "Organizer", "layout", "Library", "Application Support", "JBOOrganizer")


def clamp(v, a=0.0, b=1.0):
    return a if v < a else (b if v > b else v)


def smooth_alpha(d, aa=0.006):
    return clamp(0.5 - d / aa)


def sd_round_box(px, py, cx, cy, hx, hy, r):
    dx = abs(px - cx) - (hx - r)
    dy = abs(py - cy) - (hy - r)
    ax = max(dx, 0.0)
    ay = max(dy, 0.0)
    return math.hypot(ax, ay) + min(max(dx, dy), 0.0) - r


def sd_circle(px, py, cx, cy, r):
    return math.hypot(px - cx, py - cy) - r


def gradient(x, y, c0, c1):
    t = clamp((x + y) * 0.5)
    return tuple(c0[i] + (c1[i] - c0[i]) * t for i in range(3))


def blend(dst, src, a):
    return tuple(dst[i] * (1 - a) + src[i] * a for i in range(3))


ROW_CENTERS = (0.365, 0.5, 0.635)
ROW_BAR_LEN = (0.125, 0.150, 0.100)


def glyph_list(x, y):
    """Main icon: white rounded panel + 4-point sparkle."""
    panel = sd_round_box(x, y, 0.5, 0.5, 0.255, 0.285, 0.085)
    star = min(
        sd_round_box(x, y, 0.795, 0.215, 0.072, 0.018, 0.018),
        sd_round_box(x, y, 0.795, 0.215, 0.018, 0.072, 0.018),
    )
    d = min(panel, star)
    if d >= 0.01:
        return None
    return smooth_alpha(d)


def row_mask(x, y):
    mask = 0.0
    for idx, cy in enumerate(ROW_CENTERS):
        sq = sd_round_box(x, y, 0.335, cy, 0.038, 0.038, 0.014)
        bar = sd_round_box(x, y, 0.395 + ROW_BAR_LEN[idx], cy, ROW_BAR_LEN[idx], 0.022, 0.022)
        mask = max(mask, smooth_alpha(sq), smooth_alpha(bar))
    return mask


def glyph_puzzle(x, y):
    """Plugins icon: white puzzle piece."""
    body = sd_round_box(x, y, 0.50, 0.53, 0.225, 0.225, 0.075)
    top = sd_circle(x, y, 0.50, 0.245, 0.108)
    right = sd_circle(x, y, 0.775, 0.53, 0.100)
    left_notch = sd_circle(x, y, 0.265, 0.53, 0.098)
    d = min(body, min(top, right))
    d = max(d, -left_notch)
    if d >= 0.01:
        return None
    return smooth_alpha(d)


def glyph_grid(x, y):
    """Apps icon: 2x2 rounded tiles."""
    best = None
    for cx in (0.355, 0.645):
        for cy in (0.355, 0.645):
            d = sd_round_box(x, y, cx, cy, 0.115, 0.115, 0.042)
            best = d if best is None else min(best, d)
    if best is None or best >= 0.01:
        return None
    return smooth_alpha(best)


def render(size, kind):
    c0, c1 = {
        "main": ((0, 200, 180), (75, 95, 220)),
        "plugins": ((175, 82, 222), (110, 90, 255)),
        "apps": ((10, 132, 255), (64, 200, 255)),
    }[kind]
    ss = 4 if size <= 96 else 2
    m = size * ss
    buf = [[None for _ in range(m)] for _ in range(m)]
    for j in range(m):
        y = (j + 0.5) / m
        for i in range(m):
            x = (i + 0.5) / m
            bg = sd_round_box(x, y, 0.5, 0.5, 0.5, 0.5, 0.235)
            if bg >= 0.01:
                continue
            col = gradient(x, y, c0, c1)
            hl = max(0.0, 1.0 - (x + y) * 1.15)
            col = tuple(min(255.0, max(0.0, col[k] + 255 * 0.08 * hl)) for k in range(3))
            if kind == "main":
                g = glyph_list(x, y)
                if g is not None and g > 0.0:
                    panel = sd_round_box(x, y, 0.5, 0.5, 0.255, 0.285, 0.085)
                    if panel < -0.004:
                        rm = row_mask(x, y)
                        rowcol = gradient(x, y, (0, 150, 150), (70, 85, 200))
                        col = blend((255.0, 255.0, 255.0), rowcol, rm)
                    else:
                        col = blend(col, (255.0, 255.0, 255.0), g)
            elif kind == "plugins":
                g = glyph_puzzle(x, y)
                if g is not None and g > 0.0:
                    col = blend(col, (255.0, 255.0, 255.0), g)
            else:
                g = glyph_grid(x, y)
                if g is not None and g > 0.0:
                    col = blend(col, (255.0, 255.0, 255.0), g)
            buf[j][i] = (col[0], col[1], col[2], smooth_alpha(bg))
    rows = []
    for j in range(size):
        row = []
        for i in range(size):
            r = g = b = a = 0.0
            for dj in range(ss):
                for di in range(ss):
                    c = buf[j * ss + dj][i * ss + di]
                    if c is None:
                        continue
                    r += c[0] * c[3]; g += c[1] * c[3]; b += c[2] * c[3]; a += c[3]
            n = ss * ss
            if a > 0.0001:
                row.append((int(r / a + 0.5), int(g / a + 0.5), int(b / a + 0.5), int(clamp(a / n) * 255 + 0.5)))
            else:
                row.append((0, 0, 0, 0))
        rows.append(row)
    return rows


def write_png(path, rows):
    h = len(rows); w = len(rows[0])
    raw = bytearray()
    for row in rows:
        raw.append(0)
        for (r, g, b, a) in row:
            raw.extend((r, g, b, a))
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def main():
    jobs = [
        ("icon.png", 29, "main"), ("icon@2x.png", 58, "main"), ("icon@3x.png", 87, "main"),
        ("PackageIcon.png", 256, "main"), ("PackageIcon@2x.png", 116, "main"), ("PackageIcon@3x.png", 174, "main"),
        ("Plugins.png", 29, "plugins"), ("Plugins@2x.png", 58, "plugins"), ("Plugins@3x.png", 87, "plugins"),
        ("Apps.png", 29, "apps"), ("Apps@2x.png", 58, "apps"), ("Apps@3x.png", 87, "apps"),
    ]
    for name, size, kind in jobs:
        write_png(os.path.join(ASSETS, name), render(size, kind))
        print("wrote", name, size)
    write_png(os.path.join(ROOT, "luros-icon.png"), render(512, "main"))
    print("wrote luros-icon.png 512")


if __name__ == "__main__":
    main()

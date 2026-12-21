#!/usr/bin/env python3
"""VESPERFALL animated-SVG authoring tool.

Emits 8-frame SVG loops per portal motif (one unique set per biome, no
recycling) plus a hub emblem pulse set. Only polygon/circle primitives are
used (the widest-compatible SVG subset Godot's rasterizer accepts). Frames
are later pre-rasterized by tests/rasterize_svgs.gd into PNG frame sequences;
the .svg files remain the editable source of truth in-repo.

Run: python3 tools/gen_svgs.py [outdir]   (default assets/svg)
"""
import math
import os
import sys

OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/svg"
SIZE = 256
FRAMES = 8


def poly(points, fill, opacity=1.0):
    pts = " ".join("%.1f,%.1f" % (x, y) for x, y in points)
    return '<polygon points="%s" fill="%s" fill-opacity="%.2f"/>' % (pts, fill, opacity)


def circle(cx, cy, r, fill, opacity=1.0):
    return '<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s" fill-opacity="%.2f"/>' % (
        cx, cy, r, fill, opacity)


def ring_dots(cx, cy, radius, count, dot_r, phase, fill, opacity=0.9):
    out = []
    for i in range(count):
        a = phase + i * math.tau / count
        out.append(circle(cx + math.cos(a) * radius, cy + math.sin(a) * radius,
                          dot_r, fill, opacity))
    return "".join(out)


def strip(points_a, points_b, fill, opacity=1.0):
    """Quad-strip polygon between two sampled curves (stroke-as-fill)."""
    pts = list(points_a) + list(reversed(points_b))
    return poly(pts, fill, opacity)


def curve(f, t0, t1, steps, width_fn, offset=(0, 0)):
    a, b = [], []
    for i in range(steps + 1):
        t = t0 + (t1 - t0) * i / steps
        x, y = f(t)
        w = width_fn(t)
        dx, dy = f(t + 0.01)
        nx, ny = -(dy - y), (dx - x)
        ln = math.hypot(nx, ny) or 1.0
        nx, ny = nx / ln * w, ny / ln * w
        a.append((x + nx + offset[0], y + ny + offset[1]))
        b.append((x - nx + offset[0], y - ny + offset[1]))
    return a, b


def svg_doc(shapes):
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" '
            'viewBox="0 0 %d %d">%s</svg>' % (SIZE, SIZE, SIZE, SIZE, "".join(shapes)))


# ---------------------------------------------------------------- motifs

def motif_orchard(frame):
    p = frame / FRAMES
    sh = [circle(128, 128, 118, "#06201d")]
    for k in range(3):  # expanding ripples
        r = 30 + ((p * 90) + k * 30) % 90
        op = max(0.0, 0.8 - r / 110.0)
        sh.append(ring_dots(128, 128, r, 26, 3.2, p * math.tau, "#39e6c2", op))
    for k in range(6):  # drooping tendrils swaying with phase
        base = k * math.tau / 6 + p * 0.5
        f = lambda t, b=base: (128 + math.cos(b) * (40 + t * 70) +
                               math.sin(t * 6 + p * math.tau) * 10 * t,
                               128 + math.sin(b) * (40 + t * 70) + t * t * 26)
        a, b = curve(f, 0.15, 1.0, 8, lambda t: 3.5 * (1 - t) + 0.6)
        sh.append(strip(a, b, "#9fd437", 0.55))
        sh.append(circle(*f(1.0), 4.0, "#e8f26a", 0.9))
    return svg_doc(sh)


def motif_archive(frame):
    p = frame / FRAMES
    sh = [circle(128, 128, 118, "#160a04")]
    for k in range(7):  # tumbling pages orbiting the furnace eye
        a = p * math.tau + k * math.tau / 7
        r = 62 + math.sin(p * math.tau + k) * 10
        cx, cy = 128 + math.cos(a) * r, 128 + math.sin(a) * r
        rot = a + p * math.tau
        w, h = 16, 22
        corners = []
        for ux, uy in ((-w, -h), (w, -h), (w, h), (-w, h)):
            rx = ux * math.cos(rot) - uy * math.sin(rot)
            ry = ux * math.sin(rot) + uy * math.cos(rot)
            corners.append((cx + rx, cy + ry))
        sh.append(poly(corners, "#e8dcc0", 0.85))
    sh.append(ring_dots(128, 128, 34, 18, 4.5, -p * math.tau, "#ff7a1e", 0.95))
    sh.append(circle(128, 128, 16 + math.sin(p * math.tau) * 4, "#ffd23e", 0.95))
    for k in range(10):  # ember sparks rising
        a = k * 2.4 + p * 1.2
        sh.append(circle(60 + (k * 37) % 140, (200 - ((p * 160) + k * 23) % 160),
                         2.2, "#ff9a3c", 0.7))
    return svg_doc(sh)


def motif_tundra(frame):
    p = frame / FRAMES
    sh = [circle(128, 128, 118, "#0a1622")]
    for k in range(6):  # rotating prism shards refracting a beam
        a = p * math.tau / 3 + k * math.tau / 6
        cx, cy = 128 + math.cos(a) * 58, 128 + math.sin(a) * 58
        tip = (cx + math.cos(a) * 26, cy + math.sin(a) * 26)
        left = (cx + math.cos(a + 2.4) * 18, cy + math.sin(a + 2.4) * 18)
        right = (cx + math.cos(a - 2.4) * 18, cy + math.sin(a - 2.4) * 18)
        sh.append(poly([tip, left, right], "#bfe9ff", 0.75))
    sh.append(ring_dots(128, 128, 88, 30, 2.6, p * math.tau * 0.5, "#e8fbff", 0.6))
    sh.append(poly([(128, 40), (150, 128), (128, 216), (106, 128)],
                   "#7fd4ff", 0.5 + 0.3 * math.sin(p * math.tau)))
    return svg_doc(sh)


def motif_vineyard(frame):
    p = frame / FRAMES
    sh = [circle(128, 128, 118, "#16060c")]
    # harvest moon waxing/waning with phase
    sh.append(circle(128, 92, 34, "#f2e6d8", 0.9))
    bite = circle(128 + math.cos(p * math.tau) * 26, 92 - math.sin(p * math.tau) * 8,
                  30, "#16060c", 0.95)
    sh.append(bite)
    for k in range(8):  # vines creeping inward, leaves sprouting by phase
        a = k * math.tau / 8
        reach = 40 + ((p * 60) + k * 7) % 60
        f = lambda t, b=a: (128 - math.cos(b) * (110 - t * (110 - reach)),
                            128 - math.sin(b) * (110 - t * (110 - reach)))
        pts_a, pts_b = curve(f, 0.0, 1.0, 7, lambda t: 3.0 * (1 - t) + 0.8)
        sh.append(strip(pts_a, pts_b, "#7a2440", 0.8))
        for li in range(3):
            lx, ly = f(0.3 + li * 0.25)
            if (p * 8 + li + k) % 3 < 1.6:
                sh.append(circle(lx, ly, 4.5, "#b83a5e", 0.9))
    return svg_doc(sh)


def motif_crown(frame):
    p = frame / FRAMES
    sh = [circle(128, 128, 118, "#0b0614")]
    for k in range(9):  # gravity cracks widening with phase, gold bleed
        a = k * math.tau / 9 + 0.3
        w = 2 + ((p * 10) + k) % 9
        f = lambda t, b=a: (128 + math.cos(b + math.sin(t * 5) * 0.4) * (t * 112),
                            128 + math.sin(b + math.sin(t * 5) * 0.4) * (t * 112))
        pts_a, pts_b = curve(f, 0.1, 1.0, 6, lambda t: w * (1 - t * 0.7))
        sh.append(strip(pts_a, pts_b, "#ffd76a", 0.85))
    sh.append(ring_dots(128, 128, 46 + math.sin(p * math.tau) * 8, 22, 3.0,
                        -p * math.tau, "#b06cff", 0.8))
    sh.append(circle(128, 128, 12, "#f4e9ff", 0.9))
    return svg_doc(sh)


def motif_hub(frame):
    p = frame / FRAMES
    sh = [circle(128, 128, 118, "#141020")]
    for k in range(5):  # lantern flame licks flickering per frame
        a = -math.pi / 2 + (k - 2) * 0.5
        h = 60 + math.sin(p * math.tau + k * 1.7) * 14
        f = lambda t, b=a, hh=h: (128 + math.cos(b + math.pi / 2) * t * 46,
                                  190 - t * hh)
        pts_a, pts_b = curve(f, 0.0, 1.0, 8, lambda t: 7 * (1 - t) + 1.0)
        col = "#ffb347" if k % 2 == 0 else "#ffd98a"
        sh.append(strip(pts_a, pts_b, col, 0.85))
    sh.append(ring_dots(128, 128, 96, 24, 3.4, p * math.tau * 0.25, "#ffcf7d", 0.5))
    sh.append(circle(128, 128, 20 + math.sin(p * math.tau) * 3, "#fff98a", 0.6))
    return svg_doc(sh)


MOTIFS = {
    "swirl_orchard": motif_orchard,
    "swirl_archive": motif_archive,
    "swirl_tundra": motif_tundra,
    "swirl_vineyard": motif_vineyard,
    "swirl_crown": motif_crown,
    "swirl_hub": motif_hub,
}


def main():
    os.makedirs(OUT, exist_ok=True)
    count = 0
    for name, fn in MOTIFS.items():
        d = os.path.join(OUT, name)
        os.makedirs(d, exist_ok=True)
        for frame in range(FRAMES):
            path = os.path.join(d, "%s_f%02d.svg" % (name, frame))
            with open(path, "w") as f:
                f.write(fn(frame))
            count += 1
    print("wrote %d svg frames across %d motifs" % (count, len(MOTIFS)))


if __name__ == "__main__":
    main()
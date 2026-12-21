#!/usr/bin/env python3
"""VESPERFALL procedural texture generator — per-biome sets, zero recycling.

Every area of Veyra gets its own texture set with a dedicated palette and
biome features (USER DIRECTIVE 2026-12-21: each area is its own biome; no
texture may be shared between areas). The algorithm below is shared; the
OUTPUT ASSETS are unique per biome.

Run: python3 tools/gen_textures.py [outdir]   (default assets/textures)
Deterministic: fixed seeds per biome.
"""
import math
import os
import random
import struct
import sys
import zlib

OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/textures"


# ---------------------------------------------------------------- plumbing

def write_png(path, w, h, rgba):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        row = y * w * 4
        raw += rgba[row:row + w * 4]
    comp = zlib.compress(bytes(raw), 6)

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", comp)
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)
    print("wrote", path)


def make_noise(w, h, cells, seed):
    rnd = random.Random(seed)
    lat = [[rnd.random() for _ in range(cells)] for _ in range(cells)]

    def at(x, y):
        return lat[y % cells][x % cells]

    out = [0.0] * (w * h)
    for py in range(h):
        fy = py / h * cells
        y0 = int(fy)
        ty = fy - y0
        ty = ty * ty * (3 - 2 * ty)
        y1 = (y0 + 1) % cells
        for px in range(w):
            fx = px / w * cells
            x0 = int(fx)
            tx = fx - x0
            tx = tx * tx * (3 - 2 * tx)
            x1 = (x0 + 1) % cells
            a = at(x0, y0) + (at(x1, y0) - at(x0, y0)) * tx
            b = at(x0, y1) + (at(x1, y1) - at(x0, y1)) * tx
            out[py * w + px] = a + (b - a) * ty
    return out


def fbm(w, h, base_cells, octaves, seed):
    acc = [0.0] * (w * h)
    amp = 1.0
    total = 0.0
    cells = base_cells
    for o in range(octaves):
        n = make_noise(w, h, cells, seed + o * 101)
        for i in range(w * h):
            acc[i] += n[i] * amp
        total += amp
        amp *= 0.5
        cells *= 2
    return [v / total for v in acc]


def clamp01(v):
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


def mix(a, b, t):
    return a + (b - a) * t


def set_px(rgba, i, r, g, b, a=255):
    j = i * 4
    rgba[j] = int(clamp01(r) * 255)
    rgba[j + 1] = int(clamp01(g) * 255)
    rgba[j + 2] = int(clamp01(b) * 255)
    rgba[j + 3] = a


# ---------------------------------------------------------------- biome palettes

BIOMES = {
    # hub: lantern amber vs twilight stone
    "hub":     {"stone": (0.46, 0.43, 0.38), "mortar": 0.40, "wood": (0.44, 0.31, 0.19),
                "accent": (1.0, 0.78, 0.40), "cloth": (0.42, 0.36, 0.34), "feature": "soot"},
    # orchard: teal rot + sickly bioluminescence
    "orchard": {"stone": (0.32, 0.40, 0.34), "mortar": 0.34, "wood": (0.30, 0.27, 0.14),
                "accent": (0.62, 0.85, 0.28), "cloth": (0.30, 0.36, 0.30), "feature": "moss"},
    # archive: molten orange + ink black + parchment cream
    "archive": {"stone": (0.20, 0.15, 0.14), "mortar": 0.22, "wood": (0.26, 0.16, 0.10),
                "accent": (1.0, 0.45, 0.12), "cloth": (0.82, 0.74, 0.58), "feature": "ember"},
    # tundra: cold cyan + pale blue + white salt
    "tundra":  {"stone": (0.72, 0.80, 0.86), "mortar": 0.62, "wood": (0.42, 0.44, 0.48),
                "accent": (0.55, 0.85, 1.0), "cloth": (0.78, 0.84, 0.90), "feature": "frost"},
    # vineyard: deep crimson + bruise purple + bone ivory
    "vineyard": {"stone": (0.60, 0.54, 0.46), "mortar": 0.44, "wood": (0.34, 0.20, 0.22),
                "accent": (0.62, 0.12, 0.20), "cloth": (0.40, 0.26, 0.42), "feature": "bone"},
    # crown: void violet + gold fractures
    "crown":   {"stone": (0.22, 0.18, 0.30), "mortar": 0.20, "wood": (0.24, 0.18, 0.26),
                "accent": (1.0, 0.78, 0.25), "cloth": (0.30, 0.24, 0.40), "feature": "gold"},
}


# ---------------------------------------------------------------- pattern kernels

def blocks(w, h, pal, seed, jitter_cells=4, courses=6, bond=True):
    """Cut-block masonry in the biome palette with worn bevels and cracks."""
    rnd = random.Random(seed)
    n = make_noise(w, h, 8, seed + 1)
    grain = make_noise(w, h, 96, seed + 9)
    veins = make_noise(w, h, 24, seed + 13)
    cell = w // jitter_cells
    bw, bh = w // 4, h // courses
    shade = [[0.82 + rnd.random() * 0.32 for _ in range(4)] for _ in range(courses)]
    sr, sg, sb = pal["stone"]
    rgba = bytearray(w * h * 4)
    for y in range(h):
        row = min(y * courses // h, courses - 1)
        off = (bw // 2) if (bond and row % 2) else 0
        for x in range(w):
            col = ((x + off) // bw) % 4
            lx = (x + off) % bw
            ly = y % bh
            edge = min(lx, bw - lx, ly, bh - ly)
            base = shade[row][col]
            v = 0.38 * base + n[y * w + x] * 0.13 + (grain[y * w + x] - 0.5) * 0.12
            if edge < 2.5:
                v *= pal["mortar"]
            elif edge < 6.0:
                v = v * 0.84 + 0.05
            if abs(veins[y * w + x] - 0.5) < 0.012:
                v *= 0.62
            set_px(rgba, y * w + x, v * sr / 0.4, v * sg / 0.4, v * sb / 0.4)
    return rgba


def planks(w, h, pal, seed):
    rnd = random.Random(seed)
    n = fbm(w, h, 16, 3, seed + 1)
    pw = w // 4
    shade = [0.8 + rnd.random() * 0.4 for _ in range(4)]
    wr, wg, wb = pal["wood"]
    rgba = bytearray(w * h * 4)
    for y in range(h):
        for x in range(w):
            col = x // pw
            lx = x % pw
            grain = math.sin((y * 0.35) + n[y * w + x] * 9.0 + col * 2.1) * 0.5 + 0.5
            v = 0.32 * shade[col] + grain * 0.10 + n[y * w + x] * 0.08
            if lx < 2 or lx > pw - 3:
                v *= 0.45
            elif lx < 5 or lx > pw - 6:
                v *= 0.85
            set_px(rgba, y * w + x, v * wr / 0.35, v * wg / 0.35, v * wb / 0.35)
    return rgba


def cloth(w, h, pal, seed):
    n = fbm(w, h, 8, 3, seed)
    cr, cg, cb = pal["cloth"]
    rgba = bytearray(w * h * 4)
    for y in range(h):
        for x in range(w):
            weave = ((x // 2 + y // 2) % 2) * 0.05
            thread = (math.sin(x * 1.7) + math.sin(y * 1.9)) * 0.02
            v = 0.42 + n[y * w + x] * 0.16 + weave + thread
            set_px(rgba, y * w + x, v * cr / 0.4, v * cg / 0.4, v * cb / 0.4)
    return rgba


def organic(w, h, pal, seed):
    n = fbm(w, h, 10, 4, seed)
    dots = make_noise(w, h, 20, seed + 3)
    ar, ag, ab = pal["accent"]
    sr, sg, sb = pal["stone"]
    rgba = bytearray(w * h * 4)
    for i in range(w * h):
        v = n[i]
        r, g, b = sr * 0.5 + v * 0.12, sg * 0.5 + v * 0.16, sb * 0.5 + v * 0.06
        d = clamp01((dots[i] - 0.70) * 4.0)
        r = mix(r, ar, d)
        g = mix(g, ag, d)
        b = mix(b, ab, d)
        set_px(rgba, i, r, g, b)
    return rgba


def feature_overlay(rgba, w, h, pal, seed):
    """Biome-unique surface events painted over the base pattern."""
    f = pal["feature"]
    grain = make_noise(w, h, 64, seed + 31)
    veins = make_noise(w, h, 20, seed + 37)
    ar, ag, ab = pal["accent"]
    if f == "moss":
        moss = fbm(w, h, 6, 3, seed + 50)
        drip = make_noise(w, h, 24, seed + 70)
        for i in range(w * h):
            j = i * 4
            speck = (grain[i] - 0.5) * 0.25
            m = clamp01((moss[i] - 0.55 + speck) * 3.0)
            m = clamp01(m + clamp01((drip[i] - 0.62) * 2.0) * 0.4)
            rgba[j] = int(clamp01(rgba[j] / 255 + (0.10 - rgba[j] / 255) * m) * 255)
            rgba[j + 1] = int(clamp01(rgba[j + 1] / 255 + (0.30 - rgba[j + 1] / 255) * m) * 255)
            rgba[j + 2] = int(clamp01(rgba[j + 2] / 255 + (0.08 - rgba[j + 2] / 255) * m) * 255)
    elif f == "ember":
        for i in range(w * h):
            v = abs(veins[i] - 0.5)
            if v < 0.03:
                j = i * 4
                t = (0.03 - v) / 0.03
                rgba[j] = min(255, rgba[j] + int(180 * t))
                rgba[j + 1] = min(255, rgba[j + 1] + int(70 * t))
                rgba[j + 2] = min(255, rgba[j + 2] + int(10 * t))
    elif f == "frost":
        for i in range(w * h):
            if grain[i] > 0.86:  # salt crystal facets
                j = i * 4
                rgba[j] = min(255, rgba[j] + 90)
                rgba[j + 1] = min(255, rgba[j + 1] + 100)
                rgba[j + 2] = min(255, rgba[j + 2] + 110)
            elif grain[i] > 0.80:
                j = i * 4
                for k in range(3):
                    rgba[j + k] = min(255, rgba[j + k] + 40)
    elif f == "bone":
        for y in range(h):  # horizontal rib striations + wine stains
            stripe = math.sin(y * 0.35) * 0.5 + 0.5
            if stripe > 0.93:
                for x in range(w):
                    j = (y * w + x) * 4
                    for k in range(3):
                        rgba[j + k] = min(255, int(rgba[j + k] * 1.25) + 12)
        stain = fbm(w, h, 5, 3, seed + 61)
        for i in range(w * h):
            s = clamp01((stain[i] - 0.68) * 3.5)
            if s > 0:
                j = i * 4
                rgba[j] = int(mix(rgba[j] / 255, 0.45, s) * 255)
                rgba[j + 1] = int(mix(rgba[j + 1] / 255, 0.10, s) * 255)
                rgba[j + 2] = int(mix(rgba[j + 2] / 255, 0.14, s) * 255)
    elif f == "gold":
        for i in range(w * h):
            v = abs(veins[i] - 0.5)
            if v < 0.025:
                j = i * 4
                t = (0.025 - v) / 0.025
                rgba[j] = min(255, rgba[j] + int(230 * t))
                rgba[j + 1] = min(255, rgba[j + 1] + int(170 * t))
                rgba[j + 2] = min(255, rgba[j + 2] + int(40 * t))
            elif grain[i] > 0.93:  # void star specks
                j = i * 4
                for k in range(3):
                    rgba[j + k] = min(255, rgba[j + k] + 70)
    elif f == "soot":
        for y in range(h):
            band = y / h
            if band < 0.25:
                for x in range(w):
                    i = y * w + x
                    j = i * 4
                    t = (0.25 - band) * grain[i] * 0.8
                    for k in range(3):
                        rgba[j + k] = int(rgba[j + k] * (1 - t))
    return rgba


def sigil(w, h, seed):
    """Per-realm rune-ring mask (red channel = glow mask). Unique seed per realm."""
    rnd = random.Random(seed)
    cx = cy = w // 2
    rgba = bytearray(w * h * 4)
    runes = []
    for _ in range(10):
        ang = rnd.random() * math.tau
        rad = w * (0.26 + rnd.random() * 0.16)
        runes.append((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad,
                      6 + rnd.random() * 9))
    rings = 2 + seed % 3
    for y in range(h):
        for x in range(w):
            dx, dy = x - cx, y - cy
            r = math.hypot(dx, dy)
            ang = math.atan2(dy, dx)
            v = 0.06
            for k in range(rings):
                rr = w * (0.2 + 0.12 * k)
                if abs(r - rr) < (5 if k else 3):
                    v = 0.95
            spokes = abs(math.sin(ang * (4 + seed % 5)))
            if r < w * 0.46 and spokes > 0.95:
                v = max(v, 0.7)
            for rx, ry, rl in runes:
                if math.hypot(x - rx, y - ry) < rl * 0.8:
                    v = max(v, 0.9)
            v += (math.sin(x * 0.9 + seed) * math.sin(y * 1.1)) * 0.03
            set_px(rgba, y * w + x, v, v, v)
    return rgba


def main():
    os.makedirs(OUT, exist_ok=True)
    # Fixed per-biome seeds (python hash() is salted per process — never use it).
    biome_seeds = {"hub": 7, "orchard": 101, "archive": 211, "tundra": 307,
                   "vineyard": 409, "crown": 513}
    jobs = []
    for biome in BIOMES:
        p = BIOMES[biome]
        seed = biome_seeds[biome]
        if biome == "hub":
            jobs.append((f"tex_hub_flagstone_512", 512, blocks(512, 512, p, seed, courses=6)))
            jobs.append((f"tex_hub_ashlar_512", 512, blocks(512, 512, p, seed + 3)))
            jobs.append((f"tex_hub_timber_256", 256, planks(256, 256, p, seed + 5)))
            jobs.append((f"tex_hub_cloth_256", 256, cloth(256, 256, p, seed + 7)))
        elif biome == "orchard":
            base = blocks(512, 512, p, seed)
            jobs.append(("tex_orchard_rotstone_512", 512, feature_overlay(base, 512, 512, p, seed)))
            wood = planks(256, 256, p, seed + 5)
            jobs.append(("tex_orchard_rotwood_256", 256, feature_overlay(wood, 256, 256, p, seed + 5)))
            jobs.append(("tex_orchard_spore_256", 256, organic(256, 256, p, seed + 9)))
        elif biome == "archive":
            base = blocks(512, 512, p, seed)
            jobs.append(("tex_archive_charbrick_512", 512, feature_overlay(base, 512, 512, p, seed)))
            jobs.append(("tex_archive_parchment_256", 256, cloth(256, 256, p, seed + 7)))
            jobs.append(("tex_archive_emberrock_512", 512,
                         feature_overlay(blocks(512, 512, p, seed + 11, courses=4), 512, 512, p, seed + 11)))
        elif biome == "tundra":
            base = blocks(512, 512, p, seed)
            jobs.append(("tex_tundra_salt_512", 512, feature_overlay(base, 512, 512, p, seed)))
            jobs.append(("tex_tundra_iceglass_256", 256, cloth(256, 256, p, seed + 7)))
        elif biome == "vineyard":
            base = blocks(512, 512, p, seed)
            jobs.append(("tex_vineyard_bonestone_512", 512, feature_overlay(base, 512, 512, p, seed)))
            jobs.append(("tex_vineyard_vinebark_256", 256,
                         feature_overlay(planks(256, 256, p, seed + 5), 256, 256, p, seed + 5)))
        elif biome == "crown":
            base = blocks(512, 512, p, seed)
            jobs.append(("tex_crown_voidstone_512", 512, feature_overlay(base, 512, 512, p, seed)))
            jobs.append(("tex_crown_riftglass_256", 256, cloth(256, 256, p, seed + 7)))
    for realm, seed in (("orchard", 101), ("archive", 202), ("tundra", 303),
                        ("vineyard", 404), ("crown", 505)):
        jobs.append((f"tex_sigil_{realm}_256", 256, sigil(256, 256, seed)))
    for name, size, rgba in jobs:
        write_png(f"{OUT}/{name}.png", size, size, rgba)
    print("total textures:", len(jobs))


if __name__ == "__main__":
    main()
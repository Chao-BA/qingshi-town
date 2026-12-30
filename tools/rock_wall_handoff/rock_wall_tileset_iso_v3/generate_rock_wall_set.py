"""Isometric 64x32 basalt rock-wall kit v3 -- chunky weathered blocks, Godot 2D.

Four broad, broken basalt shafts share each 64x32 ground diamond instead of a
crowd of thin rods.  Each shaft is built from thick offset fragments with
slanted fracture planes.  Left facets catch upper-left light; right facets
sink into warm charcoal shade.  Dark seams replace hard black comic outlines.
RGBA alpha is strictly 0/255 and every plane is one flat palette entry.
"""
from __future__ import annotations
from pathlib import Path
import math, random, json
import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
OUT = HERE / "sprites"
OUT.mkdir(exist_ok=True)

# Eight-value warm grey-brown palette: contact shadow -> sunlit top facet.
HEX = ["#2B2522", "#3A322D", "#4D433C", "#62564D", "#796B61", "#918277", "#AA9A8D", "#C2B3A4"]
PAL = [tuple(int(h[i:i+2], 16) for i in (1, 3, 5)) for h in HEX]
OUTLINE = PAL[1]       # deep warm-grey seams, not black ink
CONTACT = PAL[0]       # used sparingly for undercuts / contact shadow only

# Virtual working plane.  Cell (u,v) is the diamond centred at:
#   (OX + 32*u - 32*v, OY + 16*u + 16*v)
OX, OY = 300, 250

def wc(u, v):
    return (OX + 32 * u - 32 * v, OY + 16 * u + 16 * v)


def hex_points(cx, cy, rx, rng, sides=None, jitter=0.10):
    n = sides or rng.choice([5, 6, 6, 6, 7])
    rot = rng.uniform(-0.30, 0.30)
    pts = []
    for k in range(n):
        a = rot + 2 * math.pi * k / n + rng.uniform(-jitter, jitter)
        rr = rng.uniform(0.90, 1.07)
        pts.append((cx + rx * rr * math.cos(a), cy + 0.5 * rx * rr * math.sin(a)))
    return pts


def column(draw, cx, cy, rx, rise, rng, depth_tone=0):
    """Draw one vertical basalt prism. (cx,cy) is its ground footprint centre."""
    top = hex_points(cx, cy - rise, rx, rng)
    base = [(x, y + rise) for x, y in top]
    n = len(top)
    # Visible vertical faces are the edges on the lower half of the top polygon.
    faces = []
    for k in range(n):
        j = (k + 1) % n
        mx = (top[k][0] + top[j][0]) * .5
        my = (top[k][1] + top[j][1]) * .5
        if my > cy - rise - 0.25:
            # Facing lower-left catches more light than facing lower-right.
            dx = top[j][0] - top[k][0]
            facing = -dx / max(1.0, rx)          # >0 when edge runs to the left
            faces.append((my, k, j, facing))
    # Draw faces from the far side first.
    for _, k, j, facing in sorted(faces):
        if facing > 0.18:
            col = PAL[4 - (1 if depth_tone > 0 else 0)]      # lit side
        elif facing > -0.30:
            col = PAL[3 - (1 if depth_tone > 0 else 0)]      # front
        else:
            col = PAL[2 - (1 if depth_tone > 1 else 0)]      # shadow side
        poly = [top[k], top[j], base[j], base[k]]
        draw.polygon(poly, fill=col)
        draw.line([top[k], base[k]], fill=OUTLINE)
        draw.line([top[j], base[j]], fill=OUTLINE)
        draw.line([base[k], base[j]], fill=OUTLINE)

    # Horizontal fracture seams: short staggered dark ledges on the front faces.
    if rise >= 48 and rx >= 7.0 and faces:
        seam_count = 1 if rise < 82 else rng.choice([1, 1, 2])
        for s in range(seam_count):
            frac = rng.uniform(0.32, 0.63) + s * 0.24
            if frac > .82:
                frac = .67
            # choose a contiguous run of one or two lower faces
            pick = sorted(faces, key=lambda t: abs(t[3]))[: rng.choice([1, 2])]
            for _, k, j, facing in pick:
                a = (top[k][0] + (base[k][0] - top[k][0]) * frac, top[k][1] + (base[k][1] - top[k][1]) * frac)
                b = (top[j][0] + (base[j][0] - top[j][0]) * frac, top[j][1] + (base[j][1] - top[j][1]) * frac)
                draw.line([a, b], fill=OUTLINE)
                if rng.random() < .55:
                    draw.line([(a[0], a[1] + 1), (b[0], b[1] + 1)], fill=PAL[2])

    # Top cut face: pale grey, slightly darker by depth layer.
    top_idx = 6 - (1 if depth_tone > 1 else 0)
    draw.polygon(top, fill=PAL[top_idx])
    draw.line(top + [top[0]], fill=OUTLINE)
    # A restrained cool highlight shard on the upper-left of the cut face.
    if rng.random() < .72:
        hx, hy = cx, cy - rise
        shard = [(hx - rx * .52, hy - rx * .06), (hx - rx * .14, hy - rx * .34),
                 (hx + rx * .20, hy - rx * .29), (hx - rx * .08, hy - rx * .11)]
        draw.polygon(shard, fill=PAL[7])
    # Fine chipped upper rim light along top-left silhouette.
    k_hi = min(range(n), key=lambda k: top[k][0] + top[k][1])
    k_n = (k_hi + 1) % n
    draw.line([top[k_hi], top[k_n]], fill=PAL[7])


def weathered_column(draw, cx, cy, rx, rise, rng, depth_tone=0, tier="mid"):
    """A thick irregular basalt prism broken into 2--5 stacked, shifted pieces."""
    if rise < 46:
        nseg = rng.choice([2, 2, 2, 3])
    elif rise < 80:
        nseg = rng.choice([2, 3, 3, 3, 4])
    else:
        nseg = rng.choice([3, 3, 4, 4, 5])
    # uneven fracture spacing: never a regular stack of equal slices
    raw = [rng.uniform(0.60, 1.48) for _ in range(nseg)]
    tot = sum(raw)
    cuts = [0.0]
    for val in raw:
        cuts.append(cuts[-1] + rise * val / tot)
    cuts[-1] = rise
    # consistent angular, irregular 5--8 sided cross-section family
    sides = rng.choice([5, 6, 6, 7, 7, 8])
    rot = rng.uniform(-0.34, 0.34)
    angles = [rot + 2 * math.pi * k / sides + rng.uniform(-0.16, 0.16) for k in range(sides)]
    rad = [rng.uniform(0.76, 1.15) for _ in range(sides)]
    offx, offy = 0.0, 0.0
    seg_rx = rx
    for si in range(nseg):
        a, b = cuts[si], cuts[si + 1]
        seg_h = b - a
        # individual block skews a little off the column axis
        if si > 0:
            offx += rng.uniform(-2.15, 2.15)
            offy += rng.uniform(-0.85, 0.85)
            seg_rx *= rng.uniform(0.84, 1.145)
        rr = [r * rng.uniform(0.95, 1.055) for r in rad]
        # tilted/crooked cut plane at this segment's upper fracture
        tiltx = rng.uniform(-0.31, 0.31)
        tilty = rng.uniform(-0.36, 0.36)
        def ring(z, rxloc, rrs, is_top):
            pts = []
            for k in range(sides):
                ang = angles[k] + si * rng.uniform(-0.035, 0.035)
                px = cx + offx + rxloc * rrs[k] * math.cos(ang)
                py = cy - z + offy + 0.5 * rxloc * rrs[k] * math.sin(ang)
                if is_top:
                    # chip 1-2 corners on some break planes, not on every block
                    py += tiltx * (px - (cx + offx)) + tilty * (py - (cy - z + offy))
                pts.append((px, py))
            return pts
        top = ring(b, seg_rx, rr, True)
        # bottom ring is slightly wider/narrower: rough broken sides, not machined hex
        bot_rr = [v * rng.uniform(0.965, 1.035) for v in rr]
        bottom = ring(a, rx * rng.uniform(0.95, 1.055), bot_rr, False)
        # visible cut faces are lower-half edges on screen
        faces = []
        for k in range(sides):
            j = (k + 1) % sides
            mx = (top[k][0] + top[j][0]) * .5
            my = (top[k][1] + top[j][1]) * .5
            if my > cy - b + offy - 0.15:
                dx = top[j][0] - top[k][0]
                facing = -dx / max(1.0, seg_rx)
                faces.append(((my + bottom[j][1] + bottom[k][1]) / 3, k, j, facing))
        base_shift = depth_tone + si // 2
        for _, k, j, facing in sorted(faces):
            if facing > 0.22:
                col = PAL[max(3, 4 - (1 if base_shift > 1 else 0))]
            elif facing > -0.25:
                col = PAL[3 - (1 if base_shift > 0 else 0)]
            else:
                col = PAL[2 - (1 if base_shift > 1 else 0)]
            poly = [top[k], top[j], bottom[j], bottom[k]]
            draw.polygon(poly, fill=col)
            draw.line([top[k], bottom[k]], fill=OUTLINE)
            draw.line([top[j], bottom[j]], fill=OUTLINE)
            draw.line([bottom[k], bottom[j]], fill=CONTACT)
        # A sharp shadow under the upper fragment / lighter lip on the exposed lower ledge.
        top_is_crown = (si == nseg - 1)
        face_col = PAL[6 - (1 if depth_tone > 1 else 0)] if top_is_crown else PAL[5]
        draw.polygon(top, fill=face_col)
        draw.line(top + [top[0]], fill=OUTLINE)
        if top_is_crown:
            # fractured highlight sliver at upper-left; chipped silhouette already irregular
            hx, hy = cx + offx, cy - rise + offy
            if rng.random() < .82:
                shard = [(hx - seg_rx * .56, hy - seg_rx * .02), (hx - seg_rx * .18, hy - seg_rx * .34),
                         (hx + seg_rx * .25, hy - seg_rx * .24), (hx - seg_rx * .06, hy - seg_rx * .09)]
                draw.polygon(shard, fill=PAL[7])
            k_hi = min(range(sides), key=lambda k: top[k][0] + top[k][1])
            k_n = (k_hi + 1) % sides
            draw.line([top[k_hi], top[k_n]], fill=PAL[7])
        else:
            # clear polygonal top facet on exposed lower block: upper-left plane lighter
            hx, hy = cx + offx, cy - b + offy
            facet = [(hx - seg_rx * .66, hy + seg_rx * .02), (hx - seg_rx * .22, hy - seg_rx * .30),
                     (hx + seg_rx * .12, hy - seg_rx * .22), (hx - seg_rx * .10, hy + seg_rx * .02)]
            draw.polygon(facet, fill=PAL[6])
            k_hi = min(range(sides), key=lambda k: top[k][0] + top[k][1])
            k_n = (k_hi + 1) % sides
            draw.line([top[k_hi], top[k_n]], fill=PAL[6])
        # occasional wedge-shaped missing chip: paint a dark notch on the crown outline
        if si == nseg - 1 and sides >= 6 and rng.random() < .46:
            kchip = rng.choice([k for k in range(sides) if top[k][0] < cx + offx] or [0])
            p = top[kchip]
            notch = [(p[0], p[1]), (p[0] + rng.uniform(2, 4), p[1] + rng.uniform(1, 3)), (p[0] + rng.uniform(-1, 2), p[1] + rng.uniform(2.5, 4))]
            draw.polygon(notch, fill=PAL[3])


def cluster_for_cell(u, v, rng, tier="mid"):
    """Return ground column specs inside one 64x32 diamond."""
    cx, cy = wc(u, v)
    # Four chunky weathered shafts per ground diamond.  Broad centre + chunky
    # shoulders + rear buttress; previous v2 used five narrower rods.
    patterns = [
        ((0.0, 1.0, 15.2), (-14.8, 0.2, 12.2), (15.0, 0.5, 12.4), (0.2, -7.5, 9.6)),
        ((-0.8, 0.8, 15.6), (-14.9, 0.6, 11.8), (15.4, 0.1, 12.1), (-0.2, -7.7, 10.0)),
    ]
    pat = patterns[rng.randrange(len(patterns))]
    cols = []
    for ox, oy, rr in pat:
        jx = rng.uniform(-1.1, 1.1); jy = rng.uniform(-.6, .6)
        cols.append((cx + ox + jx, cy + oy + jy, rr * rng.uniform(.95, 1.07)))
    return cols


def render_mass(cells, tier, seed, style="pillar"):
    """Render union of iso cells as a contiguous basalt outcrop on virtual plane."""
    rng = random.Random(seed)
    W, H = 650, 430
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    # Ground columns for each occupied cell.  Merge duplicate centres near seams.
    raw = []
    for u, v in cells:
        for cx, cy, rx in cluster_for_cell(u, v, rng, tier):
            raw.append((cx, cy, rx))
    # Height rises by chosen tier.  Rear columns receive a slightly darker cut face.
    if tier == "low":
        rlo, rhi = 30.0, 40.0
    elif tier == "mid":
        rlo, rhi = 58.0, 80.0
    elif tier == "high":
        rlo, rhi = 79.0, 117.0
    elif tier == "wall":
        rlo, rhi = 48.0, 86.0
    else:
        rlo, rhi = 18.0, 38.0
    cols = []
    for cx, cy, rx in raw:
        # Centre columns tend to be taller, with assorted breaks.
        r = rng.uniform(rlo, rhi)
        if style == "pillar":
            # Make the central knuckles taller for a tower silhouette.
            r = rlo + (rhi - rlo) * (0.35 + 0.65 * rng.random())
        cols.append([cx, cy, rx, r, 0])
    if not cols:
        return im
    ys = [c[1] for c in cols]
    ymean, ymin, ymax = sum(ys) / len(ys), min(ys), max(ys)
    for c in cols:
        yrel = (c[1] - ymean) / max(1.0, (ymax - ymin) * .5)
        c[4] = 2 if yrel < -0.35 else (1 if yrel < 0.40 else 0)
    # Painter: farthest ground columns first, nearest last.
    cols.sort(key=lambda c: (c[1], -c[3], c[0]))
    for cx, cy, rx, rise, dt in cols:
        weathered_column(d, cx, cy, rx, rise, rng, dt, tier)
    # Natural scree / fractured chunks gathered loosely along the foot.  No
    # regular base slab: only separate irregular stones that follow the cells.
    rubble_rng = random.Random(seed * 7 + 19)
    for u, v in cells:
        ccx, ccy = wc(u, v)
        # 5--7 chips per cell; biased toward front edges and open corners.
        for _ in range(rubble_rng.choice([5, 6, 6, 7])):
            ox = rubble_rng.uniform(-25, 25)
            oy = rubble_rng.uniform(-1.0, 13.0)
            # keep inside the 64x32 diamond footprint with a small safety margin
            if abs(ox) / 27.0 + abs(oy + 2.0) / 14.0 > 1.0:
                oy = rubble_rng.uniform(0, 9)
                if abs(ox) / 27.0 + abs(oy + 2.0) / 14.0 > 1.0:
                    continue
            sx, sy = ccx + ox, ccy + oy
            rx0 = rubble_rng.uniform(1.7, 4.8)
            pts = []
            nn = rubble_rng.choice([5, 6])
            for k in range(nn):
                an = 2 * math.pi * k / nn + rubble_rng.uniform(-.25, .25)
                pts.append((sx + rx0 * rubble_rng.uniform(.8, 1.12) * math.cos(an), sy + rx0 * .52 * math.sin(an)))
            # dark undercut then small faceted grey chip
            d.polygon([(x + .8, y + 1.2) for x, y in pts], fill=CONTACT, outline=OUTLINE)
            d.polygon(pts, fill=PAL[rubble_rng.choice([3, 4, 4, 5])], outline=OUTLINE)
            top_pts = sorted(pts, key=lambda p: p[1])[:max(2, nn // 2)]
            if len(top_pts) >= 2:
                d.line(sorted(top_pts, key=lambda p: p[0]), fill=PAL[5])
    return im


def crop_pad(im, pad=8):
    bb = im.getbbox()
    if not bb:
        return Image.new("RGBA", (16, 16), (0, 0, 0, 0)), None
    return im.crop((bb[0] - pad, bb[1] - pad, bb[2] + pad, bb[3] + pad)), bb


def center_on_canvas(im, size, bottom_margin=None):
    """Crop tight then centre horizontally; for single pillars keep bottom margin."""
    bb = im.getbbox(); w = bb[2] - bb[0]; h = bb[3] - bb[1]
    cw, ch = size
    if w > cw or h > ch:
        raise ValueError(f"content {w}x{h} does not fit {cw}x{ch}")
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    ox = (cw - w) // 2
    if bottom_margin is None:
        oy = (ch - h) // 2
    else:
        oy = ch - bottom_margin - h
    out.alpha_composite(im.crop((bb[0], bb[1], bb[2], bb[3])), (ox, oy))
    return out


def make_rubble():
    rng = random.Random(4471)
    S = 2
    im = Image.new("RGBA", (32 * S, 32 * S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    # tiny ground shards: faceted polygons, light top and two shaded side facets
    stones = [(9, 20, 7, 4.2), (22, 18, 4.2, 2.7), (18, 26, 5.0, 3.0), (27, 25, 2.8, 2.0), (6, 27, 2.4, 1.5)]
    for cx, cy, rx, ry in stones:
        pts = []
        n = rng.choice([5, 6])
        for k in range(n):
            a = rng.uniform(-.25, .25) + 2 * math.pi * k / n
            pts.append((S * (cx + rx * rng.uniform(.82, 1.08) * math.cos(a)), S * (cy + ry * rng.uniform(.82, 1.08) * math.sin(a))))
        # shadowed underside
        under = [(x, y + 1.3 * S) for x, y in pts]
        d.polygon(under, fill=PAL[1], outline=OUTLINE)
        d.polygon(pts, fill=PAL[4], outline=OUTLINE)
        # lit top half plane
        upper = sorted(pts, key=lambda p: p[1])[: max(3, n // 2 + 1)]
        upper = sorted(upper, key=lambda p: p[0])
        if len(upper) >= 3:
            cxm = sum(p[0] for p in upper) / len(upper); cym = sum(p[1] for p in upper) / len(upper)
            d.polygon([(p[0], p[1]) for p in upper], fill=PAL[6])
            if rx > 4:
                d.line([upper[0], upper[1]], fill=PAL[7])
    # downsample nearest gives one clean pixel per logical pixel (2x -> 1x)
    return im.resize((32, 32), Image.Resampling.NEAREST)


def main():
    # Remove old generated sprite PNGs from this generator only.
    for p in OUT.glob("*.png"):
        p.unlink()
    meta = {}
    # --- three standalone pillars: exactly one 64x32 ground diamond ----------
    pillar_specs = [("rock_pillar_low_64", "low", (64, 64), 0, 101),
                    ("rock_pillar_mid_96", "mid", (64, 96), 0, 202),
                    ("rock_pillar_high_128", "high", (64, 160), 16, 303)]
    for name, tier, size, bottom_margin, seed in pillar_specs:
        im = render_mass([(0, 0)], tier, seed, "pillar")
        canvas = center_on_canvas(im, size, bottom_margin)
        canvas.save(OUT / f"{name}.png")
        bb = canvas.getbbox()
        meta[name] = {"canvas": list(size), "opaque_bbox": list(bb), "tier": tier, "footprint_cells": [[0, 0]]}
        print(name, size, "bbox", bb, "content", (bb[2]-bb[0], bb[3]-bb[1]))
    # --- wall prefabs: footprints are cell sets on the iso u/v lattice ---------
    # +u projects to screen (+32,+16); +v projects to screen (-32,+16).
    walls = {
        "wall_straight_u_2cell": ([(0, 0), (1, 0)], 404),
        "wall_straight_v_2cell": ([(0, 0), (0, 1)], 505),
        "wall_long_u_4cell": ([(0, 0), (1, 0), (2, 0), (3, 0)], 414),
        "wall_long_v_4cell": ([(0, 0), (0, 1), (0, 2), (0, 3)], 515),
        "corner_turn_left": ([(0, 0), (1, 0), (1, 1)], 606),       # apex to the right
        "corner_turn_right": ([(0, 0), (0, 1), (1, 1)], 707),      # apex to the left
        "corner_outer_convex": ([(0, 0), (1, 0), (0, 1)], 808),    # broad shoulder, notch below
        "corner_inner_concave": ([(0, 0), (1, 1)], 909),           # short saddle bridging a concave bend
        "wall_end_cap": ([(0, 0)], 1010),
        "wall_end_cap_low": ([(-1, 0), (0, 0)], 1111),
    }
    # For walls use the same cluster scale as high pillars; wall height course is mid/high mix.
    for name, (cells, seed) in walls.items():
        style = "end" if name.startswith("wall_end") else "wall"
        tier = "end" if style == "end" else "wall"
        im = render_mass(cells, tier, seed, style)
        canvas, bb0 = crop_pad(im, pad=8)
        canvas.save(OUT / f"{name}.png")
        bb = canvas.getbbox()
        meta[name] = {"canvas": list(canvas.size), "opaque_bbox": list(bb) if bb else None, "tier": tier, "footprint_cells": [list(c) for c in cells]}
        print(name, canvas.size, "bbox", bb)
    # --- rubble -------------------------------------------------------------
    rub = make_rubble(); rub.save(OUT / "rubble_32x32.png")
    meta["rubble_32x32"] = {"canvas": [32, 32], "opaque_bbox": list(rub.getbbox()), "tier": "rubble", "footprint_cells": []}
    (HERE / "rockset_manifest.json").write_text(json.dumps({"grid": {"tile": [64, 32], "projection": "2:1", "axes_screen": {"u": [32, 16], "v": [-32, 16]}}, "palette": HEX, "sprites": meta}, indent=2), encoding="utf-8")

    # --- transparent packing atlas: shelf layout with a clear 16 px guard band --
    names = list(meta.keys())
    ATLAS_W, PAD = 512, 16
    shelf_x, shelf_y, shelf_h = PAD, PAD, 0
    places = {}
    for name in names:
        w, h = meta[name]["canvas"]
        if shelf_x + w + PAD > ATLAS_W:
            shelf_x = PAD; shelf_y += shelf_h + PAD; shelf_h = 0
        places[name] = (shelf_x, shelf_y)
        shelf_x += w + PAD
        shelf_h = max(shelf_h, h)
    ATLAS_H = shelf_y + shelf_h + PAD
    atlas = Image.new("RGBA", (ATLAS_W, ATLAS_H), (0, 0, 0, 0))
    for name in names:
        w, h = meta[name]["canvas"]; x, y = places[name]
        atlas.alpha_composite(Image.open(OUT / f"{name}.png").convert("RGBA"), (x, y))
        meta[name]["atlas_rect"] = [x, y, w, h]
    atlas.save(HERE / "rock_kit_atlas.png")
    doc = {"grid": {"tile": [64, 32], "projection": "2:1", "axes_screen": {"u": [32, 16], "v": [-32, 16]}}, "palette": HEX, "atlas": {"file": "rock_kit_atlas.png", "size": [ATLAS_W, ATLAS_H], "guard_px": PAD}, "sprites": meta}
    (HERE / "rockset_manifest.json").write_text(json.dumps(doc, indent=2), encoding="utf-8")

    # --- review sheet: spaced grid on dark neutral, labels only on this sheet --
    from PIL import ImageFont
    cols = 4; cellw, cellh = 300, 270; rows = math.ceil(len(names) / cols)
    sheet = Image.new("RGB", (cols * cellw, rows * cellh + 50), (45, 51, 48)); sd = ImageDraw.Draw(sheet)
    try: font = ImageFont.truetype(r"C:\Windows\Fonts\consola.ttf", 17)
    except: font = ImageFont.load_default()
    sd.text((18, 14), "CHUNKY WEATHERED BASALT WALL KIT v3  /  64x32 2:1 GRID  /  grey-brown palette", fill=(222, 218, 208), font=font)
    for i, name in enumerate(names):
        im = Image.open(OUT / f"{name}.png").convert("RGBA")
        # normalize display scale so tall pieces fit cell
        maxw, maxh = 260, 205
        sc = min(1.0, maxw / im.width, maxh / im.height)
        if sc < 1.0: im = im.resize((max(1, round(im.width * sc)), max(1, round(im.height * sc))), Image.Resampling.NEAREST)
        cx0 = (i % cols) * cellw + (cellw - im.width) // 2
        cy0 = (i // cols) * cellh + 50 + (235 - im.height) // 2
        sheet.paste(im, (cx0, cy0), im)
        label = name.replace("rock_", "").replace("wall_", "wall ").replace("_", " ")
        sd.text(((i % cols) * cellw + 15, (i // cols) * cellh + cellh + 22), label, fill=(210, 213, 204), font=font)
    sheet.save(HERE / "rock_kit_overview.png")
    # 3x detail sheet for the 3 hero pillars and rubble.
    heroes = ["rock_pillar_low_64", "rock_pillar_mid_96", "rock_pillar_high_128", "rubble_32x32"]
    big = Image.new("RGB", (4 * 300, 620), (45, 51, 48)); bd = ImageDraw.Draw(big)
    for i, name in enumerate(heroes):
        im = Image.open(OUT / f"{name}.png").convert("RGBA"); im = im.resize((im.width * 3, im.height * 3), Image.Resampling.NEAREST)
        x = i * 300 + (300 - im.width) // 2; y = 560 - im.height
        big.paste(im, (x, y), im); bd.text((i * 300 + 95, 580), name.replace("rock_", ""), fill=(223, 224, 215), font=font)
    big.save(HERE / "pillars_detail_3x.png")


if __name__ == "__main__":
    main()

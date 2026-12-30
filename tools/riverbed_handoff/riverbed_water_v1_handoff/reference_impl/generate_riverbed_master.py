"""Dry stepped riverbed - native 64 x 32 production master.

Native tile 64 x 32 RGBA, matching the user's grass7-export.png exactly.
The approved perspective rules from the larger study are applied natively:
occluded near faces show only a uniform-width boulder rim; far faces show a
camera-facing cliff wall.  Corner rays are trimmed on 0x7/0xD; the continuous
cut faces of 0x6, 0xC and 0xE are extruded as one unbroken face.
Mask bits T=1,R=2,B=4,L=8: 1 means that neighbouring world cell is part of
the exposed riverbed.  No water, no foam: cracked flagstone bottom + raised
ochre boulder rim + dark inner cliff wall.
"""
from __future__ import annotations

import json
import math
import random
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
W, H = 64, 32
CX, CY = 31.5, 15.5
BITS = (1, 2, 4, 8)
CORNERS = ("T", "R", "B", "L")

# ---------------------------------------------------------------------------
# Earth-only palette: 12 hard opaque tones.
# ---------------------------------------------------------------------------
RIM = {                                  # sunlit boulder tops on outer lip
    "dark":  (92, 78, 58),               # #5C4E3A cracks / silhouette
    "mid":   (136, 118, 88),             # #887658
    "light": (168, 149, 113),            # #A89571 lit tops
    "pale":  (204, 184, 142),            # #CCB88E sparse dry highlights
}
WALL = {                                 # shadowed vertical cut face
    "deep":  (44, 37, 29),               # #2C251D deepest recess
    "dark":  (74, 62, 48),               # #4A3E30 shadowed rock
    "mid":   (98, 83, 63),               # #62533F warm umber face
    "light": (132, 113, 86),             # #847156 chipped facet
}
FLOOR = {                                # low grey-olive cracked bed
    "crack": (77, 76, 67),               # #4D4C43 seams between stones
    "dark":  (90, 88, 78),               # #5A584E edge of a stone
    "mid":   (105, 102, 90),             # #69665A main stone face
    "light": (120, 116, 103),            # #787467 raised stone core
}
FLOOR_NAMES = ("crack", "dark", "mid", "light")


# ---------------------------------------------------------------------------
# Geometry of one native 64 x 32 tile
# ---------------------------------------------------------------------------
def mask_and_quadrants():
    yy, xx = np.indices((H, W))
    dx, dy = xx - CX, yy - CY
    inside = (np.abs(dx) / 2.0 + np.abs(dy)) <= 16.0
    quad = np.full((H, W), -1, dtype=np.int8)
    quad[(dy < 0) & (np.abs(dx) <= -2 * dy)] = 0
    quad[(dx > 0) & (np.abs(dy) <= dx / 2)] = 1
    quad[(dy > 0) & (np.abs(dx) <= 2 * dy)] = 2
    quad[(dx < 0) & (np.abs(dy) <= -dx / 2)] = 3
    return inside, quad, dx, dy


INSIDE, QUAD, DX, DY = mask_and_quadrants()
YY, XX = np.indices((H, W))
SEGMENTS = [
    ((CX, CY), (CX + 16, CY - 8)),
    ((CX, CY), (CX + 16, CY + 8)),
    ((CX, CY), (CX - 16, CY + 8)),
    ((CX, CY), (CX - 16, CY - 8)),
]


def point_segment_data(px, py, a, b):
    ax, ay = a
    bx, by = b
    vx, vy = bx - ax, by - ay
    denom = vx * vx + vy * vy
    t = np.clip(((px - ax) * vx + (py - ay) * vy) / denom, 0.0, 1.0)
    dist = np.hypot(px - (ax + vx * t), py - (ay + vy * t))
    return dist, t


def boundary_field(mask):
    """Signed shortest distance to active internal boundary; + is riverbed."""
    bed = [bool(mask & bit) for bit in BITS]
    active = [i for i in range(4) if bed[i] != bed[(i + 1) % 4]]
    if not active:
        return None, None, None, None
    dist = np.full((H, W), np.inf)
    param = np.zeros((H, W))
    visible = np.zeros((H, W), dtype=bool)
    # Camera-facing cut faces.  A raised rim only exposes its dark inner cliff
    # when the low bed lies on the camera side of that boundary; from the
    # opposite side the near rim hides the cut face and shows its top instead.
    face_visible = {
        0: (not bed[0]) and bed[1],   # T land -> R bed : faces lower-right
        1: (not bed[1]) and bed[2],   # R land -> B bed : faces lower-left
        2: (not bed[3]) and bed[2],   # L land -> B bed : faces lower-left
        3: (not bed[0]) and bed[3],   # T land -> L bed : faces lower-left
    }
    for i in active:
        di, ti = point_segment_data(XX.astype(float), YY.astype(float), *SEGMENTS[i])
        take = di < dist
        dist = np.where(take, di, dist)
        param = np.where(take, ti, param)
    bed_q = np.asarray(bed, dtype=bool)
    sign = np.where(bed_q[np.clip(QUAD, 0, 3)], 1.0, -1.0)

    # A cut face only projects into the low quadrant that actually touches it.
    # Do not choose among *all* active boundaries by nearest distance: around a
    # corner apex that lets a visible face spill across the vertex into another
    # low quadrant (0x7), or lets a hidden adjacent face truncate a visible one
    # (0xA).  For each low quadrant consider only its own two adjoining edges.
    wall_dist = np.full((H, W), np.inf)
    if mask in (0x06, 0x0C, 0x0E):
        # These three masks have one continuous visible cut face (two straight
        # halves on 0x6/0xC, and the pointed 0xE corner).  Their face bends or
        # meets at the tile centre, so limiting each ray to its own quadrant
        # leaves a floor-coloured hole in the middle of the wall.  Extrude the
        # whole visible face instead; the distance-to-segment round join fills
        # that middle section.  Other masks keep their per-quadrant trimming.
        for i in active:
            if not face_visible[i]:
                continue
            di, _ = point_segment_data(XX.astype(float), YY.astype(float), *SEGMENTS[i])
            wall_dist = np.minimum(wall_dist, di)
        wall_dist = np.where(bed_q[np.clip(QUAD, 0, 3)], wall_dist, np.inf)
        visible = np.isfinite(wall_dist)
        return dist * sign, param, visible, wall_dist

    for q in range(4):
        if not bed_q[q]:
            continue
        region = (QUAD == q)
        for i in ((q - 1) % 4, q):
            if i not in active or not face_visible[i]:
                continue
            di, _ = point_segment_data(XX.astype(float), YY.astype(float), *SEGMENTS[i])
            # Extrude the face along its own boundary ray only.  Points whose
            # perpendicular foot falls behind the corner apex are not part of
            # this wall; the round distance-to-segment end cap made the cut
            # face bulge into the bend on 0x7 and 0xD.
            ax, ay = SEGMENTS[i][0]
            bx, by = SEGMENTS[i][1]
            vx, vy = bx - ax, by - ay
            along = (XX - ax) * vx + (YY - ay) * vy
            take = region & (along > 0.0) & (di < wall_dist)
            wall_dist = np.where(take, di, wall_dist)
    visible = np.isfinite(wall_dist)
    return dist * sign, param, visible, wall_dist


def periodic_field(seed, cutoff, alpha, lo=1):
    rng = random.Random(seed)
    total = np.zeros((H, W), dtype=float)
    norm = 0.0
    for n in range(-cutoff, cutoff + 1):
        for m in range(-cutoff, cutoff + 1):
            if (n + m) % 2 or (n == 0 and m == 0):
                continue
            if max(abs(n), abs(m)) < lo:
                continue
            amp = 1.0 / ((n * n + m * m) ** (alpha / 2.0))
            phase = rng.uniform(0.0, 2.0 * math.pi)
            total += amp * np.cos(math.pi * (n * DX / 32.0 + m * DY / 16.0) + phase)
            norm += amp * amp / 2.0
    return total / math.sqrt(norm)


RA = periodic_field(211, 6, 1.15, 1)     # broad lip / bank width wobble
RB = periodic_field(307, 11, 0.65, 3)    # medium boulder / facet variation
SH = periodic_field(509, 8, 0.80, 3)     # ragged contact shadow / chips
RL = periodic_field(157, 5, 1.25, 1)     # larger boulder / wall-face clumps


# ---------------------------------------------------------------------------
# Seamless Voronoi flagstone / dry cobble bottom
# ---------------------------------------------------------------------------
V1 = np.array([32.0, 16.0])
V2 = np.array([-32.0, 16.0])
FLOOR_SEEDS = 8


def make_floor():
    """Periodic rounded flagstones on the reciprocal dual-grid lattice."""
    rng = random.Random(5)
    seeds = []
    tries = 0
    while len(seeds) < FLOOR_SEEDS and tries < 10000:
        tries += 1
        u, v = rng.random(), rng.random()
        p = u * V1 + v * V2
        if all(np.hypot(*(p - q)) > 6.5 for q in seeds):
            seeds.append(p)
    seeds = np.asarray(seeds)
    pts = np.stack([XX.reshape(-1) + 0.5, YY.reshape(-1) + 0.5], axis=-1)
    dists, ids = [], []
    for i, s in enumerate(seeds):
        for m in range(-2, 3):
            for n in range(-2, 3):
                q = s + m * V1 + n * V2
                dists.append(np.sqrt(((pts - q) ** 2).sum(axis=1)))
                ids.append(np.full(len(pts), i))
    dists = np.asarray(dists)
    ids = np.asarray(ids)
    order = np.argsort(dists, axis=0)
    rows = np.arange(len(pts))
    d1, d2 = dists[order[0], rows], dists[order[1], rows]
    nearest = ids[order[0], rows]
    gap = d2 - d1
    # Three per-stone temperatures; a lighter raised core inside each stone.
    tiers = []
    for i in range(FLOOR_SEEDS):
        f = math.sin((i + 1) * 12.9898 + 5 * 0.78) * 43758.5453
        f -= math.floor(f)
        tiers.append(0 if f < 0.10 else (1 if f < 0.88 else 2))
    tiers = np.asarray(tiers)
    idx = np.empty(len(pts), dtype=np.uint8)
    for k in range(len(pts)):
        v = 1 + tiers[nearest[k]]
        if gap[k] < 1.00:
            idx[k] = 0
        elif gap[k] > 3.0:
            idx[k] = min(4, v + 1)
        else:
            idx[k] = v
    return idx.reshape(H, W)


FLOOR_IDX = make_floor()
FLOOR_RGBA = np.zeros((H, W, 4), dtype=np.uint8)
for _i, _name in enumerate(FLOOR_NAMES):
    FLOOR_RGBA[FLOOR_IDX == _i, :3] = FLOOR[_name]
FLOOR_RGBA[:, :, 3] = 255


# ---------------------------------------------------------------------------
# Painting: floor -> contact shadow -> wall -> boulder lip
# ---------------------------------------------------------------------------
# Hand-pixelled loose pebbles.  P/L/M/D = highlight, light face, middle shade,
# dark underside.  Shapes are deliberately small and irregular, not circles.
PEBBLE_TEMPLATES = {
    "tiny":   (".PL", "LMD"),
    "chip":   (".LL.", "LPLD", ".MD."),
    "cobble": (".LLL.", "LPPLL", ".LMDD"),
    "slate":  ("..LL..", ".LPLLL", "LMMDDD"),
}
PEBBLE_TONES = {
    # Matte warm chips: keep the brightest rim cream for sunlit rock tops, not
    # for tiny loose grit, otherwise they read as golden sparkles at 1x.
    "ochre": {"P": RIM["light"], "L": RIM["light"], "M": RIM["mid"], "D": RIM["dark"]},
    "grey":  {"P": RIM["light"], "L": FLOOR["light"], "M": FLOOR["mid"], "D": RIM["dark"]},
}
# A few loose pebbles sit in the wall-foot shadow (tiles with a camera-facing
# wall); rim-only / pure-floor tiles get at most one stray bit of grit, and
# the open interior 0xF stays clean so the assembled river is never peppered.
PEBBLE_TARGETS = {
    0x02: 2, 0x04: 3, 0x05: 3, 0x06: 4, 0x07: 2,
    0x08: 2, 0x0A: 4, 0x0C: 4, 0x0D: 2, 0x0E: 4,
    0x01: 1, 0x03: 1, 0x09: 1, 0x0B: 1,
}
PEBBLE_COUNTS = {}


def scatter_pebbles(mask, rgba, signed, wall_visible, wall_dist, d_wall, shade_w):
    """Composite sparse, matte hand-pixelled pebbles on bare bed pixels only."""
    target = PEBBLE_TARGETS.get(mask, 0)
    PEBBLE_COUNTS[mask] = 0
    if not target:
        return
    floor_rgb = set(FLOOR.values())
    opaque = rgba[:, :, 3] == 255
    floor_now = np.zeros((H, W), dtype=bool)
    for col in floor_rgb:
        floor_now |= opaque & np.all(rgba[:, :, :3] == np.array(col, dtype=np.uint8), axis=2)

    if mask in (0x02, 0x04, 0x05, 0x06, 0x07, 0x08, 0x0A, 0x0C, 0x0D, 0x0E):
        # Prefer the ragged strip just outside the wall, where loose chips
        # collect at the cliff foot. Keep the centre a stone's radius away
        # from the wall so the whole stamp lands on floor / contact shadow.
        foot = floor_now & wall_visible & (wall_dist > d_wall + 1.10) & (wall_dist < d_wall + shade_w + 0.70)
        ys, xs = np.nonzero(foot)
        choices = ["chip", "tiny", "cobble", "chip", "tiny", "slate", "chip", "tiny"]
        start = 0
    else:
        # Very sparse strays on banks without an exposed wall; no 0xF stones.
        ygrid, xgrid = np.indices((H, W))
        edge_clear = (np.abs(xgrid - 31.5) / 2.0 + np.abs(ygrid - 15.5)) < 13.4
        open_bed = floor_now & edge_clear & (signed > 1.2)
        ys, xs = np.nonzero(open_bed)
        choices = ["tiny", "chip"]
        start = 3
    if not len(xs):
        return
    rng = random.Random(0x5EED + mask * 97)
    placed = []
    for k in range(target):
        for _attempt in range(900):
            name = choices[(start + k) % len(choices)] if mask not in (1, 3, 9, 11) else choices[k % len(choices)]
            tone_name = "ochre" if rng.random() < 0.46 else "grey"
            tpl = PEBBLE_TEMPLATES[name]
            th, tw = len(tpl), len(tpl[0])
            ci = rng.randrange(len(xs))
            cx, cy = int(xs[ci]), int(ys[ci])
            x0, y0 = cx - (tw - 1) // 2, cy - (th - 1) // 2
            if x0 < 0 or y0 < 0 or x0 + tw > W or y0 + th > H:
                continue
            ok = True
            for dy, row in enumerate(tpl):
                for dx, ch in enumerate(row):
                    if ch != "." and not floor_now[y0 + dy, x0 + dx]:
                        ok = False
                        break
                if not ok:
                    break
            if not ok:
                continue
            # One clear pixel of breathing room between separate stones.
            if any(not (x0 + tw + 1 <= px0 or px0 + pw + 1 <= x0 or y0 + th + 1 <= py0 or py0 + ph + 1 <= y0)
                   for px0, py0, pw, ph in placed):
                continue
            pal = PEBBLE_TONES[tone_name]
            for dy, row in enumerate(tpl):
                for dx, ch in enumerate(row):
                    if ch != ".":
                        rgba[y0 + dy, x0 + dx, :3] = pal[ch]
                        rgba[y0 + dy, x0 + dx, 3] = 255
            placed.append((x0, y0, tw, th))
            PEBBLE_COUNTS[mask] += 1
            break


def make_tile(mask):
    rgba = np.zeros((H, W, 4), dtype=np.uint8)
    PEBBLE_COUNTS[mask] = 0
    if mask == 0:
        return rgba
    if mask == 15:
        rgba[:] = FLOOR_RGBA
        rgba[~INSIDE] = 0
        return rgba

    signed, _, wall_visible, wall_dist = boundary_field(mask)
    rgba[:] = FLOOR_RGBA

    # Raised rocky lip: irregular outer reach on the grass side, rounded
    # boulder tops, then a darker vertical cut face inside the terrain edge.
    # Keep the raised rim close to one even thickness in every direction.
    # The wobble terms are deliberately small: RA gives hand-drawn irregularity,
    # RB only breaks up individual boulders.  Visible rim width is out + d_cap.
    out = 3.05 + 0.36 * RA + 0.17 * RB
    d_cap = 1.525 + 0.17 * RA + 0.21 * RB
    d_wall = 8.45 + 0.625 * RA + 0.36 * RB
    drawn = INSIDE & (signed >= -out)

    # Soft hard-stepped contact shadow on the floor just under the wall.
    shade_w = 4.85 + 0.90 * SH + 0.32 * RA
    shadow = wall_visible & INSIDE & (wall_dist > d_wall) & (wall_dist < d_wall + shade_w)
    deep_shadow = wall_visible & INSIDE & (wall_dist > d_wall) & (wall_dist < d_wall + 2.05 + 0.45 * SH)
    idx = FLOOR_IDX.astype(np.int16)
    idx[shadow] = np.maximum(1, idx[shadow] - 1)
    idx[deep_shadow] = np.maximum(1, FLOOR_IDX[deep_shadow].astype(np.int16) - 2)
    for y, x in zip(*np.nonzero(shadow)):
        rgba[y, x, :3] = FLOOR[FLOOR_NAMES[idx[y, x]]]

    for y, x in zip(*np.nonzero(drawn)):
        d = float(signed[y, x])
        ra, rb, rl = float(RA[y, x]), float(RB[y, x]), float(RL[y, x])
        if d <= d_cap[y, x]:
            # Lit rounded boulder lip.  Colour changes only on large forms
            # (one low-frequency field), never pixel-by-pixel noise.
            gap_out = d + out[y, x]
            cap = out[y, x] + d_cap[y, x]
            q = gap_out / cap
            # All banks share the lighter hand-pixelled palette pass.  Only
            # colour selection changes; every rim/wall boundary and width is
            # untouched.  Dark stays as a thin contour and a few shadow planes.
            if q < 0.14:
                col = RIM["dark"]
            elif q < 0.34 or q > 0.84 or rl < -1.05:
                col = RIM["mid"]
            elif rl > 0.38:
                col = RIM["pale"]
            else:
                col = RIM["light"]
        elif wall_visible[y, x] and wall_dist[y, x] <= d_wall[y, x]:
            # Shaded cut face: broad dark planes, deep crevices at the two
            # rim/wall junctions, and a few large chipped facets.
            dw = float(wall_dist[y, x])
            q = (dw - d_cap[y, x]) / (d_wall[y, x] - d_cap[y, x])
            # Original wall palette, restored verbatim for every tile.  The
            # softer palette pass applies to the raised bank/rim only; the
            # shaded cliff face (WALL) keeps its original dark earth blocks.
            if q < 0.13 or q > 0.89:
                col = WALL["deep"]
            elif rl > 0.92 and q < 0.62:
                col = WALL["light"]
            elif rl > 0.22:
                col = WALL["mid"]
            elif rl > -0.70:
                col = WALL["dark"]
            else:
                col = WALL["deep"]
        else:
            # No wall is exposed on the near side.  The rim stops at the same
            # boulder-top width d_cap in every direction; the low bed simply
            # continues behind it.  Do not widen the visible rim to compensate.
            continue
        rgba[y, x, :3] = col
        rgba[y, x, 3] = 255
    # Sparse loose stones over the finished bed / contact shadow.  They are
    # composited last, only where the current pixel is bare bed.
    scatter_pebbles(mask, rgba, signed, wall_visible, wall_dist, d_wall, shade_w)
    rgba[~drawn] = 0
    return rgba


def build_tiles():
    PEBBLE_COUNTS.clear()
    return [make_tile(m) for m in range(16)]


def build_preview_world(ni=19, nj=15):
    bed = np.zeros((ni, nj), dtype=bool)
    for i in range(ni):
        for j in range(nj):
            t, s = i - j, i + j
            centre = 15.4 + 3.9 * math.sin(2 * math.pi * t / 22.0 + 0.75)
            centre += 0.85 * math.sin(2 * math.pi * t / 8.0 + 0.35)
            half = 1.75 + 0.55 * math.sin(2 * math.pi * t / 13.0 - 0.8)
            bed[i, j] = abs(s - centre) <= half
    return bed


def render_scene(tiles, bed, ni=19, nj=15, margin=24):
    grass64 = Image.open(HERE / "grass7-export.png").convert("RGBA")
    grass = grass64 if grass64.size == (W, H) else grass64.resize((W, H), Image.Resampling.NEAREST)
    width, height = 32 * (ni + nj) + margin * 2, 16 * (ni + nj) + margin * 2
    ox, oy = 32 * (nj - 1) + margin, margin
    canvas = Image.new("RGBA", (width, height), (35, 40, 38, 255))
    for i in range(ni):
        for j in range(nj):
            canvas.alpha_composite(grass, (32 * (i - j) + ox, 16 * (i + j) + oy))
    used = set()
    for p in range(-nj - 1, ni + 2):
        for q in range(-1, ni + nj + 2):
            if (p + q) % 2 == 0:
                continue
            def cell(a, b):
                ii, jj = (a + b) // 2, (b - a) // 2
                return bool(bed[ii, jj]) if 0 <= ii < ni and 0 <= jj < nj else False
            mask = 0
            for bit, (a, b) in zip(BITS, [(p, q - 1), (p + 1, q), (p, q + 1), (p - 1, q)]):
                if cell(a, b):
                    mask |= bit
            if mask:
                used.add(mask)
                canvas.alpha_composite(Image.fromarray(tiles[mask], "RGBA"), (32 * p + ox, 16 * q + oy))
    return canvas, used


def tile_info(mask):
    bits = [corner for bit, corner in zip(BITS, CORNERS) if mask & bit]
    n = len(bits)
    if mask == 0:
        kind, zh, note = "empty", "全陆 · 空瓦片", "全透明｜保留给纯草地层"
    elif mask == 15:
        kind, zh, note = "pure_bed", "全河底 · 纯河床", "整片裸河床｜无岩岸"
    elif n == 1:
        kind, zh, note = "single_bed_corner", f"{bits[0]} 单床角", "凸角｜河床占一个角"
    elif n == 3:
        kind, zh, note = "three_bed_corners", f"{'+'.join(bits)} 三床角", "凹角｜只余一个草角"
    elif n == 2:
        adjacent = mask in (3, 6, 12, 9)
        kind = "straight_bank" if adjacent else "diagonal_saddle"
        zh = f"{'+'.join(bits)} " + ("直岸" if adjacent else "对角双岸")
        note = "直岸｜两相邻角为河床" if adjacent else "对角双岸｜鞍点过渡"
    return {"mask": mask, "hex": f"0x{mask:X}", "row": mask // 4, "col": mask % 4,
            "bed_corners": bits, "kind": kind, "label": zh, "note": note}


def export_atlases(tiles):
    compact = Image.new("RGBA", (4 * W, 4 * H), (0, 0, 0, 0))
    padded = Image.new("RGBA", (4 * W + 5, 4 * H + 5), (0, 0, 0, 0))
    single_dir = HERE / "tiles"
    single_dir.mkdir(exist_ok=True)
    for mask, arr in enumerate(tiles):
        row, col = divmod(mask, 4)
        im = Image.fromarray(arr, "RGBA")
        compact.paste(im, (col * W, row * H))
        padded.paste(im, (1 + col * (W + 1), 1 + row * (H + 1)))
        im.save(single_dir / f"riverbed_mask_{mask:02d}.png", optimize=True)
    compact.save(HERE / "riverbed_master_256x128.png", optimize=True)
    padded.save(HERE / "riverbed_master_261x133_1px_gutter.png", optimize=True)
    return compact, padded


def _font(size, bold=False):
    names = ["msyhbd.ttc", "msyh.ttc"] if bold else ["msyh.ttc", "msyhbd.ttc"]
    for name in names:
        p = Path("C:/Windows/Fonts") / name
        if p.exists():
            return ImageFont.truetype(str(p), size=size)
    return ImageFont.load_default()


def make_annotated_preview(tiles):
    """4x indexed preview. Labels exist only here, never in the RGBA assets."""
    scale, cols, rows = 3, 4, 4
    tw, th = W * scale, H * scale
    margin, gap_x, gap_y, header, footer = 30, 14, 12, 102, 54
    card_w, card_h = tw + 32, th + 64
    cw = margin * 2 + cols * card_w + (cols - 1) * gap_x
    ch = header + rows * card_h + (rows - 1) * gap_y + footer
    canvas = Image.new("RGBA", (cw, ch), (26, 30, 28, 255))
    d = ImageDraw.Draw(canvas)
    title_f, sub_f, head_f, note_f, foot_f = _font(30, True), _font(15), _font(18, True), _font(14), _font(14)
    warm, gold, muted, edge = (239, 228, 206, 255), (214, 174, 112, 255), (163, 166, 151, 255), (59, 64, 55, 255)
    d.rounded_rectangle((margin, 29, margin + 7, 61), radius=3, fill=gold)
    d.text((margin + 19, 23), "干涸河床 · 64×32 母版", font=title_f, fill=warm)
    d.text((margin + 21, 68), "4 × 4 = 16 tiles  ·  native 64 × 32  ·  dry rocky riverbed, no water  ·  3× nearest preview", font=sub_f, fill=muted)
    for mask, arr in enumerate(tiles):
        r, c = divmod(mask, 4)
        info = tile_info(mask)
        x0 = margin + c * (card_w + gap_x)
        y0 = header + r * (card_h + gap_y)
        d.rounded_rectangle((x0, y0, x0 + card_w - 1, y0 + card_h - 1), radius=11, fill=(34, 39, 35, 255), outline=edge, width=1)
        tile_x, tile_y = x0 + 16, y0 + 4
        im = Image.fromarray(arr, "RGBA").resize((tw, th), Image.Resampling.NEAREST)
        canvas.alpha_composite(im, (tile_x, tile_y))
        if mask == 0:
            pts = [(tile_x + tw // 2, tile_y), (tile_x + tw - 1, tile_y + th // 2),
                   (tile_x + tw // 2, tile_y + th - 1), (tile_x, tile_y + th // 2)]
            d.line(pts + [pts[0]], fill=(100, 109, 96, 255), width=2)
        head = f"0x{mask:X} · " + (info["label"] if mask not in (0, 15) else ("全陆 · 空瓦片" if mask == 0 else "全河底 · 纯河床"))
        d.text((x0 + 18, y0 + th + 8), head, font=head_f, fill=gold if mask in (0, 15) else warm)
        d.text((x0 + 18, y0 + th + 34), info["note"], font=note_f, fill=muted)
    foot = "bit: T=1  R=2  B=4  L=8（1 = 该方向为裸露河床） · 单格 64×32 px · 标注仅用于索引预览，成品图集无文字"
    box = d.textbbox((0, 0), foot, font=foot_f)
    d.text(((cw - (box[2] - box[0])) // 2, ch - footer + 12), foot, font=foot_f, fill=muted)
    canvas.convert("RGB").save(HERE / "riverbed_master_tileset_preview.png", optimize=True)


def export_metadata(tiles, used_preview_masks):
    palette = {group: {name: "#%02X%02X%02X" % rgb for name, rgb in values.items()} for group, values in
               (("boulder_rim", RIM), ("cliff_wall", WALL), ("riverbed_floor", FLOOR))}
    infos = []
    for m, arr in enumerate(tiles):
        info = tile_info(m)
        info["opaque_pixels"] = int(np.count_nonzero(arr[:, :, 3]))
        infos.append(info)
    meta = {
        "name": "isometric_dry_riverbed_overlay_4x4_master_64x32",
        "surface": "exposed rocky dry riverbed - no water",
        "layers_visual": [
            "outer raised tan/ochre boulder rim with dark contour cracks",
            "camera-facing inner shaded umber cliff wall descending into the channel (far banks only)",
            "near-bank occlusion: where the raised bank sits between viewer and bed, only its layered tan/ochre top is drawn; the dark cliff face is hidden",
            "ragged dark contact shadow on the low floor",
            "grey-olive tessellated riverbed bottom with darker seams and lighter stone cores",
            "sparse matte hand-pixelled pebbles: mostly in the wall-foot shadow, a few single stones on bare floor",
        ],
        "loose_pebbles": {
            "style": "tiny hand-pixelled four-tone stone sprites, hard pixels, no outline, no antialiasing, no new colours",
            "templates_rows_top_to_bottom": {
                "tiny": [".PL", "LMD"],
                "chip": [".LL.", "LPLD", ".MD."],
                "cobble": [".LLL.", "LPPLL", ".LMDD"],
                "slate": ["..LL..", ".LPLLL", ".LMMDDD"],
            },
            "tones_hex": {"ochre": {k: "#%02X%02X%02X" % v for k, v in PEBBLE_TONES["ochre"].items()},
                          "grey": {k: "#%02X%02X%02X" % v for k, v in PEBBLE_TONES["grey"].items()}},
            "tone_choice": "deterministic RNG: 46% matte ochre, otherwise grey; brightest rim cream is reserved for bank tops, highlights on loose stones cap at rim light",
            "placement": "bare FLOOR pixels only: sample the contact-shadow strip along a visible WALL foot on wall tiles; single stray stones go on rim-only tiles with walls hidden; never on open floor 0xF, empty 0x0, or bank/wall pixels",
            "per_tile_pixel_counts": {f"0x{m:X}": n for m, n in sorted(PEBBLE_COUNTS.items()) if n},
            "total_stamped_footprints": sum(PEBBLE_COUNTS.values()),
            "note": "counts are stamped sprite footprints, including any stone pixel whose colour matches the floor underneath; no pebble overlaps a bank or wall colour",
        },
        "perspective_occlusion": {
            "camera": "front-above; lower on screen is nearer",
            "visible_wall": "only when land is on the far side of the boundary and the low riverbed lies on the camera side",
            "hidden_wall": "near-side rim stops at the same boulder-top width d_cap as every other rim; no WALL colour is drawn there and the low bed continues behind it",
            "riverbank_rim_tone_balance_walls_original": "TERMINOLOGY: riverbank/岸 = raised lit boulder RIM only; river wall/河壁 = shaded vertical cut face WALL. Only RIM colour selection was softened, on every painted bank; the WALL palette is restored verbatim to the original master for every tile. Aggregate pure-RIM pixels, original->final: dark 997->355, mid 402->1262, light 830->722, pale 308->198; RIM total 2537 unchanged. Original pure-WALL totals are restored exactly: deep 608, dark 532, mid 596, light 26; WALL total 1762 unchanged (for example 0xC WALL is back to deep 111 / dark 88 / mid 46 / light 3). Alpha, outlines, rim/wall geometry, floor, contact shadows and all 34 loose pebbles are bit-identical. Counts are pure bank colours before pebbles are composited",
            "rim_width_normal_px": {"formula": "out + d_cap", "mean": 4.575, "std": 0.564, "min": 2.696, "max": 6.232, "p05": 3.592, "p95": 5.487},
            "single_corner_pockets": "masks 0x2 and 0x8: the upper camera-facing arm keeps its dark cut face; only the lower near arm is occluded and shows rim top",
            "corner_projection": "0x7/0xD: each cliff face projects only into the low quadrant incident to its own boundary edge and only along the forward ray from the corner apex; no round distance-to-endpoint cap is added, so walls do not bulge into the bend. 0x6/0xC/0xE: the continuous visible cut face (bent or pointed at the tile centre) is extruded as a whole, with a round join filling the middle so no floor gap can open",
            "corner_fixes": {
                "0x7": "only the camera-facing lower arm of the sole L land corner has a wall; it stays inside low quadrant B (0 pixels in R) and ends along the forward ray without a rounded cap (101 WALL pixels in B)",
                "0xD": "only the lower R-land face is visible; its wall stays in B and is trimmed along the forward boundary ray instead of bulging around the apex (97 WALL pixels in B)",
                "0xE": "far T-land V face is continuous: both wings keep their walls (R 120 / L 120) and the round join fills the lower B middle with 84 more WALL pixels; total 324, no gap under the apex",
                "0xA": "the far T land corner exposes both faces: S0 fills the R low quadrant and S3 fills the L low quadrant; the hidden near B land faces do not truncate either wall (R 108 / L 104 WALL pixels)",
                "0x2": "upper T-land face visible: wall fills the upper part of the R low pocket (108 WALL pixels); lower near arm stays rim-only",
                "0x8": "mirror of 0x2: upper T-land face visible in the L low pocket (104 WALL pixels); lower near arm stays rim-only",
                "0x6": "straight diagonal wall is one continuous face across the central bend; full projection gives R 120 + B 122 = 242 WALL pixels instead of a split band",
                "0xC": "straight diagonal wall is one continuous face across the central bend; full projection gives B 128 + L 120 = 248 WALL pixels instead of a split band",
            },
            "examples": {"0x9": "upper-left bed, lower-right bank on near side: bank top only", "0x6": "lower-right bed, upper-left bank far side: dark wall visible"},
        },
        "native_tile": {"width": W, "height": H, "projection": "2:1 isometric diamond",
                        "format": "PNG RGBA", "hard_alpha_values": [0, 255],
                        "opaque_colours": 12, "antialiasing": False},
        "atlas": {
            "compact": {"file": "riverbed_master_256x128.png", "size": [256, 128], "columns": 4, "rows": 4,
                        "first_tile_xy": [0, 0], "stride_xy": [64, 32], "gutter_px": 0},
            "padded": {"file": "riverbed_master_261x133_1px_gutter.png", "size": [261, 133], "columns": 4, "rows": 4,
                       "first_tile_xy": [1, 1], "stride_xy": [65, 33], "gutter_px": 1,
                       "gutter_colour": "transparent"},
        },
        "atlas_index": "row = floor(mask / 4), col = mask mod 4; masks 0..15 in row-major order",
        "mask_bits": {"T": 1, "R": 2, "B": 4, "L": 8},
        "mask_rule": "bit=1 when that corner's neighbouring world cell is exposed riverbed; mask = T|R|B|L",
        "dual_grid": {"world_cell_px": [64, 32], "overlay_step_px": [32, 16],
                      "world_cell_xy": "cell(i,j) top-left = (32*(i-j), 16*(i+j)) + origin",
                      "overlay_site_xy": "(32*p, 16*q) + origin, p+q odd",
                      "samples": {"T": "(p, q-1)", "R": "(p+1, q)", "B": "(p, q+1)", "L": "(p-1, q)"},
                      "layering": "draw a continuous grass layer first, then alpha-composite odd-site overlay tiles; skip mask0"},
        "palette_hex": palette,
        "tiles": infos,
        "preview_only": {"grass_tile": "grass7-export.png (user supplied, untouched, not part of atlas outputs)",
                         "masks_exercised_in_demo": sorted(used_preview_masks)},
    }
    (HERE / "riverbed_master_tileset.json").write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def validate(tiles, compact, padded, used_masks):
    assert compact.mode == padded.mode == "RGBA"
    assert compact.size == (256, 128) and padded.size == (261, 133)
    all_palette = {group[k] for group in (RIM, WALL, FLOOR) for k in group}
    opaque_total, counts = 0, {}
    for m, a in enumerate(tiles):
        assert a.shape == (H, W, 4) and a.dtype == np.uint8
        alpha = a[:, :, 3]
        assert set(np.unique(alpha).tolist()) <= {0, 255}
        assert not np.any(alpha[~INSIDE])
        if m == 0:
            assert not np.any(alpha)
        if m == 15:
            assert np.all(alpha[INSIDE] == 255) and not np.any(alpha[~INSIDE])
        cols = {tuple(c) for c in a[alpha == 255][:, :3].tolist()}
        assert cols <= all_palette
        assert all(r > g > b for r, g, b in cols), "palette must stay warm earth; no blue water tones"
        for c in cols:
            counts[tuple(c)] = counts.get(tuple(c), 0) + int(np.sum(np.all(a[:, :, :3] == c, axis=2) & (alpha == 255)))
        opaque_total += int(np.count_nonzero(alpha))
        r, c = divmod(m, 4)
        crop_p = np.asarray(padded)[1 + r * 33:1 + r * 33 + H, 1 + c * 65:1 + c * 65 + W]
        crop_c = np.asarray(compact)[r * H:(r + 1) * H, c * W:(c + 1) * W]
        assert np.array_equal(crop_p, a) and np.array_equal(crop_c, a)
    assert counts and set(counts) == all_palette, "all 12 colours should be exercised"
    wall_rgb = set(WALL.values())
    def wall_mask(a):
        return np.array([[tuple(int(v) for v in a[y, x, :3]) in wall_rgb for x in range(W)] for y in range(H)], dtype=bool)
    w7 = wall_mask(tiles[0x7])
    assert not np.any(w7 & (QUAD == 1)), "0x7: visible wall must not spill into the R low quadrant"
    assert np.count_nonzero(w7 & (QUAD == 2)) > 0, "0x7: B-side visible wall missing"
    assert not np.any(w7 & (QUAD == 0) | w7 & (QUAD == 3)), "0x7: wall must stay in the B quadrant only"
    wa = wall_mask(tiles[0xA])
    assert np.count_nonzero(wa & (QUAD == 1)) > 0 and np.count_nonzero(wa & (QUAD == 3)) > 0, "0xA: both camera-facing wall wings must be complete"
    w2 = wall_mask(tiles[0x2]); w8 = wall_mask(tiles[0x8]); wd = wall_mask(tiles[0xD])
    w6 = wall_mask(tiles[0x6]); wc = wall_mask(tiles[0xC]); we = wall_mask(tiles[0xE])
    assert np.count_nonzero(w2 & (QUAD == 1)) > 0 and not np.any(w2 & ~(QUAD == 1)), "0x2: upper-facing wall belongs only to the R pocket quadrant"
    assert np.count_nonzero(w8 & (QUAD == 3)) > 0 and not np.any(w8 & ~(QUAD == 3)), "0x8: upper-facing wall belongs only to the L pocket quadrant"
    assert np.count_nonzero(wd & (QUAD == 2)) > 0 and not np.any(wd & ~(QUAD == 2)), "0xD: only the B-side lower face is visible"
    assert int(w6.sum()) == 242 and int((w6 & (QUAD == 1)).sum()) == 120 and int((w6 & (QUAD == 2)).sum()) == 122, "0x6: continuous straight wall counts changed"
    assert int(wc.sum()) == 248 and int((wc & (QUAD == 2)).sum()) == 128 and int((wc & (QUAD == 3)).sum()) == 120, "0xC: continuous straight wall counts changed"
    assert int((we & (QUAD == 1)).sum()) == 120 and int((we & (QUAD == 3)).sum()) == 120 and int((we & (QUAD == 2)).sum()) == 84 and int(we.sum()) == 324, "0xE: joined V wall counts changed"
    print("corner walls: 0x7 R-quadrant wall pixels =", int(np.count_nonzero(w7 & (QUAD == 1))),
          "| 0xA R/L wall pixels =", int(np.count_nonzero(wa & (QUAD == 1))), "/", int(np.count_nonzero(wa & (QUAD == 3))))
    print("corner update: 0x2 R =", int(w2.sum()), "| 0x8 L =", int(w8.sum()), "| 0x7 B =", int(w7.sum()),
          "| 0xD B =", int(wd.sum()), "| 0xE R/B/L =", int((we & (QUAD == 1)).sum()),
          "/", int((we & (QUAD == 2)).sum()), "/", int((we & (QUAD == 3)).sum()))
    print("continuous joins: 0x6 R/B =", int((w6 & (QUAD == 1)).sum()), "/", int((w6 & (QUAD == 2)).sum()),
          "= total", int(w6.sum()), "| 0xC B/L =", int((wc & (QUAD == 2)).sum()), "/", int((wc & (QUAD == 3)).sum()),
          "= total", int(wc.sum()), "| 0xE total", int(we.sum()))
    pa = np.asarray(padded)
    occupied = np.zeros((133, 261), dtype=bool)
    for r in range(4):
        for c in range(4):
            occupied[1 + r * 33:1 + r * 33 + H, 1 + c * 65:1 + c * 65 + W] = True
    assert not np.any(pa[~occupied])
    # Noise fields and procedural stone fields are periodic over both dual-grid lattice vectors.
    for f in (RA, RB, SH, RL):
        assert np.allclose(f, np.roll(f, (16, 32), axis=(0, 1)), atol=1e-10)
        assert np.allclose(f, np.roll(f, (16, -32), axis=(0, 1)), atol=1e-10)
    assert np.allclose(FLOOR_IDX, np.roll(FLOOR_IDX, (16, 32), axis=(0, 1)), atol=1e-8)
    assert np.allclose(FLOOR_IDX, np.roll(FLOOR_IDX, (16, -32), axis=(0, 1)), atol=1e-8)
    assert all(PEBBLE_COUNTS.get(m, 0) == n for m, n in PEBBLE_TARGETS.items()), "pebble scatter targets not met"
    assert PEBBLE_COUNTS.get(0x00, 0) == 0 and PEBBLE_COUNTS.get(0x0F, 0) == 0, "open floor 0xF / empty tile must stay clean"
    print("loose pebbles:", {f"0x{m:X}": n for m, n in sorted(PEBBLE_COUNTS.items()) if n}, "| total", sum(PEBBLE_COUNTS.values()))
    print("VALID: production master, native 64x32 RGBA; padded slicing atlas verified")
    print("opaque pixels:", opaque_total, "| distinct opaque colours:", len(counts), "(warm earth only; no water/foam)")
    for group, vals in (("rim", RIM), ("wall", WALL), ("floor", FLOOR)):
        for name, rgb in vals.items():
            print(f"  {group:5s} {name:5s} #{rgb[0]:02X}{rgb[1]:02X}{rgb[2]:02X} : {counts.get(rgb, 0)}")
    print("masks exercised by demo scene:", sorted(used_masks))


if __name__ == "__main__":
    tiles = build_tiles()
    compact, padded = export_atlases(tiles)
    make_annotated_preview(tiles)
    bed = build_preview_world()
    scene, used = render_scene(tiles, bed)
    scene.convert("RGB").save(HERE / "riverbed_demo_scene.png", optimize=True)
    export_metadata(tiles, used)
    validate(tiles, compact, padded, used)

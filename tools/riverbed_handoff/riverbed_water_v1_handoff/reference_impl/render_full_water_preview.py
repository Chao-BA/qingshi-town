"""Fixed brim-full water look — offline visual prototype (64x32 riverbed).

One state only: the riverbed tiles + pebbles remain underneath a translucent
blue-teal body of water.  Only two optical layers are added:
  1. a semi-transparent water tint (alpha roughly 0.73-0.88, nominal 0.80), so cobbles,
     pebbles and the submerged cut wall remain visible;
  2. moving surface light.  The default is thin caustic ribbons; the alternate
     ``--wave-v2`` look replaces them with softer, horizontally stretched
     travelling ripple glints on the -2px water (useful for side-by-side review).
The animation is generated in screen/world space, so the ribbon layout does
not repeat on the 32x16 tile lattice.  It previews the intended Godot shader.
"""
from __future__ import annotations

from pathlib import Path
import sys
import math
import numpy as np
from PIL import Image, ImageFilter

import generate_riverbed_master as g
import full_water_masks as proto

HERE = Path(__file__).resolve().parent
ARGS = sys.argv[1:]
DEEP_DEMO = "--deep" in ARGS
WAVE_V2 = "--wave-v2" in ARGS
FOAM_STATIC = "--foam" in ARGS
FOAM_MOVING = "--foam-move" in ARGS
if FOAM_STATIC and FOAM_MOVING:
    raise SystemExit("choose either --foam (static froth) or --foam-move (advancing waves)")
LEVEL_ARGS = [a for a in ARGS if a in ("0", "1", "2")]
LOWER_PX = int(LEVEL_ARGS[0]) if LEVEL_ARGS else 0
if LOWER_PX not in (0, 1, 2):
    raise SystemExit("usage: render_full_water_preview.py [0|1|2] [--deep] [--wave-v2] [--foam | --foam-move]")
proto.WATER = proto.lowered(LOWER_PX)
OUT_PREFIX = "full_water" if LOWER_PX == 0 else f"full_water_low{LOWER_PX}"
if DEEP_DEMO:
    OUT_PREFIX += "_deep"
if WAVE_V2:
    OUT_PREFIX += "_glint_v2"
if FOAM_STATIC:
    OUT_PREFIX += "_foam"
if FOAM_MOVING:
    OUT_PREFIX += "_foam_move"
NI, NJ = 19, 15
MARGIN = 24
OX, OY = 32 * (NJ - 1) + MARGIN, MARGIN

# ---------------------------------------------------------------------------
# Dry substrate + coverage from the accepted fixed full-water line
# ---------------------------------------------------------------------------
_bed = g.build_preview_world()
BASE_IMG, USED = g.render_scene(proto.FINAL, _bed)
BASE = np.asarray(BASE_IMG.convert("RGB")).astype(np.float32)
CH, CW = BASE.shape[:2]
WET = np.zeros((CH, CW), bool)
for p in range(-NJ - 1, NI + 2):
    for q in range(-1, NI + NJ + 2):
        if (p + q) % 2 == 0:
            continue

        def cell(a, b):
            ii, jj = (a + b) // 2, (b - a) // 2
            return bool(_bed[ii, jj]) if 0 <= ii < NI and 0 <= jj < NJ else False

        mask = 0
        for bit, (a, b) in zip(g.BITS, [(p, q - 1), (p + 1, q), (p, q + 1), (p - 1, q)]):
            if cell(a, b):
                mask |= bit
        if mask:
            x0, y0 = 32 * p + OX, 16 * q + OY
            wm = proto.WATER[mask]
            x1, y1 = min(CW, x0 + 64), min(CH, y0 + 32)
            if x1 > 0 and y1 > 0 and x0 < CW and y0 < CH:
                sx0, sy0 = max(0, -x0), max(0, -y0)
                WET[max(0, y0):y1, max(0, x0):x1] |= wm[sy0:sy0 + (y1 - max(0, y0)), sx0:sx0 + (x1 - max(0, x0))]

YY, XX = np.indices((CH, CW), dtype=np.float32)
LOOP_SECONDS = 3.84
N_FRAMES = 32
# One fixed brim-full state.  Nominal opacity was raised from 0.596 -> 0.68
# -> 0.80.  At 80% the original honeycomb bed sits much more quietly beneath
# the blue-grey water but is still faintly visible.  Lowering the waterline
# only changes coverage; it does not change this opacity.
BODY_OPACITY = 0.80

# Bathymetry proxy for the deep-water visual demo (optional, --deep).
# Blurring the wet coverage turns distance-from-bank into a smooth 0..1 field.
if DEEP_DEMO:
    _mask_img = Image.fromarray((WET * 255).astype(np.uint8), "L")
    _soft = np.asarray(_mask_img.filter(ImageFilter.GaussianBlur(radius=13)), dtype=np.float32) / 255.0
    DEPTH = np.clip((_soft - 0.5) * 2.0, 0.0, 1.0) ** 1.12
    print("depth field quantiles on wet pixels:", np.quantile(DEPTH[WET], [0.05, 0.25, 0.5, 0.75, 0.95]).round(3))
else:
    DEPTH = np.zeros((CH, CW), np.float32)


def loop_modes(seed, count, kmin, kmax, angle_lo, angle_hi, cycles_pool):
    """Same spatial spectrum as the tuning lab, with loop-safe time phases."""
    rng = np.random.default_rng(seed)
    out = []
    for i in range(count):
        ang = rng.uniform(angle_lo, angle_hi)
        k = rng.uniform(kmin, kmax)
        kx, ky = k * np.cos(ang), k * np.sin(ang)
        ph = rng.uniform(0, 2 * np.pi)
        amp = 1.0 / (0.4 + 0.15 * i) ** 0.35
        cycles = int(rng.choice(cycles_pool))
        om = cycles * 2 * np.pi / LOOP_SECONDS
        out.append((kx, ky, ph, om, amp))
    return out


BROAD = loop_modes(20261223, 9, 0.012, 0.041, 0, 2 * np.pi, [0])
RIBBON = loop_modes(7103, 10, 0.16, 0.48, -0.55, 0.55, [-2, -1, 1, 1, 2])
SOFT = loop_modes(9917, 9, 0.035, 0.12, 0, 2 * np.pi, [-1, 0, 0, 1])
ENVELOPE = loop_modes(4409, 8, 0.050, 0.145, 0, 2 * np.pi, [-1, 0, 1])
BROAD_FIELD = None


def field(modeset, t):
    out = np.zeros((CH, CW), np.float32)
    for kx, ky, ph, om, amp in modeset:
        out += amp * (np.cos(kx * XX + ky * YY + ph + om * t)
                      + 0.28 * np.cos(0.61 * kx * XX - 1.27 * ky * YY + 1.7 * ph - om * t + 1.0))
    return out / np.std(out)


# ---------------------------------------------------------------------------
# Wave v2 look: travelling wind-ripple glints instead of thin contour loops.
# Modes are loop-safe (integer phase turns over LOOP_SECONDS).
# ---------------------------------------------------------------------------
def alt_modes(seed, count, kmin, kmax, ang_lo, ang_hi, cycles_pool, decay):
    rng = np.random.default_rng(seed)
    out = []
    for i in range(count):
        ang = rng.uniform(ang_lo, ang_hi)
        k = rng.uniform(kmin, kmax)
        kx, ky = k * math.cos(ang), k * math.sin(ang)
        ph = rng.uniform(0, 2 * math.pi)
        amp = 1.0 / (0.55 + decay * i) ** 0.32
        cycles = int(rng.choice(cycles_pool))
        om = cycles * 2 * math.pi / LOOP_SECONDS
        out.append((kx, ky, ph, om, amp))
    return out


def alt_field(modeset, t):
    out = np.zeros((CH, CW), np.float32)
    for kx, ky, ph, om, amp in modeset:
        out += amp * np.cos(kx * XX + ky * YY + ph + om * t)
    return out / np.std(out)


BROAD_V2 = alt_modes(20261224, 8, 0.012, 0.040, 0, 2 * math.pi, [-1, 0, 0, 1], 0.16)
RIP_V2 = alt_modes(8841, 10, 0.24, 0.58, 1.22, 1.92, [1, 1, 2, 2, -1], 0.14)
CROSS_V2 = alt_modes(5573, 6, 0.15, 0.30, -0.28, 0.28, [1, 2, -1], 0.17)
ENV_V2 = alt_modes(9901, 9, 0.035, 0.11, 0, 2 * math.pi, [-1, 0, 0, 1], 0.16)

# ---------------------------------------------------------------------------
# Optional shoreline froth.
#   --foam       : STATIC broken froth frozen in world space.
#   --foam-move  : successive foam crests that travel shoreward (d -> 0),
#                  fade out at the bank, with the next crest taking over.
# Both are painted after the water body and its moving horizontal glints.
# ---------------------------------------------------------------------------
def _erode4(m):
    p = np.pad(m, 1, constant_values=False)
    return p[1:-1, 1:-1] & p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]


if FOAM_STATIC or FOAM_MOVING:
    DEPTH_PX = np.zeros((CH, CW), np.int16)
    _cur = WET.copy()
    for _k in range(1, 12):
        _ne = _erode4(_cur)
        DEPTH_PX[_cur & ~_ne] = _k
        _cur = _ne
    DEPTH_PX[_cur] = 12

    def _static_ripple_noise(seed, count, kmin, kmax, decay=0.16):
        return alt_field(alt_modes(seed, count, kmin, kmax, 0, 2 * math.pi, [0], decay), 0.0)

    # Large calm/patchy weather + medium foam clumps + tiny bubble breaks.
    _foam_c1 = _static_ripple_noise(3101, 8, 0.085, 0.24)
    _foam_m1 = _static_ripple_noise(7723, 12, 0.33, 0.82)
    _foam_f1 = _static_ripple_noise(9151, 10, 0.78, 1.52, 0.10)
    _foam_score = 0.55 * _foam_c1 + 0.85 * _foam_m1 + 0.28 * _foam_f1
    _foam_score = _foam_score / np.std(_foam_score)

if FOAM_STATIC:
    _ring1 = WET & (DEPTH_PX == 1)
    _fq = [float(np.quantile(_foam_score[_ring1], q)) for q in (0.30, 0.72, 0.93)]
    _foam_width = np.zeros((CH, CW), np.int16)
    _foam_width[_foam_score > _fq[0]] = 1
    _foam_width[_foam_score > _fq[1]] = 2
    _foam_width[_foam_score > _fq[2]] = 3
    FOAM_MASK = np.zeros((CH, CW), bool)
    FOAM_COLOR = np.zeros((CH, CW, 3), np.float32)
    # Core: warm white.  Middle: lit foam.  Inner skirt: cool pale froth.
    for _d, _col in zip((1, 2, 3), ((244, 246, 235), (225, 238, 229), (188, 218, 213))):
        _fm = WET & (DEPTH_PX == _d) & (_foam_width >= _d)
        FOAM_MASK |= _fm
        FOAM_COLOR[_fm] = _col
    print(f"static foam: {int(FOAM_MASK.sum())} pixels, rings "
          f"{[int((FOAM_MASK & (DEPTH_PX == d)).sum()) for d in (1, 2, 3)]}")
elif not FOAM_MOVING:
    FOAM_MASK = np.zeros((CH, CW), bool)
    FOAM_COLOR = np.zeros((CH, CW, 3), np.float32)

if FOAM_MOVING:
    # Static patchiness decides which stretches of bank are calm (no foam)
    # and which are active surf zones.  WOBBLE makes the fronts meander.
    _m_gate = 0.82 * _foam_c1 + 0.42 * _foam_m1
    _foam_gate = _m_gate / np.std(_m_gate)
    _m_wob = 0.72 * _foam_c1 + 0.30 * _foam_m1
    _foam_wobble = _m_wob / np.std(_m_wob)
    FOAM_WAVELENGTH = 4.0       # native px between successive fronts
    FOAM_MAX_DEPTH = 9.0        # outer limit of the lapping zone (native px)
    FOAM_LOOPS = 2.0            # front cycles per 3.84 s GIF loop
    FOAM_SIGMA = 0.82           # crest half-thickness in native px

    def moving_foam(t):
        """Return RGBA foam layer for time t; crests drift toward d=0."""
        deff = DEPTH_PX.astype(np.float32) + _foam_wobble * 0.48
        phase = deff / FOAM_WAVELENGTH + FOAM_LOOPS * t / LOOP_SECONDS + 0.25
        # Periodic set of compact strokes.  As t grows the peak depths fall.
        front = np.exp(-((np.cos(2 * np.pi * phase) - 1.0)
                         / (2 * np.pi * FOAM_SIGMA / FOAM_WAVELENGTH)) ** 2)
        # Fade out when reaching the shore and fade in from open water.
        depn = np.clip(DEPTH_PX.astype(np.float32) / FOAM_MAX_DEPTH, 0.0, 1.0)
        env = np.clip(np.sin(np.pi * depn), 0.0, 1.0) ** 0.85
        coverage = np.clip((_foam_gate - 0.02) / 1.15, 0.0, 1.0)
        val = np.clip(front * env * coverage, 0.0, 1.0)
        val[~WET] = 0.0
        rgba = np.zeros((CH, CW, 4), np.uint8)
        # Three pale froth tones + a warm-white bright crest.
        for thr, rgb in ((0.20, (168, 207, 208)), (0.36, (207, 229, 222)),
                         (0.56, (235, 242, 232)), (0.76, (248, 249, 240))):
            m = val > thr
            rgba[m, :3] = rgb
            rgba[m, 3] = 255
        return rgba

    print(f"moving foam: wavelength {FOAM_WAVELENGTH:.1f}px, lapping zone <= {FOAM_MAX_DEPTH:.0f}px, "
          f"{FOAM_LOOPS:.0f} front cycles / {LOOP_SECONDS:.2f}s")


def over(base, rgb, alpha, mask):
    a = np.clip(alpha, 0, 1)[..., None]
    out = base * (1 - a) + np.array(rgb, np.float32) * a
    return np.where(mask[..., None], out, base)


def frame(t=0.0):
    global BROAD_FIELD
    if WAVE_V2:
        broad = alt_field(BROAD_V2, t)      # slow travelling swell brightness
    else:
        if BROAD_FIELD is None:
            BROAD_FIELD = field(BROAD, 0.0)
        broad = BROAD_FIELD
    out = BASE.copy()

    # 1. Translucent water volume.  Tint is desaturated slate-blue; opacity is
    # deliberately below unity everywhere, so the stone mosaic, the loose
    # pebbles and the submerged cut wall show through the water colour.
    shade = np.clip(broad / 3.0, -1, 1)
    if DEEP_DEMO:
        # Depth here is a visual bathymetry proxy: shallow near exposed banks,
        # deeper toward the middle of wide pools, shallow in narrow channels.
        # Clear/slate-teal shallows let more bed through; far pools get denser,
        # darker blue-green water that swallows the bed contrast.
        d = DEPTH
        # shallow (0) -> medium (0.5) -> deep (1)
        c0 = np.array((79.0, 143.0, 158.0), np.float32)
        c1 = np.array((45.0, 112.0, 146.0), np.float32)
        c2 = np.array((23.0, 68.0, 108.0), np.float32)
        wmid = np.clip(d * 2.0, 0.0, 1.0)[..., None]
        wdeep = np.clip((d - 0.5) * 2.0, 0.0, 1.0)[..., None]
        tint_d = (c0 * (1 - wmid) + c1 * wmid) * (1 - wdeep) + c2 * wdeep
        # Keep the approved 80% body opacity at the shallow rim, then add
        # up to +0.10 opacity in deep pool cores.  Depth must not make the
        # banks clearer again than the accepted v2 look.
        a_d = (0.80 + 0.10 * d ** 1.15) + 0.026 * np.tanh(broad * 0.9)
        tint = tint_d + shade[..., None] * np.array((-6.0, -4.0, -2.0), np.float32)
        a3 = np.clip((a_d + 0.022 * shade)[..., None], 0, 1)
        DEEP_VIS = 1.0 - 0.38 * d
    else:
        if WAVE_V2:
            a_body = BODY_OPACITY + 0.050 * np.tanh(broad * 0.9)
            col = np.array((47.0, 112.0, 145.0), np.float32)
        else:
            a_body = BODY_OPACITY + 0.045 * np.tanh(broad * 0.9)
            col = np.array((49.0, 111.0, 141.0), np.float32)
        tint = col[None, None, :] + shade[..., None] * np.array((-7.0, -5.0, -2.0), np.float32)
        a3 = np.clip((a_body + 0.03 * shade)[..., None], 0, 1)
        DEEP_VIS = 1.0
    water = a3 * tint + (1 - a3) * BASE
    out = np.where(WET[..., None], water, out)

    if WAVE_V2:
        # Soft horizontal crests of reflected sky + slightly brighter hearts.
        # Mostly-vertical wavevectors make crests long in screen-x and short in
        # y; the slow envelope lets individual glints breathe in and out.
        W = alt_field(RIP_V2, t) + 0.22 * alt_field(CROSS_V2, t)
        W = W / np.std(W)
        env = alt_field(ENV_V2, t)
        gate = np.clip((env + 0.42) * 0.88, 0.0, 1.0)
        glow = np.clip((W - 0.44) / 1.50, 0.0, 1.0) ** 1.2
        heart = np.clip((W - 1.02) / 0.95, 0.0, 1.0) ** 1.1
        a_soft = np.clip(0.44 * glow * (0.28 + 0.72 * gate) * DEEP_VIS, 0.0, 0.42)
        a_heart = np.clip(0.52 * heart * gate * DEEP_VIS, 0.0, 0.54)
        m_soft = WET & (glow > 0.035)
        m_heart = WET & (heart > 0.025)
        out = over(out, (124, 184, 202), a_soft, m_soft)
        out = over(out, (186, 224, 229), a_heart, m_heart)
    else:
        # Original look: thin moving caustic ribbons. A directional interference
        # field gives curving crests; slower fields break them into ribbons.
        R = field(RIBBON, t) + 0.42 * field(SOFT, t * 0.5)
        R = R / np.std(R)
        env = field(ENVELOPE, t)
        core = np.exp(-((R - 1.02) / 0.105) ** 2)
        halo = np.exp(-((R - 0.91) / 0.22) ** 2)
        gate = np.clip((env + 0.10) * 1.15, 0.0, 1.0)
        m_halo = WET & (halo > 0.24) & (gate > 0.32)
        m_core = WET & (core > 0.40) & (gate > 0.42)
        out = over(out, (128, 181, 195), np.clip(halo * 0.34 * gate * DEEP_VIS, 0, 0.38), m_halo)
        out = over(out, (183, 217, 220), np.clip(core * 0.68 * gate * DEEP_VIS, 0, 0.72), m_core)
    if FOAM_STATIC:
        out = np.where(FOAM_MASK[..., None], FOAM_COLOR, out)
    elif FOAM_MOVING:
        _mf = moving_foam(t)
        _mm = _mf[..., 3] > 0
        out = np.where(_mm[..., None], _mf[..., :3].astype(np.float32), out)
    return np.clip(np.rint(out), 0, 255).astype(np.uint8)


def main():
    frames = []
    for i in range(N_FRAMES):
        t = LOOP_SECONDS * i / N_FRAMES
        arr = frame(t)
        im = Image.fromarray(arr, "RGB")
        frames.append(im)
    frames[0].save(HERE / f"{OUT_PREFIX}_preview.png")

    # detail crop (native pixels, 5x nearest) exposes the translucency clearly
    crop = (70, 180, 440, 325)
    detail = frames[0].crop(crop).resize(((crop[2] - crop[0]) * 5, (crop[3] - crop[1]) * 5), Image.Resampling.NEAREST)
    detail.save(HERE / f"{OUT_PREFIX}_preview_detail_5x.png")

    # Motion strip: four equally spaced moments, same left-basin crop, 3x.
    sample_idx = (0, 4, 8, 12) if FOAM_MOVING else (0, 8, 16, 24)
    picks = [frames[i].crop((70, 180, 440, 300)) for i in sample_idx]
    w, h = picks[0].size
    strip = Image.new("RGB", (w * 3 * 2, h * 3 * 2), (24, 31, 37))
    for k, im in enumerate(picks):
        z = im.resize((w * 3, h * 3), Image.Resampling.NEAREST)
        strip.paste(z, ((k % 2) * w * 3, (k // 2) * h * 3))
    strip.save(HERE / f"{OUT_PREFIX}_motion_strip.png")

    # Seamless 32-frame GIF.  A shared adaptive palette avoids palette flicker.
    master = frames[0].quantize(colors=160, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    gif_frames = [im.quantize(palette=master, dither=Image.Dither.NONE) for im in frames]
    gif_frames[0].save(HERE / f"{OUT_PREFIX}_wave_loop.gif", save_all=True, append_images=gif_frames[1:], duration=120, loop=0, optimize=False, disposal=1)
    if FOAM_STATIC:
        foam_rgba = np.zeros((CH, CW, 4), np.uint8)
        foam_rgba[FOAM_MASK, :3] = FOAM_COLOR[FOAM_MASK].astype(np.uint8)
        foam_rgba[FOAM_MASK, 3] = 255
        Image.fromarray(foam_rgba, "RGBA").save(HERE / "foam_layer_static_rgba.png")
    elif FOAM_MOVING:
        # Transparent example layer for frame 0 only; every frame of the GIF
        # carries its own advancing crest phase.
        Image.fromarray(moving_foam(0.0), "RGBA").save(HERE / "foam_layer_moving_frame00_rgba.png")
    print(f"rendered {N_FRAMES} frames at drop {LOWER_PX}px, loop {LOOP_SECONDS:.2f}s; wet px {int(WET.sum())}/{CW*CH} ({100*WET.sum()/(CW*CH):.1f}%)")
    print("water coverage in atlas per mask:", [int(x.sum()) for x in proto.WATER])


if __name__ == "__main__":
    main()

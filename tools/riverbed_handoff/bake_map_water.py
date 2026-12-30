"""按任意河道掩码烘焙 32 帧 RGBA 水体覆盖层（与交接包 golden 公式同源）。

输入 bed.txt：每行一串 '0'/'1'，bed[i][j]（i=x 范围 w，j=y 范围 h），
与 scripts/riverbed_common.gd::bed_from_rows(rows) 的输出一致。
输出 out/water_frame_00..31.png（1136x592 等动态尺寸），与底图无关的直通 alpha 层：
    out = C*A + BASE*(1-A)
不修改交接包任何文件。
"""
from __future__ import annotations

import argparse
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2]          # godot-game/
REF_DIR = ROOT / "tools/riverbed_handoff/riverbed_water_v1_handoff/reference_impl"
sys.path.insert(0, str(REF_DIR))
import generate_riverbed_master as g               # noqa: E402
import full_water_masks as proto                   # noqa: E402

proto.WATER = proto.lowered(2)                     # 定稿「低2px满水线」
LOOP_SECONDS = 3.84
N_FRAMES = 32
MARGIN = 24


def alt_modes(seed, count, kmin, kmax, ang_lo, ang_hi, cycles_pool, decay):
    rng = np.random.default_rng(seed)
    out = []
    for i in range(count):
        ang = rng.uniform(ang_lo, ang_hi)
        k = rng.uniform(kmin, kmax)
        kx, ky = k * np.cos(ang), k * np.sin(ang)
        ph = rng.uniform(0, 2 * np.pi)
        amp = 1.0 / (0.55 + decay * i) ** 0.32
        cycles = int(rng.choice(cycles_pool))
        om = cycles * 2 * np.pi / LOOP_SECONDS
        out.append((kx, ky, ph, om, amp))
    return out


def alt_field(modeset, t, XX, YY):
    out = np.zeros_like(XX, np.float32)
    for kx, ky, ph, om, amp in modeset:
        out += amp * np.cos(kx * XX + ky * YY + ph + om * t)
    return out / np.std(out)


def over_rgba(A, C, rgb, alpha, mask):
    """标准 over 折叠进等效直通 (A, C)，与底图无关。"""
    a = np.clip(alpha, 0.0, 1.0)
    A_new = np.where(mask, A * (1.0 - a) + a, A)
    col = np.array(rgb, np.float32)[None, None, :]
    num = A[..., None] * (1.0 - a[..., None]) * C + a[..., None] * col
    den = np.maximum(A_new[..., None], 1e-9)
    C_new = np.where(mask[..., None], num / den, C)
    return A_new, C_new


def erode4(m):
    p = np.pad(m, 1, constant_values=False)
    return p[1:-1, 1:-1] & p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]


def build_fields(bed_lines):
    ni = len(bed_lines)           # bed 第一维 = 布局列数 w
    nj = len(bed_lines[0])        # bed 第二维 = 布局行数 h
    for line in bed_lines:
        if len(line) != nj:
            raise ValueError("bed.txt 各行列数不一致")
    OX, OY = 32 * (nj - 1) + MARGIN, MARGIN
    CW = 32 * (ni + nj) + MARGIN * 2
    CH = 16 * (ni + nj) + MARGIN * 2
    bed = [[c == "1" for c in line] for line in bed_lines]

    def cell(a, b):
        ii, jj = (a + b) // 2, (b - a) // 2
        return bool(bed[ii][jj]) if 0 <= ii < ni and 0 <= jj < nj else False

    WET = np.zeros((CH, CW), bool)
    for p in range(-nj - 1, ni + 2):
        for q in range(-1, ni + nj + 2):
            if (p + q) % 2 == 0:
                continue
            mask = 0
            for bit, (a, b) in zip(g.BITS, [(p, q - 1), (p + 1, q), (p, q + 1), (p - 1, q)]):
                if cell(a, b):
                    mask |= bit
            if not mask:
                continue
            x0, y0 = 32 * p + OX, 16 * q + OY
            wm = proto.WATER[mask]
            x1, y1 = min(CW, x0 + 64), min(CH, y0 + 32)
            if x1 > 0 and y1 > 0 and x0 < CW and y0 < CH:
                sx0, sy0 = max(0, -x0), max(0, -y0)
                WET[max(0, y0):y1, max(0, x0):x1] |= wm[
                    sy0:sy0 + (y1 - max(0, y0)), sx0:sx0 + (x1 - max(0, x0))]

    YY, XX = np.indices((CH, CW), dtype=np.float32)
    _soft = np.asarray(Image.fromarray((WET * 255).astype(np.uint8), "L")
                       .filter(ImageFilter.GaussianBlur(radius=13)), dtype=np.float32) / 255.0
    DEPTH = np.clip((_soft - 0.5) * 2.0, 0.0, 1.0) ** 1.12

    DEPTH_PX = np.zeros((CH, CW), np.int16)
    _cur = WET.copy()
    for k in range(1, 12):
        _ne = erode4(_cur)
        DEPTH_PX[_cur & ~_ne] = k
        _cur = _ne
    DEPTH_PX[_cur] = 12

    broad_modes = alt_modes(20261224, 8, 0.012, 0.040, 0, 2 * np.pi, [-1, 0, 0, 1], 0.16)
    rip = alt_modes(8841, 10, 0.24, 0.58, 1.22, 1.92, [1, 1, 2, 2, -1], 0.14)
    cross = alt_modes(5573, 6, 0.15, 0.30, -0.28, 0.28, [1, 2, -1], 0.17)
    env = alt_modes(9901, 9, 0.035, 0.11, 0, 2 * np.pi, [-1, 0, 0, 1], 0.16)
    noise = [(3101, 8, 0.085, 0.24, 0.16), (7723, 12, 0.33, 0.82, 0.16), (9151, 10, 0.78, 1.52, 0.10)]
    c1 = alt_field(alt_modes(noise[0][0], noise[0][1], noise[0][2], noise[0][3], 0, 2 * np.pi, [0], noise[0][4]), 0.0, XX, YY)
    m1 = alt_field(alt_modes(noise[1][0], noise[1][1], noise[1][2], noise[1][3], 0, 2 * np.pi, [0], noise[1][4]), 0.0, XX, YY)
    foam_gate = (0.82 * c1 + 0.42 * m1)
    foam_gate /= np.std(foam_gate)
    foam_wobble = (0.72 * c1 + 0.30 * m1)
    foam_wobble /= np.std(foam_wobble)
    return {
        "CW": CW, "CH": CH, "WET": WET, "DEPTH": DEPTH, "DEPTH_PX": DEPTH_PX,
        "XX": XX, "YY": YY, "broad_modes": broad_modes, "rip": rip, "cross": cross, "env": env,
        "foam_gate": foam_gate, "foam_wobble": foam_wobble,
    }


def layer_for(f, t):
    WET = f["WET"]
    DEPTH = f["DEPTH"]
    DEPTH_PX = f["DEPTH_PX"]
    XX, YY = f["XX"], f["YY"]
    broad = alt_field(f["broad_modes"], t, XX, YY)
    shade = np.clip(broad / 3.0, -1.0, 1.0)
    d = DEPTH
    A = np.zeros((f["CH"], f["CW"]), np.float32)
    C = np.zeros((f["CH"], f["CW"], 3), np.float32)

    c0 = np.array((79.0, 143.0, 158.0), np.float32)
    c1 = np.array((45.0, 112.0, 146.0), np.float32)
    c2 = np.array((23.0, 68.0, 108.0), np.float32)
    wmid = np.clip(d * 2.0, 0.0, 1.0)[..., None]
    wdeep = np.clip((d - 0.5) * 2.0, 0.0, 1.0)[..., None]
    tint_d = (c0 * (1 - wmid) + c1 * wmid) * (1 - wdeep) + c2 * wdeep
    a_d = (0.80 + 0.10 * d ** 1.15) + 0.026 * np.tanh(broad * 0.9)
    tint = tint_d + shade[..., None] * np.array((-6.0, -4.0, -2.0), np.float32)
    a3 = np.clip(a_d + 0.022 * shade, 0.0, 1.0)
    DEEP_VIS = 1.0 - 0.38 * d
    A = np.where(WET, a3, 0.0).astype(np.float32)
    C = np.broadcast_to(tint, (f["CH"], f["CW"], 3)).copy()

    W = alt_field(f["rip"], t, XX, YY) + 0.22 * alt_field(f["cross"], t, XX, YY)
    W = W / np.std(W)
    env = alt_field(f["env"], t, XX, YY)
    gate = np.clip((env + 0.42) * 0.88, 0.0, 1.0)
    glow = np.clip((W - 0.44) / 1.50, 0.0, 1.0) ** 1.2
    heart = np.clip((W - 1.02) / 0.95, 0.0, 1.0) ** 1.1
    a_soft = np.clip(0.44 * glow * (0.28 + 0.72 * gate) * DEEP_VIS, 0.0, 0.42)
    a_heart = np.clip(0.52 * heart * gate * DEEP_VIS, 0.0, 0.54)
    A, C = over_rgba(A, C, (124, 184, 202), a_soft, WET & (glow > 0.035))
    A, C = over_rgba(A, C, (186, 224, 229), a_heart, WET & (heart > 0.025))

    # 向岸推进的碎浪（4 色硬边）
    deff = DEPTH_PX.astype(np.float32) + f["foam_wobble"] * 0.48
    phase = deff / 4.0 + 2.0 * t / LOOP_SECONDS + 0.25
    front = np.exp(-((np.cos(2 * np.pi * phase) - 1.0)
                     / (2 * np.pi * 0.82 / 4.0)) ** 2)
    depn = np.clip(DEPTH_PX.astype(np.float32) / 9.0, 0.0, 1.0)
    envf = np.clip(np.sin(np.pi * depn), 0.0, 1.0) ** 0.85
    coverage = np.clip((f["foam_gate"] - 0.02) / 1.15, 0.0, 1.0)
    val = np.clip(front * envf * coverage, 0.0, 1.0)
    val[~WET] = 0.0
    foam_rgba = np.zeros((f["CH"], f["CW"], 4), np.uint8)
    for thr, rgb in ((0.20, (168, 207, 208)), (0.36, (207, 229, 222)),
                     (0.56, (235, 242, 232)), (0.76, (248, 249, 240))):
        m = val > thr
        foam_rgba[m, :3] = rgb
        foam_rgba[m, 3] = 255
    fm = foam_rgba[..., 3] > 0
    A = np.where(fm, 1.0, A)
    C = np.where(fm[..., None], foam_rgba[..., :3].astype(np.float32), C)

    rgba = np.zeros((f["CH"], f["CW"], 4), np.uint8)
    rgba[..., :3] = np.clip(np.rint(np.where(WET[..., None], C, 0.0)), 0, 255).astype(np.uint8)
    rgba[..., 3] = np.clip(np.rint(A * 255.0), 0, 255).astype(np.uint8)
    return rgba


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bed", required=True, help="bed.txt（每行 0/1，bed[i][j]）")
    ap.add_argument("--out", required=True, help="输出目录")
    a = ap.parse_args()
    lines = [ln.strip() for ln in Path(a.bed).read_text(encoding="ascii").splitlines() if ln.strip()]
    if not lines:
        raise SystemExit("bed.txt 为空")
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    f = build_fields(lines)
    print(f"bed {len(lines)}x{len(lines[0])} canvas {f['CW']}x{f['CH']} "
          f"wet={int(f['WET'].sum())} -> {out}")
    for i in range(N_FRAMES):
        t = LOOP_SECONDS * i / N_FRAMES
        rgba = layer_for(f, t)
        Image.fromarray(rgba, "RGBA").save(out / f"water_frame_{i:02d}.png", compress_level=6)
    print(f"baked {N_FRAMES} RGBA frames")


if __name__ == "__main__":
    main()

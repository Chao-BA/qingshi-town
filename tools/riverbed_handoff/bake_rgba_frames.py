"""把交接包的水体公式烘成 Godot 可直接叠加的 32 帧 RGBA 覆盖层。

不修改交接包任何文件；产物写到 assets/riverbed/。
覆盖层与最终 RGB 帧代数等价：对任意底图 BASE，
    out = C*A + BASE*(1-A)
在 demo 草地底图上与 golden_frames 逐帧误差 <= 1/255。
"""
from __future__ import annotations

import shutil
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]          # godot-game/
PACK = ROOT / "tools/riverbed_handoff/riverbed_water_v1_handoff"
REF_DIR = PACK / "reference_impl"
OUT = ROOT / "assets/riverbed"
OUT.mkdir(parents=True, exist_ok=True)

# 让参考渲染器按定稿预设初始化（import 时不执行 main）
sys.argv = ["render_full_water_preview.py", "2", "--deep", "--wave-v2", "--foam-move"]
sys.path.insert(0, str(REF_DIR))
import generate_riverbed_master as g          # noqa: E402
import render_full_water_preview as ref       # noqa: E402


def over_rgba(A: np.ndarray, C: np.ndarray, rgb, alpha: np.ndarray, mask: np.ndarray):
    """把一次标准 over 合成折叠进等效直通 (A, C)，与底图无关。"""
    a = np.clip(alpha, 0.0, 1.0)
    A_new = np.where(mask, A * (1.0 - a) + a, A)
    col = np.array(rgb, np.float32)[None, None, :]
    num = A[..., None] * (1.0 - a[..., None]) * C + a[..., None] * col
    den = np.maximum(A_new[..., None], 1e-9)
    C_new = np.where(mask[..., None], num / den, C)
    return A_new, C_new


def layer_for(t: float):
    broad = ref.alt_field(ref.BROAD_V2, t)
    shade = np.clip(broad / 3.0, -1.0, 1.0)
    d = ref.DEPTH
    WET = ref.WET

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
    C = np.broadcast_to(tint, (ref.CH, ref.CW, 3)).copy()

    W = ref.alt_field(ref.RIP_V2, t) + 0.22 * ref.alt_field(ref.CROSS_V2, t)
    W = W / np.std(W)
    env = ref.alt_field(ref.ENV_V2, t)
    gate = np.clip((env + 0.42) * 0.88, 0.0, 1.0)
    glow = np.clip((W - 0.44) / 1.50, 0.0, 1.0) ** 1.2
    heart = np.clip((W - 1.02) / 0.95, 0.0, 1.0) ** 1.1
    a_soft = np.clip(0.44 * glow * (0.28 + 0.72 * gate) * DEEP_VIS, 0.0, 0.42)
    a_heart = np.clip(0.52 * heart * gate * DEEP_VIS, 0.0, 0.54)
    A, C = over_rgba(A, C, (124, 184, 202), a_soft, WET & (glow > 0.035))
    A, C = over_rgba(A, C, (186, 224, 229), a_heart, WET & (heart > 0.025))

    foam = ref.moving_foam(t)
    fm = foam[..., 3] > 0
    A = np.where(fm, 1.0, A)
    C = np.where(fm[..., None], foam[..., :3].astype(np.float32), C)

    rgba = np.zeros((ref.CH, ref.CW, 4), np.uint8)
    rgba[..., :3] = np.clip(np.rint(np.where(WET[..., None], C, 0.0)), 0, 255).astype(np.uint8)
    rgba[..., 3] = np.clip(np.rint(A * 255.0), 0, 255).astype(np.uint8)
    return rgba


def main() -> None:
    # 1. 导出演示河道布局（19 行 × 15 列），供 Godot 用同一张 bed 铺双网格
    bed = g.build_preview_world()
    lines = ["".join("1" if bed[i, j] else "0" for j in range(ref.NJ)) for i in range(ref.NI)]
    (OUT / "riverbed_demo_bed.txt").write_text("\n".join(lines) + "\n", encoding="ascii")

    # 2. 原样复制干图集与验收草地（不改动交接包原文件）
    shutil.copy2(PACK / "dry_tileset/riverbed_master_256x128.png", OUT / "riverbed_master_256x128.png")
    shutil.copy2(PACK / "dry_tileset/grass7-export.png", OUT / "grass7-export.png")

    # 3. 32 帧 RGBA 水层 + 与 golden 帧的逐帧误差校验
    max_mae = 0.0
    for i in range(ref.N_FRAMES):
        t = ref.LOOP_SECONDS * i / ref.N_FRAMES
        rgba = layer_for(t)
        Image.fromarray(rgba, "RGBA").save(OUT / f"water_frame_{i:02d}.png", compress_level=6)
        a = rgba[..., 3:4].astype(np.float32) / 255.0
        comp = rgba[..., :3].astype(np.float32) * a + ref.BASE * (1.0 - a)
        golden = np.array(Image.open(PACK / f"golden_frames/frame_{i:02d}.png").convert("RGB"), np.float32)
        mae = float(np.abs(np.rint(comp) - golden).mean())
        max_mae = max(max_mae, mae)
        if i == 0:
            p99 = float(np.percentile(np.abs(np.rint(comp) - golden), 99))
            print(f"frame00 MAE={mae:.4f}/255 p99={p99:.2f}/255")
    print(f"baked {ref.N_FRAMES} RGBA frames, max MAE={max_mae:.4f}/255 -> {OUT}")


if __name__ == "__main__":
    main()

"""白底像素树图 → 硬边透明像素树（整数倍盒式中值降采样 + 量化，不引入插值模糊）。
用法: python tools/import_new_tree.py <源图绝对路径> <输出文件名.png> [step=8] [colors=28] [阈值=42]
"""
import sys
from PIL import Image
import numpy as np
import os

ROOT = r"C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game"
SRC = sys.argv[1] if len(sys.argv) > 1 else r"C:/Users/Nitongle/.workbuddy/clipboard-images/clipboard-2026-12-25T08-19-22-730Z-868afee1.jpg"
OUT_NAME = sys.argv[2] if len(sys.argv) > 2 else "tree_new.png"
STEP = int(sys.argv[3]) if len(sys.argv) > 3 else 8
COLORS = int(sys.argv[4]) if len(sys.argv) > 4 else 28
THRESH = float(sys.argv[5]) if len(sys.argv) > 5 else 42.0

a = np.array(Image.open(SRC).convert("RGB")).astype(np.float32)
h, w, _ = a.shape
dist = 255.0 - a.min(axis=2)
fg = (dist > THRESH).astype(np.float32)
# 右下角淡水印区（树身外）一律当背景
if h > 1400 and w > 1100:
    fg[int(h * 0.915):, int(w * 0.76):] = 0.0

ys, xs = np.where(fg > 0)
y0, y1, x0, x1 = int(ys.min()), int(ys.max()), int(xs.min()), int(xs.max())
crop_rgb = a[y0:y1 + 1, x0:x1 + 1]
crop_fg = fg[y0:y1 + 1, x0:x1 + 1]
oh = (crop_rgb.shape[0] // STEP) * STEP
ow = (crop_rgb.shape[1] // STEP) * STEP
crop_rgb, crop_fg = crop_rgb[:oh, :ow], crop_fg[:oh, :ow]
sh, sw = oh // STEP, ow // STEP
print("bbox", (x0, y0, x1, y1), "aligned", (ow, oh), "-> out", (sw, sh))

# 8x8 块内只取不透明像素的中位数：去 JPG 噪点与白边抗锯齿，大色块干净
bl = crop_rgb.reshape(sh, STEP, sw, STEP, 3)
bf = crop_fg.reshape(sh, STEP, sw, STEP)
cov = bf.sum(axis=(1, 3)) / float(STEP * STEP)
mask = cov >= 0.48
rgb = np.zeros((sh, sw, 3), np.float32)
for by in range(sh):
    for bx in range(sw):
        if not mask[by, bx]:
            continue
        cell = bl[by, :, bx, :, :].reshape(-1, 3)
        keep = bf[by, :, bx].reshape(-1) > 0
        rgb[by, bx] = np.median(cell[keep], axis=0)

q = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB").quantize(
    colors=COLORS, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
out = np.zeros((sh, sw, 4), np.uint8)
out[:, :, :3] = np.array(q.convert("RGB"))
out[:, :, 3] = np.where(mask, 255, 0).astype(np.uint8)
res = Image.fromarray(out, "RGBA")
target = os.path.join(ROOT, "assets", OUT_NAME)
res.save(target)
u, c = np.unique(out[:, :, :3][mask], axis=0, return_counts=True)
oy, ox = np.where(mask)
obot = int(oy.max())
mx, my = float(ox[oy >= obot - 3].mean()), float(obot - 3)
print("saved", target, res.size, "colors", len(u), "semi-alpha", 0)
print("anchor mox=%.1f moy=%.1f" % (mx, my))

prev = Image.new("RGB", (sw * 2 + 30, sh + 20), (28, 26, 22))
bg = Image.new("RGBA", (sw, sh), (28, 26, 22, 255))
bg.alpha_composite(res)
prev.paste(bg.convert("RGB"), (10, 10))
prev.paste(bg.resize((sw * 2, sh * 2), Image.Resampling.NEAREST).convert("RGB"), (sw + 20, 10))
cmp_path = os.path.join(ROOT, "render/校验_新像素树抠图对比.png")
prev.save(cmp_path)
print("compare", cmp_path)

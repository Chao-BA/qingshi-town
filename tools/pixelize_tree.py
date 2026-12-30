"""把 fivetrees.png 第一棵重做成项目像素画风：2x2 硬像素块 + 圆冠树色板 + 硬边 alpha。
输出尺寸与锚点口径与现有 tree_tall_1.png 一致（176x216），不改任何布局/预制参数。
"""
from collections import deque
from PIL import Image
import numpy as np
import os

ROOT = r"C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game"
SRC = r"D:/像素小游戏/DIYsucai/fivetrees.png"
TARGET_H = 216
BLOCK = 2  # 2x2 硬像素块

# 1. 项目圆冠树色板（取使用次数 >=100 的主色，剔除杂点）
ref = np.array(Image.open(os.path.join(ROOT, "assets/tree_round.png")).convert("RGBA"))
rgb = ref[:, :, :3][ref[:, :, 3] > 128]
u, c = np.unique(rgb, axis=0, return_counts=True)
pal = u[c >= 100].astype(np.float32)
print("palette", len(pal))

# 2. 与 split_fivetrees.py 同一算法取第一棵树 bbox
im = Image.open(SRC).convert("RGBA")
a = np.array(im)
h, w, _ = a.shape
mask = a[:, :, 3] > 16
s = 8
mm = mask[::s, ::s]
H, W = mm.shape
seen = np.zeros((H, W), bool)
comps = []
for y in range(H):
    for x in range(W):
        if not mm[y, x] or seen[y, x]:
            continue
        q = deque([(y, x)])
        seen[y, x] = True
        pts = []
        while q:
            cy, cx = q.popleft()
            pts.append((cy, cx))
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < H and 0 <= nx < W and mm[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        q.append((ny, nx))
        if len(pts) > 200:
            comps.append(pts)
comps.sort(key=lambda cs: (min(y for y, x in cs) // 90, min(x for y, x in cs)))
pts = comps[0]
yy = [y * s for y, x in pts]
xx = [x * s for y, x in pts]
y0, y1 = max(0, min(yy) - 2), min(h, max(yy) + 3)
x0, x1 = max(0, min(xx) - 2), min(w, max(xx) + 3)
crop = im.crop((x0, y0, x1, y1))
nw = max(1, round(crop.width * TARGET_H / crop.height))
sw, sh = nw // BLOCK, TARGET_H // BLOCK
print("crop", crop.size, "-> small", (sw, sh), "-> out", (sw * BLOCK, sh * BLOCK))

# 3. BOX 降采样去掉点彩噪点，alpha 硬化
small = crop.resize((sw, sh), Image.Resampling.BOX)
sa = np.array(small).astype(np.float32)
alpha = np.where(sa[:, :, 3] > 110, 255, 0).astype(np.uint8)

# 4. 加权 RGB + 亮度差映射到项目色板（保留明暗层次，去掉蓝绿背光）
src = sa[:, :, :3]
lum_s = src @ np.array([0.299, 0.587, 0.114], np.float32)
lum_p = pal @ np.array([0.299, 0.587, 0.114], np.float32)
w = np.array([0.9, 1.1, 0.6], np.float32)
out = np.zeros_like(sa, dtype=np.uint8)
m = alpha > 0
p = src[m]
lp = lum_s[m][:, None]
dr = (p[:, None, :] - pal[None, :, :]) ** 2 * w[None, None, :]
dl = (lp - lum_p[None, :]) ** 2 * 0.55
d = dr.sum(axis=2) + dl
idx = np.argmin(d, axis=1)
out[:, :, :3][m] = pal[idx].astype(np.uint8)
out[:, :, 3] = alpha

# 5. NEAREST 放大回原尺寸，形成干净硬边 2x2 像素块
res = Image.fromarray(out, "RGBA").resize((sw * BLOCK, sh * BLOCK), Image.Resampling.NEAREST)
target = os.path.join(ROOT, "assets/tree_tall_1.png")
res.save(target)
print("saved", target, res.size, "colors", len(np.unique(out[:, :, :3][m], axis=0)),
      "semi-alpha", int(((out[:, :, 3] > 0) & (out[:, :, 3] < 255)).sum()))

# 6. 做一张对比图（左：原 LANCZOS 版，右：像素化版；下排为 2x 放大视图）
old = Image.open(os.path.join(ROOT, "tools/tree_tall_1_lanczos_backup.png")).convert("RGBA")
cnv = Image.new("RGBA", (nw * 4 + 40, TARGET_H * 3 + 40), (28, 26, 22, 255))
cnv.alpha_composite(old, (10, 10))
cnv.alpha_composite(res, (nw + 30, 10))
cnv.alpha_composite(old.resize((nw * 2, TARGET_H * 2), Image.Resampling.NEAREST), (10, TARGET_H + 30))
cnv.alpha_composite(res.resize((nw * 2, TARGET_H * 2), Image.Resampling.NEAREST), (nw + 30, TARGET_H + 30))
cmp_path = os.path.join(ROOT, "render/校验_新树像素化对比.png")
cnv.convert("RGB").save(cmp_path)
print("compare", cmp_path)

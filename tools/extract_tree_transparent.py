"""从游戏截图里像素级抠出大树，输出 1:1 透明 PNG（不缩放、不抗锯齿糊边）。"""
from collections import deque
from PIL import Image
import numpy as np
import sys

SRC = r"C:/Users/Nitongle/.workbuddy/clipboard-images/clipboard-2026-12-25T06-48-44-611Z-00502380.png"
OUT = r"C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render/tree_transparent.png"
PREVIEW = r"C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render/tree_transparent_check.png"

a = np.array(Image.open(SRC).convert("RGB"))
h, w, _ = a.shape
keys = (a[:, :, 0].astype(np.int32) << 16) | (a[:, :, 1].astype(np.int32) << 8) | a[:, :, 2].astype(np.int32)

# 边缘带里的所有颜色视为背景调色板（草地/草纹/泥地/网格线/NPC/白色折线）
band = 14
edge_keys = set()
edge_keys.update(keys[:band, :].ravel().tolist())
edge_keys.update(keys[-band:, :].ravel().tolist())
edge_keys.update(keys[:, :band].ravel().tolist())
edge_keys.update(keys[:, -band:].ravel().tolist())
bg_col = np.isin(keys, np.array(sorted(edge_keys), dtype=np.int32))
print("bg palette", len(edge_keys), "bg pixels", int(bg_col.sum()), "of", h * w)

# 只把与图像边界连通的背景色像素抠掉，保护树内部碰巧同色的像素
outside = np.zeros((h, w), dtype=bool)
q = deque()
for x in range(w):
    for y in (0, h - 1):
        if bg_col[y, x] and not outside[y, x]:
            outside[y, x] = True
            q.append((y, x))
for y in range(h):
    for x in (0, w - 1):
        if bg_col[y, x] and not outside[y, x]:
            outside[y, x] = True
            q.append((y, x))
while q:
    y, x = q.popleft()
    for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
        if 0 <= ny < h and 0 <= nx < w and bg_col[ny, nx] and not outside[ny, nx]:
            outside[ny, nx] = True
            q.append((ny, nx))
print("outside removed", int(outside.sum()))

# 树冠内部被完全围住的纯背景色空洞也抠掉（面积 >= 3 的连通块）
seen = np.zeros((h, w), dtype=bool)
hole_px = 0
for y in range(h):
    for x in range(w):
        if outside[y, x] or not bg_col[y, x] or seen[y, x]:
            continue
        comp = []
        q = deque([(y, x)])
        seen[y, x] = True
        touch_border = False
        while q:
            cy, cx = q.popleft()
            comp.append((cy, cx))
            if cy == 0 or cx == 0 or cy == h - 1 or cx == w - 1:
                touch_border = True
            for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                if 0 <= ny < h and 0 <= nx < w and not outside[ny, nx] and bg_col[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    q.append((ny, nx))
        if not touch_border and len(comp) >= 3:
            for cy, cx in comp:
                outside[cy, cx] = True
            hole_px += len(comp)
print("holes removed", hole_px)

# 去掉孤立的前景噪点（8 邻域内没有前景邻居的，多半是草纹/背景残点）
fg = ~outside
isolated = np.zeros((h, w), dtype=bool)
for y in range(1, h - 1):
    for x in range(1, w - 1):
        if fg[y, x] and not (
            fg[y - 1, x - 1] or fg[y - 1, x] or fg[y - 1, x + 1]
            or fg[y, x - 1] or fg[y, x + 1]
            or fg[y + 1, x - 1] or fg[y + 1, x] or fg[y + 1, x + 1]
        ):
            isolated[y, x] = True
outside |= isolated
print("isolated removed", int(isolated.sum()))

# 取最大前景连通块（树本身），去掉右上角 NPC 等零散残留
seen.fill(False)
best = []
for y in range(h):
    for x in range(w):
        if outside[y, x] or seen[y, x]:
            continue
        comp = []
        q = deque([(y, x)])
        seen[y, x] = True
        while q:
            cy, cx = q.popleft()
            comp.append((cy, cx))
            for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
                if 0 <= ny < h and 0 <= nx < w and not outside[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    q.append((ny, nx))
        if len(comp) > len(best):
            best = comp
keep = np.zeros((h, w), dtype=bool)
for cy, cx in best:
    keep[cy, cx] = True
print("tree component", len(best), "px", "dropped fg", int((fg & ~keep).sum()))

rgba = np.dstack([a, np.where(keep, 255, 0).astype(np.uint8)])
ys, xs = np.where(keep)
pad = 2
y0, y1 = max(0, ys.min() - pad), min(h, ys.max() + pad + 1)
x0, x1 = max(0, xs.min() - pad), min(w, xs.max() + pad + 1)
crop = Image.fromarray(rgba[y0:y1, x0:x1], "RGBA")
crop.save(OUT)
print("saved", OUT, crop.size)

# 棋盘格预览，便于肉眼核对边缘
pimg = Image.new("RGB", crop.size, (200, 200, 200))
pa = np.array(pimg)
yy, xx = np.indices((crop.size[1], crop.size[0]))
chk = (((yy // 8) + (xx // 8)) % 2) == 0
pa[chk] = (240, 240, 240)
carr = np.array(crop)
alpha = carr[:, :, 3:4].astype(np.float32) / 255.0
comp_rgb = (carr[:, :, :3] * alpha + pa * (1 - alpha)).astype(np.uint8)
Image.fromarray(comp_rgb, "RGB").save(PREVIEW)
print("preview", PREVIEW)

"""从 fivetrees.png 裁出 5 棵树并按项目现有树高度等比缩放，不调色、不覆盖原素材。"""
from collections import deque
from PIL import Image, ImageDraw
import numpy as np
import os

SRC = r"D:/像素小游戏/DIYsucai/fivetrees.png"
ASSETS = r"C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/assets"
RENDER = r"C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render"
NAMES = ["tree_tall_1", "tree_tall_2", "tree_wide_1", "tree_wide_2", "tree_wide_3"]
TARGET_H = 216
PAD = 2

im = Image.open(SRC).convert("RGBA")
a = np.array(im)
h, w, _ = a.shape
mask = a[:, :, 3] > 16

# 8x 降采样找连通块，避免全图逐像素 BFS
s = 8
mm = mask[::s, ::s]
H, W = mm.shape
seen = np.zeros((H, W), dtype=bool)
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

comps.sort(key=lambda c: (min(y for y, x in c) // 90, min(x for y, x in c)))
assert len(comps) == 5, "expected 5 trees, got %d" % len(comps)

out_paths = []
for name, pts in zip(NAMES, comps):
    yy = [y * s for y, x in pts]
    xx = [x * s for y, x in pts]
    y0, y1 = max(0, min(yy) - PAD), min(h, max(yy) + PAD + 1)
    x0, x1 = max(0, min(xx) - PAD), min(w, max(xx) + PAD + 1)
    crop = im.crop((x0, y0, x1, y1))
    nw = max(1, round(crop.width * TARGET_H / crop.height))
    scaled = crop.resize((nw, TARGET_H), Image.Resampling.LANCZOS)
    out = os.path.join(ASSETS, name + ".png")
    scaled.save(out)
    out_paths.append((name, out, scaled.size, crop.size))
    print(name, "raw", crop.size, "->", scaled.size, out)

# 拼图校验：5 棵 + 现有 tree_round.png 同高对照
ref = Image.open(os.path.join(ASSETS, "tree_round.png")).convert("RGBA")
items = [(n, Image.open(p)) for n, p, _, _ in out_paths] + [("现有 tree_round", ref)]
gap = 16
cw = sum(it.width for _, it in items) + gap * (len(items) + 1)
ch = TARGET_H + 56
board = Image.new("RGB", (cw, ch), (240, 238, 230))
d = ImageDraw.Draw(board)
x = gap
for name, it in items:
    board.paste(it, (x, 34), it)
    d.text((x, 12), name, fill=(40, 40, 40))
    x += it.width + gap
preview = os.path.join(RENDER, "校验_五树缩放对比.png")
board.save(preview)
print("preview", preview, board.size)

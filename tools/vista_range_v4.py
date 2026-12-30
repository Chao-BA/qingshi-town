"""按用户完善图（v3 上新增 < + × 标出的绿舌下方三角区）生成 v4 贴图树范围图。"""
import json
from PIL import Image, ImageDraw

ROOT = r"C:\Users\Nitongle\WorkBuddy\2026-11-11-10-44-33\godot-game"
SRC = r"C:\Users\Nitongle\.workbuddy\clipboard-images\clipboard-2026-12-29T05-15-58-921Z-f354bf26.jpg"

d = json.load(open(ROOT + "/assets/layout_v2.json", encoding="utf-8"))
rows, rb = d["rows"], d["riverbed_rows"]
ox, oy = d["ox"], d["oy"]

S = set((rx + ox, ry + oy) for ry, r in enumerate(rows) for rx, c in enumerate(r) if c == "S")
R = set((rx + ox, ry + oy) for ry, r in enumerate(rows) for rx, c in enumerate(r)
        if c == "n" and (ry >= len(rb) or rx >= len(rb[ry]) or rb[ry][rx] != "1"))

EXCLUDES = [
    ("南侧绿舌", 16, 24, 15, 24),
    ("靠河长条", 31, 34, -9, 30),
    ("中上短条", 23, 26, -9, 8),
]
EX = set()
for name, x0, x1, y0, y1 in EXCLUDES:
    ex = {(gx, gy) for gx in range(x0, x1 + 1) for gy in range(y0, y1 + 1)}
    assert ex <= R
    EX |= ex

# 用户新增：绿舌下方整块（< + × 覆盖的矩形 x=17..24, y=25..30，含之前留出的梯形）
TRI = {(x, y) for x in range(17, 25) for y in range(25, 31) if (x, y) in R}
assert TRI.isdisjoint(EX)
EX |= TRI
FINAL = R - EX
print("R", len(R), "excluded", len(EX), "(3 arms", len(EX) - len(TRI), "+ triangle", len(TRI), ")", "final", len(FINAL))

A, B, CX, CY = 11.04, 5.78, 847, 150


def p2s(gx, gy):
    rx, ry = gx - ox, gy - oy
    return (CX + (rx - ry) * A, CY + (rx + ry) * B)


def dia(gx, gy):
    x, y = p2s(gx, gy)
    return [(x, y - B), (x + A, y), (x, y + B), (x - A, y)]


def cross(dr, gx, gy, color):
    x, y = p2s(gx, gy)
    s = 11
    dr.line([(x - s, y - s), (x + s, y + s)], fill=color, width=4)
    dr.line([(x - s, y + s), (x + s, y - s)], fill=color, width=4)


# 叠加图
im = Image.open(SRC).convert("RGBA")
ov = Image.new("RGBA", im.size, (0, 0, 0, 0))
dr = ImageDraw.Draw(ov)
for gx, gy in FINAL:
    dr.polygon(dia(gx, gy), fill=(255, 210, 40, 95))
for name, x0, x1, y0, y1 in EXCLUDES:
    cross(dr, (x0 + x1) / 2, (y0 + y1) / 2, (255, 60, 60, 255))
cross(dr, 20, 27, (255, 60, 60, 255))
for gx, gy in S:
    x, y = p2s(gx, gy)
    dr.ellipse((x - 7, y - 7, x + 7, y + 7), fill=(255, 30, 50, 255), outline=(255, 255, 255, 255), width=2)
Image.alpha_composite(im, ov).convert("RGB").save(ROOT + "/render/vista_range_v4_overlay.png")

# 纯掩码图
mask = Image.new("RGB", im.size, (18, 20, 22))
md = ImageDraw.Draw(mask)
for gx, gy in FINAL:
    md.polygon(dia(gx, gy), fill=(70, 150, 70))
for name, x0, x1, y0, y1 in EXCLUDES:
    for gx in range(x0, x1 + 1):
        for gy in range(y0, y1 + 1):
            md.polygon(dia(gx, gy), fill=(52, 56, 60))
    pts = [p2s(x0, y0), p2s(x1, y0), p2s(x1, y1), p2s(x0, y1)]
    md.line(pts + [pts[0]], fill=(255, 120, 120), width=2)
    cross(md, (x0 + x1) / 2, (y0 + y1) / 2, (255, 80, 80))
for gx, gy in TRI:
    md.polygon(dia(gx, gy), fill=(52, 56, 60))
# 新增排除矩形轮廓 (17,25)-(24,25)-(24,30)-(17,30)
tpts = [p2s(17, 25), p2s(24, 25), p2s(24, 30), p2s(17, 30)]
md.line(tpts + [tpts[0]], fill=(255, 120, 120), width=2)
cross(md, 20, 27, (255, 80, 80))
for gx, gy in S:
    x, y = p2s(gx, gy)
    md.ellipse((x - 6, y - 6, x + 6, y + 6), fill=(255, 40, 60), outline=(255, 255, 255), width=1)
for gx in range(-20, 45, 10):
    x, y = p2s(gx, oy)
    md.text((x - 8, y + 12), str(gx), fill=(255, 220, 120))
for gy in range(-20, 45, 10):
    x, y = p2s(ox, gy)
    md.text((x - 24, y - 8), str(gy), fill=(255, 220, 120))
mask.save(ROOT + "/render/vista_range_v4_mask.png")
print("saved v4")

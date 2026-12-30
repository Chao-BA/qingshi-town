"""按用户 12-29 编辑器截图，标出新增深色瓦片区域（x=54..64, y=10..14，55 格）。"""
import json
from PIL import Image, ImageDraw

ROOT = r"C:\Users\Nitongle\WorkBuddy\2026-11-11-10-44-33\godot-game"
SHOT = r"C:\Users\Nitongle\.workbuddy\clipboard-images\clipboard-2026-12-29T08-50-43-179Z-d2bb33be.png"

d = json.load(open(ROOT + "/assets/layout_v2.json", encoding="utf-8"))
rows, rb, ox, oy = d["rows"], d["riverbed_rows"], d["ox"], d["oy"]
W, H = len(rows[0]), len(rows)
EX = [(39, 39, 9, 10), (54, 15, 4, 40), (46, 15, 4, 18), (40, 49, 8, 6)]
COR = [(47, 0, 4, 11)]
NEW = {(x, y) for x in range(54, 65) for y in range(10, 15)}
assert all(rows[y][x] == "S" for x, y in NEW) and len(NEW) == 55


def is_vista(x, y):
    if rows[y][x] != "n":
        return False
    if rb[y][x] == "1":
        return False
    if any(a <= x < a + w and b <= y < b + h for a, b, w, h in EX):
        return False
    return True


# 1) 用户截图上的精确叠加：等距格心 x=404+64*(i-j), y=70+32*(i+j)，gx=i+55, gy=j+10
im = Image.open(SHOT).convert("RGBA")
ov = Image.new("RGBA", im.size, (0, 0, 0, 0))
dr = ImageDraw.Draw(ov)
A, B = 64.0, 32.0


def dia(gx, gy, inset=0.0):
    i, j = gx - 55, gy - 10
    cx, cy = 404 + A * (i - j), 70 + B * (i + j)
    a, b = A - inset, B - inset * 0.5
    return [(cx, cy - b), (cx + a, cy), (cx, cy + b), (cx - a, cy)]


# 周边会被保留的贴图树格（青绿点），凸显“只删这一块”
for y in range(6, 20):
    for x in range(48, 65):
        if 0 <= y < H and 0 <= x < W and is_vista(x, y) and (x, y) not in NEW:
            pts = dia(x, y, inset=46)
            dr.polygon(pts, fill=(40, 220, 110, 70))
for (x, y) in NEW:
    pts = dia(x, y, inset=2)
    dr.polygon(pts, fill=(0, 220, 255, 45), outline=(255, 60, 60, 255))
    dr.line(pts + [pts[0]], fill=(255, 60, 60, 255), width=3)
pts = [dia(54, 10, 2)[0], dia(64, 10, 2)[1], dia(64, 14, 2)[2], dia(54, 14, 2)[3]]
dr.line(pts + [pts[0]], fill=(255, 0, 0, 255), width=5)
dr.text((370, 6), "新标深色区 x=54..64, y=10..14（55 格）", fill=(255, 255, 0, 255))
dr.text((370, 26), "本图仅标出待放出区域，尚未修改代码", fill=(255, 255, 0, 255))
Image.alpha_composite(im, ov).convert("RGB").save(ROOT + "/render/vista_release_v5_overlay.png")

# 2) 全图位置示意
A2, B2, CX, CY = 10.0, 5.0, 760.0, 40.0


def p2s(gx, gy):
    return (CX + (gx - gy) * A2, CY + (gx + gy) * B2)


def dia2(gx, gy):
    x, y = p2s(gx, gy)
    return [(x, y - B2), (x + A2, y), (x, y + B2), (x - A2, y)]


canvas = Image.new("RGB", (1520, 760), (18, 20, 22))
md = ImageDraw.Draw(canvas)
for y in range(H):
    for x in range(W):
        if rb[y][x] == "1":
            col = (36, 92, 148)
        elif is_vista(x, y):
            col = (70, 150, 70)
        elif (x, y) in NEW:
            col = (0, 210, 240)
        elif any(a <= x < a + w and b <= y < b + h for a, b, w, h in EX):
            col = (52, 56, 60)
        elif rows[y][x] != "n":
            col = (126, 108, 88)
        else:
            col = (95, 130, 85)
        md.polygon(dia2(x, y), fill=col)
for a, b, w, h in EX + COR:
    pts = [p2s(a, b), p2s(a + w - 1, b), p2s(a + w - 1, b + h - 1), p2s(a, b + h - 1)]
    md.line(pts + [pts[0]], fill=(255, 130, 130), width=2)
pts = [p2s(54, 10), p2s(64, 10), p2s(64, 14), p2s(54, 14)]
md.line(pts + [pts[0]], fill=(255, 40, 40), width=4)
for (x, y, label, col) in [(25, 25, "镇内出生(25,25)", (255, 230, 60)),
                            (9, 9, "旧出生(9,9)", (255, 160, 60)),
                            (48, 0, "存档落点(48,0)", (255, 80, 220)),
                            (59, 12, "新放出区中心", (255, 255, 255))]:
    px, py = p2s(x, y)
    md.ellipse((px - 7, py - 7, px + 7, py + 7), fill=col, outline=(0, 0, 0))
    md.text((px + 10, py - 8), label, fill=col)
md.text((20, 14), "绿色=贴图树区  深灰=原有4块×排除区  青色=新标深色区(55格)  蓝色=水", fill=(235, 235, 235))
canvas.save(ROOT + "/render/vista_release_v5_map.png")
print("saved overlay + map")

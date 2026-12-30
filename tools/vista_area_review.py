"""生成当前贴图区域范围确认图（只读布局与 main.gd 口径，不改游戏代码）。"""
import json
from PIL import Image, ImageDraw, ImageFont

ROOT = r"C:\Users\Nitongle\WorkBuddy\2026-11-11-10-44-33\godot-game"
FONT = r"C:\Windows\Fonts\msyh.ttc"
F14 = ImageFont.truetype(FONT, 14)
F18 = ImageFont.truetype(FONT, 18)
F22 = ImageFont.truetype(FONT, 22)

d = json.load(open(ROOT + "/assets/layout_v2.json", encoding="utf-8"))
rows, rb = d["rows"], d["riverbed_rows"]
W, H = len(rows[0]), len(rows)

fr = json.load(open(ROOT + "/assets/v2_vista_frozen.json", encoding="utf-8"))
EX = [tuple(r) for r in fr["excludes"]]
EX_NAMES = ["A 南侧绿舌", "B 靠河长条", "C 中上短条", "D 绿舌下方", "E 青色释放区"]
EXTRA = [
    (0,0),(17,0),(35,0),(64,0),(49,9),(51,9),(54,9),(64,9),
    (11,14),(33,14),(44,14),(45,14),(46,14),(49,11),(49,14),(0,24),
    (11,32),(11,40),(0,44),(11,48),(11,49),(21,49),(31,49),(34,49),
    (39,49),(39,52),(57,55),(39,56),(43,56),(47,56),(51,56),(0,59),
    (0,67),(15,67),(29,67),(41,67),(57,67),
    (47,14),
]
YELLOW = [(10,3),(30,5),(55,10),(55,58),(15,60)]
RED = [(20,3),(42,5),(58,9),(30,61),(5,34)]
PORTAL = [(51,10),(52,10)]
NEW = {(x, y) for x in range(54, 65) for y in range(10, 15)}


def in_ex(x, y):
    return any(a <= x < a + w and b <= y < b + h for a, b, w, h in EX)


def is_vista(x, y):
    if (x, y) in NEW:
        return False
    if rows[y][x] != "n" and (x, y) not in EXTRA:
        return False
    if rb[y][x] == "1" or in_ex(x, y):
        return False
    return True


vista = {(x, y) for y in range(H) for x in range(W) if is_vista(x, y)}
for k, xs in fr["cells_by_row"].items():
    ry = int(k)
    for rx in xs:
        if (rx, ry) not in NEW and not in_ex(rx, ry) and rb[ry][rx] != "1":
            vista.add((rx, ry))
print("vista cells =", len(vista), "new S =", len(NEW), "extra =", len(EXTRA))


def cell_color(x, y):
    if x >= W or y >= H:
        return (16, 18, 21)
    if rb[y][x] == "1":
        return (36, 92, 148)
    if (x, y) in NEW:
        return (0, 205, 235)
    if in_ex(x, y):
        return (62, 66, 72)
    if (x, y) in vista:
        return (66, 146, 72)
    if rows[y][x] != "n":
        return (120, 101, 82)
    return (95, 130, 85)


def make_map(A, B, x0, y0, x1, y1, pad_x, pad_y, path, title, grid_step, show_cell_coords=False):
    min_u = (x0 - y1) * A
    max_u = (x1 - y0) * A
    min_v = (x0 + y0) * B
    max_v = (x1 + y1) * B
    ox = pad_x - min_u
    oy = pad_y - min_v
    iw = int(max_u - min_u + pad_x * 2)
    ih = int(max_v - min_v + pad_y * 2)
    img = Image.new("RGB", (iw, ih), (16, 18, 21))
    dr = ImageDraw.Draw(img)

    def p(gx, gy):
        return (ox + (gx - gy) * A, oy + (gx + gy) * B)

    def dia(gx, gy, inset=0.0):
        x, y = p(gx, gy)
        a, b = A - inset, B - inset * 0.5
        return [(x, y - b), (x + a, y), (x, y + b), (x - a, y)]

    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            dr.polygon(dia(x, y, 0.7), fill=cell_color(x, y))
            if show_cell_coords and (x, y) in NEW and x % 2 == 0 and y % 2 == 0:
                tx, ty = p(x, y)
                dr.text((tx - 14, ty - 8), f"{x},{y}", font=F14, fill=(10, 30, 40))

    # 格网
    for x in range(x0, x1 + 1, grid_step):
        dr.line([p(x, y0), p(x, y1)], fill=(255, 255, 255), width=1)
    for y in range(y0, y1 + 1, grid_step):
        dr.line([p(x0, y), p(x1, y)], fill=(255, 255, 255), width=1)

    # 排除区
    for idx, (a, b, w, h) in enumerate(EX):
        ca, cb = max(a, x0), max(b, y0)
        cw, ch = min(a + w - 1, x1), min(b + h - 1, y1)
        if ca > cw or cb > ch:
            continue
        pts = [p(ca, cb), p(cw, cb), p(cw, ch), p(ca, ch)]
        dr.line(pts + [pts[0]], fill=(255, 95, 95), width=3)
        mx, my = p((ca + cw) / 2, (cb + ch) / 2)
        dr.text((mx - 90, my - 12), f"{EX_NAMES[idx]} ({a}..{a+w-1},{b}..{b+h-1})",
                font=F18, fill=(255, 185, 185))

    # 55 格候选释放区
    pts = [p(54, 10), p(64, 10), p(64, 14), p(54, 14)]
    dr.line(pts + [pts[0]], fill=(255, 40, 40), width=5)
    mx, my = p(59, 12)
    lx, ly = p(56, 7)
    dr.text((lx - 20, ly - 10), "青色释放区 55 格 x=54..64, y=10..14", font=F22, fill=(255, 255, 255))
    dr.text((lx - 20, ly + 18), "可走、不长贴图树（换草地/河流照旧）", font=F18, fill=(255, 230, 160))
    if show_cell_coords:
        for cx, cy in [(54, 10), (64, 10), (54, 14), (64, 14)]:
            tx, ty = p(cx, cy)
            dr.text((tx - 24, ty - 24), f"({cx},{cy})", font=F14, fill=(255, 255, 255))

    # 37 个黄点补入单格
    for c in EXTRA:
        if x0 <= c[0] <= x1 and y0 <= c[1] <= y1:
            x, y = p(*c)
            dr.polygon([(x, y - 5), (x + 9, y), (x, y + 5), (x - 9, y)],
                       fill=(255, 220, 40), outline=(0, 0, 0))

    # 本轮新增补入单格 (47,14)
    if x0 <= 47 <= x1 and y0 <= 14 <= y1:
        x, y = p(47, 14)
        dr.ellipse((x - 11, y - 11, x + 11, y + 11), outline=(255, 255, 255), width=3)
        dr.text((x - 120, y - 40), "本次补入 (47,14)", font=F18, fill=(255, 255, 255))

    # 黄/红点缀树
    for c in YELLOW:
        if x0 <= c[0] <= x1 and y0 <= c[1] <= y1:
            x, y = p(*c)
            dr.ellipse((x - 7, y - 7, x + 7, y + 7), fill=(255, 190, 20), outline=(255, 255, 255), width=2)
    for c in RED:
        if x0 <= c[0] <= x1 and y0 <= c[1] <= y1:
            x, y = p(*c)
            dr.ellipse((x - 7, y - 7, x + 7, y + 7), fill=(230, 50, 50), outline=(255, 255, 255), width=2)

    # 传送格
    for c in PORTAL:
        if x0 <= c[0] <= x1 and y0 <= c[1] <= y1:
            dr.polygon(dia(*c, 1.5), outline=(255, 255, 255), width=4)
    if x0 <= 51 <= x1 and y0 <= 10 <= y1:
        px, py = p(51, 10)
        dr.text((px - 170, py - 50), "新传送格 (51,10)/(52,10) → 后山", font=F18, fill=(255, 255, 255))

    # 出生点
    if x0 <= 25 <= x1 and y0 <= 25 <= y1:
        px, py = p(25, 25)
        dr.ellipse((px - 8, py - 8, px + 8, py + 8), fill=(255, 90, 230), outline=(255, 255, 255), width=2)
        dr.text((px - 95, py - 32), "镇内出生 (25,25)", font=F18, fill=(255, 150, 240))

    # 坐标刻度
    for x in range(((x0 + 4) // 5) * 5, x1 + 1, 5):
        px, py = p(x, y0)
        dr.text((px - 14, py - 24), str(x), font=F14, fill=(180, 205, 225))
    for y in range(((y0 + 4) // 5) * 5, y1 + 1, 5):
        px, py = p(x0, y)
        dr.text((px - 38, py - 8), str(y), font=F14, fill=(180, 205, 225))

    # 图例
    legend = [
        ((66, 146, 72), "绿=贴图树区 2302 格（含固化白名单，换瓦片不删）"),
        ((62, 66, 72), "深灰/青+红框=A~E 五块排除与释放区（可走、无贴图树）"),
        ((0, 205, 235), "青+红框=55 格释放区（换草地/河流后仍非贴图）"),
        ((36, 92, 148), "蓝=河流水面"),
        ((120, 101, 82), "褐=镇内/道路（可走）"),
        ((255, 220, 40), "黄小菱=38 个补入单格（含 (47,14)）"),
    ]
    dr.rectangle((16, 14, 680, 176), fill=(16, 18, 21), outline=(90, 95, 100))
    dr.text((28, 20), title, font=F22, fill=(255, 255, 160))
    for i, (col, txt) in enumerate(legend):
        yy = 56 + i * 19
        dr.rectangle((30, yy, 48, yy + 12), fill=col)
        dr.text((58, yy - 3), txt, font=F14, fill=(235, 235, 235))
    img.save(ROOT + "/" + path)
    print("saved", path, img.size)


make_map(15.0, 7.5, 0, 0, W - 1, H - 1, 90, 70,
         "render/vista_area_review_v6_grid.png", "青石镇 · 主场景贴图区域范围（12-29 定稿）", 5)
make_map(44.0, 22.0, 38, 4, W - 1, 22, 70, 70,
         "render/vista_area_review_v6_zoom.png", "东北角放大 · 55 格释放区 / (47,14) / 传送格", 5, True)

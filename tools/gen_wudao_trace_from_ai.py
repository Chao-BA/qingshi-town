"""把 AI 生成的符号底图叠成武道行迹预览（细直线 + 对称环形节点）。

用法：python tools/gen_wudao_trace_from_ai.py [图片路径] [派别]
默认处理风派那张漩涡图。只出预览 PNG，不动游戏代码。
"""

import math
import sys

from PIL import Image, ImageDraw, ImageFont

SRC_DEFAULT = "C:/Users/Nitongle/.workbuddy/clipboard-images/clipboard-2026-11-28T12-41-25-780Z-bedc3d8d.png"
OUT_DIR = "C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render"
FONT = "C:/Windows/Fonts/msyh.ttc"
FONT_B = "C:/Windows/Fonts/msyhbd.ttc"

SIZE = 1200
CROP_BOTTOM = 28  # 去掉「豆包AI生成」水印
BG = "#1E1E33"
LINE = "#AFC2E0"
FAINT = "#363654"
WHITE = "#F2F2F2"
MUTED = "#B8C4DC"
BORDER = "#5C4A34"

F_TITLE = ImageFont.truetype(FONT_B, 30)
F_SUB = ImageFont.truetype(FONT, 16)
F_NAME = ImageFont.truetype(FONT_B, 17)
F_TIER = ImageFont.truetype(FONT, 13)

SMALL_NAMES = ["轻身", "疾行", "顺风", "快意", "眼疾", "追风", "连击", "迅捷", "腾挪", "身轻如燕"]
MID_NAMES = ["健步如飞", "神行", "一骑绝尘", "踏雪无痕", "连环"]
BIG_NAMES = ["追风掣电", "风隐无踪", "风卷残云"]


def polar(cx, cy, radius, angle_deg):
    a = math.radians(angle_deg)
    return (cx + radius * math.cos(a), cy + radius * math.sin(a))


def nearest_index(angles, target):
    return min(range(len(angles)), key=lambda i: abs((angles[i] - target + 180) % 360 - 180))


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else SRC_DEFAULT
    route = sys.argv[2] if len(sys.argv) > 2 else "风"

    raw = Image.open(src).convert("RGB")
    w, h = raw.size
    raw = raw.crop((0, 0, w, h - CROP_BOTTOM))
    scale = SIZE / w
    raw = raw.resize((SIZE, int(raw.height * scale)), Image.LANCZOS)

    canvas = Image.new("RGB", (SIZE, SIZE), BG)
    yoff = (SIZE - raw.height) // 2
    canvas.paste(raw, (0, yoff))
    d = ImageDraw.Draw(canvas)

    # 从底图亮部估算符号中心，让节点跟着符号走
    gray = raw.convert("L")
    pixels = gray.load()
    xs, ys = [], []
    for y in range(0, raw.height, 4):
        for x in range(0, SIZE, 4):
            if pixels[x, y] > 105:
                xs.append(x)
                ys.append(y)
    cx = (min(xs) + max(xs)) / 2 if xs else SIZE / 2
    cy = (min(ys) + max(ys)) / 2 + yoff if ys else SIZE / 2

    # 参考图的淡 Circular ring
    for r in (220, 300, 360):
        d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=FAINT, width=1)

    small_angles = [-90 + 36 * i for i in range(10)]
    mid_angles = [-72 + 72 * i for i in range(5)]
    big_angles = [-60, 60, 180]

    nodes = []
    for ang, name in zip(small_angles, SMALL_NAMES):
        nodes.append((polar(cx, cy, 340, ang), "s", name, ang))
    for ang, name in zip(mid_angles, MID_NAMES):
        nodes.append((polar(cx, cy, 190, ang), "m", name, ang))
    for ang, name in zip(big_angles, BIG_NAMES):
        nodes.append((polar(cx, cy, 300, ang), "b", name, ang))

    small_idx = list(range(10))
    mid_idx = list(range(10, 15))
    big_idx = list(range(15, 18))

    edges = []
    for i in range(10):
        edges.append((small_idx[i], small_idx[(i + 1) % 10]))
    for i in range(5):
        edges.append((mid_idx[i], mid_idx[(i + 1) % 5]))
    for bi in big_idx:
        bang = nodes[bi][3]
        for _ in range(2):
            si = nearest_index(small_angles, bang)
            edges.append((bi, small_idx[si]))
            small_angles[si] = 9999  # 临时占位，避免重复
        small_angles[:] = [-90 + 36 * i for i in range(10)]
        mi = nearest_index(mid_angles, bang)
        edges.append((bi, mid_idx[mi]))
    for mi in mid_idx:
        mang = nodes[mi][3]
        si = nearest_index(small_angles, mang)
        edges.append((mi, small_idx[si]))

    for a, b in edges:
        d.line([nodes[a][0], nodes[b][0]], fill=LINE, width=2)

    for (x, y), tier, name, ang in nodes:
        if tier == "s":
            d.ellipse([x - 15, y - 15, x + 15, y + 15], fill=WHITE, outline=BORDER, width=2)
            gap = 22
        elif tier == "m":
            d.ellipse([x - 21, y - 21, x + 21, y + 21], fill="#D8E2F2", outline=WHITE, width=2)
            d.ellipse([x - 15, y - 15, x + 15, y + 15], outline=BORDER, width=1)
            gap = 28
        else:
            d.ellipse([x - 29, y - 29, x + 29, y + 29], fill="#E8C46A", outline=WHITE, width=3)
            d.ellipse([x - 21, y - 21, x + 21, y + 21], fill="#C99542", outline=BORDER, width=2)
            d.text((x, y), "大", font=F_TIER, fill="#FFF4DC", anchor="mm")
            gap = 46

        rad = math.radians(ang)
        dx, dy = math.cos(rad), math.sin(rad)
        if tier == "b":
            # 大节点标签一律横向外放，避免和相邻小节点挤在一起
            lx, ly = x + (46 if dx >= 0 else -46), y
            anchor = "lm" if dx >= 0 else "rm"
        else:
            lx, ly = x + dx * gap, y + dy * gap
            if abs(dx) > abs(dy):
                anchor = "lm" if dx > 0 else "rm"
            else:
                anchor = "ma" if dy > 0 else "mb"
        d.text((lx, ly), name, font=F_NAME, fill=WHITE, anchor=anchor,
               stroke_width=2, stroke_fill=BG)

    d.text((40, 28), "%s系武道 · 行迹节点预览（AI 底图）" % route,
           font=F_TITLE, fill=WHITE)
    d.text((40, 72), "细直线连接 · 大节点双圈 · 左右/旋转对称环形路径 · 18 节点（10 小 / 5 中 / 3 大）· 尚未定稿",
           font=F_SUB, fill=MUTED)
    d.text((40, SIZE - 46), "节点名取自《武道加点树.md》§2 · 底图已裁掉右下角水印",
           font=F_SUB, fill=MUTED)

    out = "%s/行迹节点_%s_AI底图预览.png" % (OUT_DIR, route)
    canvas.save(out)
    print(out)


if __name__ == "__main__":
    main()

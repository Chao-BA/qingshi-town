#!/usr/bin/env python3
"""从 good11.png（4x4 图标合集）切出四道成品菜图标，风格对齐 assets/icons/。

用法：python tools/crop_four_dishes.py [源图路径]
输出：assets/icons/{veg_soup,yam_cake,wolf_stew,honey_snake}.png

切法：按 alpha 内容空隙定位每格（不按等分，避免串格），取实际内容 bbox，
用 NEAREST 等比缩到宽<=30、高<=26，居中贴到 32x32 透明画布（硬边像素无抗锯齿）。
"""
import os
import sys
from PIL import Image

SRC = sys.argv[1] if len(sys.argv) > 1 else r"D:\像素小游戏\DIYsucai\good11.png"
OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "icons")

# 4x4 内容段（alpha 投影实测，单位 px），避免等分串格
COLS = [(16, 61), (75, 119), (136, 181), (197, 243)]
ROWS = [(7, 40), (49, 80), (89, 116), (123, 163)]

# 用户指定：第一行 2/3/4 + 第二行 1 = 野菜汤/紫薯山栗饼/狼肉土豆煲/蜜汁蛇肉
DISHES = {
    "veg_soup":    (0, 1),
    "yam_cake":    (0, 2),
    "wolf_stew":   (0, 3),
    "honey_snake": (1, 0),
}

TARGET = 32
MAX_W, MAX_H = 30, 26


def crop_one(src: Image.Image, row: int, col: int) -> Image.Image:
    x0, x1 = COLS[col]
    y0, y1 = ROWS[row]
    cell = src.crop((x0, y0, x1 + 1, y1 + 1))
    bb = cell.split()[3].getbbox()
    if not bb:
        raise RuntimeError("空格 row=%d col=%d" % (row, col))
    art = cell.crop(bb)
    # 等比缩放，宽高上限
    scale = min(MAX_W / art.width, MAX_H / art.height, 1.0)
    nw = max(1, round(art.width * scale))
    nh = max(1, round(art.height * scale))
    art = art.resize((nw, nh), Image.Resampling.NEAREST)
    canvas = Image.new("RGBA", (TARGET, TARGET), (0, 0, 0, 0))
    ox = (TARGET - nw) // 2
    oy = (TARGET - nh) // 2
    canvas.paste(art, (ox, oy))
    return canvas


def main() -> None:
    src = Image.open(SRC).convert("RGBA")
    for name, (row, col) in DISHES.items():
        out = crop_one(src, row, col)
        path = os.path.join(OUT_DIR, name + ".png")
        out.save(path)
        print("saved", path, "bbox", out.split()[3].getbbox())


if __name__ == "__main__":
    main()

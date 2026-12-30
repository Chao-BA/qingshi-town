# -*- coding: utf-8 -*-
"""把 good12.png（4x4 透明底手抠图集）切成 16 张 32x32 图标。

行列边界按投影间隙标定（图集非均匀、行距不等），每格取非透明 bbox 后：
BOX 等比缩到最大边 30px → 颜色吸附回该格原调色板 → alpha 二值化(>=128) →
居中到 32x32（四周留 1px 透明边），与 assets/icons/ 既有图标规格一致。

用法: python tools/split_good12.py <src.png> <out_dir>
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

COLS = [(24, 115), (156, 238), (279, 359), (400, 511)]
ROWS = [(18, 75), (88, 162), (173, 242), (251, 340)]
SIZE, OBJ, PAD = 32, 30, 1

IDS = [
    "spirit_dust", "spirit_shard", "spirit_chunk", "spirit_jade",
    "cloth_short_coat", "cloth_leg_wraps", "cloth_waist_belt", "fen_shui_dagger",
    "boat_oar_staff", "qinghui_sailor_robe", "cable_shoulder_guard", "watersnake_bracer",
    "fenshui_sheathed_blade", "soaked_hemp", "hebang_zhuxie", "jiangxing_chenxiang",
]
NAMES = [
    "精魄碎屑", "精魄碎片", "精魄碎块", "精魄玉",
    "粗布短褂", "布绑腿", "布腰带", "分水短刀",
    "船桨短棍", "青灰水手短袍", "缆绳护肩", "水蟒护腕",
    "分水连鞘刀", "水浸麻絮", "河蚌珠屑", "江腥沉香",
]


def snap_to_palette(obj: Image.Image, palette):
    """把每个不透明像素吸附到该格原调色板最近色，避免 BOX 产生新色。"""
    out = obj.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a < 128:
                px[x, y] = (0, 0, 0, 0)
                continue
            best = min(palette, key=lambda c: (r - c[0]) ** 2 + (g - c[1]) ** 2 + (b - c[2]) ** 2)
            px[x, y] = (best[0], best[1], best[2], 255)
    return out


def main():
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    im = Image.open(src).convert("RGBA")
    sheet = Image.new("RGB", (4 * 116, 4 * 62), (28, 25, 21))
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("C:/Windows/Fonts/msyh.ttc", 12)
    except Exception:
        font = ImageFont.load_default()
    for r, (y0, y1) in enumerate(ROWS):
        for c, (x0, x1) in enumerate(COLS):
            idx = r * 4 + c
            iid, name = IDS[idx], NAMES[idx]
            crop = im.crop((x0, y0, x1 + 1, y1 + 1))
            bbox = crop.getbbox()
            if bbox is None:
                print(iid, "EMPTY")
                continue
            obj = crop.crop(bbox)
            palette = sorted({p[:3] for p in obj.getdata() if p[3] > 0})
            w, h = obj.size
            scale = min(OBJ / w, OBJ / h)
            nw, nh = max(1, round(w * scale)), max(1, round(h * scale))
            obj = obj.resize((nw, nh), Image.BOX)
            obj = snap_to_palette(obj, palette)
            canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
            ox = PAD + (OBJ - nw) // 2
            oy = PAD + (OBJ - nh) // 2
            canvas.paste(obj, (ox, oy))
            canvas.save(os.path.join(out, iid + ".png"))
            bx, by = c * 116, r * 62
            sheet.paste(canvas, (bx + 8, by + 2), canvas)
            draw.text((bx + 44, by + 12), "%d.%s" % (idx + 1, name), font=font, fill=(238, 220, 175))
            print("%2d %-24s bbox=%dx%d -> %dx%d  palette=%d" % (idx + 1, iid, w, h, nw, nh, len(palette)))
    sheet_path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(out))), "render", "校验_good12_16格.png")
    sheet.save(sheet_path)
    print("sheet:", sheet_path)


if __name__ == "__main__":
    main()

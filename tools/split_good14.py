# -*- coding: utf-8 -*-
"""把 good14.png（4x4 透明底手抠图集）切成 16 张 32x32 图标。

1~5 为装备物品图标 → assets/icons/
6~16 为招式符号图 → assets/icons_skill/
（秘籍道具图标仍用书皮，assets/icons/<id>.png 不覆盖）

行列边界按投影间隙中点标定，每格取非透明 bbox 后：
BOX 等比缩到最大边 30px → 颜色吸附回该格原调色板 → alpha 二值化(>=128) →
居中到 32x32（四周留 1px 透明边），与既有图标规格一致。

用法: python tools/split_good14.py <src.png> <game_root>
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

COLS = [(0, 131), (132, 255), (256, 382), (383, 511)]
ROWS = [(0, 86), (87, 162), (163, 249), (250, 340)]
SIZE, OBJ, PAD = 32, 30, 1

ITEMS = [
    ("tanned_leather_vest", "粗鞣皮坎肩"),
    ("tanned_leather_pants", "粗鞣皮裤子"),
    ("thick_leather_gloves", "厚皮手套"),
    ("iron_sledgehammer", "开山铁锤"),
    ("small_chisel", "小凿子"),
]
SKILLS = [
    ("lanshan_ban", "拦山绊"),
    ("yaojiang_gunfa", "摇桨棍法"),
    ("langli_tuiquan", "浪里推拳"),
    ("lieshi_chuifa", "裂石锤法"),
    ("banshan_jin", "搬山劲"),
    ("panshi_zhuang", "磐石桩"),
    ("fupishanmen", "斧劈山门"),
    ("kuanglan_jin", "狂岚劲"),
    ("duanshui_dao", "断水刀"),
    ("langshen_bu", "浪身步"),
    ("qianhe_xi", "潜河息"),
]
PAIRS = ITEMS + SKILLS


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
    src, game_root = sys.argv[1], sys.argv[2]
    icon_dir = os.path.join(game_root, "assets", "icons")
    skill_dir = os.path.join(game_root, "assets", "icons_skill")
    os.makedirs(icon_dir, exist_ok=True)
    os.makedirs(skill_dir, exist_ok=True)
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
            iid, name = PAIRS[idx]
            out_dir = icon_dir if idx < len(ITEMS) else skill_dir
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
            canvas.save(os.path.join(out_dir, iid + ".png"))
            bx, by = c * 116, r * 62
            sheet.paste(canvas, (bx + 8, by + 2), canvas)
            tag = "物品" if idx < len(ITEMS) else "招式"
            draw.text((bx + 42, by + 12), "%d.%s" % (idx + 1, name), font=font, fill=(238, 220, 175))
            draw.text((bx + 42, by + 32), tag, font=font, fill=(150, 190, 150))
            print("%2d %-24s %s  bbox=%dx%d -> %dx%d  palette=%d" % (
                idx + 1, iid, tag, w, h, nw, nh, len(palette)))
    sheet_path = os.path.join(game_root, "render", "校验_good14_16格.png")
    sheet.save(sheet_path)
    print("sheet:", sheet_path)


if __name__ == "__main__":
    main()

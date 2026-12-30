# -*- coding: utf-8 -*-
"""把 good10.png（4x4 手抠图集，透明底）切成 16 张 32x32 图标。
每格 bbox 由逐列/逐行非透明像素标定（图集有间隙、非均匀），
物体等比缩放到 30px、居中到 32x32（四周留 1px 透明边），
和 assets/icons/ 里既有图标规格一致。
用法: python tools/split_good10.py <src.png> <out_dir>
"""
import sys
from PIL import Image

COLS = [(19, 60), (78, 120), (137, 179), (197, 237)]
ROWS = [(5, 39), (45, 81), (86, 117), (121, 161)]
SIZE, OBJ, PAD = 32, 30, 1

ids = [
    "darkwind_token", "mountain_stone_heart", "puppeteer_soulthread", "frost_ape_sinew",
    "dark_chi_core", "qingming_tassel", "jiao_heart_scale", "wood_chip",
    "dried_sinew", "quenched_sand", "cold_steel_ingot", "starwood",
    "qingcui_grass", "vein_ore", "ancient_cypress", "frost_reishi",
]

def main():
    src, out = sys.argv[1], sys.argv[2]
    im = Image.open(src).convert("RGBA")
    import os
    os.makedirs(out, exist_ok=True)
    for r, (y0, y1) in enumerate(ROWS):
        for c, (x0, x1) in enumerate(COLS):
            idx = r * 4 + c
            iid = ids[idx]
            crop = im.crop((x0, y0, x1 + 1, y1 + 1))
            bbox = crop.getbbox()
            if bbox is None:
                print(iid, "EMPTY")
                continue
            obj = crop.crop(bbox)
            w, h = obj.size
            scale = min(OBJ / w, OBJ / h)
            nw, nh = max(1, round(w * scale)), max(1, round(h * scale))
            obj = obj.resize((nw, nh), Image.NEAREST)
            canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
            ox = PAD + (OBJ - nw) // 2
            oy = PAD + (OBJ - nh) // 2
            canvas.paste(obj, (ox, oy))
            canvas.save(os.path.join(out, iid + ".png"))
            print("%-24s bbox=%dx%d -> %dx%d" % (iid, w, h, nw, nh))

if __name__ == "__main__":
    main()

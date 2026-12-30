"""生成「一标签一配方图标」的共用配方图（32×32，米白油纸+线描）。

2026-12-24 用户定：物品加第三级细类标签，同类配方的食谱/方子共用一张配方图标。
7 张共用图直接覆盖对应配方道具的 PNG，原图备份在 assets/icons_spare/*_before_shared.png。
画风对齐现有 recipe_veg_soup 等：低饱和土色、米白卷纸、无黑描边、像素硬边。
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ICONS = ROOT / "assets/icons"
SPARE = ROOT / "assets/icons_spare"

PAPER = (232, 214, 177, 255)
PAPER_L = (242, 228, 198, 255)
PAPER_D = (200, 174, 126, 255)
EDGE = (154, 122, 82, 255)
INK = (108, 78, 50, 255)
GREEN = (116, 148, 86, 255)
BROWN = (176, 118, 64, 255)
MEAT = (166, 96, 68, 255)
STEEL = (136, 144, 140, 255)
CINNABAR = (182, 84, 60, 255)
HERB = (104, 146, 104, 255)


def px(im, x, y, c):
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), c)


def rect(im, x0, y0, x1, y1, c):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            px(im, x, y, c)


def line(im, x0, y0, x1, y1, c, w=1):
    steps = max(abs(x1 - x0), abs(y1 - y0), 1)
    for i in range(steps + 1):
        x = round(x0 + (x1 - x0) * i / steps)
        y = round(y0 + (y1 - y0) * i / steps)
        for dy in range(w):
            for dx in range(w):
                px(im, x + dx, y + dy, c)


def paper_base():
    im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    # 微斜的米白油纸
    for y in range(3, 29):
        for x in range(3, 29):
            # 四角斜切，右下微卷
            if x + y < 7 or x - y > 24 or y - x > 24 or (x + y) > 55:
                continue
            c = PAPER
            if y < 6 or x < 6:
                c = PAPER_L
            elif y > 25 or x > 25:
                c = PAPER_D
            px(im, x, y, c)
    # 卷边折角
    line(im, 4, 4, 9, 4, EDGE)
    line(im, 4, 4, 4, 9, EDGE)
    line(im, 27, 6, 27, 25, EDGE)
    line(im, 6, 27, 25, 27, EDGE)
    line(im, 27, 25, 25, 27, EDGE)
    for i in range(3):
        px(im, 5 + i, 6, PAPER_D)
        px(im, 6, 5 + i, PAPER_D)
    # 纸面细小墨点（固定、低对比），与现有食谱图质感一致
    for x, y in [(9, 10), (23, 11), (10, 23), (22, 23), (14, 8), (18, 24)]:
        px(im, x, y, PAPER_D)
    return im


def draw_soup(im):
    # 碗：上沿 + 弧形碗身
    rect(im, 10, 17, 22, 18, INK)
    for dy in range(1, 6):
        half = 6 - dy
        line(im, 10 + dy, 18 + dy, 22 - dy, 18 + dy, INK)
    rect(im, 11, 19, 21, 21, BROWN)
    # 汤里两片菜叶
    rect(im, 13, 16, 15, 17, GREEN)
    rect(im, 18, 16, 20, 17, GREEN)
    # 热气
    line(im, 13, 11, 14, 9, EDGE)
    line(im, 14, 9, 13, 7, EDGE)
    line(im, 18, 11, 19, 9, EDGE)
    line(im, 19, 9, 18, 7, EDGE)


def draw_bake(im):
    # 圆饼 + 压痕
    for y in range(11, 23):
        for x in range(9, 23):
            if (x - 16) ** 2 + (y - 17) ** 2 <= 40:
                px(im, x, y, BROWN)
    for y in range(12, 22):
        for x in range(10, 22):
            if (x - 16) ** 2 + (y - 17) ** 2 <= 28:
                px(im, x, y, (206, 156, 96, 255))
    line(im, 12, 15, 19, 14, INK)
    line(im, 12, 19, 20, 18, INK)
    for x, y in [(13, 17), (17, 16), (20, 20), (15, 21)]:
        px(im, x, y, INK)


def draw_dish(im):
    # 盘子 + 两块炖肉 + 点缀
    rect(im, 8, 19, 24, 21, EDGE)
    line(im, 9, 22, 23, 22, INK)
    rect(im, 11, 14, 16, 18, MEAT)
    rect(im, 17, 15, 22, 19, MEAT)
    rect(im, 12, 15, 14, 16, (196, 132, 96, 255))
    rect(im, 18, 16, 20, 17, (196, 132, 96, 255))
    px(im, 10, 18, GREEN)
    px(im, 23, 18, GREEN)


def draw_sword(im):
    # 斜剑：剑身 + 护手 + 柄
    line(im, 9, 23, 21, 9, STEEL, 3)
    line(im, 10, 22, 20, 10, (196, 200, 194, 255), 1)
    line(im, 18, 14, 23, 19, INK, 2)   # 护手
    line(im, 8, 26, 11, 23, BROWN, 2)  # 剑柄
    px(im, 7, 27, EDGE)


def draw_glove(im):
    # 手套/护具：掌 + 四指
    rect(im, 10, 16, 21, 23, BROWN)
    for x in [10, 13, 16, 19]:
        rect(im, x, 11, x + 1, 16, BROWN)
    rect(im, 8, 17, 10, 20, BROWN)  # 拇指
    line(im, 10, 22, 21, 22, INK)
    line(im, 12, 18, 19, 18, INK)


def draw_pill(im):
    # 丹丸 + 药气
    for y in range(13, 23):
        for x in range(11, 21):
            if (x - 16) ** 2 + (y - 18) ** 2 <= 24:
                px(im, x, y, CINNABAR)
    px(im, 14, 16, (224, 162, 128, 255))
    px(im, 15, 15, (224, 162, 128, 255))
    line(im, 13, 10, 14, 8, EDGE)
    line(im, 18, 10, 19, 8, EDGE)
    line(im, 11, 24, 21, 24, INK)


def draw_medicine(im):
    # 药瓶/研钵 + 一株草药
    rect(im, 13, 15, 21, 23, HERB)
    rect(im, 15, 12, 19, 15, INK)
    rect(im, 14, 17, 20, 19, (150, 184, 138, 255))
    line(im, 9, 22, 13, 15, GREEN)
    line(im, 9, 19, 7, 17, GREEN)
    line(im, 10, 17, 8, 14, GREEN)
    line(im, 11, 20, 13, 18, GREEN)


ICONS_OF = {
    "recipe_veg_soup": draw_soup,      # 汤
    "recipe_yam_cake": draw_bake,      # 饼
    "recipe_honey_snake": draw_dish,   # 菜
    "sword_recipe": draw_sword,        # 剑
    "glove_recipe": draw_glove,        # 手套
    "qi_pill_formula": draw_pill,      # 丹
    "prescription": draw_medicine,     # 药
}


def main():
    SPARE.mkdir(parents=True, exist_ok=True)
    for name, painter in ICONS_OF.items():
        target = ICONS / (name + ".png")
        backup = SPARE / (name + "_before_shared.png")
        if target.exists() and not backup.exists():
            target.replace(backup)
            # 备份后原路径暂时不在，改回副本让旧图仍可引用
            Image.open(backup).save(target)
        im = paper_base()
        painter(im)
        im.save(target)
        print("wrote", target.name)

    # 拼一张总览便于肉眼核对
    names = list(ICONS_OF.keys())
    s = 4
    out = Image.new("RGBA", (len(names) * 32 * s + (len(names) + 1) * 8, 32 * s + 16), (30, 28, 24, 255))
    for i, n in enumerate(names):
        tile = Image.open(ICONS / (n + ".png")).convert("RGBA")
        out.alpha_composite(tile.resize((32 * s, 32 * s), Image.NEAREST), (8 + i * (32 * s + 8), 8))
    out.save(ROOT / "render/共用配方图标_总览.png")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""生成野狼纯色像素贴图 assets/enemy_wolf.png（64×64，硬边无描边）。

风格对齐 assets/enemy_snake.png：纯色块、无黑描边、脚底落在帧内 y≈45
（WorldEnemy.setup 里 sprite.position 用 -45*SCALE 让脚底贴格心）。
"""
import os
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                   "assets", "enemy_wolf.png")
F = 64
BODY = (139, 115, 85, 255)   # 灰褐主色
BELLY = (176, 152, 120, 255) # 腹部浅色
DARK = (74, 60, 44, 255)     # 腿/耳内侧
EYE = (214, 160, 23, 255)    # 琥珀眼

im = Image.new("RGBA", (F, F), (0, 0, 0, 0))
d = ImageDraw.Draw(im)

# 尾巴：从臀部向左上翘起
d.polygon([(14, 32), (9, 26), (5, 19), (8, 18), (13, 23), (18, 28)], fill=BODY)
d.polygon([(5, 19), (4, 15), (8, 18)], fill=DARK)

# 四条腿（脚底 y=45）
for x in (20, 27, 38, 45):
    d.rectangle([x, 36, x + 4, 44], fill=BODY)
    d.rectangle([x, 43, x + 4, 45], fill=DARK)

# 身体侧身轮廓
d.polygon([(13, 31), (18, 25), (30, 22), (41, 23), (46, 21),
           (51, 23), (54, 28), (53, 33), (46, 36), (34, 38), (20, 37)], fill=BODY)
# 腹部浅色
d.polygon([(22, 36), (34, 37), (45, 35), (43, 38), (32, 39), (23, 38)], fill=BELLY)

# 头（右侧）+ 吻部
d.polygon([(46, 21), (52, 20), (57, 24), (58, 28), (54, 31), (48, 30)], fill=BODY)
d.polygon([(55, 26), (60, 27), (59, 30), (55, 30)], fill=BODY)  # 吻
d.rectangle([58, 27, 60, 28], fill=DARK)  # 鼻

# 双耳（尖）
d.polygon([(47, 22), (48, 14), (52, 21)], fill=BODY)
d.polygon([(52, 21), (55, 15), (56, 23)], fill=BODY)

# 眼（琥珀点）
d.rectangle([53, 24, 54, 25], fill=EYE)

im.save(OUT)
print("saved", OUT, im.size)

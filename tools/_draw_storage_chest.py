from PIL import Image, ImageDraw

W = H = 48
MAIN = (164, 120, 68, 255)      # 暖木主色
LIGHT = (196, 154, 96, 255)     # 箱盖/受光面
DARK = (118, 82, 44, 255)       # 侧面/木缝暗部
TRIM = (206, 176, 112, 255)     # 铜包角与锁扣
LOCK = (92, 64, 34, 255)        # 锁孔

im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(im)


def rect(x0, y0, x1, y1, col):
    d.rectangle([x0, y0, x1, y1], fill=col)


def poly(pts, col):
    d.polygon(pts, fill=col)


# 箱体（正面 + 右侧暗面，轻等距感，无黑描边）
poly([(7, 17), (36, 17), (41, 20), (41, 42), (36, 45), (7, 45)], MAIN)
poly([(36, 17), (41, 20), (41, 42), (36, 45)], DARK)
# 箱底略深的落地边
rect(7, 43, 36, 45, DARK)

# 箱盖：稍宽的一层，顶面浅、前缘主色、右缘暗
poly([(5, 13), (34, 13), (43, 17), (14, 17)], LIGHT)
poly([(5, 13), (14, 17), (14, 21), (5, 17)], MAIN)
poly([(14, 17), (43, 17), (43, 21), (14, 21)], MAIN)
poly([(34, 13), (43, 17), (43, 21), (34, 17)], DARK)
rect(5, 20, 41, 21, DARK)

# 正面两条竖木条缝
rect(15, 22, 16, 43, DARK)
rect(29, 22, 30, 43, DARK)
# 正面铜包角（左上、右上、左下、右下）
rect(6, 21, 10, 25, TRIM)
rect(32, 21, 36, 25, TRIM)
rect(6, 40, 10, 44, TRIM)
rect(32, 40, 36, 44, TRIM)
# 中央铜锁扣
rect(20, 20, 26, 29, TRIM)
rect(22, 24, 24, 26, LOCK)

im.save('assets/storage_chest.png')
im.resize((288, 288), Image.NEAREST).save(
    'C:/Users/Nitongle/WorkBuddy/2026-12-15-13-45-28/储物箱贴图_纯色占位.png')
print('bbox=', im.getbbox())

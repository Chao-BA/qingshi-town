# -*- coding: utf-8 -*-
"""从 shizhuan11(左尖端内转角) 生成其余3个方向的内转角瓦片。
等距90°旋转用4x超采样+众数下采样，保持像素锐利。
"""
from PIL import Image, ImageDraw
from collections import Counter
import os

ROOT = r'C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game'
SRC  = r'D:/像素小游戏/DIYsucai/shizhuan11.png'
OUT  = ROOT + '/render/inner_corners'
os.makedirs(OUT, exist_ok=True)

SS = 4  # 超采样倍率
W, H = 64, 32

def to_grid(x, y):
    """屏幕像素(浮点) -> 等距格坐标(i,j)"""
    sx = (x - 32.0) / 32.0
    sy = (y - 16.0) / 16.0
    return ((sx + sy) / 2.0, (sy - sx) / 2.0)

def to_screen(i, j):
    return (32.0 + (i - j) * 32.0, 16.0 + (i + j) * 16.0)

def rot_grid(i, j, k):
    """反向采样用的逆旋转(目标格坐标->源格坐标)。
    菱形格坐标范围 [-0.5,0.5]，左尖(-0.5,0.5)为源。
    k=1 目标上尖(-0.5,-0.5), k=2 目标右尖(0.5,-0.5), k=3 目标下尖(0.5,0.5)
    """
    if k == 1:  return (j, -i)      # 逆旋转 F^-1: 上->左
    if k == 2:  return (-i, -j)     # 180°
    return (-j, i)                 # k==3: 下->左

def rotate(img, k):
    """反向映射+超采样众数。img为RGBA 64x32，返回同尺寸。"""
    big = img.resize((W*SS, H*SS), Image.NEAREST)
    bp = big.load()
    out = Image.new('RGBA', (W, H), (0,0,0,0))
    op = out.load()
    for y in range(H):
        for x in range(W):
            c = Counter()
            for dy in range(SS):
                for dx in range(SS):
                    # 目标子像素(超采样坐标)
                    tx = x + (dx + 0.5)/SS
                    ty = y + (dy + 0.5)/SS
                    gi, gj = to_grid(tx, ty)
                    si, sj = rot_grid(gi, gj, k)
                    sx, sy = to_screen(si, sj)
                    ix = int(round(sx*SS - 0.5))
                    iy = int(round(sy*SS - 0.5))
                    if 0 <= ix < W*SS and 0 <= iy < H*SS:
                        p = bp[ix, iy]
                        if p[3] > 128:
                            c[p[:3]] += 1
            if c:
                col = c.most_common(1)[0][0]
                op[x, y] = col + (255,)
    return out

src = Image.open(SRC).convert('RGBA')
# 四个方向: 左=原图, 上=k1, 右=k2, 下=k3
variants = {
    'inner_left':  src,
    'inner_up':    rotate(src, 1),
    'inner_right': rotate(src, 2),
    'inner_down':  rotate(src, 3),
}
for name, im in variants.items():
    im.save(OUT + '/' + name + '.png')
    print('saved', name)

# 放大预览
S = 8; tw, th = W*S, H*S
canvas = Image.new('RGBA', (tw*2+30, (th+28)*2+20), (38,38,40,255))
d = ImageDraw.Draw(canvas)
labels = [('inner_left','左尖端(原图)'),('inner_up','上尖端'),('inner_right','右尖端'),('inner_down','下尖端')]
for idx,(name,lab) in enumerate(labels):
    z = variants[name].resize((tw,th), Image.NEAREST)
    x = (idx%2)*(tw+20)+10
    y = (idx//2)*(th+28)+24
    canvas.paste(z,(x,y),z)
    d.text((x,y-16), lab, fill=(255,220,90,255))
p = ROOT + '/render/inner_corners_4.png'
canvas.save(p)
print('saved', p)

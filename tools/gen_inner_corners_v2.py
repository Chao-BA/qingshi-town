# -*- coding: utf-8 -*-
"""内转角4方向 v2: 砖面纹理保持原图不旋转，只把10像素V形交线按几何规则搬到各尖端。
避免等距90°整砖旋转导致的纹理拉伸。
"""
from PIL import Image, ImageDraw
import os

ROOT = r'C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game'
SRC  = r'D:/像素小游戏/DIYsucai/shizhuan11.png'
SRC  = r'D:/像素小游戏/DIYsucai/shizhuan11.png'.replace('像素小游戏','像素小游戏')
SRC  = 'D:/像素小游戏/DIYsucai/shizhuan11.png'
OUT  = ROOT + '/render/inner_corners'
os.makedirs(OUT, exist_ok=True)
W,H = 64,32

# 原图V形标记(深色31,29,29)像素
MARK = [(5,14),(6,14),(7,15),(8,15),(9,16),(10,16),(7,17),(8,17),(5,18),(6,18)]
# 高光(198)紧邻标记内侧
HI   = [(4,14),(5,15),(6,15),(7,16),(8,16),(5,17),(6,17)]

def to_grid(x,y):
    sx=(x-32)/32.0; sy=(y-16)/16.0
    return ((sx+sy)/2.0,(sy-sx)/2.0)
def to_screen(i,j):
    return (32+(i-j)*32, 16+(i+j)*16)

def rot(i,j,k):
    """格坐标旋转(中心0): k=1 左尖->上尖, k=2->右, k=3->下"""
    if k==1: return (-j, i)
    if k==2: return (-i,-j)
    return (j,-i)

def paste_mark(base, k):
    """把V形标记按旋转k投到新位置。砖面用base(原图)不动。"""
    im = base.copy(); op = im.load()
    src = Image.open(SRC).convert('RGBA'); sp = src.load()
    # 先清除原标记区域(用石砖4纯面同位置填充, 但要保持是同一张砖的纹理->用原图镜像纹理近似)
    # 实际上: 内转角砖纹理本就随机, 保留原V形不清除会导致两个V形. 
    # 做法: 用 base 的对应旋转对称位置纹理覆盖原V形区域
    # 简化: 原图V形在左尖, 若目标是上/右/下, 需要抹掉左尖V形
    if k != 0:
        # 用水平镜像的纹理覆盖左尖V形区 (x=3..11,y=13..19) <- 取 x=52..60 同y
        for y in range(13,20):
            for x in range(3,12):
                mx = 63-x
                if 0<=mx<W: op[x,y]=sp[mx,y]
    # 散射标记到旋转后位置(正向, 逐像素)
    pts = [(x,y,sp[x,y]) for x,y in MARK+HI]
    for x,y,col in pts:
        gi,gj = to_grid(x,y)
        ri,rj = rot(gi,gj,k)
        tx,ty = to_screen(ri,rj)
        ix,iy = int(round(tx)),int(round(ty))
        if 0<=ix<W and 0<=iy<H: op[ix,iy]=col
    return im

src = Image.open(SRC).convert('RGBA')
variants = {
    'inner_left':  src,
    'inner_up':    paste_mark(src,1),
    'inner_right': paste_mark(src,2),
    'inner_down':  paste_mark(src,3),
}
for n,im in variants.items():
    im.save(OUT+'/'+n+'.png')
    p=im.load();dark=[(x,y) for y in range(H) for x in range(W) if p[x,y][3]>128 and p[x,y][0]<70 and p[x,y][1]<70]
    cen=(round(sum(x for x,y in dark)/len(dark),1),round(sum(y for x,y in dark)/len(dark),1)) if dark else '-'
    print(n,'深色数',len(dark),'质心',cen)

# 预览
S=8;tw,th=W*S,H*S
cv=Image.new('RGBA',(tw*2+30,(th+28)*2+20),(38,38,40,255));d=ImageDraw.Draw(cv)
for idx,(n,lab) in enumerate([('inner_left','左尖(原图)'),('inner_up','上尖'),('inner_right','右尖'),('inner_down','下尖')]):
    z=variants[n].resize((tw,th),Image.NEAREST)
    x=(idx%2)*(tw+20)+10;y=(idx//2)*(th+28)+24
    cv.paste(z,(x,y),z);d.text((x,y-16),lab,fill=(255,220,90,255))
cv.save(ROOT+'/render/inner_corners_4.png')
print('saved preview')

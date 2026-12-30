# -*- coding: utf-8 -*-
"""生成4个外凸角：从用户的4张单边立面砖提取立面带，贴到纯砖面，两两组合。
石砖2=NW(左上) 石砖3=NE(右上) 石砖1=SE(右下) 石砖5=SW(左下) 石砖4=纯面
外凸角: N(上尖)=NW+NE / E(右尖)=NE+SE / S(下尖)=SE+SW / W(左尖)=SW+NW
"""
from PIL import Image
import os
ROOT=r'C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game'
BASE='D:/像素小游戏/DIYsucai/'
OUT=ROOT+'/render/stone_corners'
os.makedirs(OUT,exist_ok=True)
W,H=64,32

def load(n): return Image.open(BASE+n+'.png').convert('RGBA')
plain=load('石砖4')
brick={'NW':load('石砖2'),'NE':load('石砖3'),'SE':load('石砖1'),'SW':load('石砖5')}

# 立面带颜色集合（原始像素值）：31/48描边, 162灰面, 198高光, 114暗部
BAND_COLORS={(31,29,29),(48,45,43),(162,158,153),(198,192,187),(114,110,106),(134,130,126)}

def in_diamond(x,y):
    return abs(x-32)/33.0+abs(y-16)/17.0<=1.0

def extract_band(side):
    """提取单边砖的立面带mask：非纯面色系 且 在菱形边界外圈"""
    src=brick[side];sp=src.load();pp=plain.load()
    mask=set()
    for y in range(H):
        for x in range(W):
            c=sp[x,y]; pc=pp[x,y]
            if c[3]<128: continue
            rgb=(c[0],c[1],c[2])
            # 立面带的特征色
            is_band = any(abs(rgb[0]-b[0])<14 and abs(rgb[1]-b[1])<14 for b in BAND_COLORS)
            # 和纯面不同 且 在边缘区
            diff=sum(abs(c[i]-pc[i]) for i in range(3))
            u=(x-32)/32.0;v=(y-16)/16.0
            if side=='NW': edge = (u<0 and v<0 and -u-v>0.6)
            elif side=='NE': edge=(u>0 and v<0 and u-v>0.6)
            elif side=='SE': edge=(u>0 and v>0 and u+v>0.6)
            else: edge=(u<0 and v>0 and -u+v>0.6)
            if is_band and diff>40 and edge:
                mask.add((x,y))
    return mask

def compose(sides,name):
    out=plain.copy(); op=out.load()
    for s in sides:
        m=extract_band(s); sp=brick[s].load()
        for (x,y) in m:
            op[x,y]=sp[x,y]
    out.save(OUT+'/outer_'+name+'.png')
    return len(m)

CORNERS={'N':['NW','NE'],'E':['NE','SE'],'S':['SE','SW'],'W':['SW','NW']}
for name,sides in CORNERS.items():
    tot=sum(len(extract_band(s)) for s in sides)
    compose(sides,name)
    print('outer_'+name, 'sides',sides,'band px',tot)
print('done')

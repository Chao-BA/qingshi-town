# -*- coding: utf-8 -*-
"""生成 4 个外凸角瓦片（64x32 透明底）。
以石砖4纯砖面为底，沿菱形两条相邻边程序化画立面带（几何贴合、像素锐利）。
等距90°旋转会丢像素/断裂，故不用旋转。
"""
from PIL import Image
import os, sys
ROOT = r'C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game'
SRC_PLAIN = r'D:/像素小游戏/DIYsucai/石砖4.png'
OUTDIR = ROOT + '/render/stone_corners'
W,H=64,32
os.makedirs(OUTDIR,exist_ok=True)

C_EDGE=(31,29,29,255); C_FACE=(162,158,153,255)
C_HI=(198,192,187,255); C_SHADE=(114,110,106,255)

def diamond_span(y):
    d=abs(y-16); half=1+(16-d)*1.94
    return max(0,int(round(32-half))), min(63,int(round(32+half)))

def draw_band(base, side):
    out=base.copy(); op=out.load()
    for y in range(H):
        xl,xr=diamond_span(y)
        for x in range(xl,xr+1):
            u=(x-32)/32.0; v=(y-16)/16.0
            dist=abs(u)+abs(v)
            if dist<0.80: continue
            take = (side=='U' and v<-0.55) or (side=='D' and v>0.55) or \
                   (side=='L' and u<-0.55) or (side=='R' and u>0.55)
            if not take: continue
            if dist>0.98: op[x,y]=C_EDGE
            elif dist>0.90: op[x,y]=C_HI
            else: op[x,y]=C_FACE
    return out

CORNERS={'N':('U','L'),'E':('U','R'),'S':('D','R'),'W':('D','L')}
def main():
    plain=Image.open(SRC_PLAIN).convert('RGBA')
    for nm,sides in CORNERS.items():
        im=plain.copy()
        for s in sides: im=draw_band(im,s)
        im.save(OUTDIR+'/outer_'+nm+'.png')
    print('saved to',OUTDIR)
if __name__=='__main__': main()

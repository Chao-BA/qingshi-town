# -*- coding: utf-8 -*-
"""生成石砖转角瓦片：4个外凸角 + 4个内凹角，各 64x32 透明底。
外凸角由已有的 stone_corner_nw_ne.png 通过对等距参数空间做 90° 旋转得到，
内凹角由石砖4纯砖面挖掉一个角并在切口画立面构造。
锯齿按用户要求可接受（点采样）。"""
from PIL import Image, ImageDraw
import os

ROOT = r'C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game'
SRC_OUTER = ROOT + '/assets/stone_corner_nw_ne.png'
SRC_PLAIN = r'D:/像素小游戏/DIYsucai/石砖4.png'
OUTDIR = ROOT + '/render/stone_corners'
W, H = 64, 32

os.makedirs(OUTDIR, exist_ok=True)


def iso_to_screen(i, j):
    # 修正：(i,j)=(0,0) 对应菱形上顶点 (32,0)，不是中心，y 不加 16
    return (int(round(32 + (i - j) * 32)), int(round((i + j) * 16)))


def screen_to_iso(x, y):
    s = y / 16.0
    d = (x - 32) / 32.0
    return ((s + d) / 2.0, (s - d) / 2.0)


def iso_rotate(img, k):
    """在等距参数空间旋转 k 次顺时针 90°。目标->源: src=(1-j, i)"""
    out = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    sp, op = img.load(), out.load()
    for y in range(H):
        for x in range(W):
            ip, jp = screen_to_iso(x, y)
            si, sj = ip, jp
            for _ in range(k):
                si, sj = 1 - sj, si
            sx, sy = iso_to_screen(si, sj)
            if 0 <= sx < W and 0 <= sy < H:
                op[x, y] = sp[sx, sy]
    return out


def make_inner_north():
    """北向内凹角：菱形的上顶点象限被挖掉，切口画立面阴影。"""
    base = Image.open(SRC_PLAIN).convert('RGBA')
    bp = base.load()
    out = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    op = out.load()
    t = 0.34        # 挖角大小（iso 单位）
    w_edge = 0.05   # 切口黑描边宽度
    w_lit = 0.13    # 立面亮灰带宽度
    for y in range(H):
        for x in range(W):
            i, j = screen_to_iso(x + 0.5, y + 0.5)
            if not (0 <= i <= 1 and 0 <= j <= 1):
                continue
            lo, hi = min(i, j), max(i, j)
            if hi < t:            # 上顶点象限挖空
                continue
            if hi < t + w_lit:    # 紧挨切口的保留区域画立面
                d = hi - t
                if d < w_edge:
                    op[x, y] = (31, 29, 29, 255)
                else:
                    op[x, y] = (198, 192, 187, 255)
            else:
                op[x, y] = bp[x, y]
    return out


def main():
    outer = Image.open(SRC_OUTER).convert('RGBA')
    inner = make_inner_north()
    names = ['N', 'W', 'S', 'E']  # 北/西/南/东
    for k, nm in enumerate(names):
        iso_rotate(outer, k).save(OUTDIR + '/outer_' + nm + '.png')
        iso_rotate(inner, k).save(OUTDIR + '/inner_' + nm + '.png')

    # 拼预览图：上排外凸角，下排内凹角，放大 4 倍
    scale = 4
    tw, th = W * scale, H * scale
    pad, head = 12, 22
    cols = 4
    pw = pad + cols * (tw + pad)
    ph = head + 2 * (th + head + pad) + pad
    prev = Image.new('RGBA', (pw, ph), (38, 38, 40, 255))
    d = ImageDraw.Draw(prev)
    for row, (prefix, label) in enumerate([('outer', 'WAI TU JUE (convex)'),
                                            ('inner', 'NEI TU JUE (concave)')]):
        y0 = head + row * (th + head + pad)
        d.text((pad, y0 - 16), label, fill=(255, 220, 90, 255))
        for c, nm in enumerate(names):
            im = Image.open(OUTDIR + '/' + prefix + '_' + nm + '.png').convert('RGBA')
            im = im.resize((tw, th), Image.NEAREST)
            x0 = pad + c * (tw + pad)
            prev.paste(im, (x0, y0), im)
            d.text((x0 + 4, y0 + th + 2), prefix + '_' + nm, fill=(200, 230, 255, 255))
    out_preview = ROOT + '/render/stone_corners_8.png'
    prev.save(out_preview)
    print('saved:', out_preview)


if __name__ == '__main__':
    main()

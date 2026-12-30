# -*- coding: utf-8 -*-
"""把用户给的5张石砖 + 4个外凸转角 + 4个内凹转角并入地面主层图集 tiles_ground.png。
幂等：可在备份基础上重跑。写入前会确认目标格为空。
"""
from PIL import Image
import os

ROOT = r'C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game'
ATLAS = ROOT + '/assets/tiles_ground.png'
SRC = 'D:/像素小游戏/DIYsucai/'

# (源图, 图集列, 图集行, 字符, brush_name, 说明)
BRICKS = [
    ('石砖4.png',      2, 4, 'a', '石砖-纯面',   '内部平铺'),
    ('石砖2.png',      3, 4, 'b', '石砖-左上边', 'NW 单边立面'),
    ('石砖3.png',      5, 4, 'd', '石砖-右上边', 'NE 单边立面'),
    ('石砖1.png',      6, 4, 'e', '石砖-右下边', 'SE 单边立面'),
    ('石砖5.png',      7, 4, 'h', '石砖-左下边', 'SW 单边立面'),
    ('shizhuan6.png',  2, 5, 'i', '石砖-上转角', '上尖角 NW+NE'),
    ('shizhuan8t.png', 3, 5, 'j', '石砖-右转角', '右尖角 NE+SE'),
    ('shizhuan9.png',  4, 5, 'k', '石砖-下转角', '下尖角 SE+SW'),
    ('shizhuan10t.png',5, 5, 'q', '石砖-左转角', '左尖角 SW+NW'),
    ('shizhuan11.png',  6, 5, 'r', '石砖-内转角-左', '内凹角，交线在左尖 (原误标斑纹面)'),
    ('shizhuan12.png',  7, 5, 't', '石砖-内转角-上', '内凹角，交线在上尖'),
    ('shizhuan13.png',  4, 2, 'u', '石砖-内转角-下', '内凹角，交线在下尖'),
    ('shizhuan14.png',  5, 2, 'x', '石砖-内转角-右', '内凹角，交线在右尖'),
]

def main():
    atlas = Image.open(ATLAS).convert('RGBA')
    ap = atlas.load()
    for name, col, row, ch, brush, memo in BRICKS:
        tile = Image.open(SRC + name).convert('RGBA')
        assert tile.size == (64, 32), (name, tile.size)
        # 幂等：目标格已是该瓦片则跳过；被别的瓦片占用则报错，绝不覆盖。
        # 注意：不能用 ImageChops.difference().getbbox()，RGBA 下它只看 alpha 通道，
        # 会把「纹理不同但 alpha 相同」的两张图误判为一致（2026-12-12 踩过这个坑）。
        existing = atlas.crop((col*64, row*32, (col+1)*64, (row+1)*32))
        if list(existing.getdata()) == list(tile.getdata()):
            print(f'已存在，跳过 {name} ({col},{row})')
            continue
        cnt = sum(1 for yy in range(row*32, (row+1)*32)
                    for xx in range(col*64, (col+1)*64) if ap[xx, yy][3] > 16)
        assert cnt < 10, f'目标格 ({col},{row}) 非空({cnt}px)且非本瓦片，拒绝覆盖: {name}'
        atlas.paste(tile, (col*64, row*32), tile)
        print(f'写入 {name} -> ({col},{row}) ch={ch} {brush}')
    atlas.save(ATLAS)
    print('图集已保存:', ATLAS, atlas.size)

    # 打印 tres 片段
    print('\n--- 追加到 ground_tileset.tres 的内容 ---')
    for name, col, row, ch, brush, memo in BRICKS:
        print(f'{col}:{row}/0 = 0')
        print(f'{col}:{row}/0/metadata/brush_name = "{brush}"')

if __name__ == '__main__':
    main()

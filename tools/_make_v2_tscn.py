#!/usr/bin/env python3
"""从 level_editor.tscn 生成 level_editor_v2.tscn：
   - 地表换成程序化的新地图（石板主街 + 房前院子 + 草地）
   - 物件只留工坊体系（工坊民居 / 古树 / 巨石 / 桌子 / 包子），删掉老茅草民居
   - layout_path 指向 res://assets/layout_v2.json

用法：python tools/_make_v2_tscn.py
"""
import base64
import re
import struct

SRC = "scenes/editor/level_editor.tscn"
DST = "scenes/editor/level_editor_v2.tscn"

W, H = 26, 20  # 新地图格数

# 格 → 图集坐标（与 gen_tileset.js 的排布一致）
def atlas(ch, gx, gy):
    if ch == 'g': return ((gx * 3 + gy * 5) % 6, 0)
    if ch == 'w': return (4 + ((gx + gy) % 2), 1)
    if ch == 'p': return ((gx + gy) % 2, 1)
    if ch == 'l': return (2 + ((gx * 2 + gy) % 2), 2)
    if ch == 'm': return (6 + (gx % 2), 0)
    return (0, 0)

HX, HY = 19, 8  # 工坊民居锚点格（footprint 最南格）


def ground(gx, gy):
    # 房前院子（按工坊房锚点 HX,HY 相对铺：footprint = gx HX-5..HX, gy HY-3..HY）
    if HX - 4 <= gx <= HX + 1 and HY <= gy <= HY + 1:
        return 'l'
    # 院门到主街的连接
    if HX - 2 <= gx <= HX - 1 and gy == HY + 2:
        return 'l'
    # 主街：东西向两格宽（规整青石板，碎石板只留给院子）
    if 3 <= gx <= 23 and gy in (11, 12):
        return 'm'
    # 街道两侧的土路过渡
    if 3 <= gx <= 23 and gy in (10, 13):
        return 'p'
    # 零星草丛点缀
    h = ((gx * 73856093) ^ (gy * 19349663)) & 0xffffffff
    return 'w' if h % 5 == 0 else 'g'

cells = []
for gy in range(H):
    for gx in range(W):
        ax, ay = atlas(ground(gx, gy), gx, gy)
        cells.append(struct.pack('<hhhhhh', gx, gy, 0, ax, ay, 0))
b64 = base64.b64encode(b''.join(cells)).decode('ascii')

src = open(SRC, encoding='utf-8').read()

# 1) 换 uid，避免与原场景冲突
src = src.replace('[gd_scene format=4 uid="uid://cleveleditor"]',
                  '[gd_scene format=4 uid="uid://cleveleditorv2"]', 1)

# 2) 地表留空：二进制格式由 Godot 自己编码（tools/_build_v2.gd 里 set_cell 后存盘）
src = re.sub(r'tile_map_data = PackedByteArray\("[^"]*"\)\n?', '', src, count=1)

# 3) 根节点挂 layout_path
src = src.replace('script = ExtResource("1_editor")',
                  'script = ExtResource("1_editor")\nlayout_path = "res://assets/layout_v2.json"', 1)

# 4) 清空 Props 下的所有节点，只保留到 Props 头
head, rest = src.split('[node name="Props" type="Node2D" parent="." unique_id=146653352]\ny_sort_enabled = true\n', 1)
src = head + '[node name="Props" type="Node2D" parent="." unique_id=146653352]\ny_sort_enabled = true\n'

# 5) 重新堆放物件
def node(name, gx, gy, proto, fw, fh, sprite_props, pos=None):
    # pos 给了就按像素放（用于修正精灵落点与格心的偏差），否则按格心
    x, y = pos if pos else ((gx - gy) * 32, (gx + gy) * 16)
    out = '\n[node name="%s" type="Node2D" parent="Props" unique_id=%d]\n' % (name, node.uid)
    node.uid += 2
    def fmt(v):
        return ('%d' % v) if float(v).is_integer() else ('%.3f' % v)
    out += 'position = Vector2(%s, %s)\n' % (fmt(x), fmt(y))
    out += 'metadata/proto_name = "%s"\n' % proto
    out += 'metadata/proto_fw = %d\nmetadata/proto_fh = %d\n' % (fw, fh)
    out += '\n[node name="Sprite" type="Sprite2D" parent="Props/%s" unique_id=%d]\n' % (name, node.uid)
    node.uid += 2
    out += sprite_props
    return out

node.uid = 2100000001

HOUSE = ('position = Vector2(-246, -352.49)\n'
         'texture = ExtResource("11_tbh")\n'
         'centered = false\n'
         'metadata/base_offset = Vector2(-246, -352.49)\n'
         'metadata/tip_offset = Vector2(246, 368.49)\n')
TREE = ('position = Vector2(43.000008, -152.00002)\n'
        'scale = Vector2(0.65, 0.65)\n'
        'texture = ExtResource("6_cw8ns")\n'
        'centered = false\n'
        'metadata/base_offset = Vector2(43.000008, -152.00002)\n'
        'metadata/tip_offset = Vector2(52.975, 139.75)\n')
ROCK = ('position = Vector2(-97, -146)\n'
        'scale = Vector2(0.22898, 0.22857)\n'
        'texture = ExtResource("5_iqgpm")\n'
        'centered = false\n'
        'metadata/base_offset = Vector2(-97, -146)\n'
        'metadata/tip_offset = Vector2(63.65644, 130.2848)\n')
TABLE = ('position = Vector2(-25, -18.000011)\n'
         'texture = ExtResource("8_forrt")\n'
         'centered = false\n'
         'metadata/base_offset = Vector2(-25, -18.000011)\n'
         'metadata/tip_offset = Vector2(26, 18.8)\n')
BAOZI = ('position = Vector2(-8, -16)\n'
         'texture = ExtResource("9_0g8ek")\n'
         'centered = false\n'
         'metadata/base_offset = Vector2(-8, -16)\n'
         'metadata/tip_offset = Vector2(8, 11.5)\n')

props = ''
# 单格物件：精灵落点 = node + (95.975, -12.25)（tree.png 的 mox/moy 换算），
# 要让落点落在目标格心，node 就得反过来减掉这个偏移。
def cell(x, gy_):
    return ((x - gy_) * 32, (x + gy_) * 16)

def stand(gx, gy, dx=95.975, dy=-12.25):
    cx, cy = cell(gx, gy)
    return (round(cx - dx, 3), round(cy - dy, 3))

props += node('工坊民居', 19, 8, '工坊民居', 6, 4, HOUSE)
props += node('古树', 8, 9, '古树', 1, 1, TREE, stand(8, 9))
props += node('古树2', 20, 4, '古树', 1, 1, TREE, stand(20, 4))
props += node('古树3', 21, 10, '古树', 1, 1, TREE, stand(21, 10))
# 巨石是 2×2，落点在 footprint 东南角，偏移换算不同：(+33.34, -0.28) 反向
# 巨石：fy = ly - 16，ly = node.y + 0.28 → node.y = 格心y + 16 - 0.28；lx = node.x - 33.34
props += node('巨石', 9, 14, '巨石', 2, 2, ROCK,
              (round(cell(9, 14)[0] + 33.34, 3), round(cell(9, 14)[1] + 16 - 0.28, 3)))
# 桌子：lx = node.x + 1，fy = node.y + 0.8（格心 y=480）
props += node('桌子', 17, 13, '桌子', 1, 1, TABLE, (127, 479.2))
# 包子：lx = node.x，fy = node.y - 4.5，落在同一格
props += node('包子', 17, 13, '包子', 1, 1, BAOZI, (128, 484.5))

open(DST, 'w', encoding='utf-8').write(src + props)
print('wrote', DST, 'tiles', len(cells), 'props 7', 'map', '%dx%d' % (W, H))

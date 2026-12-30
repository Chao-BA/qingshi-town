@tool
extends Node2D
## 青石镇 · 关卡搭图编辑器（所见即所得）
## ==================================================================
## 打开 scenes/editor/level_editor.tscn 后（都在 Godot 编辑器里操作）：
##   1. 刷地表：选中 GroundTiles 图层，用"画笔"在 2D 视图里刷地表
##      （TileSet 里已按 brush_name 命名：草1-6 / 石1-2 / 土路1-2 / 菜畦1-2
##       / 沙土路1-2 / 石板路1-2 / 小草1-2 —— 后三组是参考村落图新增的浅米黄泥土路、
##       浅灰碎石板路与带小草的草地；小草1 稀疏、小草2 茂密）
##      第二层：选中 PebbleOverlay 图层，用 pebble_tileset.tres 的「石子1-3」或「耕地」刷；
##      该层透明，只往布局 json 写 overlay_rows（"o"=石子 / "f"=耕地），不盖底层地表。
##   2. 摆物件：选中 Props 下的物件精灵（民宅/巨石/古树/池塘/桌子/包子），
##      用移动工具(W)拖到想要的位置——拖"物件节点"改格，拖其下"Sprite"改格内像素偏移
##      摆 NPC：Npcs 层下 5 个 NPC 同样可拖/吸附，导出写 npcs 字段，游戏读回覆盖站位。
##   3. 导出：在根节点 Inspector 最下方勾选 [导出布局] → 生成 res://assets/layout.json
##      （勾选后会自动取消勾选；导出结果即游戏实际加载的地图）
##   4. [重置物件] 可把所有物件位置恢复到内置默认值；[填充默认地表] 用内置地图铺一遍格
##   5. 网格：场景里有一层 GridOverlay 常驻显示等距菱形格线，拖动物件时也能看见对齐格。
##      在根节点 Inspector 取消勾选 [显示网格] 即可隐藏（细节颜色在 GridOverlay 节点上调）。
##   6. 按格吸附：拖动 Props 下的物件节点时，位置自动"咔哒"落在最近格心（占地多格的大物件
##      锚点也在格心，整块贴图随锚点对齐格线）。格内像素微调仍走各物件下的 Sprite 子节点。
##      根节点 Inspector 的 [按格吸附] 可关闭（关掉后回到自由像素移动）。
##   7. 占格高亮：选中 Props 下的物件（或它下面的 Sprite/Roof）时，网格层会高亮该物件的
##      footprint 占格（fw×fh，锚点为最南格）；根节点 [显示占用格] 可关，颜色在 GridOverlay 上调。
##
## 坐标约定：物件节点 position = 格心((x-y)*32,(x+y)*HH)，Sprite 相对节点偏移 = 基准+yOff
##   导出反算：格 = round(逆投影)；xOff = 节点x-格心x；yOff = Sprite.y - 基准(-moy+(multi?HH:0))
##   与游戏 main.gd / IsoProp 完全同一套公式，保证所见即所得。

const HW := 32.0
const HH := 16.0
const MAPW := 48
const MAPH := 48
## [布局文件]：每个搭图场景导到自己的文件。旧地图 layout.json、新地图 layout_v2.json，
## 互不覆盖；游戏用 `-- --layout=res://assets/layout_v2.json` 加载对应的那一套。
@export_file("*.json") var layout_path := "res://assets/layout.json"

# 民居屋顶层：游戏里墙体+屋顶两层精灵叠出完整民居，搭图场景也必须显示屋顶。
# 参数与 main.gd PROPS「民居屋顶」及 house_6x2.tscn 的 Roof 节点一致。
const HOUSE_ROOF := {"src": "res://assets/house6_roof.png", "msx": 0.38965, "mox": 559.0, "moy": 354.0, "yOff": -129.0}
const WALL_NAME := "民居墙体"
const ROOF_NAME := "民居屋顶"

# 地表 atlas 坐标 → 字符（草 g / 土路 p / 石 m / 菜畦 v / 沙土路 s / 石板路 l / 小草草地 w）
const ATLAS_GRASS := [Vector2i(0,0), Vector2i(1,0), Vector2i(2,0), Vector2i(3,0), Vector2i(4,0), Vector2i(5,0)]
const ATLAS_STONE := [Vector2i(6,0), Vector2i(7,0)]
const ATLAS_DIRT  := [Vector2i(0,1), Vector2i(1,1)]
const ATLAS_FIELD := [Vector2i(2,1), Vector2i(3,1)]
# 新增（参考村落图）：浅米黄沙土路 / 浅灰大石板路，位于图集 row2
const ATLAS_SAND  := [Vector2i(0,2), Vector2i(1,2)]
const ATLAS_SLAB  := [Vector2i(2,2), Vector2i(3,2)]
# 带小草的草地：row1 空位，稀疏/茂密两变体
const ATLAS_TUFT  := [Vector2i(4,1), Vector2i(5,1)]
# 用户提供的草地瓦片：row3 col0..6，独立字符 n
const ATLAS_NEWGRASS := [Vector2i(0,3), Vector2i(1,3), Vector2i(2,3), Vector2i(3,3), Vector2i(4,3), Vector2i(5,3), Vector2i(6,3)]
# 黄砖路：row4 col0..1 / row5 col0..1，4 变体，独立字符 c（原青灰碎石路已替换）
const ATLAS_GRAVEL := [Vector2i(0,4), Vector2i(1,4), Vector2i(0,5), Vector2i(1,5)]

# 试验：AI 米黄石砖单格 row4 col4，独立字符 y
const ATLAS_YELLOW_TEST := [Vector2i(4,4)]
# 用户自制黄土瓦片 3 变体，独立字符 z（2026-12-16）
# (7,3) 左上暗纹 / (6,1) 右上暗纹 / (7,1) 下方纯色
const ATLAS_HUANGTU := [Vector2i(7,3), Vector2i(6,1), Vector2i(7,1)]
# 室内木地板（单格 row2 col6，独立字符 W）——2026-12-25 换为 muban2.png（原 muban1.png，2026-12-16 起）
const ATLAS_MUBAN := [Vector2i(6,2)]
# 茅屋石板地板 4 变体（row8 col0..3，独立字符 S）——2026-12-25，来自 shiban1.png，按格哈希混搭
const ATLAS_SHIBAN := [Vector2i(0,8), Vector2i(1,8), Vector2i(2,8), Vector2i(3,8)]
const ATLAS_BANDIT_WOOD := [Vector2i(0,11), Vector2i(1,11), Vector2i(2,11), Vector2i(3,11)]
# 石砖（用户手绘 5 张 + 4 转角，2026-12-12 并入主层图集 row4/5 空位）。
# 每个转角带方向必须精确放置，故每块独立字符，不做变体随机。
# 字符 a/b/d/e/h/i/j/k/q 与现有地表/过渡字符均不冲突。
const ATLAS_BRICK_PLAIN := [Vector2i(2,4)]   # a 石砖-纯面
const ATLAS_BRICK_NW    := [Vector2i(3,4)]   # b 石砖-左上边
const ATLAS_BRICK_NE    := [Vector2i(5,4)]   # d 石砖-右上边
const ATLAS_BRICK_SE    := [Vector2i(6,4)]   # e 石砖-右下边
const ATLAS_BRICK_SW    := [Vector2i(7,4)]   # h 石砖-左下边
const ATLAS_BRICK_TOP   := [Vector2i(2,5)]   # i 石砖-上转角
const ATLAS_BRICK_RIGHT := [Vector2i(3,5)]   # j 石砖-右转角
const ATLAS_BRICK_BOT   := [Vector2i(4,5)]   # k 石砖-下转角
const ATLAS_BRICK_LEFT  := [Vector2i(5,5)]   # q 石砖-左转角
const ATLAS_BRICK_IN_L  := [Vector2i(6,5)] # r 石砖-内转角-左（交线左尖）
const ATLAS_BRICK_IN_U  := [Vector2i(7,5)] # t 石砖-内转角-上（交线上尖）
const ATLAS_BRICK_IN_D  := [Vector2i(4,2)] # u 石砖-内转角-下（交线下尖）
const ATLAS_BRICK_IN_R  := [Vector2i(5,2)] # x 石砖-内转角-右（交线右尖）
# 草土过渡 16 块（原双网格瓦片，2026-12-09 并入普通瓦片集第6/7行）：
# rows 字符 0-9A-F ↔ atlas(m%8, 6+m/8)，与主程序 main.gd 同一套映射。
const TRANSITION_CHARS := "0123456789ABCDEF"
# 草×黄土过渡 16 块（2026-12-26）：rows 字符 GHIJKLMNOPQRTUVX ↔ atlas(m%8, 9+m/8)，与主程序一致。
const HUANGTU_TRANSITION_CHARS := "GHIJKLMNOPQRTUVX"

# 第二层石子固定变体（2026-12-16）：与 main.gd 的 PEBBLE_TILES / PEBBLE_VARIANT_CHARS 同一套。
# overlay_rows 字符 '0'..'4' = 这 5 个 atlas；'o'=老哈希兼容（五变体）；'f'=耕地；'.'=空。
const PEBBLE_VARIANTS := [Vector2i(0,0), Vector2i(1,0), Vector2i(2,0), Vector2i(4,0), Vector2i(5,0)]
const PEBBLE_VARIANT_CHARS := ["0", "1", "2", "3", "4"]

# 内置默认地图（与 main.gd 的 ROWS 一致，仅用于"填充默认地表"）
const DEFAULT_ROWS := [
	"gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg",
	"gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg",
	"pppppppppppppppppppppppppppppppppppppppppppppppp", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg",
	"gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg",
	"gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg",
	"gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg",
	"gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg",
	"gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg",
	"gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg",
	"gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg",
	"gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg",
	"gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg", "gggggggggggggggggggggggggggggggggggggggggggggggg"
]
# 内置物件默认：name / 格x / 格y / msx / msy / mox / moy / yOff / multi / 贴图
# fw/fh = footprint 占格（与 main.gd PROPS 一致），锚点为 footprint 最南格。
# 选中物件时网格层据此高亮它占的格子，占地多格的大物件也能看清覆盖范围。
const DEFAULT_PROPS := [
	{"name": "民居墙体", "x": 13, "y": 6,  "msx": 0.38965, "msy": 0.38965, "mox": 496.0, "moy": 550.0, "yOff": 0.0,   "multi": true,  "fw": 6, "fh": 2, "src": "res://assets/house6_base.png"},
	{"name": "巨石",     "x": 5,  "y": 7,  "msx": 0.22898, "msy": 0.22857, "mox": 278.0, "moy": 640.0, "yOff": 0.0,   "multi": true,  "fw": 2, "fh": 2, "src": "res://assets/rock2.png"},
	{"name": "古树",     "x": 1,  "y": 14, "msx": 0.65,    "msy": 0.65,    "mox": 81.5,  "moy": 215.0, "yOff": 0.0,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/tree.png"},
	# 圆冠树（2026-11-29 参考图提取的新场景树）：贴图底尖 (72,213) 仅 3px，
	#   根须主体中轴 x≈85；按根须团重心取锚点 (81,206)，msx=0.65。
	#   与古树不同源，mox/moy 按自身实测；x=13,y=16 出生点南侧空地。
	#   ⚠️ 必须留在这张原型表里：编辑器靠 proto_name 认原型，_repair_props/导出/占格高亮都查它。
	#   2026-11-29 同步进编辑器场景，之前只在 main.gd PROPS + layout_v2.json 里，
	#   导致编辑器里看不见、且一导出就会被抹掉。
	{"name": "圆冠树",   "x": 13, "y": 16, "msx": 0.65,    "msy": 0.65,    "mox": 81.0,  "moy": 206.0, "yOff": 0.0,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/tree_round.png"},
	# 五棵高清树（2026-12-25 fivetrees.png 原样等比缩至 216px 高，不调色）；与 main.gd PROPS 同锚点口径。
	{"name": "高冠树一", "x": 22, "y": 6, "msx": 0.65, "msy": 0.65, "mox": 91.4,  "moy": 205.0, "yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/tree_tall_1.png"},
	{"name": "高冠树二", "x": 22, "y": 6, "msx": 0.65, "msy": 0.65, "mox": 90.9,  "moy": 205.0, "yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/tree_tall_2.png"},
	{"name": "阔冠树一", "x": 22, "y": 6, "msx": 0.65, "msy": 0.65, "mox": 136.8, "moy": 205.0, "yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/tree_wide_1.png"},
	{"name": "阔冠树二", "x": 22, "y": 6, "msx": 0.65, "msy": 0.65, "mox": 133.3, "moy": 204.0, "yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/tree_wide_2.png"},
	{"name": "阔冠树三", "x": 22, "y": 6, "msx": 0.65, "msy": 0.65, "mox": 130.9, "moy": 205.0, "yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/tree_wide_3.png"},
	# 景观树（真实体绿色、不砍）：导出用 proto_extras 保留 interact="" / glow=false。
	{"name": "景观树·高冠", "x": 22, "y": 6, "msx": 0.65, "msy": 0.65, "mox": 90.9,  "moy": 205.0, "yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/tree_tall_2.png"},
	{"name": "景观树·阔冠", "x": 22, "y": 6, "msx": 0.65, "msy": 0.65, "mox": 130.9, "moy": 205.0, "yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/tree_wide_3.png"},
	# 矿脉（2026-12-02 采矿小游戏入口）：2×2 占格，泥土菱形 112×56 → msx=msy=128/112=1.142857，边缘贴齐网格线。
	#   与 main.gd PROPS + layout_v2.json 同参数，漏一处编辑器就会在导出时抹掉这个实体。
	{"name": "矿脉",     "x": 16, "y": 18, "msx": 1.142857, "msy": 1.142857, "mox": 55.5,  "moy": 67.0,  "yOff": 0.0,   "multi": true,  "fw": 2, "fh": 2, "src": "res://assets/ore_rock.png"},
	# 草药丛（2026-12-02 采药小游戏入口）：素材 bush_herb.png 96×61，泥土底座宽 94px，底尖 (50,60)，msx=msy=0.47（2026-12-03 泥土不越网格线）。
	#   2026-12-08 用户要求往中间移：yOff=+4.5 把泥土底座（0.47×19px≈8.9px 厚）下沉一半，
	#     让底座跨在格心上 —— 底尖贴格心时整块底座都在格心上方，看着像站在格子后缘。
	#   与 main.gd PROPS + layout_v2.json 同参数，漏一处编辑器就会在导出时抹掉这个实体。
	{"name": "草药丛",   "x": 18, "y": 17, "msx": 0.47,     "msy": 0.47,     "mox": 50.0,  "moy": 60.0,  "yOff": 4.5,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/bush_herb.png"},
	# 工作台（2026-12-26 用户给 worktai1.png，同日改压矮版，1×2 占地、高一格）：
	#   贴图 768×648（顶面不变、侧面压矮 76px），等比 msx=msy=0.125；
	#   底尖 (505.5,643) 落在 fw=2/fh=1 footprint 南顶点（cells=(x-1,y)、(x,y)，锚点南格）。
	#   与 main.gd PROPS + layout_v2.json 同参数，漏一处编辑器就会在导出时抹掉这个实体。
	{"name": "工作台",   "x": 20, "y": 13, "msx": 0.125,   "msy": 0.125,   "mox": 505.5, "moy": 643.0, "yOff": 0.0,   "multi": true,  "fw": 2, "fh": 1, "src": "res://assets/workbench.png"},
	# 篝火（2026-12-15 用户给的 gouhuo1.png，烹饪素材，占地一格、可拖动）：素材 256×256，
	#   内容 bbox 宽138/高193，底点 (128.5,223)；2026-12-15 用户定 msx=0.24 → 显示宽≈33px/高≈46px，
	#   稳稳坐进一格菱形，不冒出格子。
	#   与 main.gd PROPS + layout_v2.json 同参数，漏一处编辑器就会在导出时抹掉。
	{"name": "篝火",     "x": 20, "y": 15, "msx": 0.24,    "msy": 0.24,    "mox": 128.5, "moy": 190.0, "yOff": 0.0,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/campfire.png"},
	# 山贼营地动态火焰铁火盆：编辑器显示首帧火焰，游戏里 IsoProp 逐帧循环；三脚落地中心 (64,134)
	{"name": "铁火盆",   "x": 16, "y": 29, "msx": 0.42,    "msy": 0.42,    "mox": 64.0,  "moy": 134.0, "yOff": 0.0,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/brazier_base.png",
		"flame": {"sheet": "res://assets/brazier_flame_8frames.png", "frames": 8, "frameMs": 110.0, "frameW": 128.0, "frameH": 160.0}},
	# 镇上野狗（2026-12-20 友好装饰摆设）：暖土黄纯色剪影，不挡路/不交互/不显名字；
	#   与 main.gd PROPS + layout_v2.json 同参数，漏一处编辑器导出就会抹掉。
	{"name": "镇上野狗", "x": 19, "y": 15, "msx": 0.5,     "msy": 0.5,     "mox": 37.0,  "moy": 45.0,  "yOff": 0.0,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/friendly_dog.png"},
	{"name": "池塘",     "x": 15, "y": 12, "msx": 0.10180, "msy": 0.10180, "mox": 947.0, "moy": 942.0, "yOff": 0.0,   "multi": true,  "fw": 3, "fh": 3, "src": "res://assets/pond3.png"},
	{"name": "桌子",     "x": 9,  "y": 10, "msx": 1.0,     "msy": 1.0,     "mox": 26.0,  "moy": 34.8,  "yOff": 16.0,  "multi": false, "fw": 1, "fh": 1, "src": "res://assets/table.png"},
	{"name": "包子",     "x": 9,  "y": 10, "msx": 1.0,     "msy": 1.0,     "mox": 8.0,   "moy": 7.0,   "yOff": -4.5,  "multi": false, "fw": 1, "fh": 1, "src": "res://assets/baozi.png"},
	# 工坊民居：Topdown 建筑工坊（正交 / 俯角30° / yaw45° / ppm45.25）出图，台基 6.24×3.24 米 → 6×3 格
	#   mox/moy 由工坊 --godot-prefab 的 CollisionPolygon 顶点 (47.99,75.83) + origin(230,296) 得出
	{"name": "工坊民居", "x": 18, "y": 15,  "msx": 1.0,     "msy": 1.0,     "mox": 246.0,  "moy": 368.49, "yOff": 0.0, "multi": true,  "fw": 6, "fh": 4, "src": "res://assets/tb_house_6x4.png"},
	# 新民居（用户手绘 20 色简约屋，2×3）：与 main.gd PROPS「新民居」参数一致
	{"name": "新民居",   "x": 5,  "y": 9,   "msx": 1.3474,  "msy": 1.4587,  "mox": 95.0,   "moy": 155.0,  "yOff": 0.0,   "multi": true,  "fw": 3, "fh": 4, "src": "res://assets/house_candidate_game.png"},
	# 棚屋 B 型（2026-12-01 用户提供的等距图，木板墙 + 长条茅草顶）：与 main.gd PROPS「棚屋」参数一致
	#   素材 128×111（原 260×226 裁边后缩一半），硬边像素、alpha 仅 0/255，地基两条边都是标准 2:1。
	#   锚点 = 最低点（南角）(81.5,110)；multi=true 让底尖落在 footprint 南顶点。
	#   2026-12-02 用户要求"占地 3×4 格" → msx=msy=1.75（224×215.25＝7 格菱形宽）、fw=4/fh=3、
	#   锚点格东移 1 格到 (9,9)：4 宽会吃 x5 和手工新民居抢列，必须让开。
	#   同日再定：**加高靠改素材**（`shed_long_tall.png` 128×123，tools/taller_walls.py，
	#   墙身 +12px、屋顶平移），不能用 msy>msx —— 纵向放大会把地基 2:1 变成 0.5k，底边离开网格线。
	{"name": "棚屋",     "x": 9,  "y": 9,   "msx": 1.75,    "msy": 1.75,    "mox": 81.5,   "moy": 122.0,  "yOff": 0.0,   "multi": true,  "fw": 4, "fh": 3, "src": "res://assets/shed_long_tall.png"},
	# 大陶缸（2026-12-06 good8 批）：32×32 物品图放大 4 倍成 128×128，msx=0.32 → 显示宽约 33px。
	#   锚点 = 放大后罐底中点 (64,124)。2026-12-08 用户要求「底部对准格子中心」：
	#     原来 yOff=16 把罐底压到南顶点（格心+16px），罐子看着站在格子前沿、压到前面那格 →
	#     改 yOff=0，罐底正好落在格心。
	#   ⚠️ 之前只在 main.gd PROPS + layout_v2.json 里写过，编辑器场景没有它 →
	#      编辑器里看不见、一导出就被抹掉，而且布局里 sx/sy 留 0 把罐子整体推了半格（穿模）。
	{"name": "大陶缸",   "x": 14, "y": 8,   "msx": 0.32,    "msy": 0.32,    "mox": 64.0,   "moy": 124.0,  "yOff": 0.0,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/clay_jar_prop.png"},
	# 石灯（2026-12-13 用户给的 deng1.png，切成左右两盏独立 1×1 场景建筑，实验照明系统用）。
	#   底座是一枚标准 1 格等距菱形：宽 80px、半高 20px，菱形中心 (41.5,94)、南角 y=115。
	#   msx=msy=0.75 → 显示宽 60px≈一格菱形宽(64)；锚点必须取菱形中心 (41.5,94) 落格心，
	#   台基才正好铺满占格。早期误取南角 (41.5,115) 使台基浮高一个 HH，已修（2026-12-13）。
	#   与 main.gd PROPS 同参数；编辑器靠 proto_name 认原型，导出/占格高亮/重建都查它。
	{"name": "石灯",     "x": 18, "y": 9,   "msx": 0.75,    "msy": 0.75,    "mox": 41.5,   "moy": 94.0,   "yOff": 0.0,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/deng_left.png"},
	{"name": "石灯·右",  "x": 19, "y": 9,   "msx": 0.75,    "msy": 0.75,    "mox": 41.5,   "moy": 94.0,   "yOff": 0.0,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/deng_right.png"},
	# 后山功能物件（2026-12-13）：补进原型表，后山编辑器打开时才能显示它们。
	# 参数与 main.gd PROPS 同原型，避免重建/锚点反推错位；导出走"后山模式"原样保留。
	# 注意：这两条不会污染镇子——镇子布局里没有这两个名字，_rebuild_from_layout 不会生成。
	{"name": "回镇牌",   "x": 10, "y": 2,   "msx": 1.0,     "msy": 1.0,     "mox": 16.0,   "moy": 40.0,   "yOff": 0.0,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/signpost.png"},
	{"name": "青蛇",     "x": 8,  "y": 7,   "msx": 0.5,     "msy": 0.5,     "mox": 32.0,   "moy": 64.0,   "yOff": 0.0,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/enemy_snake.png"},
	# 2026-12-17 野狼：后山第二只纯色 WorldEnemy，参数与 main.gd PROPS 同名条目一致。
	{"name": "野狼",     "x": 6,  "y": 11,  "msx": 0.5,     "msy": 0.5,     "mox": 32.0,   "moy": 45.0,   "yOff": 0.0,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/enemy_wolf.png"},
	# 2026-12-16 房屋进出传送牌：之前只写在 main.gd PROPS 模板里，布局/编辑器都没有节点，
	# 编辑器里看不到也拖不了，一导出还会被抹掉。现补进原型表并同步进对应编辑器场景。
	# 参数与 main.gd 同名条目一致；x/y 是编辑器绝对格（= 布局格 + 该布局的 ox/oy）。
	{"name": "民居进门", "x": 3,  "y": 17, "msx": 1.0,     "msy": 1.0,     "mox": 16.0,   "moy": 40.0,   "yOff": 0.0,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/signpost.png"},
	{"name": "室内出门", "x": 8,  "y": 10, "msx": 1.0,     "msy": 1.0,     "mox": 16.0,   "moy": 40.0,   "yOff": 0.0,   "multi": false, "fw": 1, "fh": 1, "src": "res://assets/signpost.png"},
	# 家园一期：自家屋储物箱（2026-12-26 换 xiangzi1.png 新木箱 104×86，占 2×1 格贴网格线），与 main.gd PROPS + layout_indoor.json 同参数。
	{"name": "储物箱",   "x": 8,  "y": 3,  "msx": 1.0,     "msy": 1.0,     "mox": 67.5,   "moy": 81.0,   "yOff": 0.0,   "multi": true,  "fw": 2, "fh": 1, "src": "res://assets/storage_chest.png"},
	# 2026-12-25 岩壁素材 v3（14 件，assets/rock_wall/）：与主场景 PROPS 完全同参，
	#   编辑器里可拖动/Ctrl+D 复制，导出后游戏按同名模板实例化并带上 footprint 碰撞。
	{"name": "岩柱·低",   "x": -8, "y": -2, "msx": 1.0, "msy": 1.0, "mox": 32.0,  "moy": 50.0,  "yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/rock_wall/rock_pillar_low_64.png"},
	{"name": "岩柱·中",   "x": -8, "y": 1,  "msx": 1.0, "msy": 1.0, "mox": 32.0,  "moy": 94.0,  "yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/rock_wall/rock_pillar_mid_96.png"},
	{"name": "岩柱·高",   "x": -8, "y": 5,  "msx": 1.0, "msy": 1.0, "mox": 32.0,  "moy": 142.0, "yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/rock_wall/rock_pillar_high_128.png"},
	{"name": "岩壁·直u2", "x": -8, "y": 9,  "msx": 1.0, "msy": 1.0, "mox": 67.0,  "moy": 116.0, "yOff": 0.0, "multi": true,  "fw": 2, "fh": 1, "src": "res://assets/rock_wall/wall_straight_u_2cell.png"},
	{"name": "岩壁·直v2", "x": -5, "y": -4, "msx": 1.0, "msy": 1.0, "mox": 34.0,  "moy": 129.0, "yOff": 0.0, "multi": true,  "fw": 1, "fh": 2, "src": "res://assets/rock_wall/wall_straight_v_2cell.png"},
	{"name": "岩壁·长u4", "x": -8, "y": 13, "msx": 1.0, "msy": 1.0, "mox": 130.0, "moy": 159.0, "yOff": 0.0, "multi": true,  "fw": 4, "fh": 1, "src": "res://assets/rock_wall/wall_long_u_4cell.png"},
	{"name": "岩壁·长v4", "x": -3, "y": 1,  "msx": 1.0, "msy": 1.0, "mox": 37.0,  "moy": 163.0, "yOff": 0.0, "multi": true,  "fw": 1, "fh": 4, "src": "res://assets/rock_wall/wall_long_v_4cell.png"},
	{"name": "岩壁·左转", "x": -3, "y": 6,  "msx": 1.0, "msy": 1.0, "mox": 38.0,  "moy": 148.0, "yOff": 0.0, "multi": true,  "fw": 2, "fh": 2, "src": "res://assets/rock_wall/corner_turn_left.png"},
	{"name": "岩壁·右转", "x": -3, "y": 10, "msx": 1.0, "msy": 1.0, "mox": 69.0,  "moy": 140.0, "yOff": 0.0, "multi": true,  "fw": 2, "fh": 2, "src": "res://assets/rock_wall/corner_turn_right.png"},
	# 12-26 视觉底尖校准：贴图真实最低尖 (105,129) 对准 2×2 footprint 南顶点（原包 67,151 偏左上）
	{"name": "岩壁·外凸", "x": -3, "y": 14, "msx": 1.0, "msy": 1.0, "mox": 67.0,  "moy": 141.0, "yOff": 0.0, "multi": true,  "fw": 2, "fh": 2, "src": "res://assets/rock_wall/corner_outer_convex.png"},
	{"name": "岩壁·内凹", "x": -8, "y": 17, "msx": 1.0, "msy": 1.0, "mox": 39.0,  "moy": 139.0, "yOff": 0.0, "multi": true,  "fw": 2, "fh": 2, "src": "res://assets/rock_wall/corner_inner_concave.png"},
	{"name": "岩壁·端帽", "x": -3, "y": 18, "msx": 1.0, "msy": 1.0, "mox": 41.0,  "moy": 52.0,  "yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/rock_wall/wall_end_cap.png"},
	{"name": "岩壁·端帽低","x": -8, "y": 21, "msx": 1.0, "msy": 1.0, "mox": 68.0,  "moy": 75.0,  "yOff": 0.0, "multi": true,  "fw": 2, "fh": 1, "src": "res://assets/rock_wall/wall_end_cap_low.png"},
	{"name": "碎石·岩",   "x": -3, "y": 21, "msx": 1.0, "msy": 1.0, "mox": 16.0,  "moy": 24.0,  "yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/rock_wall/rubble_32x32.png"},
	# 茅屋（2026-12-25 用户给的 house2.png + door2.png，按拼接示意图同画布叠门）：
	#   Door 子节点与主 Sprite 同 transform，移动父节点时房门一体同步；游戏里仅门泛白。
	{"name": "茅屋", "x": -14, "y": 25, "msx": 0.2266, "msy": 0.2266, "mox": 851.0, "moy": 1407.0,
		"yOff": 0.0, "multi": true, "fw": 5, "fh": 5, "src": "res://assets/house_thatch.png",
		"door": "res://assets/house_thatch_door.png"},
	# 2026-12-27 山贼营地茅屋：与主场景「茅屋」同 house2 + door2 房型和锚点，进独立山贼屋室内
	{"name": "山贼茅屋", "x": 19, "y": 20, "msx": 0.2266, "msy": 0.2266, "mox": 851.0, "moy": 1407.0,
		"yOff": 0.0, "multi": true, "fw": 5, "fh": 5, "src": "res://assets/house_thatch.png",
		"door": "res://assets/house_thatch_door.png"},
	# 第二栋山贼茅屋（house3 + door3 抠底门层，4×4 原尺寸）与吊锅篝火（houhuo2）
	{"name": "山贼茅屋二", "x": 23, "y": 18, "msx": 1.0, "msy": 1.0, "mox": 142.0, "moy": 254.0,
		"yOff": 0.0, "multi": true, "fw": 4, "fh": 4, "src": "res://assets/house_thatch_b.png",
		"door": "res://assets/house_thatch_b_door.png"},
	# 2026-12-28 主场景南向/东向茅草屋：与上面两款镜像房型同参数，各进独立空室内
	{"name": "茅屋·南", "x": -2, "y": 3, "msx": 0.2266, "msy": 0.2266, "mox": 851.0, "moy": 1407.0,
		"yOff": 0.0, "multi": true, "fw": 5, "fh": 5, "src": "res://assets/house_thatch.png",
		"door": "res://assets/house_thatch_door.png", "target": "hut_south"},
	{"name": "茅屋·东", "x": 0, "y": 17, "msx": 1.0, "msy": 1.0, "mox": 142.0, "moy": 254.0,
		"yOff": 0.0, "multi": true, "fw": 4, "fh": 4, "src": "res://assets/house_thatch_b.png",
		"door": "res://assets/house_thatch_b_door.png", "target": "hut_east"},
	# 小号茅草屋 3×3：与大屋同图等比缩（南 0.6 倍、东 0.75 倍）
	{"name": "小茅屋·南", "x": 2, "y": 5, "msx": 0.13596, "msy": 0.13596,
		"mox": 851.0, "moy": 1407.0, "yOff": 0.0, "multi": true, "fw": 3, "fh": 3,
		"src": "res://assets/house_thatch.png",
		"door": "res://assets/house_thatch_door.png", "target": "hut_small_south"},
	{"name": "小茅屋·东", "x": 2, "y": 8, "msx": 0.75, "msy": 0.75,
		"mox": 142.0, "moy": 254.0, "yOff": 0.0, "multi": true, "fw": 3, "fh": 3,
		"src": "res://assets/house_thatch_b.png",
		"door": "res://assets/house_thatch_b_door.png", "target": "hut_small_east"},
	{"name": "吊锅篝火", "x": 16, "y": 21, "msx": 0.36, "msy": 0.36, "mox": 60.3, "moy": 223.5,
		"yOff": 0.0, "multi": true, "fw": 1, "fh": 2, "src": "res://assets/hangpot_fire.png"},
	# 山贼屋室内木墙（muqiangleft2 / muqiangright2，128×360，轮廓与茅屋 3 代石墙逐列一致）
	{"name": "山贼屋左墙", "x": 0, "y": 1, "msx": 0.5, "msy": 0.5, "mox": 63.5, "moy": 348.25,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/bandit_wall_left.png"},
	{"name": "山贼屋右墙", "x": 1, "y": 0, "msx": 0.5, "msy": 0.5, "mox": 63.5, "moy": 348.75,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/bandit_wall_right.png"},
	{"name": "山贼屋出门", "x": 4, "y": 7, "msx": 1.0, "msy": 1.0, "mox": 16.0, "moy": 40.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/signpost.png"},
	# 山贼屋室内虎皮地毯（tiger1.png）：4×4 等距菱形地面装饰，可踩不挡路
	{"name": "虎皮地毯", "x": 6, "y": 6, "msx": 0.4755, "msy": 0.4755, "mox": 364.0, "moy": 305.0,
		"yOff": 0.0, "multi": true, "fw": 4, "fh": 4, "src": "res://assets/tiger_rug.png"},
	# 山贼屋室内长桌（langtable1.png）：原尺寸贴 4×1 格，靠北墙 (8,2) 占 x=5..8 / y=2
	{"name": "山贼长桌", "x": 8, "y": 2, "msx": 1.0, "msy": 1.0, "mox": 136.0, "moy": 115.0,
		"yOff": 0.0, "multi": true, "fw": 4, "fh": 1, "src": "res://assets/long_table.png"},
	# 茅屋室内墙（2026-12-26 用户换 shiqiangleft3 / shiqiangright3，128×360）：
	#   等比 0.5 → 64×180 逻辑像素，墙底斜边仍跨 2 格等距边（64×32）；
	#   较 2 代墙底边上移 42px、顶边下移 22px，moy 同步 -42 让砖墙基线继续贴地板边。
	#   mox/moy 取墙底边中点，使锚点格 (x,y) 的墙底中点落在 (格心.x, 格心.y-16) 的墙基线上：
	#   左墙贴 x=0 一列锚点 (0,1)(0,3)(0,5)(0,7)(0,9)，右墙贴 y=0 一行锚点 (1,0)(3,0)(5,0)(7,0)(9,0)。
	{"name": "茅屋左墙", "x": 0, "y": 1, "msx": 0.5, "msy": 0.5, "mox": 63.5, "moy": 348.25,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/hut_wall_left.png"},
	{"name": "茅屋右墙", "x": 1, "y": 0, "msx": 0.5, "msy": 0.5, "mox": 63.5, "moy": 348.75,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/hut_wall_right.png"},
	# 家园（自家屋 indoor）木墙：轮廓与茅屋 3 代石墙逐像素一致，同锚点口径
	{"name": "家园左木墙", "x": 0, "y": 1, "msx": 0.5, "msy": 0.5, "mox": 63.5, "moy": 348.25,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/home_wall_left.png"},
	{"name": "家园右木墙", "x": 1, "y": 0, "msx": 0.5, "msy": 0.5, "mox": 63.5, "moy": 348.75,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/home_wall_right.png"},
	{"name": "茅屋木桌", "x": 4, "y": 4, "msx": 0.5664, "msy": 0.5664, "mox": 136.0, "moy": 284.0,
		"yOff": 0.0, "multi": true, "fw": 2, "fh": 2, "src": "res://assets/hut_table.png"},
	{"name": "茅屋木椅", "x": 2, "y": 4, "msx": 0.634, "msy": 0.634, "mox": 64.0, "moy": 118.0,
		"yOff": 16.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/hut_chair.png"},
	{"name": "茅屋出门", "x": 4, "y": 6, "msx": 1.0, "msy": 1.0, "mox": 16.0, "moy": 40.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/signpost.png"},
	# 2026-12-26 秘境样板（山寨后山 L15）：与 main.gd PROPS 同参，编辑器可直接拖动
	{"name": "山贼", "x": 7, "y": 12, "msx": 0.5, "msy": 0.5, "mox": 32.0, "moy": 62.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/enemy_bandit.png",
		"mode": "guard", "dungeon_level": 15},
	# 2026-12-29 从后山迁入山寨后山秘境的黑大风（精英）：与主程序 PROPS 同参
	{"name": "黑大风", "x": 8, "y": 13, "msx": 0.5, "msy": 0.5, "mox": 32.0, "moy": 62.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/enemy_heidadafeng.png",
		"mode": "guard", "dungeon_level": 15},
	{"name": "山寨后山碑", "x": 7, "y": 6, "msx": 1.0, "msy": 1.0, "mox": 16.0, "moy": 40.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/signpost.png",
		"interact": "portal", "target": "bandit_trail", "landing": [7, 15]},
	{"name": "秘境出口牌", "x": 7, "y": 16, "msx": 1.0, "msy": 1.0, "mox": 16.0, "moy": 40.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/signpost.png",
		"interact": "portal", "target": "houshan", "landing": [7, 5]},
	{"name": "山寨后山关底碑", "x": 7, "y": 2, "msx": 1.0, "msy": 1.0, "mox": 16.0, "moy": 40.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/signpost.png",
		"interact": "encounter", "encounter_id": "bandit_camp", "dungeon_level": 15},
	{"name": "粗木碎屑堆", "x": 3, "y": 14, "msx": 0.75, "msy": 0.75, "mox": 16.0, "moy": 32.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "src": "res://assets/icons/wood_chip.png",
		"interact": "pickup", "item": "wood_chip"},
	# 2026-12-27 山贼副本围栏（libaleft1 / libaright1 4× 无损还原 116×168）：
	#   等比 1.0，底边 64×32 贴齐 2 格等距边；锚点为底边最南顶点，multi=true。
	#   与 main.gd PROPS 同参；x/y 为预放进山贼编辑器的初始位置，用户可拖动/Ctrl+D 复制。
	{"name": "左篱笆", "x": 2, "y": 10, "msx": 1.0, "msy": 1.0, "mox": 20.0, "moy": 158.0,
		"yOff": 0.0, "multi": true, "fw": 1, "fh": 2, "dynamic_layer": true,
		"src": "res://assets/fence_left.png"},
	{"name": "右篱笆", "x": 14, "y": 12, "msx": 1.0, "msy": 1.0, "mox": 79.0, "moy": 156.0,
		"yOff": 0.0, "multi": true, "fw": 2, "fh": 1, "dynamic_layer": true,
		"src": "res://assets/fence_right.png"},
	{"name": "耕地栅栏·左上", "x": 6, "y": 14, "msx": 1.0, "msy": 1.0, "mox": 41.0, "moy": 55.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "dynamic_layer": true,
		"src": "res://assets/field_fence_left.png"},
	{"name": "耕地栅栏·右上", "x": 8, "y": 14, "msx": 1.0, "msy": 1.0, "mox": 8.0, "moy": 54.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "dynamic_layer": true,
		"src": "res://assets/field_fence_right.png"},
	{"name": "耕地栅栏·左下", "x": 10, "y": 14, "msx": 1.0, "msy": 1.0, "mox": 40.0, "moy": 38.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "dynamic_layer": true,
		"src": "res://assets/field_fence_right.png"},
	{"name": "耕地栅栏·右下", "x": 12, "y": 14, "msx": 1.0, "msy": 1.0, "mox": 9.0, "moy": 39.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "dynamic_layer": true,
		"src": "res://assets/field_fence_left.png"},
	{"name": "木围墙·左上", "x": 14, "y": 14, "msx": 1.0, "msy": 1.0, "mox": 48.0, "moy": 87.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "dynamic_layer": true,
		"src": "res://assets/wood_wall_left.png"},
	{"name": "木围墙·右上", "x": 16, "y": 14, "msx": 1.0, "msy": 1.0, "mox": 16.0, "moy": 87.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "dynamic_layer": true,
		"src": "res://assets/wood_wall_right.png"},
	{"name": "木围墙·左下", "x": 18, "y": 14, "msx": 1.0, "msy": 1.0, "mox": 48.0, "moy": 71.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "dynamic_layer": true,
		"src": "res://assets/wood_wall_right.png"},
	{"name": "木围墙·右下", "x": 20, "y": 14, "msx": 1.0, "msy": 1.0, "mox": 16.0, "moy": 71.0,
		"yOff": 0.0, "multi": false, "fw": 1, "fh": 1, "dynamic_layer": true,
		"src": "res://assets/wood_wall_left.png"},
]

# 可拖动的 NPC（2026-12-12 用户要"在搭图编辑器里移动 NPC"）。
# 与 main.gd 的 NPCS 同 id/站位；精灵用动作表 down 行第 0 帧，脚底落格心。
# 这些节点放在 Props 下、带 npc_id meta：吸附/网格高亮/y-sort 全部复用物件的那套，
# 导出时单独写 npcs 字段，不混进 props（否则游戏里会当成物件又生成一份）。
const NPC_SHEET_FRAME := 64
const NPC_SHEET_SCALE := 2.0
const DEFAULT_NPCS := [
	{"id": "wangshe", "name": "王婶", "sheet": "res://assets/npc_wangshe.png", "x": 12, "y": 8},
	{"id": "chenpopo", "name": "陈婆婆", "sheet": "res://assets/npc_chenpopo.png", "x": 5, "y": 13},
	{"id": "laozhe", "name": "树下老者", "sheet": "res://assets/npc_laozhe.png", "x": 10, "y": 7},
	{"id": "wufu", "name": "武夫", "sheet": "res://assets/npc_wufu.png", "x": 16, "y": 14},
	{"id": "shifu", "name": "老师傅", "sheet": "res://assets/npc_shifu.png", "x": 21, "y": 12},
	# 乐绾宁（2026-12-13）：与 main.gd NPCS 同 id，站位 (22,17)。
	{"id": "leinning", "name": "乐绾宁", "sheet": "res://assets/npc_leinning.png", "x": 22, "y": 17},
	# 陈大山（2026-12-15 烹饪线）：猎户，卖菜谱；与 main.gd NPCS 同 id/站位 (28,9)。
	# 原 (24,13) 被工坊民居屋顶盖住看不见，2026-12-15 挪到露天空地 (28,9)。
	{"id": "chenDashan", "name": "陈大山", "sheet": "res://assets/npc_dashan.png", "x": 28, "y": 9},
]

# Inspector 按钮（勾选即触发，随后自动复位）
@export var 导出布局: bool = false:
	set(v):
		if v:
			call_deferred("do_export")
			导出布局 = false
@export var 重置物件: bool = false:
	set(v):
		if v:
			call_deferred("do_reset_props")
			重置物件 = false
@export var 填充默认地表: bool = false:
	set(v):
		if v:
			call_deferred("do_fill_ground")
			填充默认地表 = false
# 常驻等距网格开关：拖动/摆放物件时也能看见格线对齐
@export var 显示网格: bool = true:
	set(v):
		显示网格 = v
		if Engine.is_editor_hint():
			call_deferred("_apply_grid_visibility")
# 松手后按格吸附：拖动过程中完全不干预（绝不和编辑器拖拽抢位置，否则瞬移），
# 等物件位置静止 SNAP_SETTLE_SEC 后才一次性把位移归到格心。
# 拖节点、拖其下 Sprite 都支持：精灵的净位移转给父节点、精灵恢复基准偏移
# （包子在桌面中心这类格内微调不丢）。关掉开关即为纯自由移动。
@export var 按格吸附: bool = true:
	set(v):
		按格吸附 = v
		if Engine.is_editor_hint():
			_clear_snap_cache()
			# 2026-12-28：吸附开关只管「是否归到格心」，不能停掉 _process，
			# 否则关掉吸附时拖 NPC 的子精灵，位移永远转不到父节点上（导出仍是旧站位）。
			set_process(true)
## 后山模式（2026-12-13）：后山不补建镇上的 5 个 NPC；物件与地表一样在编辑器里可拖动/删除，
## 导出时物件以编辑器当前节点为准（移动石灯、删回镇牌都会写回 json）。
## 仅 spawn 从原 json 保留（编辑器无出生点节点，避免刷地时出生点乱跳）；npcs 沿用原 json。
@export var 后山模式: bool = false

## 2026-12-16：打开场景是否用 json 覆盖编辑器里刷好的格子（默认关）。
## 关闭时以 tscn 保存状态为准——你在编辑器里刷的、Ctrl+S 存的一直在，打开不会被冲掉。
## 需要把 json 的改动同步回编辑器时勾选，触发一次后自动复位，不会每次打开都反复覆盖。
@export var 从布局重建: bool = false:
	set(v):
		if v:
			call_deferred("_rebuild_from_layout")
			从布局重建 = false

# 选中物件时高亮它占的格子（只读覆盖层，不影响拖拽/吸附）
@export var 显示占用格: bool = true:
	set(v):
		显示占用格 = v
		if Engine.is_editor_hint():
			# 热重载后旧节点可能还没有 tip_offset 等 meta，切换开关时补一次
			_ensure_props()
			call_deferred("_apply_grid_visibility")

## 河道水体烘焙（2026-12-24）：在 RiverMask 层刷好河道后勾选，按当前掩码重算 32 帧 RGBA 水层。
## 32 帧输出到 assets/riverbed/<布局名>/water_frame_00..31.png，并立刻在编辑器预览。
@export var 烘焙水体: bool = false:
	set(v):
		if v:
			call_deferred("do_bake_water")
			烘焙水体 = false

## 批量排篱笆（2026-12-27）：沿一条等距边按 2 格步长首尾相接生成左/右篱笆，
## 省去一块块 Ctrl+D 与方向放反的麻烦。用法二选一：
##   A. 直接填 [篱笆起点X/Y] + [篱笆方向沿gx] + [篱笆块数]，勾 [排篱笆]；
##   B. 先在场上摆好/选中第一块篱笆，勾 [从选中篱笆续排] 再勾 [排篱笆]，
##      自动认它的原型与方向，从它后面 +2 格接着排。
## 已占格（物件/NPC）与未铺地表的格自动跳过，不覆盖已摆好的东西；
## 生成的仍是带 proto_name 的普通物件节点，可单拖/框选删除、照常勾 [导出布局]。
@export var 篱笆起点X: int = 0
@export var 篱笆起点Y: int = 0
@export var 篱笆块数: int = 4
@export var 篱笆方向沿gx: bool = true   # true=沿 +gx 用右篱笆(fw2×fh1)；false=沿 +gy 用左篱笆(fw1×fh2)
@export var 从选中篱笆续排: bool = false
@export var 排篱笆: bool = false:
	set(v):
		if v:
			call_deferred("do_place_fences")
			排篱笆 = false

## 轻量分类审计（2026-12-27）：勾选后只读检查当前场景的分类覆盖、
## 占格重叠与越界，打印报告；不改动任何节点、布局或文件。
@export var 检查分类与占格: bool = false:
	set(v):
		if v:
			call_deferred("do_kind_audit")
			检查分类与占格 = false

@onready var _tiles: TileMapLayer = $GroundTiles
@onready var _overlay_tiles: TileMapLayer = get_node_or_null("PebbleOverlay") as TileMapLayer
@onready var _props: Node2D = $Props
@onready var _river_mask: TileMapLayer = _find_river_mask()
@onready var _riverbed_tiles: TileMapLayer = get_node_or_null("RiverbedTiles") as TileMapLayer
@onready var _water_preview: Sprite2D = get_node_or_null("RiverWaterPreview") as Sprite2D

## 2026-12-28：编辑器场景里 RiverMask 挂在 GridOverlay 下（随网格层一起管理），
## 旧代码只找根节点的 "RiverMask" 一直拿到 null，导致导出永远写 riverbed_rows=[]、
## 游戏里河水全消失。两种挂载位置都兼容，避免旧场景/其他地图回归。
func _find_river_mask() -> TileMapLayer:
	var m := get_node_or_null("GridOverlay/RiverMask") as TileMapLayer
	if m == null:
		m = get_node_or_null("RiverMask") as TileMapLayer
	return m

const RIVERBED_COMMON := preload("res://scripts/riverbed_common.gd")

const GRID_SCRIPT_PATH := "res://scenes/editor/iso_grid_overlay.gd"

# 松手多久才吸附（秒）：大于一帧，确保拖拽结束后编辑器不再改位置
const SNAP_SETTLE_SEC := 0.2
var _grid_tick := 0.0              # 网格尺寸同步节流计时
var _snap_seen: Dictionary = {}    # key -> Vector2 上次看到的位置（判断是否在动）
var _snap_still: Dictionary = {}   # key -> float 已静止时长
var _sprite_base: Dictionary = {}  # 精灵 key -> Vector2 基准局部偏移（含用户格内微调）

func _clear_snap_cache() -> void:
	_snap_seen.clear()
	_snap_still.clear()
	_sprite_base.clear()


func _ready() -> void:
	if Engine.is_editor_hint():
		_ensure_tileset()
		_ensure_grid()
		_apply_grid_visibility()
		_ensure_props()
		# 打开即见地图：地表一格都没有时自动铺一遍内置默认地图。
		# 用户刷地后 Ctrl+S 保存，格子数据会写进 tscn，下次打开非空就不会重铺。
		# 地表图层位置必须和游戏一致。误拖整层会让"编辑器看到的地"与导出的格数据错开，
		# 所以每次打开都强制归位（_ensure_tileset 里也会设一次，双保险）。
		if _tiles != null and _tiles.position != Vector2(-HW, -HH):
			print("[关卡] 地表图层位置异常(", _tiles.position, ") → 已归位 ", Vector2(-HW, -HH))
			_tiles.position = Vector2(-HW, -HH)
		# 2026-12-16 改：tscn（你在编辑器里刷好、Ctrl+S 保存的）才是编辑器所见真相源。
		# 旧版每次打开都用布局 json 完整重建，会把用户刷好但还没导出的地表/石子/物件
		# 冲掉，造成"我明明改好了，打开又变回去"。现在只在地表完全为空时才按 json 铺底；
		# 非空就保留 tscn 的格子，仅补洞。需要强制同步 json 时勾 Inspector 的 [从布局重建]。
		# 改完记得勾 [导出布局] 写回 json —— 游戏读的是 json，不导出游戏就看不到。
		if _tiles != null and _tiles.get_used_cells().is_empty() and FileAccess.file_exists(layout_path):
			_rebuild_from_layout()
		elif _tiles != null:
			if _tiles.get_used_cells().is_empty():
				do_fill_ground()
			else:
				_fill_missing_ground()
		# 河道层与预览初始化（掩码刷动时由 _process 自动重建 16 格河床）
		_ensure_riverbed()
		# 吸附与河床自动重建都靠 _process；内部各自判开关
		set_process(true)


func _process(delta: float) -> void:
	# 核心：拖动中什么都不做，只记录位置；静止满 SNAP_SETTLE_SEC 才吸附一次。
	# 这样绝不打断编辑器拖拽，不会瞬移。
	if not Engine.is_editor_hint():
		return
	# 网格覆盖范围跟着"你刷到哪"扩展（节流 0.4s，避免每帧遍历所有格子）
	_grid_tick += delta
	if _grid_tick >= 0.4:
		_grid_tick = 0.0
		_sync_grid_size()
	_tick_riverbed(delta)
	var props := get_node_or_null("Props")
	if props == null:
		return
	for node in props.get_children():
		var nkey := "N:" + node.name
		var np: Vector2 = node.position
		var node_moving := np.distance_squared_to(_snap_seen.get(nkey, np)) > 0.01
		_snap_seen[nkey] = np

		# 1) 精灵是否在动；并记录每个精灵基准偏移（首次见到的位置即基准）
		var sprite_moving := false
		var sprites: Array[Sprite2D] = []
		for child in node.get_children():
			if child is Sprite2D:
				sprites.append(child)
				var skey := str(node.name) + "/" + str(child.name)
				var sp: Vector2 = child.position
				if not _sprite_base.has(skey):
					# 基准统一用 meta（_ensure_props 已补），高亮用同一个基准实时跟随
					_sprite_base[skey] = child.get_meta("base_offset", sp)
				var prev: Vector2 = _snap_seen.get(skey, sp)
				if sp.distance_squared_to(prev) > 0.01:
					sprite_moving = true
				_snap_seen[skey] = sp

		# 2) 还在拖 → 归零静止计时，绝不改位置
		if node_moving or sprite_moving:
			_snap_still[nkey] = 0.0
			continue

		# 3) 静止累计计时
		var still: float = float(_snap_still.get(nkey, 0.0)) + delta
		_snap_still[nkey] = still
		if still < SNAP_SETTLE_SEC:
			continue

		# 4) 松手已稳定：把每个精灵相对基准的净位移转给父节点，精灵恢复基准。
		#    净位移用「当前 - 基准」而非逐帧累加：逐帧差值在拖动中已被 seen 覆盖，累加会得 0。
		var sprite_shift := Vector2.ZERO
		for child in sprites:
			var skey := str(node.name) + "/" + str(child.name)
			var base: Vector2 = _sprite_base[skey]
			var shift: Vector2 = child.position - base
			if shift.length_squared() > 0.01:
				sprite_shift += shift
				child.position = base
				_snap_seen[skey] = base
		if sprite_shift.length_squared() > 0.01:
			node.position = np + sprite_shift
			np = node.position

		# 4b) 关掉 [按格吸附] 时到这一步就停：位移已从子精灵转到父节点，
		#      导出读的是父节点 position，不再做格心归位（纯自由移动）。
		if not 按格吸附:
			_snap_seen[nkey] = node.position
			_snap_still[nkey] = 0.0
			continue

		# 5) 物件锚点吸附到最近格心（只在此刻改一次位置）
		var gx := int(round((np.x / HW + np.y / HH) / 2.0))
		var gy := int(round((np.y / HH - np.x / HW) / 2.0))
		var target := Vector2((gx - gy) * HW, (gx + gy) * HH)
		if np.distance_squared_to(target) > 0.01:
			node.position = target
		_snap_seen[nkey] = node.position
		_snap_still[nkey] = 0.0


func _ensure_grid() -> void:
	# 编辑器里补一层常驻等距网格。节点不存在才建，且插在 GroundTiles 之后、
	# Props 之前——格线压在地表上、被物件盖住，不干扰精灵显示。
	# 用 get_node_or_null 而非 _props：脚本热重载后 @onready 变量可能还没赋值，
	# 那样勾选 [显示网格] 补建会静默失败，永远看不到网格节点。
	var props := get_node_or_null("Props")
	if props == null:
		return
	var grid := get_node_or_null("GridOverlay")
	if grid == null:
		var scr: Script = load(GRID_SCRIPT_PATH)
		if scr == null:
			return
		grid = Node2D.new()
		grid.name = "GridOverlay"
		grid.set_script(scr)
		add_child(grid)
		move_child(grid, props.get_index())
		var root := get_tree().edited_scene_root if Engine.is_editor_hint() else null
		if root != null:
			grid.owner = root


## 把"已刷地表的外接框"告诉网格层，网格就只画在实际地图范围内。
## 关键：必须同时算左上角（可能为负）和右下角。旧写法 mx/my 从 0 起算、隐含
## "左上角是原点"，在原点西北方向也刷过地时，网格会从 (0,0) 画起，地图左上
## 一大片没有格线（现象：编辑器里地图边界看起来和实际地表对不上）。
## 口径与 do_export() 完全一致：地表已刷格 ∪ 物件锚点与 footprint。
func _sync_grid_size() -> void:
	var grid := get_node_or_null("GridOverlay")
	if grid == null or _tiles == null:
		return
	var used := _tiles.get_used_cells()
	if used.is_empty():
		return
	var mnx := 0
	var mny := 0
	var mx := 0
	var my := 0
	var first := true
	for c in used:
		if first:
			mnx = c.x
			mny = c.y
			mx = c.x
			my = c.y
			first = false
		mnx = mini(mnx, c.x)
		mx = maxi(mx, c.x)
		mny = mini(mny, c.y)
		my = maxi(my, c.y)
	# 物件所占格也算进范围，和导出口径一致
	var props := get_node_or_null("Props")
	if props != null:
		for node in props.get_children():
			if not (node is Node2D):
				continue
			var np: Vector2 = (node as Node2D).position
			var gx := int(round((np.x / HW + np.y / HH) / 2.0))
			var gy := int(round((np.y / HH - np.x / HW) / 2.0))
			mnx = mini(mnx, gx - int(node.get_meta("proto_fw", 1)) + 1)
			mx = maxi(mx, gx)
			mny = mini(mny, gy - int(node.get_meta("proto_fh", 1)) + 1)
			my = maxi(my, gy)
	var w: int = maxi(mx - mnx + 1, 8)
	var h: int = maxi(my - mny + 1, 8)
	if int(grid.get("map_w")) != w or int(grid.get("map_h")) != h \
			or int(grid.get("map_ox")) != mnx or int(grid.get("map_oy")) != mny:
		grid.set("map_ox", mnx)
		grid.set("map_oy", mny)
		grid.set("map_w", w)
		grid.set("map_h", h)
		grid.queue_redraw()


func _apply_grid_visibility() -> void:
	if not Engine.is_editor_hint():
		return
	var grid := get_node_or_null("GridOverlay")
	# 脚本热重载 / 旧场景未重开时节点可能还没有，勾选一次即补建，无需重开场景
	if grid == null:
		_ensure_grid()
		grid = get_node_or_null("GridOverlay")
	if grid != null:
		# 脚本里导出名是中文，直接设属性；setter 内部会 queue_redraw
		grid.set("显示网格", 显示网格)
		grid.set("显示占用格", 显示占用格)


func _ensure_tileset() -> void:
	if _tiles == null:
		return
	# 场景里已带 tile_set 时还要验一下是不是"旧版资源"：缺新增瓦片（如 0,2 沙土路）
	# 说明内存里缓存的是改 .tres 之前加载的旧实例，强制从磁盘重载，画笔面板才会出现新瓦片。
	var ts := _tiles.tile_set as TileSet
	var src := (ts.get_source(0) if ts != null and ts.has_source(0) else null) as TileSetAtlasSource
	if src == null or not src.has_tile(Vector2i(0, 2)) or not src.has_tile(Vector2i(0, 3)) or not src.has_tile(Vector2i(0, 4)) or not src.has_tile(Vector2i(4, 4)) \
	   or not src.has_tile(Vector2i(2, 4)) or not src.has_tile(Vector2i(5, 5)) or not src.has_tile(Vector2i(6, 5)) \
	   or not src.has_tile(Vector2i(7, 5)) or not src.has_tile(Vector2i(4, 2)) or not src.has_tile(Vector2i(5, 2)) \
	   or not src.has_tile(Vector2i(7, 3)) or not src.has_tile(Vector2i(6, 1)) or not src.has_tile(Vector2i(7, 1)) \
	   or not src.has_tile(Vector2i(6, 2)) or not src.has_tile(Vector2i(0, 9)):  # 黄土 12-16 / 木地板 12-16 / 草黄土过渡 12-26：旧缓存缺则强制重载
		_tiles.tile_set = load("res://assets/ground_tileset.tres")
	_tiles.position = Vector2(-HW, -HH)   # 与游戏一致：等距 map 原点偏移半格


func _ensure_props() -> void:
	# 热重载后 @onready 变量不会重新赋值，_props 会是 null —— 必须实时查找，
	# 否则下面补 meta 的逻辑整个跳过，高亮拿不到 tip_offset 就算错位置。
	if _props == null:
		_props = get_node_or_null("Props") as Node2D
	if _props == null:
		return
	# 与游戏一致：实体层 y-sort，越靠南（y 越大）越后画。不开的话按节点树
	# 顺序绘制，巨石会永远压在民居屋顶上——即使两者格子并不相接。
	if not _props.y_sort_enabled:
		_props.y_sort_enabled = true
	# 节点不存在时才建（避免覆盖用户在编辑器里摆好的位置）
	if _props.get_child_count() == 0:
		_build_props_from(DEFAULT_PROPS)
	else:
		# 兼容旧场景：已存过物件但墙体还没屋顶层时补上（不改动用户摆好的位置）
		var wall := _props.get_node_or_null(WALL_NAME)
		if wall != null and wall.get_node_or_null("Roof") == null:
			_add_roof_to(wall)
	# 兼容旧场景/脚本热重载：给没记过 footprint 的物件补 meta（含 Ctrl+D 副本），
	# 这样不用重建场景就能高亮占格。不覆盖已有值。
	for node in _props.get_children():
		var pn := _proto_name(node)
		if _find_default(pn).has("door") and node.get_node_or_null("Door") == null:
			_add_door_to(node as Node2D, pn)
		if not node.has_meta("proto_name"):
			node.set_meta("proto_name", pn)
		var d := _find_default(pn)
		if d.has("flame") and node.get_node_or_null("Flame") == null:
			_add_flame_to(node as Node2D, d)
		if not node.has_meta("proto_fw"):
			node.set_meta("proto_fw", int(d.get("fw", 1)))
		if not node.has_meta("proto_fh"):
			node.set_meta("proto_fh", int(d.get("fh", 1)))
		if not node.has_meta("proto_extras"):
			node.set_meta("proto_extras", _extras_of(d))
		# 精灵基准偏移：吸附与占格高亮共用同一基准，拖动中高亮才能实时跟随。
		# 旧场景节点第一次见到时的位置即基准（与吸附的 _sprite_base 逻辑一致）。
		for child in node.get_children():
			if child is Sprite2D:
				if not child.has_meta("base_offset"):
					child.set_meta("base_offset", child.position)
				# 贴图底尖到格心的回退量。multi 物件底尖在南顶点(格心+HH)，
				# 非 multi 的 yOff 也会抬离格心，减掉才不偏格。每次都重算：
				# 旧 meta 可能是修复前的错误值，必须覆盖。
				if child.name == "Sprite":
					var back_y := (HH if bool(d.get("multi", false)) else 0.0) + float(d.get("yOff", 0.0))
					child.set_meta("tip_offset", Vector2(float(d.get("mox", 0.0)),
						float(d.get("moy", 0.0))) * child.scale - Vector2(0.0, back_y))
	# 打开场景就顺手把空壳物件补回精灵（老场景自愈），否则它在编辑器里是隐形的
	_repair_props()
	_ensure_npcs()


## 补建 NPC 节点：节点不存在才建（不覆盖用户拖好的位置），缺精灵的老场景补回。
## NPC 脚底 = 节点原点（格心），和游戏 Npc.setup 同一套：sprite 取 down 行第 0 帧、
## scale 2、position=(-64,-126)，base_offset 记下供吸附/占格高亮共用。
## from_layout=true 仅用于 [从布局重建]：此时才按 json 站位覆盖。
## 2026-12-28：日常打开场景一律以 tscn 为真相源，绝不拿 layout json 把用户拖好并存盘的
## NPC 拉回原地（与地表/物件口径统一）；只有「节点是本次新建」才用 json 站位初始化。
func _ensure_npcs(from_layout: bool = false) -> void:
	# 热重载/无编辑器上下文时 @onready 可能没赋值，实时兜底（同 _ensure_props）
	if _props == null:
		_props = get_node_or_null("Props") as Node2D
	if _props == null:
		return
	# 后山模式：不补镇上的 NPC（后山本来就不生成 NPC，补了只会让编辑器画面多 5 个人）
	if 后山模式:
		return
	var created_ids: Dictionary = {}
	for cfg in DEFAULT_NPCS:
		var id := String(cfg["id"])
		var node: Node2D = null
		for child in _props.get_children():
			if child is Node2D and String(child.get_meta("npc_id", "")) == id:
				node = child as Node2D
				break
		if node == null:
			node = Node2D.new()
			node.name = "Npc_" + id
			var cx := (int(cfg["x"]) - int(cfg["y"])) * HW
			var cy := (int(cfg["x"]) + int(cfg["y"])) * HH
			node.position = Vector2(cx, cy)
			node.set_meta("proto_name", String(cfg["name"]))
			node.set_meta("proto_fw", 1)
			node.set_meta("proto_fh", 1)
			_props.add_child(node)
			var root := get_tree().edited_scene_root if Engine.is_editor_hint() else null
			if root != null:
				node.owner = root
			created_ids[id] = true
		node.set_meta("npc_id", id)
		var sp: Sprite2D = node.get_node_or_null("Sprite") as Sprite2D
		if sp == null:
			var atlas := AtlasTexture.new()
			atlas.atlas = load(String(cfg["sheet"]))
			atlas.region = Rect2(0, 7 * NPC_SHEET_FRAME, NPC_SHEET_FRAME, NPC_SHEET_FRAME)
			sp = Sprite2D.new()
			sp.name = "Sprite"
			sp.texture = atlas
			sp.centered = false
			sp.scale = Vector2(NPC_SHEET_SCALE, NPC_SHEET_SCALE)
			sp.position = Vector2(-NPC_SHEET_FRAME * 0.5 * NPC_SHEET_SCALE,
				-63.0 * NPC_SHEET_SCALE)
			node.add_child(sp)
			var root2 := get_tree().edited_scene_root if Engine.is_editor_hint() else null
			if root2 != null:
				sp.owner = root2
		if not sp.has_meta("base_offset"):
			sp.set_meta("base_offset", sp.position)
		sp.set_meta("tip_offset", Vector2.ZERO)
	# 从布局 json 的 npcs 恢复站位：仅「本次新建的 NPC」或「显式从布局重建」才应用。
	# 已存在于 tscn 的节点保持用户的拖动结果，Ctrl+S 存盘后重开不会被 json 拉回原地。
	# 要把新站位同步给游戏，需点 [导出布局] 写回 json。
	if Engine.is_editor_hint() and (from_layout or not created_ids.is_empty()) and FileAccess.file_exists(layout_path):
		var f := FileAccess.open(layout_path, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary and (parsed as Dictionary).has("npcs"):
				var ox: int = int((parsed as Dictionary).get("ox", 0))
				var oy: int = int((parsed as Dictionary).get("oy", 0))
				for item in (parsed as Dictionary)["npcs"]:
					if not item is Dictionary:
						continue
					var id2 := String((item as Dictionary).get("id", ""))
					if not from_layout and not created_ids.has(id2):
						continue
					for child in _props.get_children():
						if child is Node2D and String(child.get_meta("npc_id", "")) == id2:
							var gx: int = int(item.get("x", 0)) + ox
							var gy: int = int(item.get("y", 0)) + oy
							(child as Node2D).position = Vector2((gx - gy) * HW, (gx + gy) * HH)
							break


## 需要随布局导出、又不属于位置/缩放的物件语义字段（秘境敌人模式/路径、传送目标等）。
## item 优先于原型模板 d，这样同一「山贼」原型可分别导出 guard 与 patrol 两条记录。
const EXTRA_PROP_KEYS := [
	"mode", "path", "vision_range", "lose_range", "dungeon_level",
	"target", "landing", "encounter_id", "interact", "enemy_id", "item", "doorCells", "glow",
]
func _extras_of(item: Dictionary, fallback: Dictionary = {}) -> Dictionary:
	var out := {}
	for k in EXTRA_PROP_KEYS:
		if item.has(k):
			out[k] = item[k]
		elif not fallback.is_empty() and fallback.has(k):
			out[k] = fallback[k]
	return out


func _build_props_from(list: Array) -> void:
	for d in list:
		var node := Node2D.new()
		node.name = String(d["name"])
		# 记下原型名：用户 Ctrl+D 复制出的副本节点名会变成"古树2"/"@古树@2"，
		# 导出时靠这个 meta 认出它原本是"古树"，才能作为第二条同名记录导出
		node.set_meta("proto_name", String(d["name"]))
		# footprint 占格：选中时高亮用，Ctrl+D 副本会继承这两个 meta
		node.set_meta("proto_fw", int(d.get("fw", 1)))
		node.set_meta("proto_fh", int(d.get("fh", 1)))
		node.set_meta("proto_extras", _extras_of(d))
		# 2026-12-27 轻量分类：显式行为类型（不参与渲染/排序，仅供审计与导出）
		node.set_meta("kind", PropKinds.kind_of(d))
		var cx := (int(d["x"]) - int(d["y"])) * HW
		var cy := (int(d["x"]) + int(d["y"])) * HH
		node.position = Vector2(cx, cy)
		var multi: bool = bool(d.get("multi", false))
		var msx := float(d["msx"])
		var msy := float(d.get("msy", msx))
		var sp := Sprite2D.new()
		sp.name = "Sprite"
		sp.texture = load(String(d["src"]))
		sp.centered = false
		sp.scale = Vector2(msx, msy)
		sp.position = Vector2(-float(d["mox"]) * msx,
			(HH if multi else 0.0) - float(d["moy"]) * msy + float(d.get("yOff", 0.0)))
		sp.set_meta("base_offset", sp.position)
		# tip_offset = 贴图底尖到「锚点格心」的回退量。multi 物件底尖落在南顶点
		# (格心+HH)，非 multi 若有 yOff 也会抬离格心，都要减掉才不偏格。
		var back_y := (HH if multi else 0.0) + float(d.get("yOff", 0.0))
		sp.set_meta("tip_offset", Vector2(float(d["mox"]), float(d["moy"])) * sp.scale
			- Vector2(0.0, back_y))
		node.add_child(sp)
		_props.add_child(node)
		var root := get_tree().edited_scene_root if Engine.is_editor_hint() else null
		if root != null:
			node.owner = root
			sp.owner = root
		# 民居墙体补屋顶层（与游戏 house_6x2 预制体、--no-prefab 独立屋顶一致）
		if String(d["name"]) == WALL_NAME:
			_add_roof_to(node)
		if d.has("door"):
			_add_door_to(node, String(d["name"]))
		if d.has("flame"):
			_add_flame_to(node, d)


## 动态火焰物件的编辑器预览层（与底座同画布同 transform，静态首帧；游戏里由 IsoProp 逐帧循环）
func _add_flame_to(node: Node2D, d: Dictionary) -> void:
	var fd: Dictionary = d.get("flame", {})
	var ftex: Texture2D = load(String(fd.get("sheet", ""))) as Texture2D
	var base := node.get_node_or_null("Sprite") as Sprite2D
	if ftex == null or base == null or node.get_node_or_null("Flame") != null:
		return
	var frames := maxi(1, int(fd.get("frames", 8)))
	var fl := Sprite2D.new()
	fl.name = "Flame"
	fl.texture = ftex
	fl.centered = false
	fl.transform = base.transform
	fl.region_enabled = true
	fl.region_rect = Rect2(0, 0, float(fd.get("frameW", ftex.get_width() / frames)),
		float(fd.get("frameH", ftex.get_height())))
	node.add_child(fl)
	var root := get_tree().edited_scene_root if Engine.is_editor_hint() and get_tree() != null else null
	if root != null:
		fl.owner = root


## 空壳物件修复：老场景里某些物件节点可能只剩一个 Node2D（精灵被误删、
## Ctrl+D 复制异常等）。它在编辑器里不可见，导出时被 `Sprite == null` 跳过，
## 游戏启动时就退回 PROPS 表里的默认格子 —— 现象就是"编辑器里明明没有池塘，
## 游戏里房子旁边却冒出一个"。这里按原型参数补回精灵，节点位置（格）不动。
func _repair_props() -> void:
	if _props == null:
		return
	for node in _props.get_children():
		if not (node is Node2D):
			continue
		if node.get_node_or_null("Sprite") != null:
			continue
		var pn := _proto_name(node)
		var d := _find_default(pn)
		if d == null:
			push_warning("[关卡] 物件 " + String(node.name) + " 没有精灵，且找不到原型参数，导出会被跳过")
			continue
		var multi: bool = bool(d.get("multi", false))
		var msx := float(d["msx"])
		var msy := float(d.get("msy", msx))
		var sp := Sprite2D.new()
		sp.name = "Sprite"
		sp.texture = load(String(d["src"]))
		sp.centered = false
		sp.scale = Vector2(msx, msy)
		sp.position = Vector2(-float(d["mox"]) * msx,
			(HH if multi else 0.0) - float(d["moy"]) * msy + float(d.get("yOff", 0.0)))
		sp.set_meta("base_offset", sp.position)
		var back_y := (HH if multi else 0.0) + float(d.get("yOff", 0.0))
		sp.set_meta("tip_offset", Vector2(float(d["mox"]), float(d["moy"])) * sp.scale
			- Vector2(0.0, back_y))
		node.add_child(sp)
		var eroot := get_tree().edited_scene_root if (Engine.is_editor_hint() and get_tree() != null) else null
		if eroot != null:
			sp.owner = eroot
		print("[关卡] 已补回缺失精灵：", node.name, " → ", String(d["src"]))
		if pn == WALL_NAME and node.get_node_or_null("Roof") == null:
			_add_roof_to(node as Node2D)
		if d.has("door") and node.get_node_or_null("Door") == null:
			_add_door_to(node as Node2D, pn)
		if d.has("flame") and node.get_node_or_null("Flame") == null:
			_add_flame_to(node as Node2D, d)


## 茅屋的门子精灵：与房子同画布、同 transform，作为父节点子节点跟着整体移动。
func _add_door_to(hut: Node2D, proto: String = "茅屋") -> void:
	var d := _find_default(proto)
	var sp := hut.get_node_or_null("Sprite") as Sprite2D
	if d.is_empty() or sp == null or not d.has("door"):
		return
	var door := Sprite2D.new()
	door.name = "Door"
	door.texture = load(String(d["door"]))
	door.centered = false
	door.position = sp.position
	door.scale = sp.scale
	# 门与房子同层（按子节点顺序画在墙上），不额外抬 z；否则门前角色会被门板压住
	door.z_index = 0
	door.set_meta("base_offset", door.position)
	hut.add_child(door)
	var root := get_tree().edited_scene_root if Engine.is_editor_hint() else null
	if root != null:
		door.owner = root


func _add_roof_to(wall: Node2D) -> void:
	var roof := Sprite2D.new()
	roof.name = "Roof"
	roof.texture = load(String(HOUSE_ROOF["src"]))
	roof.centered = false
	var msx := float(HOUSE_ROOF["msx"])
	roof.scale = Vector2(msx, msx)
	# 屋顶与墙体 same-canvas：偏移 = -mox*msx, HH - moy*msy + yOff
	roof.position = Vector2(-float(HOUSE_ROOF["mox"]) * msx,
		HH - float(HOUSE_ROOF["moy"]) * msx + float(HOUSE_ROOF["yOff"]))
	roof.set_meta("base_offset", roof.position)
	wall.add_child(roof)
	var root := get_tree().edited_scene_root if Engine.is_editor_hint() else null
	if root != null:
		roof.owner = root


func do_reset_props() -> void:
	if _props == null:
		return
	_clear_snap_cache()
	for c in _props.get_children():
		c.queue_free()
	_build_props_from(DEFAULT_PROPS)
	print("[关卡] 物件已重置为默认位置")


## 只把"已有地表外接框内"的空洞补成草，不向外扩边。
## 地图大小 = 你实际刷到哪，导出时按外接框裁切，游戏场景就一样大。
func _fill_missing_ground() -> void:
	if _tiles == null:
		return
	var used := _tiles.get_used_cells()
	if used.is_empty():
		return
	# 外接框（含负坐标：在原点左上方刷过地时 cell 会是负数）
	var mnx := 0
	var mny := 0
	var mx := 0
	var my := 0
	var first := true
	for c in used:
		if first:
			mnx = c.x; mny = c.y; mx = c.x; my = c.y
			first = false
		mnx = mini(mnx, c.x); mx = maxi(mx, c.x)
		mny = mini(mny, c.y); my = maxi(my, c.y)
	# 物件所在格也要算进范围：物件摆在地表外时，脚下必须有草地，否则编辑器里会"悬空"，
	# 导出后游戏里却是草地（游戏对空字符默认铺草）——两边就对不上了。
	for node in _props.get_children():
		if not (node is Node2D):
			continue
		var np: Vector2 = (node as Node2D).position
		var gx0 := int(round((np.x / HW + np.y / HH) / 2.0))
		var gy0 := int(round((np.y / HH - np.x / HW) / 2.0))
		mx = maxi(mx, gx0); my = maxi(my, gy0)
		mnx = mini(mnx, gx0); mny = mini(mny, gy0)
	# 2026-12-26：布局里明确写"."的空格是"故意留空"（如茅屋传送格两侧的黑背景），
	# 不能当成漏洞补草地；否则一打开编辑器草地就会回来、导出后又覆盖游戏布局。
	var intentional_empty := {}
	if FileAccess.file_exists(layout_path):
		var ef := FileAccess.open(layout_path, FileAccess.READ)
		if ef != null:
			var ep: Variant = JSON.parse_string(ef.get_as_text())
			ef.close()
			if ep is Dictionary and (ep as Dictionary).has("rows"):
				var eox: int = int((ep as Dictionary).get("ox", 0))
				var eoy: int = int((ep as Dictionary).get("oy", 0))
				for ry in (ep as Dictionary)["rows"].size():
					var line := String((ep as Dictionary)["rows"][ry])
					for rx in line.length():
						if line.substr(rx, 1) == ".":
							intentional_empty[Vector2i(rx + eox, ry + eoy)] = true
	var added := 0
	for y in range(mny, my + 1):
		for x in range(mnx, mx + 1):
			var coord := Vector2i(x, y)
			if intentional_empty.has(coord):
				continue
			if _tiles.get_cell_atlas_coords(coord) == Vector2i(-1, -1):
				_tiles.set_cell(coord, 0, ATLAS_GRASS[(x + y * 7) % ATLAS_GRASS.size()])
				added += 1
	if added > 0:
		print("[关卡] 补齐地表空洞 ", added, " 格（外接框内）")


func do_fill_ground() -> void:
	if _tiles == null:
		return
	_tiles.clear()
	for y in MAPH:
		for x in MAPW:
			var ch: String = DEFAULT_ROWS[y].substr(x, 1)
			var atlas: Vector2i
			match ch:
				"m": atlas = ATLAS_STONE[x % ATLAS_STONE.size()]
				"p": atlas = ATLAS_DIRT[x % ATLAS_DIRT.size()]
				"v": atlas = ATLAS_FIELD[x % ATLAS_FIELD.size()]
				"s": atlas = ATLAS_SAND[x % ATLAS_SAND.size()]
				"l": atlas = ATLAS_SLAB[x % ATLAS_SLAB.size()]
				"w": atlas = ATLAS_TUFT[x % ATLAS_TUFT.size()]
				"n": atlas = ATLAS_NEWGRASS[x % ATLAS_NEWGRASS.size()]
				"z": atlas = ATLAS_HUANGTU[x % ATLAS_HUANGTU.size()]
				"W": atlas = ATLAS_MUBAN[0]
				"S": atlas = ATLAS_SHIBAN[x % ATLAS_SHIBAN.size()]
				"Y": atlas = ATLAS_BANDIT_WOOD[x % ATLAS_BANDIT_WOOD.size()]
				"a": atlas = ATLAS_BRICK_PLAIN[0]
				"b": atlas = ATLAS_BRICK_NW[0]
				"d": atlas = ATLAS_BRICK_NE[0]
				"e": atlas = ATLAS_BRICK_SE[0]
				"h": atlas = ATLAS_BRICK_SW[0]
				"i": atlas = ATLAS_BRICK_TOP[0]
				"j": atlas = ATLAS_BRICK_RIGHT[0]
				"k": atlas = ATLAS_BRICK_BOT[0]
				"q": atlas = ATLAS_BRICK_LEFT[0]
				"r": atlas = ATLAS_BRICK_IN_L[0]
				"t": atlas = ATLAS_BRICK_IN_U[0]
				"u": atlas = ATLAS_BRICK_IN_D[0]
				"x": atlas = ATLAS_BRICK_IN_R[0]
				_:  atlas = ATLAS_GRASS[x % ATLAS_GRASS.size()]
			_tiles.set_cell(Vector2i(x, y), 0, atlas)
	print("[关卡] 地表已填充为内置默认地图")


## 物件实际"站"在哪一格：以精灵里 (mox,moy) 那个像素的世界落点为准反推。
## 旧版直接用节点位置。一旦精灵在节点内被挪过（历史误拖），精灵就画到了别的格上，
## 而占格/碰撞/深度仍留在节点格 —— 表现为"树动了、格子没动"，角色能站进树里。
## 这里让格子跟着精灵走：落点吸附到最近的格，视觉位置由 sx/sy 残差补偿，画面不变。
func _prop_anchor(node: Node2D) -> Vector2i:
	# NPC 与物件口径不同：NPC 脚底 = 节点原点（格心），精灵只是把贴图往上/左挪让脚落在原点。
	# 若套下面的物件公式（node+sp.position+底尖），因 NPC 不在物件的 mox/moy 表里会取 0，
	# 结果算到精灵左上角 (-64,-126)，占格高亮就飘到 NPC 左上好几格（2026-12-12 蓝格错位 BUG）。
	# 这里直接返回节点原点格，与外接框/导出 npcs 字段/游戏站位三处口径一致。
	if not String(node.get_meta("npc_id", "")).is_empty():
		var np: Vector2 = node.position
		return Vector2i(int(round((np.x / HW + np.y / HH) / 2.0)),
			int(round((np.y / HH - np.x / HW) / 2.0)))
	var sp: Sprite2D = node.get_node_or_null("Sprite")
	var d := _find_default(_proto_name(node))
	var multi := false
	var mox := 0.0
	var moy := 0.0
	var base_yoff := 0.0
	if d != null:
		multi = bool(d.get("multi", false))
		mox = float(d.get("mox", 0.0))
		moy = float(d.get("moy", 0.0))
		base_yoff = float(d.get("yOff", 0.0))
	if sp == null:
		return Vector2i(int(round((node.position.x / HW + node.position.y / HH) / 2.0)),
			int(round((node.position.y / HH - node.position.x / HW) / 2.0)))
	var lx := node.position.x + sp.position.x + mox * sp.scale.x
	var ly := node.position.y + sp.position.y + moy * sp.scale.y
	# 设计落点：多格物件在南顶点（格心+HH），单格物件在格心，再加模板自带的 yOff
	var fy := ly - (HH if multi else 0.0) - base_yoff
	return Vector2i(int(round((lx / HW + fy / HH) / 2.0)),
		int(round((fy / HH - lx / HW) / 2.0)))


## ============ 按布局 json 重建场景（2026-12-12）============
## 编辑器场景 .tscn 里硬编码了一套"出厂摆设"（几棵树/巨石 + 地表/覆盖层瓦片），
## 但读回布局时旧逻辑只恢复 NPC，不碰这些物件和瓦片 —— 于是编辑器和游戏看到的
## 地图对不上，编辑器里残留几棵错位的树和石头。layout_v2.json 才是真相源：
## 打开编辑器时按它完整重建地表 / 覆盖层 / 物件，做到所见即游戏所见。

## 与 main.gd 同款确定性哈希：同一格永远挑同一张变体贴图。
func _hash(x: int, y: int, s: int) -> float:
	var h := (x * 374761393 + y * 668265263 + s * 144665) & 0x7fffffff
	h = (h ^ (h >> 13)) * 1274126177 & 0x7fffffff
	return float(h % 1000) / 1000.0


func _pick_tile(list: Array, x: int, y: int, seed: int) -> Vector2i:
	return list[int(_hash(x, y, seed) * float(list.size())) % list.size()]


## 地表字符 → 图集坐标。与游戏 main.gd::_atlas_for_char 完全同一套映射和种子，
## 保证重建后编辑器画面 = 游戏画面，导出又是同一字符（幂等）。
func _atlas_for_char(ch: String, x: int, y: int) -> Vector2i:
	match ch:
		"m": return _pick_tile(ATLAS_STONE, x, y, 3)
		"p": return _pick_tile(ATLAS_DIRT, x, y, 5)
		"v": return _pick_tile(ATLAS_FIELD, x, y, 9)
		"s": return _pick_tile(ATLAS_SAND, x, y, 13)
		"l": return _pick_tile(ATLAS_SLAB, x, y, 17)
		"w": return _pick_tile(ATLAS_TUFT, x, y, 21)
		"n": return _pick_tile(ATLAS_NEWGRASS, x, y, 25)
		"c": return _pick_tile(ATLAS_GRAVEL, x, y, 29)
		"y": return _pick_tile(ATLAS_YELLOW_TEST, x, y, 31)
		"z": return _pick_tile(ATLAS_HUANGTU, x, y, 33)
		"W": return ATLAS_MUBAN[0]
		"S": return _pick_tile(ATLAS_SHIBAN, x, y, 37)
		"Y": return _pick_tile(ATLAS_BANDIT_WOOD, x, y, 53)
		"a": return ATLAS_BRICK_PLAIN[0]
		"b": return ATLAS_BRICK_NW[0]
		"d": return ATLAS_BRICK_NE[0]
		"e": return ATLAS_BRICK_SE[0]
		"h": return ATLAS_BRICK_SW[0]
		"i": return ATLAS_BRICK_TOP[0]
		"j": return ATLAS_BRICK_RIGHT[0]
		"k": return ATLAS_BRICK_BOT[0]
		"q": return ATLAS_BRICK_LEFT[0]
		"r": return ATLAS_BRICK_IN_L[0]
		"t": return ATLAS_BRICK_IN_U[0]
		"u": return ATLAS_BRICK_IN_D[0]
		"x": return ATLAS_BRICK_IN_R[0]
		_:
			var hm := HUANGTU_TRANSITION_CHARS.find(ch)
			if hm >= 0:
				return Vector2i(hm % 8, 9 + int(hm / 8))
			var tm := TRANSITION_CHARS.find(ch)
			if tm >= 0:
				return Vector2i(tm % 8, 6 + int(tm / 8))
			return _pick_tile(ATLAS_GRASS, x, y, 7)


## 从 layout json 完整重建编辑器场景：地表瓦片、第二层覆盖、物件节点、NPC 站位。
## 只在编辑器打开时（_ready）调用；不写回 json，导出仍走 do_export。
func _rebuild_from_layout() -> void:
	if _props == null:
		_props = get_node_or_null("Props") as Node2D
	if _tiles == null:
		_tiles = get_node_or_null("GroundTiles") as TileMapLayer
	if _overlay_tiles == null:
		_overlay_tiles = get_node_or_null("PebbleOverlay") as TileMapLayer
	if _props == null or _tiles == null or not FileAccess.file_exists(layout_path):
		return
	var f := FileAccess.open(layout_path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed
	var ox: int = int(data.get("ox", 0))
	var oy: int = int(data.get("oy", 0))

	# ---- 1. 地表瓦片：json 行是归一化的（0 起），加 ox/oy 还原到编辑器绝对格 ----
	_tiles.clear()
	if data.has("rows") and data["rows"] is Array:
		var rows: Array = data["rows"]
		for ry in rows.size():
			var line := String(rows[ry])
			for rx in line.length():
				var ch := line.substr(rx, 1)
				var cell := Vector2i(rx + ox, ry + oy)
				# "." = 空地表（不铺瓦片），别画成草地 atlas(0,0)
				if ch == ".":
					_tiles.set_cell(cell, -1)
					continue
				_tiles.set_cell(cell, 0, _atlas_for_char(ch, rx + ox, ry + oy))

	# ---- 2. 第二层覆盖：'.'=空 / 'o'=石子(哈希) / 'f'=耕地(3,0) ----
	if _overlay_tiles != null:
		_overlay_tiles.clear()
		if data.has("overlay_rows") and data["overlay_rows"] is Array:
			var orows: Array = data["overlay_rows"]
			for ry in orows.size():
				var line := String(orows[ry])
				for rx in line.length():
					var ch := line.substr(rx, 1)
					if ch == ".":
						continue
					var gx: int = rx + ox
					var gy: int = ry + oy
					var vi: int = PEBBLE_VARIANT_CHARS.find(ch)
					var atlas: Vector2i
					if ch == "f":
						atlas = Vector2i(3, 0)
					elif vi >= 0:
						atlas = PEBBLE_VARIANTS[vi]
					else:
						# 老数据 'o'：按坐标哈希挑（五变体，与游戏 main.gd 一致）
						atlas = _pick_tile(PEBBLE_VARIANTS, gx, gy, 41)
					_overlay_tiles.set_cell(Vector2i(gx, gy), 0, atlas)

	# ---- 3. 物件：删掉场景里所有旧物件节点（保留 NPC），按 json 逐条重建 ----
	# 必须立即 free（不能用 queue_free）：@tool 下 _ready 里延迟删除可能不生效，
	# 新节点与旧节点同名会在一帧内共存，_prop_anchor/导出都读到旧节点。
	var old: Array[Node] = []
	for c in _props.get_children():
		if not (c is Node2D):
			continue
		# 后山模式：连 tscn 里硬编码的镇上 NPC 一起清掉（后山没有 NPC，
		# 留着既污染画面，又会撑大导出外接框、让物件/spawn 坐标错位）
		if 后山模式:
			old.append(c)
		elif String((c as Node2D).get_meta("npc_id", "")).is_empty():
			old.append(c)
	for c in old:
		_props.remove_child(c)
		c.free()

	var root := get_tree().edited_scene_root if Engine.is_editor_hint() else null
	if data.has("props") and data["props"] is Array:
		for item in data["props"]:
			if not (item is Dictionary):
				continue
			_rebuild_one_prop(item as Dictionary, ox, oy, root)

	# ---- 4. NPC 节点补建（若缺）+ 从 json 站位恢复（仅此入口显式按 json 覆盖） ----
	_ensure_npcs(true)
	_repair_props()
	_clear_snap_cache()
	# 网格覆盖范围跟着新地表走
	_sync_grid_size()
	print("[关卡] 已按 ", layout_path.get_file(), " 重建：地表 ", _tiles.get_used_cells().size(),
		" 格 / 物件 ", _props.get_child_count(), " 节点")


## 按 json 的一条 props 记录重建一个物件节点，公式与 do_export 严格互逆。
func _rebuild_one_prop(item: Dictionary, ox: int, oy: int, root: Node) -> void:
	var pname := String(item.get("name", ""))
	var d := _find_default(pname)
	if d == null or d.is_empty():
		push_warning("[关卡] 重建跳过未知物件原型：", pname)
		return
	var gx_abs: int = int(item.get("x", 0)) + ox
	var gy_abs: int = int(item.get("y", 0)) + oy
	var cx := (gx_abs - gy_abs) * HW
	var cy := (gx_abs + gy_abs) * HH
	var node := Node2D.new()
	node.name = pname
	node.set_meta("proto_name", pname)
	node.set_meta("proto_fw", int(item.get("fw", d.get("fw", 1))))
	node.set_meta("proto_fh", int(item.get("fh", d.get("fh", 1))))
	node.set_meta("proto_extras", _extras_of(item, d))
	node.position = Vector2(cx + float(item.get("xOff", 0.0)),
		cy + float(item.get("ndy", 0.0)))
	var multi: bool = bool(d.get("multi", false))
	var msx := float(item.get("msx", d.get("msx", 1.0)))
	var msy := float(item.get("msy", msx))
	var sp := Sprite2D.new()
	sp.name = "Sprite"
	sp.texture = load(String(d["src"]))
	sp.centered = false
	sp.scale = Vector2(msx, msy)
	# 精灵快照：json 带 sx/sy 就照搬（与游戏 IsoProp 像素级一致），否则按原型参数算
	if item.has("sx") and item.has("sy"):
		sp.position = Vector2(float(item["sx"]), float(item["sy"]))
	else:
		sp.position = Vector2(-float(d.get("mox", 0.0)) * msx,
			(HH if multi else 0.0) - float(d.get("moy", 0.0)) * msy + float(item.get("yOff", d.get("yOff", 0.0))))
	sp.set_meta("base_offset", sp.position)
	var back_y := (HH if multi else 0.0) + float(d.get("yOff", 0.0))
	sp.set_meta("tip_offset", Vector2(float(d.get("mox", 0.0)), float(d.get("moy", 0.0))) * sp.scale
		- Vector2(0.0, back_y))
	node.add_child(sp)
	_props.add_child(node)
	if root != null:
		node.owner = root
		sp.owner = root
	if pname == WALL_NAME or pname == "民居墙体":
		_add_roof_to(node)


## atlas 坐标 → 地表字符。导出和"地表比对"工具共用这一处，
## 免得两边各写一套映射、哪天加瓦片就悄悄不一致。
func _char_for_atlas(atlas: Vector2i) -> String:
	if atlas in ATLAS_STONE:
		return "m"
	if atlas in ATLAS_DIRT:
		return "p"
	if atlas in ATLAS_FIELD:
		return "v"
	if atlas in ATLAS_SAND:
		return "s"
	if atlas in ATLAS_SLAB:
		return "l"
	if atlas in ATLAS_TUFT:
		return "w"
	if atlas in ATLAS_NEWGRASS:
		return "n"
	if atlas in ATLAS_GRAVEL:
		return "c"
	if atlas in ATLAS_YELLOW_TEST:
		return "y"
	if atlas in ATLAS_HUANGTU:
		return "z"
	if atlas in ATLAS_MUBAN:
		return "W"
	if atlas in ATLAS_SHIBAN:
		return "S"
	if atlas in ATLAS_BANDIT_WOOD:
		return "Y"
	# 石砖 9 块（每块独立字符，转角带方向不做随机）
	if atlas in ATLAS_BRICK_PLAIN:  return "a"
	if atlas in ATLAS_BRICK_NW:     return "b"
	if atlas in ATLAS_BRICK_NE:     return "d"
	if atlas in ATLAS_BRICK_SE:     return "e"
	if atlas in ATLAS_BRICK_SW:     return "h"
	if atlas in ATLAS_BRICK_TOP:    return "i"
	if atlas in ATLAS_BRICK_RIGHT:  return "j"
	if atlas in ATLAS_BRICK_BOT:    return "k"
	if atlas in ATLAS_BRICK_LEFT:   return "q"
	if atlas in ATLAS_BRICK_IN_L:  return "r"
	if atlas in ATLAS_BRICK_IN_U:  return "t"
	if atlas in ATLAS_BRICK_IN_D:  return "u"
	if atlas in ATLAS_BRICK_IN_R:  return "x"
	# 草×黄土过渡 16 块：atlas(m%8, 9+m/8) → "GHIJKLMNOPQRTUVX"[m]
	for m in 16:
		if atlas == Vector2i(m % 8, 9 + int(m / 8)):
			return HUANGTU_TRANSITION_CHARS.substr(m, 1)
	# 草土过渡 16 块：atlas(m%8, 6+m/8) → "0123456789ABCDEF"[m]
	for m in 16:
		if atlas == Vector2i(m % 8, 6 + int(m / 8)):
			return TRANSITION_CHARS.substr(m, 1)
	return "g"


# ---------------- 河道掩码 → 16 格双网格河床 + 32 帧水体（2026-12-24） ----------------
# 用户在 RiverMask 层用单格笔刷刷「河」，这里按四邻自动算出半格覆盖点的 16 格掩码，
# 填进 RiverbedTiles 层；导出布局时一并写 riverbed_rows 并烘焙水体覆盖层。
var _river_sig := ""
var _river_tick := 0.0
var _water_tick := 0.0
var _water_idx := 0
var _water_frames: Array[Texture2D] = []


func _ensure_riverbed() -> void:
	if _river_mask == null:
		_river_mask = _find_river_mask()
	if _riverbed_tiles == null:
		_riverbed_tiles = get_node_or_null("RiverbedTiles") as TileMapLayer
	if _water_preview == null:
		_water_preview = get_node_or_null("RiverWaterPreview") as Sprite2D
	if _river_mask != null:
		_river_mask.tile_set = load("res://assets/riverbed_mask_tileset.tres")
		_river_mask.position = Vector2(-HW, -HH)
	if _riverbed_tiles != null:
		_riverbed_tiles.tile_set = load("res://assets/riverbed_tileset.tres")
		_riverbed_tiles.position = Vector2(-HW, 0.0)
	_recover_mask_from_riverbed_tiles()
	_rebuild_riverbed()
	_river_sig = str(_river_mask.get_used_cells()) if _river_mask != null else ""
	_refresh_water_preview()


## 2026-12-24：兼容"直接刷在 RiverbedTiles 可见层、没刷 RiverMask"的情况。
## 导出/水层烘焙只认 RiverMask 掩码，RiverbedTiles 是自动连接生成的派生层；
## 若 RiverMask 为空而 RiverbedTiles 有格子，按 16 格掩码 T/R/B/L 四邻反推回掩码格，
## 回填 RiverMask 并清空派生层（下一步 _rebuild_riverbed 会用统一公式重画，补齐边缘）。
func _recover_mask_from_riverbed_tiles() -> void:
	if _river_mask == null or _riverbed_tiles == null:
		return
	if not _river_mask.get_used_cells().is_empty():
		return
	var used := _riverbed_tiles.get_used_cells()
	if used.is_empty():
		return
	var mask_set := {}
	for c in used:
		var atlas := _riverbed_tiles.get_cell_atlas_coords(c)
		var m: int = int(atlas.x) + 4 * int(atlas.y)
		if m & 1:
			mask_set[Vector2i(c.x, c.y)] = true
		if m & 2:
			mask_set[Vector2i(c.x + 1, c.y)] = true
		if m & 4:
			mask_set[Vector2i(c.x + 1, c.y + 1)] = true
		if m & 8:
			mask_set[Vector2i(c.x, c.y + 1)] = true
	for c in mask_set.keys():
		_river_mask.set_cell(c, 0, Vector2i(0, 0))
	_riverbed_tiles.clear()
	print("[河道] 从 RiverbedTiles 反推掩码 ", mask_set.size(), " 格 → 已回填 RiverMask（请 Ctrl+S 保存场景）")


func _mask_cells() -> Dictionary:
	var d := {}
	if _river_mask != null:
		for c in _river_mask.get_used_cells():
			d[c] = true
	return d


func _tick_riverbed(delta: float) -> void:
	if _river_mask == null or _riverbed_tiles == null:
		return
	_river_tick += delta
	if _river_tick >= 0.25:
		_river_tick = 0.0
		var cells := _river_mask.get_used_cells()
		var sig := str(cells)
		if sig != _river_sig:
			_river_sig = sig
			_rebuild_riverbed()
	if _water_preview != null and not _water_frames.is_empty():
		_water_tick += delta
		if _water_tick >= RIVERBED_COMMON.FRAME_STEP:
			_water_tick -= RIVERBED_COMMON.FRAME_STEP
			_water_idx = (_water_idx + 1) % _water_frames.size()
			_water_preview.texture = _water_frames[_water_idx]


func _rebuild_riverbed() -> void:
	if _riverbed_tiles == null or _river_mask == null:
		return
	var mask_set := _mask_cells()
	if not _riverbed_tiles.get_used_cells().is_empty():
		_riverbed_tiles.clear()
	if mask_set.is_empty():
		return
	var min_x := 99999
	var min_y := 99999
	var max_x := -99999
	var max_y := -99999
	for c in mask_set.keys():
		min_x = mini(min_x, int(c.x)); max_x = maxi(max_x, int(c.x))
		min_y = mini(min_y, int(c.y)); max_y = maxi(max_y, int(c.y))
	for a in range(min_x - 1, max_x + 2):
		for b in range(min_y - 1, max_y + 2):
			var m := RIVERBED_COMMON.tile_mask_at(mask_set, a, b)
			if m > 0:
				_riverbed_tiles.set_cell(Vector2i(a, b), 0, RIVERBED_COMMON.atlas_for(m))


func _riverbed_bake_dir() -> String:
	return "res://assets/riverbed/" + layout_path.get_file().get_basename()


func _current_layout_dict() -> Dictionary:
	if FileAccess.file_exists(layout_path):
		var f := FileAccess.open(layout_path, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			f.close()
			if d is Dictionary:
				return d
	return {}


func _current_layout_offset() -> Vector2i:
	var d := _current_layout_dict()
	return Vector2i(int(d.get("ox", 0)), int(d.get("oy", 0)))


func _current_map_h() -> int:
	var d := _current_layout_dict()
	if d.has("rows"):
		return int((d["rows"] as Array).size())
	if _tiles == null or _tiles.get_used_cells().is_empty():
		return 1
	var y0 := 99999
	var y1 := -99999
	for c in _tiles.get_used_cells():
		y0 = mini(y0, int(c.y)); y1 = maxi(y1, int(c.y))
	return y1 - y0 + 1


func _refresh_water_preview(h: int = -1) -> void:
	if _water_preview == null:
		return
	var rows_h := h if h > 0 else _current_map_h()
	_water_frames.clear()
	for i in RIVERBED_COMMON.FRAME_COUNT:
		var p := _riverbed_bake_dir() + "/water_frame_%02d.png" % i
		var tex := RIVERBED_COMMON.load_water_frame(p)
		if tex != null:
			_water_frames.append(tex)
	if _water_frames.is_empty():
		_water_preview.texture = null
		return
	_water_idx = 0
	_water_preview.texture = _water_frames[0]
	# 布局导出时会按外接框归一化（ox/oy），而水层是按归一化后的 rows 烘的；
	# 编辑器里图层仍用原始 cell 坐标，所以预览要补回 iso(ox,oy) 才能与地表对齐。
	var off := _current_layout_offset()
	var adjust := Vector2(HW * float(off.x - off.y), HH * float(off.x + off.y))
	_water_preview.position = Vector2(RIVERBED_COMMON.water_origin(rows_h)) + adjust


## Inspector [烘焙水体] 按钮：先按当前编辑器状态导出布局（保证 riverbed_rows 与 rows 同框），
## 再按这份掩码重算 32 帧水层并刷新预览。
## Inspector [排篱笆]：沿 +gx 或 +gy 按 2 格步长批量生成首尾相接的篱笆。
## 右篱笆 fw=2,fh=1 锚点为 footprint 南格，沿 +gx 每块 (x+2k, y)；
## 左篱笆 fw=1,fh=2 锚点为 footprint 南格，沿 +gy 每块 (x, y+2k)。
## 只往「自身 2 格都空闲且已铺地表」的位置放，避免压到手刷好的物件或刷到虚空。
func do_place_fences() -> void:
	if not Engine.is_editor_hint():
		return
	_ensure_props()
	if _props == null or _tiles == null:
		return
	var along_gx := 篱笆方向沿gx
	var start := Vector2i(篱笆起点X, 篱笆起点Y)
	if 从选中篱笆续排:
		var picked: Node2D = null
		var sel: Array[Node] = EditorInterface.get_selection().get_selected_nodes()
		for n in sel:
			var cand: Node2D = null
			if n is Node2D and n.get_parent() == _props:
				cand = n as Node2D
			elif n is Sprite2D and n.get_parent() != null and n.get_parent().get_parent() == _props:
				cand = n.get_parent() as Node2D   # 点中 Sprite 子节点也能认出父物件
			if cand != null:
				var pn := _proto_name(cand)
				if pn == "左篱笆" or pn == "右篱笆":
					picked = cand
					break
		if picked != null:
			var pname := _proto_name(picked)
			along_gx = pname == "右篱笆"
			var a := _prop_anchor(picked)
			start = a + (Vector2i(2, 0) if along_gx else Vector2i(0, 2))
		else:
			print("[围栏] 没选中篱笆，改用起点 (", start.x, ",", start.y, ")")
	var proto_name := "右篱笆" if along_gx else "左篱笆"
	var d := _find_default(proto_name)
	if d.is_empty():
		push_warning("[围栏] DEFAULT_PROPS 找不到原型 " + proto_name)
		return
	var fw: int = int(d.get("fw", 2 if along_gx else 1))
	var fh: int = int(d.get("fh", 1 if along_gx else 2))
	# 现有物件/NPC 的 footprint 占格，防止重叠
	var taken: Dictionary = {}
	for node in _props.get_children():
		if not (node is Node2D):
			continue
		var a := _prop_anchor(node as Node2D)
		var nfw := int(node.get_meta("proto_fw", 1))
		var nfh := int(node.get_meta("proto_fh", 1))
		if not String(node.get_meta("npc_id", "")).is_empty():
			nfw = 1
			nfh = 1
		for xx in nfw:
			for yy in nfh:
				taken[Vector2i(a.x - nfw + 1 + xx, a.y - nfh + 1 + yy)] = true
	var plan := _plan_fence_placements(start, along_gx, 篱笆块数, fw, fh, taken, _tiles)
	var used_names: Dictionary = {}
	for node in _props.get_children():
		used_names[String(node.name)] = true
	var root := get_tree().edited_scene_root if Engine.is_editor_hint() else null
	var msx := float(d["msx"])
	var msy := float(d.get("msy", msx))
	var mox := float(d["mox"])
	var moy := float(d["moy"])
	var yoff := float(d.get("yOff", 0.0))
	var base_pos := Vector2(-mox * msx, HH - moy * msy + yoff)
	var tip_off := Vector2(mox, moy) * Vector2(msx, msy) - Vector2(0.0, HH + yoff)
	var made := 0
	for item in plan:
		var a: Vector2i = item["anchor"]
		var nname := proto_name
		var idx := 2
		while used_names.has(nname):
			nname = proto_name + str(idx)
			idx += 1
		used_names[nname] = true
		var node := Node2D.new()
		node.name = nname
		node.position = Vector2((a.x - a.y) * HW, (a.x + a.y) * HH)
		node.set_meta("proto_name", proto_name)
		node.set_meta("proto_fw", fw)
		node.set_meta("proto_fh", fh)
		node.set_meta("proto_extras", {})
		var sp := Sprite2D.new()
		sp.name = "Sprite"
		sp.texture = load(String(d["src"]))
		sp.centered = false
		sp.scale = Vector2(msx, msy)
		sp.position = base_pos
		sp.set_meta("base_offset", base_pos)
		sp.set_meta("tip_offset", tip_off)
		node.add_child(sp)
		_props.add_child(node)
		if root != null:
			node.owner = root
			sp.owner = root
		made += 1
	_clear_snap_cache()
	print("[围栏] ", ("+gx 右篱笆" if along_gx else "+gy 左篱笆"),
		" 生成 ", made, " 块、跳过 ", maxi(0, 篱笆块数 - made),
		" 块；可继续单拖/框选删除，勾 [导出布局] 写回 json")


## 排篱笆的纯规划逻辑：按 2 格步长算锚点与 footprint 占格，冲突/无地表则跳过。
## 单独抽出来便于自检直接验证首尾衔接与跳过规则，不依赖编辑器 UI。
func _plan_fence_placements(start: Vector2i, along_gx: bool, count: int,
		fw: int, fh: int, taken: Dictionary, tiles: TileMapLayer) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k in maxi(0, count):
		var a: Vector2i = start + (Vector2i(2 * k, 0) if along_gx else Vector2i(0, 2 * k))
		var cells: Array[Vector2i] = []
		var ok := true
		for xx in fw:
			for yy in fh:
				var c := Vector2i(a.x - fw + 1 + xx, a.y - fh + 1 + yy)
				cells.append(c)
				if taken.has(c) or tiles == null or tiles.get_cell_source_id(c) < 0:
					ok = false
		if not ok:
			print("[围栏] 跳过锚点 (", a.x, ",", a.y, ")：已有物件或无地表")
			continue
		for c in cells:
			taken[c] = true
		out.append({"anchor": a, "cells": cells})
	return out


## 只读审计当前搭图场景：分类覆盖、按类数量、占格重叠与越界。
## 有意重叠（屋顶/墙体、包子/桌子）在 PropKinds.OVERLAP_ALLOWED 里放行。
func do_kind_audit() -> void:
	if _props == null:
		_props = get_node_or_null("Props")
	if _tiles == null:
		_tiles = get_node_or_null("GroundTiles")
	if _props == null:
		print("[分类] 找不到 Props 容器")
		return
	var min_x := 0
	var min_y := 0
	var max_x := 0
	var max_y := 0
	var has_ground := false
	if _tiles != null:
		for c in _tiles.get_used_cells():
			if not has_ground:
				min_x = int(c.x); max_x = int(c.x)
				min_y = int(c.y); max_y = int(c.y)
				has_ground = true
			min_x = mini(min_x, int(c.x)); max_x = maxi(max_x, int(c.x))
			min_y = mini(min_y, int(c.y)); max_y = maxi(max_y, int(c.y))
	var items: Array = []
	for node in _props.get_children():
		if not (node is Node2D):
			continue
		if not String((node as Node2D).get_meta("npc_id", "")).is_empty():
			continue
		if (node as Node2D).get_node_or_null("Sprite") == null:
			continue
		var a := _prop_anchor(node as Node2D)
		items.append({
			"name": _proto_name(node),
			"kind": String(node.get_meta("kind", "")),
			"x": a.x - min_x, "y": a.y - min_y,
			"fw": int(node.get_meta("proto_fw", 1)),
			"fh": int(node.get_meta("proto_fh", 1)),
		})
	var rep := PropKinds.audit_layout(items,
		(max_x - min_x + 1) if has_ground else 0,
		(max_y - min_y + 1) if has_ground else 0)
	var counts: Dictionary = rep["counts"]
	var parts: Array = []
	for k in PropKinds.ORDER:
		if int(counts.get(k, 0)) > 0:
			parts.append("%s %d" % [PropKinds.label_of(k), int(counts[k])])
	print("[分类] 共 ", rep["total"], " 件：", ", ".join(parts))
	if not (rep["unknown"] as Array).is_empty():
		print("[分类] 未归类：", rep["unknown"])
	if not (rep["overlaps"] as Array).is_empty():
		print("[分类] 占格重叠（有意重叠已白名单放行）：", rep["overlaps"])
	if not (rep["oob"] as Array).is_empty():
		print("[分类] 越出地表范围：", rep["oob"])
	if (rep["unknown"] as Array).is_empty() \
			and (rep["overlaps"] as Array).is_empty() \
			and (rep["oob"] as Array).is_empty():
		print("[分类] 检查通过：无未归类、无冲突重叠、无越界")


func do_bake_water() -> void:
	if _river_mask == null:
		_river_mask = _find_river_mask()
	if _riverbed_tiles == null:
		_riverbed_tiles = get_node_or_null("RiverbedTiles") as TileMapLayer
	_recover_mask_from_riverbed_tiles()
	if _river_mask == null or _river_mask.get_used_cells().is_empty():
		print("[河道] RiverMask 为空，先在 RiverMask 图层刷出河道再烘焙")
		return
	do_export()


func _bake_water_from_rows(rows: Array) -> void:
	var bed := RIVERBED_COMMON.bed_from_rows(rows)
	var lines: PackedStringArray = PackedStringArray()
	for s in bed:
		lines.append(String(s))
	var tmp := "user://riverbed_current_bed.txt"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("[河道] 写临时 bed.txt 失败")
		return
	f.store_string("\n".join(lines) + "\n")
	f.close()
	var args := [
		ProjectSettings.globalize_path("res://tools/riverbed_handoff/bake_map_water.py"),
		"--bed=" + ProjectSettings.globalize_path(tmp),
		"--out=" + ProjectSettings.globalize_path(_riverbed_bake_dir()),
	]
	var out: Array = []
	var ok := false
	for exe in ["python", "py", "C:/Users/Nitongle/.workbuddy/binaries/python/versions/3.13.12/python.exe"]:
		var code := OS.execute(exe, args, out, true)
		if code == 0:
			ok = true
			break
	if ok:
		print("[河道] 32 帧水层已烘焙 → ", _riverbed_bake_dir())
		_refresh_water_preview(rows.size())
	else:
		push_error("[河道] 水层烘焙失败：" + str(out))


func do_export() -> void:
	# 热重载/无编辑器上下文时 @onready 可能还没生效，兜底实时取节点
	if _tiles == null:
		_tiles = get_node_or_null("GroundTiles")
	if _overlay_tiles == null:
		_overlay_tiles = get_node_or_null("PebbleOverlay") as TileMapLayer
	if _props == null:
		_props = get_node_or_null("Props")
	if _river_mask == null:
		_river_mask = _find_river_mask()
	if _riverbed_tiles == null:
		_riverbed_tiles = get_node_or_null("RiverbedTiles") as TileMapLayer
	if _tiles == null or _props == null:
		push_error("[关卡] 导出失败：找不到 GroundTiles / Props")
		return
	_recover_mask_from_riverbed_tiles()
	# 先自检空壳物件：只剩 Node2D、没有 Sprite 的物件在编辑器里看不见，
	# 导出时会被跳过 → 游戏里退回 PROPS 的默认格子（表现为"编辑器里没这物件，
	# 游戏里它却出现在别处"）。这里按原型参数补回精灵，位置沿用节点当前格。
	_repair_props()
	var data := {"rows": [], "overlay_rows": [], "props": []}
	# ===== 1. 外接框：地表实际刷过的格子 ∪ 物件锚点与占格 =====
	# ⚠️ 不能假设左上角就是 (0,0)。在原点左上方刷地时 cell 是负坐标，
	# 旧版用 `for x in w` 从 0 往上读，负坐标那一片会被整块丢掉
	# （实测刷了 47×36 只导出 34×28），游戏里地图比编辑器小一圈，
	# 物件相对地图看起来就"移位"了。这里算出 min/max，导出时统一平移到 (0,0)。
	var min_x := 0
	var min_y := 0
	var max_x := 0
	var max_y := 0
	var has_any := false
	for c in _tiles.get_used_cells():
		var cx := int(c.x)
		var cy := int(c.y)
		if not has_any:
			min_x = cx; max_x = cx; min_y = cy; max_y = cy
			has_any = true
		min_x = mini(min_x, cx); max_x = maxi(max_x, cx)
		min_y = mini(min_y, cy); max_y = maxi(max_y, cy)
	# 第二层石子也算进外接框：只在 PebbleOverlay 刷了石子、底层没刷时不被裁掉
	if _overlay_tiles != null:
		for c in _overlay_tiles.get_used_cells():
			var cx := int(c.x)
			var cy := int(c.y)
			if not has_any:
				min_x = cx; max_x = cx; min_y = cy; max_y = cy
				has_any = true
			min_x = mini(min_x, cx); max_x = maxi(max_x, cx)
			min_y = mini(min_y, cy); max_y = maxi(max_y, cy)
	# 河道掩码也算进外接框：在地图边缘刷河时不被裁掉
	if _river_mask != null:
		for c in _river_mask.get_used_cells():
			var cx := int(c.x)
			var cy := int(c.y)
			if not has_any:
				min_x = cx; max_x = cx; min_y = cy; max_y = cy
				has_any = true
			min_x = mini(min_x, cx); max_x = maxi(max_x, cx)
			min_y = mini(min_y, cy); max_y = maxi(max_y, cy)
	for node in _props.get_children():
		if not (node is Node2D):
			continue
		# NPC 用节点原点当格（脚底落格心），不套物件的精灵落点反推
		var a: Vector2i
		if String((node as Node2D).get_meta("npc_id", "")).is_empty():
			a = _prop_anchor(node as Node2D)
		else:
			var np: Vector2 = (node as Node2D).position
			a = Vector2i(int(round((np.x / HW + np.y / HH) / 2.0)),
				int(round((np.y / HH - np.x / HW) / 2.0)))
		var gx0 := a.x
		var gy0 := a.y
		# 占地多格的大物件，footprint 向西北展开，左上也要算进去
		var fw := int(node.get_meta("proto_fw", 1))
		var fh := int(node.get_meta("proto_fh", 1))
		if not has_any:
			min_x = gx0 - fw + 1; max_x = gx0
			min_y = gy0 - fh + 1; max_y = gy0
			has_any = true
		min_x = mini(min_x, gx0 - fw + 1); max_x = maxi(max_x, gx0)
		min_y = mini(min_y, gy0 - fh + 1); max_y = maxi(max_y, gy0)
	if not has_any:
		min_x = 0; min_y = 0; max_x = 0; max_y = 0
	var w := max_x - min_x + 1
	var h := max_y - min_y + 1
	# 地表：按外接框逐格读 atlas → 字符（负坐标也照读，最后整体平移回 0 起）。
	# 草土过渡 16 块已是 source0 的普通瓦片，和草/土路一样走 _char_for_atlas，
	# 字符是 0-9A-F（掩码 0..15），不再有单独的 dual 字段。
	for y in range(min_y, max_y + 1):
		var line := ""
		for x in range(min_x, max_x + 1):
			var cell := Vector2i(x, y)
			# 2026-12-26：没铺瓦片的格导出 "."（空地表），不再一律导出 "g" 草地，
			# 否则用户只刷两块传送格时，游戏里会自动冒出大片草地。
			line += _char_for_atlas(_tiles.get_cell_atlas_coords(cell)) \
				if _tiles.get_cell_source_id(cell) >= 0 else "."
		data["rows"].append(line)
	# 第二层：与 rows 同尺寸的 overlay_rows；"."=空，"f"=耕地，
	# 石子按具体变体写 '0'..'4'（2026-12-16：editor 刷哪个变体游戏就显示哪个，
	# 不再靠哈希重挑，否则大石块路会混进小石子）。耕地固定 (3,0)。
	for y in range(min_y, max_y + 1):
		var line := ""
		for x in range(min_x, max_x + 1):
			var c := Vector2i(x, y)
			if _overlay_tiles == null or _overlay_tiles.get_cell_source_id(c) < 0:
				line += "."
			else:
				var oa := _overlay_tiles.get_cell_atlas_coords(c)
				if oa == Vector2i(3, 0):
					line += "f"
				else:
					var oi: int = PEBBLE_VARIANTS.find(oa)
					line += PEBBLE_VARIANT_CHARS[oi] if oi >= 0 else "o"
		data["overlay_rows"].append(line)
	# 河道掩码：与 rows 同尺寸，'1'=河、'0'=岸；交给游戏铺 16 格河床 + 32 帧水层。
	# 没刷过河时写空数组，清掉旧布局可能残留的河床。
	var mask_set := _mask_cells()
	var riverbed_rows: Array = []
	if not mask_set.is_empty():
		for y in range(min_y, max_y + 1):
			var line := ""
			for x in range(min_x, max_x + 1):
				line += "1" if mask_set.has(Vector2i(x, y)) else "0"
			riverbed_rows.append(line)
		data["riverbed_rows"] = riverbed_rows
		data["riverbed_water_dir"] = _riverbed_bake_dir()
	else:
		data["riverbed_rows"] = []
	# 物件：节点位置 → 格 + xOff；精灵 y → yOff。
	# 名字用「原型名」而非节点名：用户 Ctrl+D 复制出的"古树2"等副本节点，
	# 原型仍是"古树"，导出成同名多条记录，主场景据此生成多个实例。
	for node in _props.get_children():
		# NPC 不进 props：否则游戏会把同名的东西再当物件生成一份
		if not String(node.get_meta("npc_id", "")).is_empty():
			continue
		var sp: Sprite2D = node.get_node_or_null("Sprite")
		if sp == null:
			continue
		var pname := _proto_name(node)
		var p: Vector2 = node.position
		# 绝对格：按精灵落点反推，保证占格/深度与画面在同一位置
		var anchor := _prop_anchor(node)
		var gx_abs := anchor.x
		var gy_abs := anchor.y
		var gx := gx_abs - min_x
		var gy := gy_abs - min_y
		var cx := (gx_abs - gy_abs) * HW
		var cy := (gx_abs + gy_abs) * HH
		var d := _find_default(pname)
		var multi: bool = false
		var moy := 0.0
		if d != null:
			multi = bool(d.get("multi", false))
			moy = float(d["moy"])
		var base_y := (HH if multi else 0.0) - moy * absf(sp.scale.y)
		var xoff := roundf((p.x - cx) * 10.0) / 10.0
		var yoff := roundf((sp.position.y - base_y) * 10.0) / 10.0
		# 精灵快照：编辑器里精灵的**真实**局部位置/缩放。
		#   旧版只记 yOff，且隐含假设 sprite.position.x 恒等于 -mox*msx。
		#   一旦精灵在节点内被挪过（本例：一棵古树 x 偏了 96px = 1.5 格），
		#   游戏侧按公式重推就会把它拉回“标准位”，表现为物件整体横移。
		#   这里原样存下来，游戏侧直接照搬，两边像素级一致。
		var sx := roundf(sp.position.x * 10.0) / 10.0
		var sy := roundf(sp.position.y * 10.0) / 10.0
		var smsx := roundf(sp.scale.x * 100000.0) / 100000.0
		var smsy := roundf(sp.scale.y * 100000.0) / 100000.0
		# 节点相对格心的亚格级偏移（x 方向就是上面的 xOff；y 方向旧版没记）
		var ndy := roundf((p.y - cy) * 10.0) / 10.0
		var entry := {
			"name": pname,
			# 2026-12-27 轻量分类：可选字段，老布局无此字段时游戏按名字查 PropKinds 推断
			"kind": PropKinds.kind_of(pname),
			"x": gx, "y": gy,
			"xOff": xoff,
			"yOff": yoff,
			"sx": sx, "sy": sy,
			"ndy": ndy,
			"msx": smsx, "msy": smsy,
		}
		# 2026-12-26 秘境语义字段随物件一起导出（驻守/巡逻模式、路径、传送目标等）
		var extras: Variant = node.get_meta("proto_extras", {})
		if extras is Dictionary and not (extras as Dictionary).is_empty():
			for ek in extras:
				entry[ek] = extras[ek]
		elif d != null:
			for ek in _extras_of(d):
				entry[ek] = d[ek]
		data["props"].append(entry)
		# 民居屋顶：与墙体同格同格内偏移，yOff 固定为内置值；
		# 这样 --no-prefab 回退模式下独立屋顶才跟着墙走，不留在原地
		if pname == WALL_NAME:
			data["props"].append({
				"name": ROOF_NAME,
				"kind": PropKinds.kind_of(ROOF_NAME),
				"x": gx, "y": gy,
				"xOff": xoff,
				"yOff": float(HOUSE_ROOF["yOff"]),
			})
	# NPC 站位：节点原点=脚底格心，导出 id + 归一化后的格。老布局没有该字段 → 游戏用 NPCS 默认站位。
	data["npcs"] = []
	for node in _props.get_children():
		var id := String(node.get_meta("npc_id", ""))
		if id.is_empty():
			continue
		var np: Vector2 = node.position
		var gx_abs := int(round((np.x / HW + np.y / HH) / 2.0))
		var gy_abs := int(round((np.y / HH - np.x / HW) / 2.0))
		data["npcs"].append({"id": id, "x": gx_abs - min_x, "y": gy_abs - min_y})
	data["w"] = w
	data["h"] = h
	# 归一化时用掉的偏移量，留档方便排查"游戏里整体平移几格"这类问题
	data["ox"] = min_x
	data["oy"] = min_y
	# 出生点：默认放在民居南侧两格（门口）。归一化会搬走地图原点，
	# 游戏里写死的出生格不改的话，角色就会跑到地图角落去，所以一并发出去。
	var sx := int((min_x + max_x) / 2)
	var sy := int((min_y + max_y) / 2)
	for item in data["props"]:
		if String(item["name"]) == WALL_NAME:
			sx = int(item["x"])
			sy = int(item["y"]) + 2
			break
	data["spawn"] = {"x": sx, "y": sy}
	# 所有模式统一保留旧布局的出生点（编辑器没有 spawn 节点，外接框中心常把出生点
	# 推到地图角落/主场景贴图树林里）；随归一化基准 min_x/min_y 平移。
	if FileAccess.file_exists(layout_path):
		var of0 := FileAccess.open(layout_path, FileAccess.READ)
		if of0 != null:
			var op0: Variant = JSON.parse_string(of0.get_as_text())
			of0.close()
			if op0 is Dictionary and (op0 as Dictionary).has("spawn"):
				var sp0: Dictionary = (op0["spawn"] as Dictionary).duplicate()
				var oox0: int = int((op0 as Dictionary).get("ox", 0))
				var ooy0: int = int((op0 as Dictionary).get("oy", 0))
				data["spawn"] = {
					"x": int(sp0.get("x", 0)) + oox0 - min_x,
					"y": int(sp0.get("y", 0)) + ooy0 - min_y,
				}
	# 后山模式（2026-12-13 修）：物件和青石镇一样，以编辑器当前节点为准 ——
	# 用户移动石灯、删回镇牌都要能导出。旧版把 props 从原 json 原样覆盖回去，
	# 导致这些改动一导出就丢失（游戏里看到的还是旧物件），这是 bug。
	# 只有 spawn 仍从原 json 读回（编辑器没有 spawn 节点，通用算法拿外接框中心当出生点，
	# 刷一下地表就会乱跳）；npcs 沿用原 json（后山本来就不放 NPC）。
	# 外接框变化时，这些字段是按旧 ox/oy 归一化的，需按新 min 做差平移。
	if 后山模式 and FileAccess.file_exists(layout_path):
		var of := FileAccess.open(layout_path, FileAccess.READ)
		if of != null:
			var op: Variant = JSON.parse_string(of.get_as_text())
			of.close()
			if op is Dictionary:
				var old: Dictionary = op
				var oox: int = int(old.get("ox", 0))
				var ooy: int = int(old.get("oy", 0))
				# 旧字段相对原 ox/oy，新版归一化基准是 min_x/min_y，做差平移
				var shift_x: int = oox - min_x
				var shift_y: int = ooy - min_y
				if old.has("npcs"):
					var kept_npcs: Array = []
					for it2 in old.get("npcs", []):
						var cn: Dictionary = (it2 as Dictionary).duplicate()
						cn["x"] = int(cn.get("x", 0)) + shift_x
						cn["y"] = int(cn.get("y", 0)) + shift_y
						kept_npcs.append(cn)
					data["npcs"] = kept_npcs
				if old.has("spawn"):
					var sp0: Dictionary = (old["spawn"] as Dictionary).duplicate()
					sp0["x"] = int(sp0.get("x", 0)) + shift_x
					sp0["y"] = int(sp0.get("y", 0)) + shift_y
					data["spawn"] = sp0
	# 自定义传送格（teleport_tiles）：导出时保留，坐标随外接框平移；
	# 对应格地板被擦掉的条目自动剔除，避免踩空传送。
	if FileAccess.file_exists(layout_path):
		var tf := FileAccess.open(layout_path, FileAccess.READ)
		if tf != null:
			var tp: Variant = JSON.parse_string(tf.get_as_text())
			tf.close()
			if tp is Dictionary and (tp as Dictionary).has("teleport_tiles"):
				var toox: int = int((tp as Dictionary).get("ox", 0))
				var kept_tt: Array = []
				for itt in (tp as Dictionary).get("teleport_tiles", []):
					if not (itt is Dictionary):
						continue
					var abs_x: int = int((itt as Dictionary).get("x", 0)) + toox
					var abs_y: int = int((itt as Dictionary).get("y", 0)) + int((tp as Dictionary).get("oy", 0))
					if _tiles.get_cell_source_id(Vector2i(abs_x, abs_y)) >= 0:
						var nt: Dictionary = (itt as Dictionary).duplicate()
						nt["x"] = abs_x - min_x
						nt["y"] = abs_y - min_y
						kept_tt.append(nt)
				data["teleport_tiles"] = kept_tt
	# 边界贴图实验区（凹字形）：深色 S 瓦片只是定位标记，用户随后会换回草地，
	# 所以区域范围必须随导出保留，坐标随外接框平移，不依赖 S 瓦片。
	for vk in ["vista_rects", "vista_exclude"]:
		if FileAccess.file_exists(layout_path):
			var vf := FileAccess.open(layout_path, FileAccess.READ)
			if vf != null:
				var vp: Variant = JSON.parse_string(vf.get_as_text())
				vf.close()
				if vp is Dictionary and (vp as Dictionary).has(vk):
					var vd: Dictionary = vp
					var vox: int = int(vd.get("ox", 0))
					var voy: int = int(vd.get("oy", 0))
					var kept_vr: Array = []
					for vr in vd.get(vk, []):
						if vr is Array and (vr as Array).size() >= 4:
							kept_vr.append([int(vr[0]) + vox - min_x, int(vr[1]) + voy - min_y,
								int(vr[2]), int(vr[3])])
					data[vk] = kept_vr
	var f := FileAccess.open(layout_path, FileAccess.WRITE)
	if f == null:
		push_error("无法写入 " + layout_path)
		return
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	print("[关卡] 布局已导出 → ", layout_path, "（", w, "×", h, " 地图，", data["props"].size(),
		" 个物件，", (data["npcs"] as Array).size(), " 个 NPC；归一化偏移 ", Vector2i(min_x, min_y), "）")
	if not riverbed_rows.is_empty():
		_bake_water_from_rows(riverbed_rows)


func _find_default(name: String) -> Dictionary:
	for d in DEFAULT_PROPS:
		if String(d.get("name", "")) == name:
			return d
	return {}


## 取节点的「原型名」：优先 meta（Ctrl+D 副本会继承），否则按名字前缀匹配内置物件。
## 这样"古树2"/"@古树@3"等副本导出为原型名"古树"，主场景才能据此多实例化。
func _proto_name(node: Node) -> String:
	var n := node.name
	if node.has_meta("proto_name"):
		return String(node.get_meta("proto_name"))
	for d in DEFAULT_PROPS:
		var base := String(d.get("name", ""))
		if n == base:
			return base
		if n.begins_with(base) and n.length() > base.length():
			# Godot 复制命名形如 "古树2" / "@古树@2" / "古树@2"
			var tail := n.substr(base.length())
			var only_suffix := true
			for c in tail:
				# Godot 4 的 String 单字符仍是 String，用字典序判断 0-9
				if not (("0" <= c and c <= "9") or c == "@"):
					only_suffix = false
					break
			if only_suffix:
				return base
	return n

@tool
extends Node2D
## 青石镇 · 关卡搭图编辑器（所见即所得）
## ==================================================================
## 打开 scenes/editor/level_editor.tscn 后（都在 Godot 编辑器里操作）：
##   1. 刷地表：选中 GroundTiles 图层，用"画笔"在 2D 视图里刷地表
##      （TileSet 里已按 brush_name 命名：草1-6 / 石1-2 / 土路1-2 / 菜畦1-2
##       / 沙土路1-2 / 石板路1-2 / 小草1-2 —— 后三组是参考村落图新增的浅米黄泥土路、
##       浅灰碎石板路与带小草的草地；小草1 稀疏、小草2 茂密）
##   2. 摆物件：选中 Props 下的物件精灵（民宅/巨石/古树/池塘/桌子/包子），
##      用移动工具(W)拖到想要的位置——拖"物件节点"改格，拖其下"Sprite"改格内像素偏移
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
			set_process(v)
# 选中物件时高亮它占的格子（只读覆盖层，不影响拖拽/吸附）
@export var 显示占用格: bool = true:
	set(v):
		显示占用格 = v
		if Engine.is_editor_hint():
			# 热重载后旧节点可能还没有 tip_offset 等 meta，切换开关时补一次
			_ensure_props()
			call_deferred("_apply_grid_visibility")

@onready var _tiles: TileMapLayer = $GroundTiles
@onready var _props: Node2D = $Props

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
		if _tiles != null:
			if _tiles.get_used_cells().is_empty():
				do_fill_ground()
			else:
				_fill_missing_ground()
		# 吸附靠 _process 在编辑期每帧把物件节点拉回最近格心
		set_process(按格吸附)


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
	if not 按格吸附:
		return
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
	if src == null or not src.has_tile(Vector2i(0, 2)) or not src.has_tile(Vector2i(0, 3)) or not src.has_tile(Vector2i(0, 4)) or not src.has_tile(Vector2i(4, 4)):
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
		if not node.has_meta("proto_name"):
			node.set_meta("proto_name", pn)
		var d := _find_default(pn)
		if not node.has_meta("proto_fw"):
			node.set_meta("proto_fw", int(d.get("fw", 1)))
		if not node.has_meta("proto_fh"):
			node.set_meta("proto_fh", int(d.get("fh", 1)))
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
	var added := 0
	for y in range(mny, my + 1):
		for x in range(mnx, mx + 1):
			var coord := Vector2i(x, y)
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
				_:  atlas = ATLAS_GRASS[x % ATLAS_GRASS.size()]
			_tiles.set_cell(Vector2i(x, y), 0, atlas)
	print("[关卡] 地表已填充为内置默认地图")


## 物件实际"站"在哪一格：以精灵里 (mox,moy) 那个像素的世界落点为准反推。
## 旧版直接用节点位置。一旦精灵在节点内被挪过（历史误拖），精灵就画到了别的格上，
## 而占格/碰撞/深度仍留在节点格 —— 表现为"树动了、格子没动"，角色能站进树里。
## 这里让格子跟着精灵走：落点吸附到最近的格，视觉位置由 sx/sy 残差补偿，画面不变。
func _prop_anchor(node: Node2D) -> Vector2i:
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
	return "g"


func do_export() -> void:
	# 热重载/无编辑器上下文时 @onready 可能还没生效，兜底实时取节点
	if _tiles == null:
		_tiles = get_node_or_null("GroundTiles")
	if _props == null:
		_props = get_node_or_null("Props")
	if _tiles == null or _props == null:
		push_error("[关卡] 导出失败：找不到 GroundTiles / Props")
		return
	# 先自检空壳物件：只剩 Node2D、没有 Sprite 的物件在编辑器里看不见，
	# 导出时会被跳过 → 游戏里退回 PROPS 的默认格子（表现为"编辑器里没这物件，
	# 游戏里它却出现在别处"）。这里按原型参数补回精灵，位置沿用节点当前格。
	_repair_props()
	var data := {"rows": [], "props": []}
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
	for node in _props.get_children():
		if not (node is Node2D):
			continue
		# 格按精灵落点反推（不是节点位置），与外接框/导出/游戏三处保持同一口径
		var a := _prop_anchor(node as Node2D)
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
	# 地表：按外接框逐格读 atlas → 字符（负坐标也照读，最后整体平移回 0 起）
	for y in range(min_y, max_y + 1):
		var line := ""
		for x in range(min_x, max_x + 1):
			line += _char_for_atlas(_tiles.get_cell_atlas_coords(Vector2i(x, y)))
		data["rows"].append(line)
	# 物件：节点位置 → 格 + xOff；精灵 y → yOff。
	# 名字用「原型名」而非节点名：用户 Ctrl+D 复制出的"古树2"等副本节点，
	# 原型仍是"古树"，导出成同名多条记录，主场景据此生成多个实例。
	for node in _props.get_children():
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
		data["props"].append({
			"name": pname,
			"x": gx, "y": gy,
			"xOff": xoff,
			"yOff": yoff,
			"sx": sx, "sy": sy,
			"ndy": ndy,
			"msx": smsx, "msy": smsy,
		})
		# 民居屋顶：与墙体同格同格内偏移，yOff 固定为内置值；
		# 这样 --no-prefab 回退模式下独立屋顶才跟着墙走，不留在原地
		if pname == WALL_NAME:
			data["props"].append({
				"name": ROOF_NAME,
				"x": gx, "y": gy,
				"xOff": xoff,
				"yOff": float(HOUSE_ROOF["yOff"]),
			})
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
	var f := FileAccess.open(layout_path, FileAccess.WRITE)
	if f == null:
		push_error("无法写入 " + layout_path)
		return
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	print("[关卡] 布局已导出 → ", layout_path, "（", w, "×", h, " 地图，", data["props"].size(),
		" 个物件；归一化偏移 ", Vector2i(min_x, min_y), "）")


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

@tool
extends Node2D
## 青石镇 · 关卡搭图编辑器（所见即所得）
## ==================================================================
## 打开 scenes/editor/level_editor.tscn 后（都在 Godot 编辑器里操作）：
##   1. 刷地表：选中 GroundTiles 图层，用"画笔"在 2D 视图里刷草/土路/石/菜畦
##      （TileSet 里已按 brush_name 命名：草1-6 / 石1-2 / 土路1-2 / 菜畦1-2）
##   2. 摆物件：选中 Props 下的物件精灵（民宅/巨石/古树/池塘/桌子/包子），
##      用移动工具(W)拖到想要的位置——拖"物件节点"改格，拖其下"Sprite"改格内像素偏移
##   3. 导出：在根节点 Inspector 最下方勾选 [导出布局] → 生成 res://assets/layout.json
##      （勾选后会自动取消勾选；导出结果即游戏实际加载的地图）
##   4. [重置物件] 可把所有物件位置恢复到内置默认值；[填充默认地表] 用内置地图铺一遍格
##
## 坐标约定：物件节点 position = 格心((x-y)*32,(x+y)*HH)，Sprite 相对节点偏移 = 基准+yOff
##   导出反算：格 = round(逆投影)；xOff = 节点x-格心x；yOff = Sprite.y - 基准(-moy+(multi?HH:0))
##   与游戏 main.gd / IsoProp 完全同一套公式，保证所见即所得。

const HW := 32.0
const HH := 16.0
const MAPW := 16
const MAPH := 16
const LAYOUT_PATH := "res://assets/layout.json"

# 民居屋顶层：游戏里墙体+屋顶两层精灵叠出完整民居，搭图场景也必须显示屋顶。
# 参数与 main.gd PROPS「民居屋顶」及 house_6x2.tscn 的 Roof 节点一致。
const HOUSE_ROOF := {"src": "res://assets/house6_roof.png", "msx": 0.38965, "mox": 559.0, "moy": 354.0, "yOff": -129.0}
const WALL_NAME := "民居墙体"
const ROOF_NAME := "民居屋顶"

# 地表 atlas 坐标 → 字符（草 g / 土路 p / 石 m / 菜畦 v）
const ATLAS_GRASS := [Vector2i(0,0), Vector2i(1,0), Vector2i(2,0), Vector2i(3,0), Vector2i(4,0), Vector2i(5,0)]
const ATLAS_STONE := [Vector2i(6,0), Vector2i(7,0)]
const ATLAS_DIRT  := [Vector2i(0,1), Vector2i(1,1)]
const ATLAS_FIELD := [Vector2i(2,1), Vector2i(3,1)]

# 内置默认地图（与 main.gd 的 ROWS 一致，仅用于"填充默认地表"）
const DEFAULT_ROWS := [
	"gggggggggggggggg", "gggggggggggggggg", "gggggggggggggggg", "gggggggggggggggg",
	"gggggggggggggggg", "gggggggggggggggg", "gggggggggggggggg", "gggggggggggggggg",
	"pppppppppppppppp",
	"gggggggggggggggg", "gggggggggggggggg", "gggggggggggggggg", "gggggggggggggggg",
	"gggggggggggggggg", 	"gggggggggggggggg", "gggggggggggggggg",
]
# 内置物件默认：name / 格x / 格y / msx / msy / mox / moy / yOff / multi / 贴图
const DEFAULT_PROPS := [
	{"name": "民居墙体", "x": 13, "y": 6,  "msx": 0.38965, "msy": 0.38965, "mox": 496.0, "moy": 550.0, "yOff": 0.0,   "multi": true,  "src": "res://assets/house6_base.png"},
	{"name": "巨石",     "x": 5,  "y": 7,  "msx": 0.22898, "msy": 0.22857, "mox": 278.0, "moy": 640.0, "yOff": 0.0,   "multi": true,  "src": "res://assets/rock2.png"},
	{"name": "古树",     "x": 1,  "y": 14, "msx": 0.65,    "msy": 0.65,    "mox": 81.5,  "moy": 215.0, "yOff": 0.0,   "multi": false, "src": "res://assets/tree.png"},
	{"name": "池塘",     "x": 15, "y": 12, "msx": 0.10180, "msy": 0.10180, "mox": 947.0, "moy": 942.0, "yOff": 0.0,   "multi": true,  "src": "res://assets/pond3.png"},
	{"name": "桌子",     "x": 9,  "y": 10, "msx": 1.0,     "msy": 1.0,     "mox": 26.0,  "moy": 34.8,  "yOff": 16.0,  "multi": false, "src": "res://assets/table.png"},
	{"name": "包子",     "x": 9,  "y": 10, "msx": 1.0,     "msy": 1.0,     "mox": 8.0,   "moy": 7.0,   "yOff": -4.5,  "multi": false, "src": "res://assets/baozi.png"},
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

@onready var _tiles: TileMapLayer = $GroundTiles
@onready var _props: Node2D = $Props


func _ready() -> void:
	if Engine.is_editor_hint():
		_ensure_tileset()
		_ensure_props()
		# 打开即见地图：地表一格都没有时自动铺一遍内置默认地图。
		# 用户刷地后 Ctrl+S 保存，格子数据会写进 tscn，下次打开非空就不会重铺。
		if _tiles != null and _tiles.get_used_cells().is_empty():
			do_fill_ground()


func _ensure_tileset() -> void:
	if _tiles == null:
		return
	if _tiles.tile_set == null:
		_tiles.tile_set = load("res://assets/ground_tileset.tres")
	_tiles.position = Vector2(-HW, -HH)   # 与游戏一致：等距 map 原点偏移半格


func _ensure_props() -> void:
	if _props == null:
		return
	# 节点不存在时才建（避免覆盖用户在编辑器里摆好的位置）
	if _props.get_child_count() == 0:
		_build_props_from(DEFAULT_PROPS)
	else:
		# 兼容旧场景：已存过物件但墙体还没屋顶层时补上（不改动用户摆好的位置）
		var wall := _props.get_node_or_null(WALL_NAME)
		if wall != null and wall.get_node_or_null("Roof") == null:
			_add_roof_to(wall)


func _build_props_from(list: Array) -> void:
	for d in list:
		var node := Node2D.new()
		node.name = String(d["name"])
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
		node.add_child(sp)
		_props.add_child(node)
		var root := get_tree().edited_scene_root if Engine.is_editor_hint() else null
		if root != null:
			node.owner = root
			sp.owner = root
		# 民居墙体补屋顶层（与游戏 house_6x2 预制体、--no-prefab 独立屋顶一致）
		if String(d["name"]) == WALL_NAME:
			_add_roof_to(node)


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
	wall.add_child(roof)
	var root := get_tree().edited_scene_root if Engine.is_editor_hint() else null
	if root != null:
		roof.owner = root


func do_reset_props() -> void:
	if _props == null:
		return
	for c in _props.get_children():
		c.queue_free()
	_build_props_from(DEFAULT_PROPS)
	print("[关卡] 物件已重置为默认位置")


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
				_:  atlas = ATLAS_GRASS[x % ATLAS_GRASS.size()]
			_tiles.set_cell(Vector2i(x, y), 0, atlas)
	print("[关卡] 地表已填充为内置默认地图")


func do_export() -> void:
	var data := {"rows": [], "props": []}
	# 地表：读 TileMap 每格 atlas → 字符
	for y in MAPH:
		var line := ""
		for x in MAPW:
			var atlas: Vector2i = _tiles.get_cell_atlas_coords(Vector2i(x, y))
			var ch := "g"
			if atlas in ATLAS_STONE: ch = "m"
			elif atlas in ATLAS_DIRT: ch = "p"
			elif atlas in ATLAS_FIELD: ch = "v"
			line += ch
		data["rows"].append(line)
	# 物件：节点位置 → 格 + xOff；精灵 y → yOff
	for node in _props.get_children():
		var sp: Sprite2D = node.get_node_or_null("Sprite")
		if sp == null:
			continue
		var p: Vector2 = node.position
		var gx := clampi(int(round((p.x / HW + p.y / HH) / 2.0)), 0, MAPW - 1)
		var gy := clampi(int(round((p.y / HH - p.x / HW) / 2.0)), 0, MAPH - 1)
		var cx := (gx - gy) * HW
		var cy := (gx + gy) * HH
		var d := _find_default(node.name)
		var multi: bool = false
		var moy := 0.0
		if d != null:
			multi = bool(d.get("multi", false))
			moy = float(d["moy"])
		var base_y := (HH if multi else 0.0) - moy * absf(sp.scale.y)
		var xoff := roundf((p.x - cx) * 10.0) / 10.0
		var yoff := roundf((sp.position.y - base_y) * 10.0) / 10.0
		data["props"].append({
			"name": node.name,
			"x": gx, "y": gy,
			"xOff": xoff,
			"yOff": yoff,
		})
		# 民居屋顶：与墙体同格同格内偏移，yOff 固定为内置值；
		# 这样 --no-prefab 回退模式下独立屋顶才跟着墙走，不留在原地
		if node.name == WALL_NAME:
			data["props"].append({
				"name": ROOF_NAME,
				"x": gx, "y": gy,
				"xOff": xoff,
				"yOff": float(HOUSE_ROOF["yOff"]),
			})
	var f := FileAccess.open(LAYOUT_PATH, FileAccess.WRITE)
	if f == null:
		push_error("无法写入 " + LAYOUT_PATH)
		return
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	print("[关卡] 布局已导出 → ", LAYOUT_PATH, "（", data["props"].size(), " 个物件）")


func _find_default(name: String) -> Dictionary:
	for d in DEFAULT_PROPS:
		if String(d.get("name", "")) == name:
			return d
	return {}

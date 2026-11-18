extends Node2D
## 青石镇 · 等距原型（Godot 版）
## 2:1 菱形瓦片 / 深度排序遮挡 / 格子碰撞 / WASD 四向走格 / 点击 BFS 寻路
## 素材：AI 生成的像素风建筑，作为深度实体（房屋）或地面贴片（广场、桥）贴入

# ---------------- 网格与尺寸 ----------------
const TW := 64
const TH := 32
const HW := 32.0
const HH := 16.0
const MAPW := 16
const MAPH := 16
const STEP := 0.20          # 每走一格耗时（秒）
const SPRITE_SCALE := 3.0   # 角色像素放大倍数

# 地图：g草地 p土路 m石板 v菜畦 t树 r石
const ROWS := [
	"gggggggggggggggg",
	"gggggggggggggggg",
	"gggggggggggggggg",
	"gggggggggggggggg",
	"gggggggggggggggg",
	"gggggggggggggggg",
	"gggggggggggggggg",
	"gggggggggggggggg",
	"pppppppppppppppp",
	"gggggggggggggggg",
	"gggggggggggggggg",
	"gggggggggggggggg",
	"gggggggggggggggg",
	"gggggggggggggggg",
	"gggggggggggggggg",
	"gggggggggggggggg"
]

# AI 像素素材地块（已清空：平台回归干净地表，等待新素材逐个加入）
#   depth  = 深度实体（房屋），footprint 全不可走，按地台南格做深度排序
#   ground = 地面贴片（广场 / 桥），画在地表之上，blocked 子矩形不可走（相对格）
var SCENES := []

# 独立物件：贴图底边对齐基准线，可挂碰撞
#   W = 显示宽度（逻辑像素），alignX = 底部顶点在图中的水平比例（抠图 tipX 输出）
#   fw/fh = footprint 占格（默认 1x1），锚点格 (x,y) 为 footprint 最南格
#   block = true 时 footprint 全部不可走；多格物件按建筑方式对齐（底边落在 footprint 南顶点）
#   fade / fadeAlpha = 是否参与“角色遮挡渐隐”，以及被遮挡时的透明度
var PROPS := [
	# 茅草民居（2×6，参考《大侠立志传》比例）：石基极矮、门贴地，墙高≈2.4 倍角色高
	#   锚点 (13,6)，footprint 覆盖 (8..13, 5..6)，长边与黄土路平行，位于路北侧
	#   解析映射：模板约束生图 + 实测——地面菱形宽 657px ↔ footprint 256px → msx=0.38965
	#   S 角(512,526) 对准 footprint 南顶点；墙顶前角 (512,193) → 墙高 333px*0.39 ≈ 130 逻辑px
	{"name": "民居墙体", "src": "res://assets/house6_base.png", "x": 13, "y": 6,
		"msx": 0.38965, "mox": 496.0, "moy": 550.0,
		"fw": 6, "fh": 2, "block": true, "solid": true,
		"hole": true, "fade": true, "fadeAlpha": 0.3},
	# 屋顶：由"墙体+屋顶"合成图剥离（gen_house6_roof.js），与墙体同画布同比例，
	#   底边轮廓=墙顶线 → msx 同墙体；檐口前角锚定墙顶前角 (961,566)canvas → (559,354)trim
	#   merged=true：预制体模式下屋顶已并入墙体预制体（scenes/props/house_6x2.tscn），
	#   本行只为数据驱动模式保留，不再单独实例化
	{"name": "民居屋顶", "src": "res://assets/house6_roof.png", "x": 13, "y": 6,
		"msx": 0.38965, "mox": 559.0, "moy": 354.0, "yOff": -129.0,
		"fw": 6, "fh": 2, "block": false, "fade": true, "fadeAlpha": 0.3,
		"hole": true, "merged": true},
	# 2×2 巨石（民居西侧，隔 1 格不重叠）：锚点 (5,7)，footprint (4..5, 6..7)
	#   红菱形模板约束生图，实测菱形宽 559px（AI 放大 1.75×，2:1 比例正确）→ msx=0.22898
	#   S 角(766,903) 对准 footprint 南顶点；石头本体比菱形略靠北（底部阴影落在菱形内）
	{"name": "巨石", "src": "res://assets/rock2.png", "x": 5, "y": 7,
		"msx": 0.22898, "msy": 0.22857, "mox": 278.0, "moy": 640.0,
		"fw": 2, "fh": 2, "block": true, "solid": true,
		"hole": true, "fade": true, "fadeAlpha": 0.3, "holeRadius": 34.0,
		"fadeGap": 1.0},
	# 古树（地图左下角）：锚点 (1,14)，1×1 占格
	#   树干底尖 (81.5,215) 对准锚点格中心；显示宽 104 逻辑px（1.6 格，树冠越界正常）
	#   fadeGap 1.0：1×1 深度跨度只有 1 格，默认 1.5 会导致树后贴格不触发渐隐
	{"name": "古树", "src": "res://assets/tree.png", "x": 1, "y": 14,
		"msx": 0.65, "msy": 0.65, "mox": 81.5, "moy": 215.0,
		"fw": 1, "fh": 1, "block": true,
		"hole": true, "fade": true, "fadeAlpha": 0.3, "holeRadius": 36.0,
		"fadeGap": 1.0},
	# 3×3 池塘（地图右下角，参考用户提供的等距池塘图）：锚点 (15,12)，footprint (13..15, 10..12)
	#   素材管线：参考图(JPEG) → Godot 转 PNG → gen_pond3.js（泛洪抠白底+最大连通域去水印+清晕
	#   + 陡菱形0.74纵向压缩到标准2:1 1886×943 + 裁剪）
	#   S 顶点 (947,942) 对准 footprint 南顶点；msx = 192/1886 = 0.10180
	#   地面贴片：block 不可走（角色无法踏入），参与动态分层（南侧站位不被盖），无遮挡渐隐
	{"name": "池塘", "src": "res://assets/pond3.png", "x": 15, "y": 12,
		"msx": 0.10180, "msy": 0.10180, "mox": 947.0, "moy": 942.0,
		"fw": 3, "fh": 3, "block": true},
	# 桌子（角色旁空地 (9,10)，1×1 精灵体）：桌面平整可摆放物品，占 1 格不可走
	#   素材：AI 生成国风等距像素桌 → gen_table.js（抠白底+降采样到显示宽 52px）
	#   锚点取底边中点（mox=26, moy=34.8）。关键：单格物件默认锚点落格心，但桌子是
	#   铺满一格的立体家具，桌腿必须落到格子南顶点（格心+HH=16px）才不浮空 → yOff=+16。
	#   solid 碰撞/红色占格线也以南顶点为底，与桌腿对齐。
	{"name": "桌子", "src": "res://assets/table.png", "x": 9, "y": 10,
		"msx": 1.0, "msy": 1.0, "mox": 26.0, "moy": 34.8, "yOff": 16.0,
		"fw": 1, "fh": 1, "block": true, "solid": true},
	# 可拾取物·包子（放在桌子上）：与桌子同格 (9,10)，yOff 把包子抬到桌面中心
	#   显示宽 16 逻辑px ≈ 1/4 格；锚点精灵中心（mox=8, moy=7）
	#   桌面顶面菱形中心（截图实测）在格心上方约 4.5px → yOff=-4.5。
	#   gen_table.js 的 yOffForTopItem 按满宽带算会偏低，只作参考；以截图量顶面中心为准。
	#   block=false：地面占格由桌子承担，包子只做桌面上的可拾取摆件
	#   label/prompt 由 IsoProp 生成白色小字；glow=true 靠近泛白光
	#   interact/item：F 拾取后物品入背包、从场景移除、红线刷新（桌子仍留原地）
	{"name": "包子", "src": "res://assets/baozi.png", "x": 9, "y": 10,
		"msx": 1.0, "msy": 1.0, "mox": 8.0, "moy": 7.0, "yOff": -4.5,
		"fw": 1, "fh": 1, "block": false, "draggable": true,
		"label": "包子", "prompt": "按 F 拾取", "glow": true,
		"labelScale": 0.6, "labelLift": -10.0,
		"interact": "pickup", "item": "baozi"},
]

# 预制体映射：物件名 → 场景（默认启用；--no-prefab 回退到运行时构建）
#   场景里已经摆好 Sprite2D（贴图/缩放/锚点）与 StaticBody2D 菱形碰撞，
#   数据表只负责"放在哪个格"；未登记的物件仍走原来的运行时构建路径
#   民居：墙体与屋顶合为一个预制体（两个 Sprite2D 子节点），占格与锚点不变
const PREFABS := {
	"民居墙体": preload("res://scenes/props/house_6x2.tscn"),
	"包子": preload("res://scenes/props/baozi.tscn"),
}
var use_prefabs := true

# 行囊界面（B 键开关）：独立场景，挂在 CanvasLayer 上
const INV_UI_SCENE := preload("res://scenes/ui/inventory_ui.tscn")

# 角色像素图（12×18，两帧走路）
const SPRITE_PAL := {
	"h": Color("2b2320"), "s": Color("e8c39a"), "e": Color("1a1410"),
	"r": Color("4a6f9e"), "R": Color("2f4d73"), "b": Color("8a5a2b"),
	"f": Color("3a2f26")
}
const FRAME_A := [
	"...hhhhhh...",
	"..hhhhhhhh..",
	"..hssssssh..",
	"..hsessesh..",
	"..hssssssh..",
	"...ssssss...",
	"...rrrrrr...",
	"..rrrrrrrr..",
	".srrrrrrrrs.",
	".srrRRRRrrs.",
	".srrRRRRrrs.",
	"..rrRRRRrr..",
	"..rbrrrrbr..",
	"..bbbbbbbb..",
	"..rrr..rrr..",
	"..rrr..rrr..",
	"..fff..fff..",
	"...f....f..."
]
const FRAME_B := [
	"...hhhhhh...",
	"..hhhhhhhh..",
	"..hssssssh..",
	"..hsessesh..",
	"..hssssssh..",
	"...ssssss...",
	"...rrrrrr...",
	"..rrrrrrrr..",
	".srrrrrrrrs.",
	".srrRRRRrrs.",
	".srrRRRRrrs.",
	"..rrRRRRrr..",
	"..rbrrrrbr..",
	"..bbbbbbbb..",
	"..rrrr.rrr..",
	"..rr....rr..",
	".ff......ff.",
	"............"
]


# ---------------- 通用绘制层 ----------------
class Layer extends Node2D:
	var host: Node
	var method: String = ""
	func _draw() -> void:
		host.call(method, self)


# ---------------- 状态 ----------------
var blocked: Array = []          # blocked[y][x] -> bool
var ground_layer: TileMapLayer
var plateau_layer: Layer
var entity_layer: Node2D
var props: Array = []            # 所有 IsoProp 节点（供遮挡渐隐遍历）
var player: Node2D
var player_sprite: Sprite2D
var frames: Array = []
var cam: Camera2D
var hud: Label
var debug_grid: Node2D            # 常驻网格层（物件增删后需 queue_redraw）
var inventory: Inventory
var inv_ui                      # inventory_ui 场景实例（CanvasLayer，动态调用）
var interact_target: IsoProp = null   # 当前可交互目标（最近的 interact 物件）
# 运行时拖拽（调位置用）：左键按住 draggable 物件拖动，松手落位。
#   只改节点 position，不改 data/PROPS → 重启即恢复原样；松手打印等效格坐标供写回数据表。
var drag_target: IsoProp = null
var drag_grab_offset: Vector2 = Vector2.ZERO
const DRAG_HIT_PAD := 5.0             # 命中外扩像素（包子精灵很小，便于点中）
const DRAG_Z := 50                    # 拖拽期间置顶 z，避免被桌子等物件盖住
const INTERACT_RANGE := 46.0         # 交互触发距离（约 1.4 格）
const NAME_REVEAL_TILES := 3         # 物件名显示范围（格）：角色走到 3 格内才显示
const ABSORB_TIME := 0.26            # 拾取动画：飞向角色的时长（秒）
const ABSORB_FADE := 0.12            # 拾取动画：到达后淡出的时长（秒）

var px: int = 9
var py: int = 8
var from_tile := Vector2i(9, 8)
var to_tile := Vector2i(9, 8)
var moving := false
var mt := 0.0
var path: Array = []


func _ready() -> void:
	# 调试参数：--at=x,y 指定出生格（用于验证遮挡渐隐）
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--at="):
			var v := a.substr(5).split(",")
			if v.size() == 2:
				px = int(v[0])
				py = int(v[1])
				from_tile = Vector2i(px, py)
				to_tile = from_tile
		if a == "--prefab":
			use_prefabs = true
		if a == "--no-prefab":
			use_prefabs = false
	for s in SCENES:
		s["tex"] = load(s["src"])
	for p in PROPS:
		p["tex"] = load(p["src"])
	_build_blocked()
	_build_ground()
	_build_entities()
	# 拖拽模拟（仅调试截图用）：--drag-to=像素x,像素y 把包子直接放到指定世界坐标
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--drag-to="):
			var v := a.substr(10).split(",")
			if v.size() == 2:
				for p in props:
					if p.data.get("draggable", false):
						p.position = Vector2(float(v[0]), float(v[1]))
						break
	_build_player()
	_build_camera()
	_build_hud()
	_build_inventory()
	# 截图辅助：--shot-pick 先拾取最近的可交互物再截图（验证消失后红线也消失）
	if "--shot-pick" in OS.get_cmdline_user_args():
		for p in props.duplicate():
			if String(p.data.get("interact", "")) == "pickup":
				_pick_up(p)
				break
	for a in OS.get_cmdline_user_args():
		if a == "--shot" or a.begins_with("--shot="):
			_capture()
	if "--shot-absorb" in OS.get_cmdline_user_args():
		_capture_absorb()
	if "--test" in OS.get_cmdline_user_args():
		_self_test()
	if "--fade-test" in OS.get_cmdline_user_args():
		_fade_test()
	if "--pick-test" in OS.get_cmdline_user_args():
		_pick_test()
	# 网格线常驻显示：白色瓦片格线 + 房子占格红线（用户要求）
	_build_debug_grid()
	if "--manifest" in OS.get_cmdline_user_args():
		_export_manifest()


# ---------------- 网格线（常驻） ----------------
## 叠画等距格线 + 每个物件的 footprint 菱形，用来核对"房子到底占了几格"
func _build_debug_grid() -> void:
	var g := Layer.new()
	g.name = "DebugGrid"
	g.host = self
	g.method = "_draw_debug_grid"
	g.z_index = 1000
	add_child(g)
	debug_grid = g


## 物件增删后重绘网格（否则拾取物消失后它的红线会留在画面上）
func _refresh_grid() -> void:
	if debug_grid != null and is_instance_valid(debug_grid):
		debug_grid.queue_redraw()


func _draw_debug_grid(ci: CanvasItem) -> void:
	# 所有瓦片的菱形轮廓
	for y in MAPH:
		for x in MAPW:
			var c := tile_center(x, y)
			var pts := PackedVector2Array([
				c + Vector2(0, -HH), c + Vector2(HW, 0), c + Vector2(0, HH), c + Vector2(-HW, 0),
				c + Vector2(0, -HH)
			])
			ci.draw_polyline(pts, Color(1, 1, 1, 0.16), 1.0)
	# 每个物件的 footprint 轮廓（红）
	for p in props:
		var d: Dictionary = p.data
		var fw := int(d.get("fw", 1))
		var fh := int(d.get("fh", 1))
		var ax := int(d["x"])
		var ay := int(d["y"])
		# 可拖拽物件按节点实际位置反算格，红线随拖动跟随（数据包坐标不变，重启恢复）
		if d.get("draggable", false):
			var g: Vector2i = screen_to_tile(p.position)
			ax = g.x
			ay = g.y
		var n := tile_center(ax - fw + 1, ay - fh + 1) + Vector2(0, -HH)
		var e := tile_center(ax, ay - fh + 1) + Vector2(HW, 0)
		var s := tile_center(ax, ay) + Vector2(0, HH)
		var w := tile_center(ax - fw + 1, ay) + Vector2(-HW, 0)
		ci.draw_polyline(PackedVector2Array([n, e, s, w, n]), Color(1, 0.3, 0.25, 0.95), 2.0)


# ---------------- 素材清单导出 ----------------
## 把 PROPS 全部参数导成与引擎无关的 JSON（换引擎/重建工程时按此表重新接入）
## 通用公式（任何平台）：显示宽 = 图片px宽 × (fw+fh) × 半格宽 ÷ 图内地基菱形px宽
##   单格物件（fw=fh=1）直接用 display_w / tile_w 的比例换算
func _export_manifest() -> void:
	var items: Array = []
	for p in PROPS:
		var tex: Texture2D = p["tex"]
		var pw := tex.get_width()
		var ph := tex.get_height()
		var fw: int = int(p.get("fw", 1))
		var fh: int = int(p.get("fh", 1))
		var d := {}
		d["file"] = String(p["src"]).replace("res://", "")
		d["px"] = [pw, ph]
		d["name"] = p.get("name", "")
		d["footprint"] = [fw, fh]
		d["anchor_tile"] = [int(p["x"]), int(p["y"])]
		d["anchor_note"] = "footprint 最南角格；footprint 向西北 (x-fw+1, y-fh+1) 展开"
		if p.has("msx"):
			# 解析映射模式（推荐）：贴图点 (mox,moy) 对准 footprint 南顶点，轴缩放 msx/msy
			d["mode"] = "mapped"
			d["msx"] = float(p["msx"])
			d["msy"] = float(p.get("msy", p["msx"]))
			d["anchor_px"] = [float(p.get("mox", 0.0)), float(p.get("moy", 0.0))]
			d["display_w"] = snappedf(pw * float(p["msx"]), 0.1)
			d["display_h"] = snappedf(ph * float(d["msy"]), 0.1)
		else:
			# 传统模式：等比缩放 + 底尖水平比例
			d["mode"] = "legacy"
			var dw_legacy: float = float(p["W"])
			d["align_bottom_x_ratio"] = float(p.get("alignX", 0.5))
			d["display_w"] = dw_legacy
			d["display_w_in_tiles"] = snappedf(dw_legacy / (float(HW) * 2.0), 0.001)
			d["display_h"] = snappedf(dw_legacy * float(ph) / float(pw), 0.1)
		d["y_offset"] = float(p.get("yOff", 0.0))
		d["x_offset"] = float(p.get("xOff", 0.0))
		d["blocks_walk"] = bool(p.get("block", false))
		d["has_physics_body"] = bool(p.get("solid", false))
		d["fades_when_occluded"] = bool(p.get("fade", false))
		d["fade_alpha"] = float(p.get("fadeAlpha", 0.42))
		items.append(d)
	var manifest := {}
	manifest["generated_by"] = "godot-game/main.gd -- --manifest"
	manifest["engine"] = "Godot 4.7.2"
	manifest["tile"] = {"w": HW * 2, "h": HH * 2, "half_w": HW, "half_h": HH}
	manifest["coordinate_system"] = "2:1 等轴菱形瓦片；屏幕 x 向右、y 向下；深度按 gx+gy 排序"
	manifest["notes"] = [
		"align_bottom_x_ratio = 贴图底边顶点在图片宽度上的水平比例（抠图工具 tipX 输出）",
		"display_w = 当 tile.w=64 时的显示宽度（逻辑像素）；换平台按 display_w_in_tiles * 你的 tile.w 换算",
		"双层建筑：基座与屋顶 anchor_tile 相同，屋顶靠 y_offset 抬到屋檐高度，屋顶不参与阻挡",
		"所有 PNG 已带 alpha 通道，白底与水印已清除"
	]
	manifest["items"] = items
	var f := FileAccess.open("res://assets/manifest.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(manifest, "  "))
		f.close()
		print("MANIFEST saved assets/manifest.json items=", items.size())
	else:
		print("MANIFEST FAILED")
	get_tree().quit(0)


# ---------------- 遮挡渐隐判定测试 ----------------
## 断言：站在建筑正面不渐隐，站在建筑背面才渐隐，离远了不渐隐
func _fade_test() -> void:
	var fails := 0
	for p in props:
		if not p.data.get("fade", false):
			continue
		var fw := int(p.data.get("fw", 1))
		var fh := int(p.data.get("fh", 1))
		if fw * fh <= 1:
			continue   # 只看建筑
		var ax := int(p.data["x"])
		var ay := int(p.data["y"])
		var front := tile_center(ax, ay + 1)               # 正前方一格
		var back := tile_center(ax - fw + 1, ay - fh)      # 背面一格
		var far := tile_center(0, 15)

		var b_front: bool = p.is_blocking_view(front)
		var b_back: bool = p.is_blocking_view(back)
		var b_far: bool = p.is_blocking_view(far)

		if b_front:
			print("FAIL 正面误判渐隐 ", p.name, " @", ax, ",", ay)
			fails += 1
		if not b_back:
			print("FAIL 背面未渐隐 ", p.name, " @", ax, ",", ay)
			fails += 1
		if b_far:
			print("FAIL 远处误判渐隐 ", p.name)
			fails += 1
		print("  ", p.name, " 正面=", b_front, " 背面=", b_back, " 远处=", b_far)
	print("FADETEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


# ---------------- 自检 ----------------
func _self_test() -> void:
	var fails := 0
	# 1) 房屋 footprint 全部不可走
	for s in SCENES:
		if s["kind"] != "depth":
			continue
		for yy in s["h"]:
			for xx in s["w"]:
				if walkable(int(s["x"]) + xx, int(s["y"]) + yy):
					print("FAIL 房屋内可走 ", int(s["x"]) + xx, ",", int(s["y"]) + yy)
					fails += 1
	# 2) 物件 footprint 全部不可走
	for p in PROPS:
		if not p.get("block", true):
			continue
		var fw: int = p.get("fw", 1)
		var fh: int = p.get("fh", 1)
		for yy in fh:
			for xx in fw:
				var tx: int = int(p["x"]) - fw + 1 + xx
				var ty: int = int(p["y"]) - fh + 1 + yy
				if walkable(tx, ty):
					print("FAIL 物件内可走 ", tx, ",", ty)
					fails += 1
	# 3) 出生点可达若干目标，且路径不穿障碍
	var targets := [Vector2i(1, 1), Vector2i(15, 1), Vector2i(2, 14), Vector2i(14, 14), Vector2i(9, 12)]
	for t in targets:
		var p := _find_path(Vector2i(px, py), t)
		if p.is_empty():
			print("FAIL 不可达 ", t)
			fails += 1
			continue
		var c := Vector2i(px, py)
		for step in p:
			if not walkable(step.x, step.y):
				print("FAIL 路径穿障碍 ", c, " -> ", step)
				fails += 1
			c = step
	# 4) 障碍格寻路必须失败
	# 4) 障碍格寻路必须失败（从数据表动态取点，场景怎么改都自动适配）
	for p in PROPS:
		if not p.get("block", false):
			continue
		var t := Vector2i(int(p["x"]), int(p["y"]))
		if not _find_path(Vector2i(px, py), t).is_empty():
			print("FAIL 竟可进入障碍 ", t)
			fails += 1
	print("SELFTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


# ---------------- 坐标换算 ----------------
func iso_x(gx: float, gy: float) -> float:
	return (gx - gy) * HW


func iso_y(gx: float, gy: float) -> float:
	return (gx + gy) * HH


func tile_center(tx: int, ty: int) -> Vector2:
	return Vector2(iso_x(tx, ty), iso_y(tx, ty))


func screen_to_tile(p: Vector2) -> Vector2i:
	var gx := (p.x / HW + p.y / HH) / 2.0
	var gy := (p.y / HH - p.x / HW) / 2.0
	return Vector2i(int(floor(gx)), int(floor(gy)))


# ---------------- 碰撞 ----------------
func _build_blocked() -> void:
	for y in MAPH:
		var row: Array = []
		var line: String = ROWS[y]
		for x in MAPW:
			row.append("trv".contains(line.substr(x, 1)))
		blocked.append(row)
	for s in SCENES:
		var sx: int = s["x"]
		var sy: int = s["y"]
		if s["kind"] == "depth":
			for yy in s["h"]:
				for xx in s["w"]:
					blocked[sy + yy][sx + xx] = true
		else:
			var spec: String = s["blocked"]
			if spec == "":
				continue
			for part in spec.split(";", false):
				var n: PackedStringArray = part.split(",")
				if n.size() < 4:
					continue
				var bx := int(n[0])
				var by := int(n[1])
				var bw := int(n[2])
				var bh := int(n[3])
				for yy2 in bh:
					for xx2 in bw:
						var tx := sx + bx + xx2
						var ty := sy + by + yy2
						if tx >= 0 and ty >= 0 and tx < MAPW and ty < MAPH:
							blocked[ty][tx] = true
	# 独立物件占格（footprint = 锚点格向北/西扩展 fw×fh）
	for p in PROPS:
		if not p.get("block", true):
			continue
		var fw: int = p.get("fw", 1)
		var fh: int = p.get("fh", 1)
		for yy in fh:
			for xx in fw:
				var ptx: int = int(p["x"]) - fw + 1 + xx
				var pty: int = int(p["y"]) - fh + 1 + yy
				if ptx >= 0 and pty >= 0 and ptx < MAPW and pty < MAPH:
					blocked[pty][ptx] = true


func walkable(tx: int, ty: int) -> bool:
	if tx < 0 or ty < 0 or tx >= MAPW or ty >= MAPH:
		return false
	return not blocked[ty][tx]


# ---------------- 地表 ----------------
# 地面瓦片图集（assets/tiles_ground.png，由 tools/gen_tileset.js 生成）
const GRASS_TILES := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)]
const STONE_TILES := [Vector2i(6, 0), Vector2i(7, 0)]
const DIRT_TILES := [Vector2i(0, 1), Vector2i(1, 1)]
const FIELD_TILES := [Vector2i(2, 1), Vector2i(3, 1)]


func _build_ground() -> void:
	# 台地侧面（土层、分层线、草皮垂边）保留程序化绘制，垫在瓦片下方
	plateau_layer = Layer.new()
	plateau_layer.name = "Plateau"
	plateau_layer.host = self
	plateau_layer.method = "_draw_plateau"
	plateau_layer.z_index = -30
	add_child(plateau_layer)

	# 顶面瓦片：真正的 TileMapLayer（等距 DIAMOND_DOWN 布局）
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = Vector2i(TW, TH)
	var src := TileSetAtlasSource.new()
	src.texture = load("res://assets/tiles_ground.png")
	src.texture_region_size = Vector2i(TW, TH)
	for t in GRASS_TILES + STONE_TILES + DIRT_TILES + FIELD_TILES:
		src.create_tile(t)
	ts.add_source(src, 0)

	ground_layer = TileMapLayer.new()
	ground_layer.name = "GroundTiles"
	ground_layer.tile_set = ts
	# Godot 等距 tile 的 map 原点在图集中心，偏移半个瓦片使其与 iso_x/iso_y 对齐
	ground_layer.position = Vector2(-HW, -HH)
	ground_layer.z_index = -20
	add_child(ground_layer)
	_fill_ground_tiles()


func _pick_tile(list: Array, x: int, y: int, seed: int) -> Vector2i:
	return list[int(_hash(x, y, seed) * float(list.size())) % list.size()]


func _fill_ground_tiles() -> void:
	for y in MAPH:
		for x in MAPW:
			var ch: String = ROWS[y].substr(x, 1)
			var atlas: Vector2i
			match ch:
				"m":
					atlas = _pick_tile(STONE_TILES, x, y, 3)
				"p":
					atlas = _pick_tile(DIRT_TILES, x, y, 5)
				"v":
					atlas = _pick_tile(FIELD_TILES, x, y, 9)
				_:
					# 草地（含树 t / 石 r 的格子：树下仍是草皮）
					atlas = _pick_tile(GRASS_TILES, x, y, 7)
			ground_layer.set_cell(Vector2i(x, y), 0, atlas)


func _draw_ground(ci: CanvasItem) -> void:
	# 兼容旧调用点：现在只有台地侧面（瓦片由 TileMapLayer 负责）
	_draw_plateau(ci)


## 台地侧面（地图悬浮感）
func _draw_plateau(ci: CanvasItem) -> void:
	var deep := 86.0
	# 边界取地图菱形的真实角点：西角西顶点 / 南角南底尖(+HH 才与瓦片外轮廓重合) / 东角东顶点
	var a := Vector2(iso_x(0, MAPH - 1) - HW, iso_y(0, MAPH - 1))
	var b := Vector2(iso_x(MAPW - 1, MAPH - 1), iso_y(MAPW - 1, MAPH - 1) + HH)
	var e := Vector2(iso_x(MAPW - 1, 0) + HW, iso_y(MAPW - 1, 0))
	# 左（西南）侧面：背光暗
	ci.draw_colored_polygon(PackedVector2Array([a, b, b + Vector2(0, deep), a + Vector2(0, deep)]),
		Color("4a3c28"))
	# 右（东南）侧面：受光亮
	ci.draw_colored_polygon(PackedVector2Array([b, e, e + Vector2(0, deep), b + Vector2(0, deep)]),
		Color("6b5638"))
	# 土层分层线
	for i in range(1, 5):
		var yoff := deep * float(i) / 5.0
		ci.draw_line(a + Vector2(0, yoff), b + Vector2(0, yoff), Color(0, 0, 0, 0.16), 1.0)
		ci.draw_line(b + Vector2(0, yoff), e + Vector2(0, yoff), Color(0, 0, 0, 0.12), 1.0)
	# 草皮包边：草色从顶面垂下包住侧面顶部（替代旧的深色描边线，避免边缘发黑）
	var grass := 6.0
	ci.draw_colored_polygon(PackedVector2Array([a, b, b + Vector2(0, grass), a + Vector2(0, grass)]),
		Color("4c672d"))
	ci.draw_colored_polygon(PackedVector2Array([b, e, e + Vector2(0, grass), b + Vector2(0, grass)]),
		Color("587a37"))


func _tile_color(ch: String, x: int, y: int) -> Color:
	var n := _hash(x, y, 7) * 0.06 - 0.03
	match ch:
		"m":
			return Color(0.545 + n, 0.545 + n, 0.510 + n)
		"p":
			return Color(0.545 + n, 0.445 + n, 0.310 + n)
		"v":
			return Color(0.345 + n, 0.255 + n, 0.180 + n)
		_:
			return Color(0.360 + n, 0.490 + n, 0.275 + n)


func _draw_tile(ci: CanvasItem, x: int, y: int) -> void:
	var ch: String = ROWS[y].substr(x, 1)
	var c := tile_center(x, y)
	var base := _tile_color(ch, x, y)
	var pts := PackedVector2Array([
		c + Vector2(0, -HH), c + Vector2(HW, 0), c + Vector2(0, HH), c + Vector2(-HW, 0)
	])
	ci.draw_colored_polygon(pts, base)
	if ch == "m":
		# 石板缝
		ci.draw_line(c + Vector2(-HW * 0.5, -HH * 0.5), c + Vector2(HW * 0.1, HH * 0.1),
			base.darkened(0.18), 1.0)
	elif ch == "v":
		# 菜畦：三行菜苗
		for i in range(-1, 2):
			ci.draw_rect(Rect2(c + Vector2(-10 + i * 2, i * 4 - 2), Vector2(20, 2)),
				Color("4e7a33").darkened(_hash(x, y, i + 3) * 0.25))
	elif ch == "t" or ch == "r":
		pass
	else:
		# 草地噪点
		for i in 3:
			var ox := (_hash(x, y, i) - 0.5) * (HW * 1.2)
			var oy := (_hash(x, y, i + 11) - 0.5) * (HH * 1.2)
			var p := c + Vector2(ox, oy)
			var col := base.lightened(0.10) if i % 2 == 0 else base.darkened(0.10)
			ci.draw_rect(Rect2(p, Vector2(2, 2)), col)


func _hash(x: int, y: int, s: int) -> float:
	var h := (x * 374761393 + y * 668265263 + s * 144665) & 0x7fffffff
	h = (h ^ (h >> 13)) * 1274126177 & 0x7fffffff
	return float(h % 1000) / 1000.0


# ---------------- 实体层 ----------------
func _build_entities() -> void:
	entity_layer = Node2D.new()
	entity_layer.name = "Entities"
	entity_layer.y_sort_enabled = true
	add_child(entity_layer)

	for s in SCENES:
		s["tex"] = load(s["src"])

	# 树、石（地图点景，也走深度排序）
	for y in MAPH:
		for x in MAPW:
			var ch: String = ROWS[y].substr(x, 1)
			if ch != "t" and ch != "r":
				continue
			var node := Layer.new()
			node.host = self
			node.method = "_draw_tree" if ch == "t" else "_draw_rock"
			node.position = tile_center(x, y)
			node.set_meta("seed", x * 31 + y * 17)
			entity_layer.add_child(node)

	# 房屋（SCENES.depth）：统一走 IsoProp，数据里的 w/h 归一成 fw/fh
	for s in SCENES:
		if s["kind"] != "depth":
			continue
		var d: Dictionary = s.duplicate()
		d["fw"] = int(s["w"])
		d["fh"] = int(s["h"])
		d["fade"] = true
		d["fadeAlpha"] = 0.34
		_spawn_prop(d, int(s["x"]) + int(s["w"]) - 1, int(s["y"]) + int(s["h"]) - 1)

	# 独立物件：底边对齐基准线，按锚点格（footprint 最南格）做深度排序
	for p in PROPS:
		# 合体预制体模式下，已并入其它物件的部件（如民居屋顶）不再单独实例化
		if use_prefabs and p.get("merged", false):
			continue
		_spawn_prop(p, int(p["x"]), int(p["y"]))


## 实例化一个独立物件到实体层（数据驱动 → 节点）
func _spawn_prop(d: Dictionary, ax: int, ay: int) -> void:
	var node: IsoProp
	var pname := str(d.get("name", ""))
	if use_prefabs and PREFABS.has(pname):
		node = PREFABS[pname].instantiate()
		print("[prefab] %s → 实例化场景" % pname)
	else:
		node = IsoProp.new()
	node.name = "%s_%d_%d" % [d.get("name", "prop"), ax, ay]
	node.position = tile_center(ax, ay)
	node.setup(d, Vector2i(ax, ay))
	entity_layer.add_child(node)
	props.append(node)


func _draw_tree(ci: CanvasItem) -> void:
	var seed: int = ci.get_meta("seed", 0)
	var sway := (_hash(seed, 3, 1) - 0.5) * 3.0
	# 影子
	ci.draw_colored_polygon(_ellipse(Vector2(0, 0), 11, 5), Color(0, 0, 0, 0.18))
	# 树干
	ci.draw_rect(Rect2(Vector2(-2, -18), Vector2(4, 18)), Color("5a4227"))
	# 树冠三层
	var blobs := [
		[Vector2(0, -34), 15.0, Color("2f4a24")],
		[Vector2(-6 + sway, -40), 12.0, Color("3a5a2b")],
		[Vector2(6 + sway, -42), 12.0, Color("446830")],
		[Vector2(0 + sway, -48), 10.0, Color("527a37")]
	]
	for b in blobs:
		ci.draw_colored_polygon(_ellipse(b[0], b[1], b[1] * 0.78), b[2])


func _draw_rock(ci: CanvasItem) -> void:
	ci.draw_colored_polygon(_ellipse(Vector2(0, 0), 10, 4), Color(0, 0, 0, 0.18))
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(-9, 0), Vector2(-6, -7), Vector2(0, -10), Vector2(7, -6), Vector2(9, 0)
	]), Color("7b7b74"))
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(-6, -7), Vector2(0, -10), Vector2(7, -6), Vector2(0, -4)
	]), Color("9a9a90"))


func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 12:
		var a := TAU * float(i) / 12.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


# ---------------- 角色 ----------------
func _build_player() -> void:
	frames = [_make_tex(FRAME_A), _make_tex(FRAME_B)]
	player = Node2D.new()
	player.name = "Player"
	player.position = tile_center(px, py)
	player_sprite = Sprite2D.new()
	player_sprite.texture = frames[0]
	player_sprite.centered = false
	var w: float = 12.0 * SPRITE_SCALE
	var h: float = 18.0 * SPRITE_SCALE
	player_sprite.scale = Vector2(SPRITE_SCALE, SPRITE_SCALE)
	player_sprite.position = Vector2(-w * 0.5, -h)
	player.add_child(player_sprite)
	# 影子
	var shadow := Layer.new()
	shadow.host = self
	shadow.method = "_draw_shadow"
	shadow.z_index = -1
	player.add_child(shadow)
	entity_layer.add_child(player)


func _draw_shadow(ci: CanvasItem) -> void:
	ci.draw_colored_polygon(_ellipse(Vector2(0, 0), 8.0, 3.4), Color(0, 0, 0, 0.22))


func _make_tex(art: Array) -> ImageTexture:
	var w: int = (art[0] as String).length()
	var h: int = art.size()
	var data := PackedByteArray()
	data.resize(w * h * 4)
	for y in h:
		var line: String = art[y]
		for x in w:
			var k := line.substr(x, 1)
			if not SPRITE_PAL.has(k):
				continue
			var c: Color = SPRITE_PAL[k]
			var i := (y * w + x) * 4
			data[i] = int(c.r8)
			data[i + 1] = int(c.g8)
			data[i + 2] = int(c.b8)
			data[i + 3] = 255
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
	return ImageTexture.create_from_image(img)


# ---------------- 相机与界面 ----------------
func _build_camera() -> void:
	cam = Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 9.0
	add_child(cam)
	cam.make_current()
	cam.position = player.position


func _build_hud() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 10
	add_child(cl)
	hud = Label.new()
	hud.text = "WASD / ↑↓←→ 移动    左键点地寻路    左键按住包子拖动(临时)    B 行囊    F 拾取    走到房屋与树木背后会自动半透明"
	hud.position = Vector2(6, 2)
	hud.add_theme_font_size_override("font_size", 9)
	hud.add_theme_color_override("font_color", Color("f2e6c8"))
	hud.add_theme_color_override("font_outline_color", Color("181a12"))
	hud.add_theme_constant_override("outline_size", 3)
	cl.add_child(hud)

	# 地块名
	for s in SCENES:
		var lb := Label.new()
		lb.text = s["name"]
		lb.add_theme_font_size_override("font_size", 8)
		lb.add_theme_color_override("font_color", Color("2a2118"))
		lb.add_theme_color_override("font_outline_color", Color("efe4c4"))
		lb.add_theme_constant_override("outline_size", 3)
		var pos := tile_center(s["x"] + s["w"] / 2, s["y"])
		lb.position = pos + Vector2(-16, -6)
		lb.z_index = 100
		add_child(lb)


# ---------------- 输入与移动 ----------------
## 行囊：数据在 Inventory，界面是独立场景（scenes/ui/inventory_ui.tscn）
##   原型阶段的起始物品，用来验证格子布局、堆叠数字与点击说明
func _build_inventory() -> void:
	inventory = Inventory.new(20)
	inventory.add("stone_piece", 3)
	inventory.add("herb", 2)
	inventory.add("dry_ration", 1)
	inventory.add("copper_coin", 5)
	inventory.add("old_letter", 1)
	inv_ui = INV_UI_SCENE.instantiate()
	inv_ui.inventory = inventory
	add_child(inv_ui)
	# --bag：开局即打开（截图验证界面用）
	if "--bag" in OS.get_cmdline_user_args():
		inv_ui.set_open(true)


func _dir_from_keys() -> Vector2i:
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		return Vector2i(0, -1)
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		return Vector2i(0, 1)
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		return Vector2i(-1, 0)
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		return Vector2i(1, 0)
	return Vector2i.ZERO


func _unhandled_input(event: InputEvent) -> void:
	# 行囊开关：B 打开/关闭，Esc 关闭（界面打开时不再响应点地寻路）
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_B:
			if inv_ui != null:
				inv_ui.toggle()
				path.clear()
				get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and inv_ui != null and inv_ui.is_open():
			inv_ui.set_open(false)
			get_viewport().set_input_as_handled()
			return
		# F：拾取当前交互目标
		if event.keycode == KEY_F and interact_target != null:
			_pick_up(interact_target)
			get_viewport().set_input_as_handled()
			return
	if inv_ui != null and inv_ui.is_open():
		return
	if event is InputEventMouseMotion and drag_target != null:
		# 拖拽中：物件跟随鼠标（保持抓取时的相对偏移），红线同步跟随
		drag_target.position = get_global_mouse_position() + drag_grab_offset
		_refresh_grid()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var mp := get_global_mouse_position()
			var hit := _prop_at_point(mp)
			if hit != null:
				# 点中可拖拽物件 → 开始拖拽（不再寻路）
				drag_target = hit
				drag_grab_offset = hit.position - mp
				hit.z_index = DRAG_Z
				path.clear()
				get_viewport().set_input_as_handled()
				return
			# 点空地 → 寻路（原逻辑）
			var t := screen_to_tile(mp)
			path = _find_path(Vector2i(px, py), t)
		elif drag_target != null:
			# 松手 → 落位
			_end_drag()
			get_viewport().set_input_as_handled()
			return


## 命中检测：鼠标点落在哪个可拖拽物件的精灵矩形内（含外扩）
func _prop_at_point(mp: Vector2) -> IsoProp:
	for p in props:
		if not p.data.get("draggable", false):
			continue
		var r: Rect2 = p.screen_rect().grow(DRAG_HIT_PAD)
		if r.has_point(mp):
			return p
	return null


## 结束拖拽：恢复层级，打印等效坐标（格 + 精灵偏移），供写回数据表固化
func _end_drag() -> void:
	if drag_target == null:
		return
	var p := drag_target
	p.z_index = 0
	_refresh_grid()   # 红线落到新格
	# 节点位置反算：格 = screen_to_tile(pos)；精灵偏移 = pos - 格心 - 原 xOff/yOff 基准
	var g: Vector2i = screen_to_tile(p.position)
	var center := tile_center(g.x, g.y)
	var dx := p.position.x - center.x
	var dy := p.position.y - center.y
	print("[DRAG] %s 落位 pos=(%.1f,%.1f) 格=(%d,%d) 格心偏移=(%.1f,%.1f)"
		% [p.data.get("name", "?"), p.position.x, p.position.y, g.x, g.y, dx, dy])
	drag_target = null


func _find_path(from: Vector2i, to: Vector2i) -> Array:
	if not walkable(to.x, to.y):
		return []
	var seen := {from: true}
	var prev := {}
	var q: Array = [from]
	while not q.is_empty():
		var cur: Vector2i = q.pop_front()
		if cur == to:
			break
		for d in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
			var nxt: Vector2i = cur + d
			if seen.has(nxt) or not walkable(nxt.x, nxt.y):
				continue
			seen[nxt] = true
			prev[nxt] = cur
			q.append(nxt)
	if not seen.has(to):
		return []
	var out: Array = []
	var c := to
	while c != from:
		out.push_front(c)
		c = prev[c]
	return out


func _try_step(d: Vector2i) -> void:
	if d == Vector2i.ZERO:
		return
	var nx := px + d.x
	var ny := py + d.y
	if not walkable(nx, ny):
		return
	from_tile = Vector2i(px, py)
	to_tile = Vector2i(nx, ny)
	moving = true
	mt = 0.0


func _process(delta: float) -> void:
	if moving:
		mt += delta / STEP
		if mt >= 1.0:
			mt = 0.0
			moving = false
			px = to_tile.x
			py = to_tile.y
			from_tile = to_tile
			_update_player_pos(0.0)
			player_sprite.texture = frames[0]
		else:
			_update_player_pos(mt)
			player_sprite.texture = frames[1] if int(mt * 4.0) % 2 == 1 else frames[0]
	else:
		# 行囊打开时冻结移动输入（正在走的那一步会走完，不会卡在半格）
		if inv_ui != null and inv_ui.is_open():
			path.clear()
		else:
			var d := _dir_from_keys()
			if d != Vector2i.ZERO:
				path.clear()
				_try_step(d)
			elif not path.is_empty():
				var nxt: Vector2i = path.pop_front()
				_try_step(nxt - Vector2i(px, py))
	_update_occlusion()
	_update_interact()
	_update_name_labels()
	cam.position = player.position


## 交互目标：距角色最近、在触发距离内的 interact 物件；切换时更新泛光与提示显隐
func _update_interact() -> void:
	var best: IsoProp = null
	var best_d := 1e9
	for p in props:
		if not p.data.has("interact"):
			continue
		var dist: float = p.position.distance_to(player.position)
		if dist <= INTERACT_RANGE and dist < best_d:
			best_d = dist
			best = p
	if best == interact_target:
		return
	if interact_target != null:
		interact_target.set_glow(0.0)
		interact_target.set_prompt(false)
	interact_target = best
	if interact_target != null:
		interact_target.set_glow(1.0)
		interact_target.set_prompt(true)


## 物件名显示：角色走到 3 格内才显现（切比雪夫格距，斜向也算 1 格）
func _update_name_labels() -> void:
	for p in props:
		if p.name_label == null:
			continue
		var dx: int = abs(int(p.data.get("x", 0)) - px)
		var dy: int = abs(int(p.data.get("y", 0)) - py)
		p.set_name_visible(maxi(dx, dy) <= NAME_REVEAL_TILES)


## 拾取：物品入背包，物件从场景移除
func _pick_up(p: IsoProp) -> void:
	var item := String(p.data.get("item", ""))
	if item != "":
		inventory.add(item, 1)
	var fw: int = int(p.data.get("fw", 1))
	var fh: int = int(p.data.get("fh", 1))
	var ax: int = int(p.data.get("x", -1))
	var ay: int = int(p.data.get("y", -1))
	if interact_target == p:
		interact_target = null
	props.erase(p)           # 先从列表移除，重算占格时不再计入被拾取的物件
	# 重算 footprint 每格：按地表 + 剩余 block 物件判定。
	# 桌上包子与桌子同格且包子 block=false，拾取后该格仍由桌子占据（不会误解锁）
	for yy in fh:
		for xx in fw:
			var tx := ax - fw + 1 + xx
			var ty := ay - fh + 1 + yy
			if tx >= 0 and ty >= 0 and tx < MAPW and ty < MAPH:
				blocked[ty][tx] = _cell_has_blocker(tx, ty)
	_refresh_grid()          # 物件已移除：同步清掉它的红色占格线
	_play_absorb(p)          # 包子飞向角色、缩小淡出后自行消失


## 某格是否应阻挡：地表字符(tr/v) 或任一剩余 block 物件的 footprint 覆盖此格
func _cell_has_blocker(tx: int, ty: int) -> bool:
	if "trv".contains(ROWS[ty].substr(tx, 1)):
		return true
	for q in props:
		if not q.data.get("block", false):
			continue
		var qfw: int = int(q.data.get("fw", 1))
		var qfh: int = int(q.data.get("fh", 1))
		for yy in qfh:
			for xx in qfw:
				if int(q.data.get("x")) - qfw + 1 + xx == tx and int(q.data.get("y")) - qfh + 1 + yy == ty:
					return true
	return false


## 拾取动画：物件脱离场景列表后吸附到角色身上（位移+缩小），到达后淡出并移除
func _play_absorb(p: IsoProp) -> void:
	if p == null or not is_instance_valid(p):
		return
	p.set_glow(0.0)
	p.set_prompt(false)
	p.set_name_visible(false)
	# 吸附点：角色躯干位置（角色锚点在脚下，包子精灵自锚点向上绘制）
	var dst: Vector2 = player.position + Vector2(0.0, -5.0)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(p, "position", dst, ABSORB_TIME)
	tw.parallel().tween_property(p, "scale", Vector2(0.55, 0.55), ABSORB_TIME)
	tw.tween_property(p, "modulate:a", 0.0, ABSORB_FADE)
	tw.tween_callback(p.queue_free)


## 拾取流程自检：靠近包子 → 成为交互目标 + 提示显示 → 拾取 → 入包、占格解锁、
## 吸附动画结束后物件移除；名字只在 3 格内显示
## 用法: godot --headless --path . -- --pick-test
func _pick_test() -> void:
	var fails := 0
	var target: IsoProp = null
	for p in props:
		if String(p.data.get("interact", "")) == "pickup":
			target = p
	if target == null:
		fails += 1
		print("PICKTEST FAIL 找不到可拾取物")
	else:
		var bx: int = int(target.data.get("x", -1))
		var by: int = int(target.data.get("y", -1))
		# 名字距离：远处隐藏、3 格内显示
		var orig_px := px
		var orig_py := py
		px = bx + NAME_REVEAL_TILES + 1
		py = by
		_update_name_labels()
		if target.name_label != null and target.name_label.visible:
			fails += 1
			print("PICKTEST FAIL 名字超出 3 格仍显示")
		px = bx + NAME_REVEAL_TILES
		py = by
		_update_name_labels()
		if target.name_label == null or not target.name_label.visible:
			fails += 1
			print("PICKTEST FAIL 名字在 3 格内未显示")
		px = orig_px
		py = orig_py
		# 站到包子南侧相邻位（+22px，1 格=16px）
		player.position = target.position + Vector2(0, 22.0)
		_update_interact()
		if interact_target != target:
			fails += 1
			print("PICKTEST FAIL 未成为交互目标")
		if target.prompt_label == null or not target.prompt_label.visible:
			fails += 1
			print("PICKTEST FAIL 提示未显示")
		var before := inventory.count_of("baozi")
		_pick_up(target)
		if inventory.count_of("baozi") != before + 1:
			fails += 1
			print("PICKTEST FAIL 物品未入包")
		# 桌上包子 block=false，占格由桌子承担：拾取后该格仍被桌子阻挡（不可走）
		if walkable(bx, by):
			fails += 1
			print("PICKTEST FAIL 拾取包子后桌子占格被误解锁")
		var table_alive := false
		for q in props:
			if q.data.get("name", "") == "桌子":
				table_alive = true
		if not table_alive:
			fails += 1
			print("PICKTEST FAIL 拾取包子后桌子被误删")
		if interact_target != null:
			fails += 1
			print("PICKTEST FAIL 目标未清空")
		if target in props:
			fails += 1
			print("PICKTEST FAIL 物件未从场景列表移除")
		# 吸附动画期间物件仍在场上（有位移），动画结束后才移除
		var start_pos: Vector2 = target.position
		var waited := 0.0
		var moved := false
		while is_instance_valid(target) and waited < 1.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
			if is_instance_valid(target) and target.position.distance_to(start_pos) > 1.0:
				moved = true
		if not moved:
			fails += 1
			print("PICKTEST FAIL 拾取时物件没有吸附位移")
		if is_instance_valid(target):
			fails += 1
			print("PICKTEST FAIL 吸附动画结束后物件未消失")
	print("PICKTEST fails=", fails)
	get_tree().quit()


## 每帧刷新：被建筑/树木挡住时，物件自己渐隐
func _update_occlusion() -> void:
	for p in props:
		p.set_occluded(p.is_blocking_view(player.position), player.position)
	_update_player_layering()


## 宽建筑深度修正：角色与实体基座屏幕重叠时按逐格深度动态调 z，
## 避免"站在房子侧前方却被房子盖住"（y-sort 单锚点的固有缺陷）
func _update_player_layering() -> void:
	var z := 0
	for p in props:
		if not p.data.get("block", false):
			continue
		var l: int = p.player_layer(player.position)
		if l == 1:
			z = maxi(z, 1)
		elif l == -1:
			z = mini(z, -1)
	player.z_index = z


func _update_player_pos(t: float) -> void:
	var gx := lerpf(float(from_tile.x), float(to_tile.x), t)
	var gy := lerpf(float(from_tile.y), float(to_tile.y), t)
	player.position = Vector2(iso_x(gx, gy), iso_y(gx, gy))


# ---------------- 截图 ----------------
func _capture() -> void:
	# --shot=full：拉远相机俯瞰整张地图（验证物件落位用）；默认跟角色视角
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot=full"):
			cam.zoom = Vector2(0.42, 0.42)
			cam.position_smoothing_enabled = false
			cam.position = Vector2(0, (MAPW + MAPH) * HH * 0.5)
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://render")
	var err := img.save_png("res://render/game.png")
	print("CAPTURE err=", err, " size=", img.get_width(), "x", img.get_height())
	get_tree().quit()


## 抓拾取吸附动画的中间帧（验证位移效果用）
## 用法: godot --path . -- --shot-absorb [--at=x,y]
func _capture_absorb() -> void:
	for p in props.duplicate():
		if String(p.data.get("interact", "")) == "pickup":
			_pick_up(p)
			break
	await get_tree().create_timer(0.13).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://render")
	var err := img.save_png("res://render/absorb.png")
	print("ABSORB SHOT err=", err, " size=", img.get_width(), "x", img.get_height())
	get_tree().quit()

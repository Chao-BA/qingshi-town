@tool
extends Node2D
## 青石镇 · 编辑器可视化定位工具（包子摆位）
## ==================================================================
## 用法（在 Godot 编辑器里）：
##   1. 打开本场景 scenes/editor/baozi_positioner.tscn
##   2. 选中 Baozi 节点，用移动工具（W）把它拖到桌面上你觉得合适的位置
##   3. 看 2D 视图顶部/输出面板的 [定位] 提示，或把 Baozi 的 Position 记下来发我
##   4. Ctrl+S 保存场景（position 会写进 tscn，我读它换算回数据表）
##
## 为什么这样能无损换算：
##   包子贴图的锚点（贴图内 (mox,moy)=(8,7) 那一点）的世界坐标 = Baozi 节点 position
##   （因为 Sprite 固定偏移 -mox,-moy，见场景 tscn）。而游戏运行时：
##     锚点世界坐标 = 格心(x,y) + (xOff, yOff)
##   所以给定拖动后的锚点 A：
##     (格x,格y) = round( A 的等距逆投影 )    ← 与 main.gd screen_to_tile 同式
##     xOff = A.x - 格心.x ;  yOff = A.y - 格心.y
##   （逆投影： gx=(px/HW+py/HH)/2, gy=(py/HH-px/HW)/2）
##   初始 A=(-32,299.5) → 格(9,10), xOff=0, yOff=-4.5，与 main.gd 现值一致。

const HW := 32.0
const HH := 16.0
const MAPW := 48
const MAPH := 48
const MOX := 8.0   # 包子锚点（贴图 16×14 的中心）
const MOY := 7.0

# 拖动后自动算出的等效数据表参数（只读展示，抄给我写回 main.gd 即可）
@export var params: String = ""

@onready var _baozi: Node2D = $Baozi
@onready var _sprite: Sprite2D = $Baozi/Sprite


func _ready() -> void:
	if Engine.is_editor_hint():
		set_process(true)
		_sync()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		_sync()


## 从包子节点当前位置反算等效参数；仅在变化时打印，避免刷屏
func _sync() -> void:
	if _baozi == null or _sprite == null:
		return
	# 锚点世界坐标 = 节点位置 + 精灵偏移 + (mox,moy)；拖节点或拖精灵都由此正确换算
	var p: Vector2 = _baozi.position + _sprite.position + Vector2(MOX, MOY)
	var gx := clampi(int(round((p.x / HW + p.y / HH) / 2.0)), 0, MAPW - 1)
	var gy := clampi(int(round((p.y / HH - p.x / HW) / 2.0)), 0, MAPH - 1)
	var cx := (gx - gy) * HW
	var cy := (gx + gy) * HH
	var s := "格(%d,%d) xOff=%.1f yOff=%.1f" % [gx, gy, p.x - cx, p.y - cy]
	if s != params:
		params = s
		print("[定位] 包子等效参数 → ", s)


func _draw() -> void:
	# 等距网格底图（草地/土路，与游戏地表一致）
	for y in MAPH:
		for x in MAPW:
			var c := Vector2((x - y) * HW, (x + y) * HH)
			var road := y == 8
			var n := _hash(x, y, 7) * 0.06 - 0.03
			var base := Color(0.545 + n, 0.445 + n, 0.310 + n) if road else Color(0.360 + n, 0.490 + n, 0.275 + n)
			var pts := PackedVector2Array([
				c + Vector2(0, -HH), c + Vector2(HW, 0),
				c + Vector2(0, HH), c + Vector2(-HW, 0),
			])
			draw_colored_polygon(pts, base)
			draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]),
				Color(0, 0, 0, 0.10), 1.0)

	# 桌子所在格 (9,10) 的红色占格菱形参照
	var tc := Vector2((9 - 10) * HW, (9 + 10) * HH)
	var diamond := PackedVector2Array([
		tc + Vector2(0, -HH), tc + Vector2(HW, 0),
		tc + Vector2(0, HH), tc + Vector2(-HW, 0), tc + Vector2(0, -HH),
	])
	draw_polyline(diamond, Color(0.85, 0.2, 0.2, 0.9), 1.5)


func _hash(x: int, y: int, s: int) -> float:
	var h := (x * 374761393 + y * 668265263 + s * 144665) & 0x7fffffff
	h = (h ^ (h >> 13)) * 1274126177 & 0x7fffffff
	return float(h % 1000) / 1000.0

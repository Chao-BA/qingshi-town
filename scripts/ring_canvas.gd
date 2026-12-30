extends Control
## 环形菜单的绘制画布：暗底圆盘 + 细环 + hover 高亮。
## 逻辑由 ring_menu.gd 驱动（它把屏幕坐标的圆心列表写进来），这里只管画。

const BTN_D := 44.0
const FILL := Color(0.07, 0.07, 0.05, 0.82)
const RING := Color("b79b62")

var centers: Array = []      # Vector2 列表，屏幕坐标
var hover: int = -1
var orbit_center: Vector2 = Vector2.ZERO   # 串起各圆心的连接环中心（NPC 胸口）
var orbit_radius: float = 0.0              # 连接环半径；0 表示不画（只有一个圆框时）
var orbit_count: int = 0                   # 圆框数量，>=2 才画连接环


func _draw() -> void:
	# 连接环：经过各圆盘中心，把选项串成一圈（半透明金，不抢圆盘）
	if orbit_count >= 2 and orbit_radius > 0.0:
		draw_arc(orbit_center, orbit_radius, 0, TAU, 64,
			Color(RING.r, RING.g, RING.b, 0.35), 1.0)
	for i in centers.size():
		var c: Vector2 = centers[i]
		draw_circle(c, BTN_D * 0.5, FILL)
		draw_arc(c, BTN_D * 0.5 - 1.0, 0, TAU, 28, RING, 1.0)
		if i == hover:
			draw_arc(c, BTN_D * 0.5 + 1.5, 0, TAU, 28, Color(RING.r, RING.g, RING.b, 0.5), 1.0)

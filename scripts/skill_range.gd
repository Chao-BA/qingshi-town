extends RefCounted
## 招式范围（招式数值表 §2.2）：武器类型 × 武学品阶 → 可选方向 / 命中格。
##
## 方向一律按**网格坐标**算，不按屏幕像素（等距视角下 4 方向在屏幕上是斜的）：
##   4 方向 = 前后左右 4 个正交邻居；8 方向 = 再加 4 个斜邻居。
##   「前方」= 玩家攻击时选中的那个方向，不是单位固定朝向。
##
## 拳掌 / 弓 = 单体 + 8 方向；其它武器默认群攻 + 4 方向。
## 品阶取 quality_db 的秘籍档位（天>地>玄>黄>甲>乙>丙），与武学品质同源。

const QUALITY_DB := preload("res://scripts/quality_db.gd")

const TIER_NAME := {
	"tian": "天", "di": "地", "xuan": "玄", "huang": "黄",
	"jia": "甲", "yi": "乙", "bing": "丙",
}
const TIER_ORDER := ["丙", "乙", "甲", "黄", "玄", "地", "天"]

const DIR4: Array = [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]
const DIR8: Array = [
	Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

## 项目四门武学 + 保底冲拳 / 普攻。未知 id 一律按拳掌兜底（无装备门槛）。
const WEAPON_OF := {
	"punch": "fist", "chongquan": "fist", "external_manual": "fist",
	"manual": "fist", "internal_manual": "fist",
	"yellow_scroll": "sword",
	"langli_tuiquan": "fist", "yaojiang_gunfa": "pole",  # 2026-12-23 漕帮两门丙档武学
	"lieshi_chuifa": "pole", "banshan_jin": "fist", "panshi_zhuang": "fist",
	"lanshan_ban": "fist", "fupishanmen": "blade", "kuanglan_jin": "fist",
	"duanshui_dao": "blade", "hengjiang_duandu": "blade",
	"langshen_bu": "fist", "qianhe_xi": "fist",
}


static func weapon_of(skill_id: String) -> String:
	return String(WEAPON_OF.get(skill_id, "fist"))


static func tier_of(skill_id: String) -> String:
	return String(TIER_NAME.get(QUALITY_DB.tier_of(skill_id), "丙"))


static func tier_index(skill_id: String) -> int:
	return maxi(0, TIER_ORDER.find(tier_of(skill_id)))


static func is_single(skill_id: String) -> bool:
	var w := weapon_of(skill_id)
	return w == "fist" or w == "bow"


static func dir_count(skill_id: String) -> int:
	return 8 if is_single(skill_id) else 4


static func dirs_of(skill_id: String) -> Array:
	return DIR8.duplicate() if is_single(skill_id) else DIR4.duplicate()


## 该招式最远能打几格（写进 skill["range"]，供提示/自检用）。
static func max_range(skill_id: String) -> int:
	var g := tier_index(skill_id)
	var w := weapon_of(skill_id)
	match w:
		"fist": return [1, 2, 3, 4, 5, 6, 6][g]
		"bow": return [3, 3, 4, 6, 6, 7, 7][g]
		"sword": return [2, 3, 3, 3, 4, 5, 5][g]
		"blade": return 2 if g <= 2 else 4
		"short": return 1 if g <= 1 else (3 if g <= 4 else 4)
		"pole": return [2, 2, 3, 3, 3, 4, 4][g]
		"flex": return [2, 2, 3, 4, 4, 4, 4][g]
		"music": return [1, 1, 2, 3, 3, 5, 5][g]
	return 1


static func _mul(d: Vector2i, n: int) -> Vector2i:
	return Vector2i(d.x * n, d.y * n)


static func _perps(d: Vector2i) -> Array:
	return [Vector2i(-d.y, d.x), Vector2i(d.y, -d.x)]


static func _in_grid(c: Vector2i, grid: Dictionary) -> bool:
	var w := int(grid.get("w", 14))
	var h := int(grid.get("h", 12))
	return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h


static func _blocked_set(grid: Dictionary) -> Dictionary:
	var out := {}
	for k in grid.get("blocked", []):
		out[String(k)] = true
	return out


static func _add(out: Dictionary, c: Vector2i, grid: Dictionary, blocked: Dictionary) -> void:
	if not _in_grid(c, grid):
		return
	var k := "%d,%d" % [c.x, c.y]
	if blocked.has(k):
		return
	out[k] = c


static func _line(out: Dictionary, o: Vector2i, d: Vector2i, n: int,
		grid: Dictionary, blocked: Dictionary) -> void:
	for i in range(1, n + 1):
		_add(out, o + _mul(d, i), grid, blocked)


static func _cross(out: Dictionary, o: Vector2i, d: Vector2i, n: int,
		grid: Dictionary, blocked: Dictionary) -> void:
	var ps: Array = _perps(d)
	for i in range(1, n + 1):
		_add(out, o + _mul(d, i), grid, blocked)
		_add(out, o - _mul(d, i), grid, blocked)
		for p in ps:
			_add(out, o + _mul(p, i), grid, blocked)
			_add(out, o - _mul(p, i), grid, blocked)


static func _sides(out: Dictionary, o: Vector2i, d: Vector2i, n: int,
		grid: Dictionary, blocked: Dictionary) -> void:
	for p in _perps(d):
		for i in range(1, n + 1):
			_add(out, o + _mul(p, i), grid, blocked)


static func _front_row(out: Dictionary, o: Vector2i, d: Vector2i,
		dist: int, width: int, grid: Dictionary, blocked: Dictionary) -> void:
	var ps: Array = _perps(d)
	var p: Vector2i = ps[0]
	var base := o + _mul(d, dist)
	var half := width / 2
	for i in range(width):
		_add(out, base + _mul(p, i - half), grid, blocked)


## 返回这次攻击覆盖的格子（Array[Vector2i]）。
## 单体武器（拳掌/弓）返回一条直线，由调用方挑第一个目标；群攻返回整片。
static func cells_for(skill_id: String, origin: Vector2i, d: Vector2i,
		grid: Dictionary) -> Array:
	var out := {}
	var blocked := _blocked_set(grid)
	var g := tier_index(skill_id)
	var w := weapon_of(skill_id)
	match w:
		"fist", "bow":
			var n := 1
			if w == "fist":
				n = [1, 2, 3, 4, 5, 6, 6][g]
			else:
				n = [3, 3, 4, 6, 6, 7, 7][g]
			_line(out, origin, d, n, grid, blocked)
		"sword":
			var n: int = [2, 3, 3, 3, 4, 5, 5][g]
			_line(out, origin, d, n, grid, blocked)
			if g >= 3:
				_sides(out, origin, d, 1, grid, blocked)
			if g >= 4:
				_add(out, origin - d, grid, blocked)
		"blade":
			if g <= 2:
				_front_row(out, origin, d, 1, 3, grid, blocked)
			else:
				_front_row(out, origin, d, 1, 3 if g <= 4 else 5, grid, blocked)
				_front_row(out, origin, d, 2, 3, grid, blocked)
				_sides(out, origin, d, 2, grid, blocked)
		"short":
			if g <= 1:
				_line(out, origin, d, 1, grid, blocked)
			elif g == 2:
				_front_row(out, origin, d, 1, 3, grid, blocked)
			elif g <= 4:
				_front_row(out, origin, d, 1, 3, grid, blocked)
				_add(out, origin - d, grid, blocked)
			else:
				_line(out, origin, d, 3, grid, blocked)
				_add(out, origin - d, grid, blocked)
				_sides(out, origin, d, 1, grid, blocked)
		"pole":
			var n: int = [2, 2, 3, 3, 3, 4, 4][g]
			_cross(out, origin, d, n, grid, blocked)
			if g >= 3:
				for q in DIR8:
					if absi(q.x) == 1 and absi(q.y) == 1:
						_add(out, origin + q, grid, blocked)
		"flex":
			var n: int = [2, 2, 3, 4, 4, 4, 4][g]
			_line(out, origin, d, n, grid, blocked)
			if g >= 3:
				_sides(out, origin, d, 2, grid, blocked)
			if g >= 5:
				_front_row(out, origin, d, 1, 5, grid, blocked)
		"music":
			if g <= 1:
				_front_row(out, origin, d, 1, 3, grid, blocked)
			elif g == 2:
				for q in DIR8:
					_add(out, origin + q, grid, blocked)
			elif g <= 4:
				for q in DIR8:
					_add(out, origin + q, grid, blocked)
				_cross(out, origin, d, 2, grid, blocked)
			else:
				for q in DIR4:
					_front_row(out, origin, q, 1, 5, grid, blocked)
					_front_row(out, origin, q, 2, 3, grid, blocked)
	return out.values()

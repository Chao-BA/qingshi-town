extends Control
## 战斗场上人物动态信息板（2026-12-23 用户定，参考图改版）。
## 点场上人物即弹出：头像 + 姓名 + 等级（不显经验）+ 生命/内力条与数值 + 当前人物状态行。
## 参考图里的「战意/怒气/中毒/内伤/封穴/流血/致盲」占位行换成真实人物状态，
## 底部「长按人物查看完整详情」删除。每手刷新，随气血/真气/状态实时变化。

const STATUS := preload("res://scripts/status_effects.gd")

var _uid := ""
var _name_lb: Label
var _level_lb: Label
var _hp_lb: Label
var _mp_lb: Label
var _status_lb: Label
var _hp_fill: ColorRect
var _mp_fill: ColorRect
var _portrait: TextureRect


func _init() -> void:
	name = "BattleUnitInfo"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(260, 110)
	visible = false
	z_index = 180

	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("17140f")
	sb.bg_color.a = 0.97
	sb.border_color = Color("6b5335")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(2)
	bg.add_theme_stylebox_override("panel", sb)
	add_child(bg)

	# 头像框：红棕细边，参考图同款
	var pframe := Panel.new()
	pframe.position = Vector2(9, 8)
	pframe.size = Vector2(50, 50)
	pframe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color("241a14")
	psb.border_color = Color("be583c")
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(2)
	pframe.add_theme_stylebox_override("panel", psb)
	add_child(pframe)
	_portrait = _mk_tex(null, 12, 11, 44, 44)
	add_child(_portrait)

	_name_lb = _mk_lb("", 67, 4, 184, 22, 16, Color("f2e6cf"))
	_level_lb = _mk_lb("", 67, 27, 184, 18, 11, Color("d8d2c0"))
	add_child(_name_lb)
	add_child(_level_lb)

	# 生命 / 内力：左标签 + 中条 + 右数值
	add_child(_mk_lb("生命", 10, 58, 36, 16, 11, Color("d8d2c0")))
	add_child(_mk_lb("内力", 10, 76, 36, 16, 11, Color("d8d2c0")))
	_hp_fill = _mk_bar(48, 60, Color("6fbf5a"), Color("26331f"))
	_mp_fill = _mk_bar(48, 78, Color("5cb8c8"), Color("1f2c35"))
	add_child((_hp_fill.get_meta("outer") as Panel))
	add_child((_mp_fill.get_meta("outer") as Panel))
	_hp_lb = _mk_lb("", 188, 58, 64, 16, 11, Color("e8e2d0"))
	_mp_lb = _mk_lb("", 188, 76, 64, 16, 11, Color("e8e2d0"))
	add_child(_hp_lb)
	add_child(_mp_lb)

	# 状态行：只显示当前真实状态与剩余回合；无状态显示「状态：无」
	_status_lb = _mk_lb("", 10, 90, 242, 18, 10, Color("c96a56"))
	add_child(_status_lb)


func _draw() -> void:
	if not visible:
		return
	# 四角装饰短线（参考图深木框的角花）
	var c := Color("c8a86a", 0.75)
	var w := 2.0
	var corners := [
		[Vector2(4, 4), Vector2(14, 4), Vector2(4, 14)],
		[Vector2(size.x - 4, 4), Vector2(size.x - 14, 4), Vector2(size.x - 4, 14)],
		[Vector2(4, size.y - 4), Vector2(14, size.y - 4), Vector2(4, size.y - 14)],
		[Vector2(size.x - 4, size.y - 4), Vector2(size.x - 14, size.y - 4), Vector2(size.x - 4, size.y - 14)],
	]
	for k in corners:
		draw_line(k[0], k[1], c, w)
		draw_line(k[0], k[2], c, w)


static func _mk_lb(text: String, x: float, y: float, w: float, h: float,
		fs: int, col: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.position = Vector2(x, y)
	lb.size = Vector2(w, h)
	lb.add_theme_font_size_override("font_size", fs)
	lb.add_theme_color_override("font_color", col)
	lb.add_theme_color_override("font_outline_color", Color("100e0b"))
	lb.add_theme_constant_override("outline_size", 2)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


static func _mk_tex(tex: Texture2D, x: float, y: float, w: float, h: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.position = Vector2(x, y)
	tr.size = Vector2(w, h)
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = tex
	return tr


static func _mk_bar(x: float, y: float, fill_col: Color, back_col: Color) -> ColorRect:
	var outer := Panel.new()
	outer.position = Vector2(x, y)
	outer.size = Vector2(134, 10)
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = back_col
	sb.border_color = Color("0d0c09")
	sb.set_border_width_all(1)
	outer.add_theme_stylebox_override("panel", sb)
	var fill := ColorRect.new()
	fill.position = Vector2(1, 1)
	fill.size = Vector2(132, 8)
	fill.color = fill_col
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(fill)
	# 调用方拿到的 ColorRect 是 outer 的父节点场景中的 fill 引用
	fill.set_meta("outer", outer)
	return fill


func show_for(uid: String, u: Dictionary, portrait: Texture2D, center: Vector2,
		avoid_centers: Array = []) -> void:
	_uid = uid
	place_near(center, avoid_centers)
	refresh(u, portrait)
	visible = true


## 浮在人物旁：在「近身左右 / 下方左右」四个候选里挑不压住其他人物与 HUD 的位置。
func place_near(center: Vector2, avoid_centers: Array = []) -> void:
	var rx := center.x + 28.0
	var lx := center.x - 28.0 - size.x
	var ny := clampf(center.y - size.y * 0.5, 58.0, 210.0)
	var ly := 214.0   # 下沿 324，正好压在底部技能栏(328)上沿之前，避开人物与脚下淡黄格
	var max_x := 314.0   # 右沿 574，避开右侧竖排功能键(586)
	var cands := [
		Vector2(clampf(rx, 6.0, max_x), ny),
		Vector2(clampf(lx, 6.0, max_x), ny),
		Vector2(clampf(rx, 6.0, max_x), ly),
		Vector2(clampf(lx, 6.0, max_x), ly),
	]
	var best: Vector2 = cands[0]
	var best_score: float = 1e9
	for p in cands:
		var r: Rect2 = Rect2(p, size)
		var score: float = p.distance_to(center) * 0.01
		for c in avoid_centers:
			if r.has_point(c as Vector2):
				score += 100.0
		# HUD 区权重高于人物：绝不能盖住头像列 / 技能栏 / 右侧功能键
		if r.intersects(Rect2(0, 52, 196, 182)):
			score += 200.0
		if r.intersects(Rect2(130, 326, 380, 74)):
			score += 200.0
		if r.intersects(Rect2(580, 60, 60, 140)):
			score += 200.0
		if score < best_score:
			best_score = score
			best = p
	position = best


func refresh(u: Dictionary, portrait: Texture2D = null) -> void:
	if u.is_empty():
		return
	if portrait != null:
		_portrait.texture = portrait
	var nm := String(u.get("name", ""))
	_name_lb.text = nm
	_name_lb.add_theme_color_override("font_color",
		Color("e8a49a") if String(u.get("side", "enemy")) == "enemy" else Color("a8d8a0"))
	_level_lb.text = "等级 %d 级" % int(u.get("level", 1))
	var hp_max := maxf(1.0, float(u.get("hp_max", 1.0)))
	var mp_max := maxf(1.0, float(u.get("mp_max", 1.0)))
	var hp_now := clampf(float(u.get("hp", 0.0)), 0.0, hp_max)
	var mp_now := clampf(float(u.get("mp", 0.0)), 0.0, mp_max)
	_hp_fill.size.x = 132.0 * (hp_now / hp_max)
	_mp_fill.size.x = 132.0 * (mp_now / mp_max)
	_hp_lb.text = "%d/%d" % [int(roundf(hp_now)), int(roundf(hp_max))]
	_mp_lb.text = "%d/%d" % [int(roundf(mp_now)), int(roundf(mp_max))]
	var parts: Array[String] = []
	var list: Array = u.get("statuses", [])
	for sid in STATUS.ORDER:
		var ent := STATUS.find(list, String(sid))
		if ent.is_empty():
			continue
		var d := STATUS.def_of(String(sid))
		parts.append("%s %d" % [String(d.get("name", sid)), maxi(1, int(ent.get("dur", 0)))])
	_status_lb.text = "状态：" + (" · ".join(parts) if not parts.is_empty() else "无")


func uid() -> String:
	return _uid


func debug_texts() -> Dictionary:
	return {
		"name": _name_lb.text,
		"level": _level_lb.text,
		"hp": _hp_lb.text,
		"mp": _mp_lb.text,
		"status": _status_lb.text,
		"has_exp": _level_lb.text.contains("经验"),
		"has_long_press": _status_lb.text.contains("长按"),
		"has_placeholder": _status_lb.text.contains("战意") or _status_lb.text.contains("怒气"),
		"pos": position,
		"size": size,
	}

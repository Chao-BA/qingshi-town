extends Control
## 右上角圆形时辰钟（2026-12-29 用户照参考图定）：
## 十二地支环 + 随时刻转动的金色指针 + 中央「辰正」木牌 + 下方「69天」黑牌 +
## 左上小太阳 / 右下小月亮昼夜标记。纯代码绘制，不吃任何新贴图。
## 时间真源仍是 main.game_day / main.clock_min；按键 M 打坐 / R 歇息功能保留，
## 但不再在 HUD 上显示操作提示文字。

const SHICHEN := ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
const SIZE := Vector2(76.0, 104.0)
const CX := 38.0
const CY := 38.0

var game_day := 1
var clock_min := 480.0
var sky_override := ""
var _font: Font = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()
	if _font == null:
		_font = ThemeDB.fallback_font


func set_time(day: int, minutes: float, override_mode: String = "") -> void:
	game_day = day
	clock_min = minutes
	sky_override = override_mode
	queue_redraw()


## 十二时辰序号（0=子，与 main._hour_index 同口径：23:00-01:00 为子）
func hour_index() -> int:
	var h := fmod(clock_min / 60.0, 24.0)
	if h < 0.0:
		h += 24.0
	return int(floor(h + 1.0)) / 2 % 12


## 中央木牌文案：时辰 + 初/正（7:00-8:00 辰初，8:00-9:00 辰正）
func shichen_label() -> String:
	var h := fmod(clock_min / 60.0 + 1.0, 24.0)
	if h < 0.0:
		h += 24.0
	var idx := int(h / 2.0) % 12
	return SHICHEN[idx] + ("初" if fmod(h, 2.0) < 1.0 else "正")


## 指针角度（度）：子时在正下(90°)、午时正上(270°)，每小时转 15°，与地支环严格对齐
func hand_angle_deg() -> float:
	var h := fmod(clock_min / 60.0, 24.0)
	if h < 0.0:
		h += 24.0
	return 90.0 + h * 15.0


func day_label() -> String:
	return "%d天" % game_day


func _centered_text(c: Vector2, text: String, fs: int, col: Color) -> void:
	var f: Font = _font if _font != null else ThemeDB.fallback_font
	var tsz: Vector2 = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	draw_string(f, Vector2(c.x - tsz.x * 0.5, c.y + tsz.y * 0.32),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw() -> void:
	var c := Vector2(CX, CY)
	# ① 外框：深黑底 + 青蓝外环 + 米黄表盘
	draw_circle(c, 35.0, Color("121110"))
	draw_circle(c, 32.5, Color("5b95aa"))
	draw_circle(c, 29.0, Color("e5d5ad"))
	draw_circle(c, 29.0, Color("6a5336"), false, 1.2)

	# ② 十二地支环：子在下、午在上，按顺时针排布；当前时辰深棕底金字突出
	var cur := hour_index()
	for i in 12:
		var a := deg_to_rad(90.0 + float(i) * 30.0)
		var p := c + Vector2(cos(a), sin(a)) * 23.0
		if i == cur:
			draw_circle(p, 6.8, Color("4d3820"))
			draw_circle(p, 6.8, Color("d4ab5c"), false, 1.0)
			_centered_text(p, SHICHEN[i], 8, Color("f3d07a"))
		else:
			_centered_text(p, SHICHEN[i], 8, Color("4a3a27"))

	# ③ 中央木牌：先盖住指针根部，金字时辰（如「辰正」）
	draw_rect(Rect2(CX - 15.0, CY - 7.0, 30.0, 14.0), Color("3b2d1d"))
	draw_rect(Rect2(CX - 15.0, CY - 7.0, 30.0, 14.0), Color("d4ab5c"), false, 1.0)
	_centered_text(c + Vector2(0.0, -0.5), shichen_label(), 10, Color("f3dc99"))

	# ④ 金色指针：只画木牌边缘以外的一段，深棕描边 + 金芯 + 箭簇，指向当前地支
	var ang := deg_to_rad(hand_angle_deg())
	var dir := Vector2(cos(ang), sin(ang))
	var perp := Vector2(-dir.y, dir.x)
	var edge_dist := mini(15.0 / maxf(absf(dir.x), 0.001), 7.0 / maxf(absf(dir.y), 0.001))
	var p0 := c + dir * edge_dist
	var p1 := c + dir * 19.5
	draw_line(p0, p1, Color("2b1e10"), 4.2)
	draw_line(p0, p1, Color("f3c857"), 2.4)
	var tip := c + dir * 21.0
	var wing := c + dir * 16.5
	draw_colored_polygon(PackedVector2Array([
		tip, wing + perp * 3.2, wing - perp * 3.2,
	]), Color("2b1e10"))
	draw_colored_polygon(PackedVector2Array([
		tip - dir * 1.0, wing + dir * 1.2 + perp * 2.1,
		wing + dir * 1.2 - perp * 2.1,
	]), Color("f3c857"))

	# ⑤ 左上小太阳 / 右下小月亮（照参考图的昼夜小圆）
	var sun := c + Vector2(-26.0, -26.0)
	for i in 8:
		var sa := deg_to_rad(float(i) * 45.0)
		draw_line(sun + Vector2(cos(sa), sin(sa)) * 4.2,
			sun + Vector2(cos(sa), sin(sa)) * 6.8, Color("2b241b"), 1.0)
	draw_circle(sun, 4.0, Color("f3ecd6"))
	draw_circle(sun, 1.4, Color("2b241b"))
	var moon := c + Vector2(27.5, 27.5)
	draw_circle(moon, 6.2, Color("2b3a4a"))
	draw_circle(moon + Vector2(2.4, -1.8), 4.4, Color("e5d5ad"))

	# ⑥ 天数牌：黑底金边「69天」样式
	var day_rect := Rect2(CX - 25.0, 77.0, 50.0, 20.0)
	draw_rect(day_rect, Color("121110"))
	draw_rect(day_rect, Color("8c7448"), false, 1.2)
	_centered_text(Vector2(CX, 87.0), day_label(), 13, Color("f3ead4"))

	# ⑦ 昼夜测试开关（F7）的调试标记，仅在强制昼/夜时出现
	if not sky_override.is_empty():
		_centered_text(Vector2(CX, 102.0), "[昼夜:白天]" if sky_override == "day" else "[昼夜:黑夜]",
			7, Color("c8d4a8"))

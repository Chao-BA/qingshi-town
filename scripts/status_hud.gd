extends CanvasLayer
## 左上角状态牌（用户 2026-11-30 拍板）：
##   - 体力、心情：数值条 + 数字；
##   - 铜钱、灵石：纯数字，不要条；
##   - 声望：只显示成语，不显示数字（5 档，映射在 main._reputation_phrase）。
## 半透明木牌承载，和右侧「物品/任务/图鉴」按钮同一套深木+金边配色。
## 数据由 main 通过 provider 注入（同 inventory_ui.status_provider 的写法），本脚本只负责画。
## layer 11：在世界/HUD 之上、行囊/对话（20）之下。

const BG := Color("171512", 0.82)
const BORDER := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("a89f88")
const TRACK := Color("2a241c")
const STAMINA_FILL := Color("8fae6a")

const PANEL_W := 224.0
const BAR_W := 92.0
const FONT := 8

var provider: Callable = Callable()

var _stam_bar: ProgressBar
var _mood_bar: ProgressBar
var _stam_val: Label
var _mood_val: Label
var _numbers: Label
var _mood_fill: StyleBoxFlat


func _ready() -> void:
	layer = 11
	_build()
	refresh()


## 由 main 注入：func() -> Dictionary，键见 refresh()。
func set_provider(fn: Callable) -> void:
	provider = fn
	refresh()


func refresh() -> void:
	if not provider.is_valid():
		return
	var d: Dictionary = provider.call()
	var stam: int = int(d.get("stamina", 0))
	var stam_max: int = maxi(1, int(d.get("stamina_max", 1)))
	var mood_v: int = int(d.get("mood_value", 0))
	var mood_s: String = String(d.get("mood_state", ""))
	var mood_c: Color = d.get("mood_tint", TEXT)
	var coin: int = int(d.get("coin", 0))
	var spirit: int = int(d.get("spirit", 0))
	var rep: String = String(d.get("reputation_phrase", ""))

	_stam_bar.max_value = stam_max
	_stam_bar.value = clampf(stam, 0, stam_max)
	_stam_val.text = "%d/%d" % [stam, stam_max]

	_mood_bar.max_value = 100.0
	_mood_bar.value = clampf(mood_v, 0, 100)
	_mood_fill.bg_color = mood_c
	_mood_val.text = "%s %d" % [mood_s, mood_v]

	_numbers.text = "铜钱 %d 文 · 灵石 %d · 声望 %s" % [coin, spirit, rep]


# ---------------- 界面搭建 ----------------
func _build() -> void:
	var root := Control.new()
	root.name = "StatusRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var panel := PanelContainer.new()
	panel.name = "StatusPanel"
	panel.position = Vector2(8, 8)
	panel.custom_minimum_size = Vector2(PANEL_W, 0)
	panel.add_theme_stylebox_override("panel", _box(BG, BORDER, 2, 4))
	root.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	margin.add_child(col)

	col.add_child(_stat_row("体力", "Stam", STAMINA_FILL))
	col.add_child(_stat_row("心情", "Mood", TEXT))

	_stam_bar = col.find_child("StamBar", true, false) as ProgressBar
	_stam_val = col.find_child("StamVal", true, false) as Label
	_mood_bar = col.find_child("MoodBar", true, false) as ProgressBar
	_mood_val = col.find_child("MoodVal", true, false) as Label

	_numbers = _label("铜钱 0 文 · 灵石 0 · 声望 默默无闻", FONT, DIM)
	_numbers.name = "StatusNumbers"
	col.add_child(_numbers)


## 一行：[名称] [条] [数值]。tag 用于命名节点供 find_child 取回；心情行的 fill 存在 _mood_fill。
func _stat_row(name: String, tag: String, color: Color) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)

	var name_lb := _label(name, FONT, TEXT)
	name_lb.custom_minimum_size = Vector2(24, 0)
	row.add_child(name_lb)

	var bar := ProgressBar.new()
	bar.name = tag + "Bar"
	bar.custom_minimum_size = Vector2(BAR_W, 9)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0
	bar.add_theme_stylebox_override("background", _box(TRACK, TRACK, 1, 2))
	var fill := _box(color, color, 0, 2)
	bar.add_theme_stylebox_override("fill", fill)
	if tag == "Mood":
		_mood_fill = fill
	row.add_child(bar)

	var val_lb := _label("0/0", FONT, TEXT)
	val_lb.name = tag + "Val"
	val_lb.custom_minimum_size = Vector2(56, 0)
	val_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val_lb)
	return row


func _label(text: String, size: int, color: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	lb.add_theme_color_override("font_outline_color", Color("100f0c"))
	lb.add_theme_constant_override("outline_size", 2)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb

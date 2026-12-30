extends CanvasLayer
## 左上角状态牌（2026-12-29 用户按参考图比例定稿）：两行紧凑横排
##   第一行（同一水平线）：体力 / 心情 用「文字+数值+等长细条」，
##                         铜钱 / 灵石 用小图标+数字，声望只用文字成语；
##   第二行（下面一条线）：气血 / 真气 用「文字+数值+等长细线条」。
## 整体按参考图比例收小：字号 7、图标 10×10、细条 2px，面板宽度由内容自适应。
## 半透明木牌承载，和右侧「物品/任务/图鉴」按钮同一套深木+金边配色。
## 数据由 main 通过 provider 注入（同 inventory_ui.status_provider 的写法），本脚本只负责画。
## layer 11：在世界/HUD 之上、行囊/对话（20）之下。

const BG := Color("171512", 0.82)
const BORDER := Color("d8bb78")
const TEXT := Color("ece2c8")
const STAMINA_FILL := Color("d9a441")    # 体力：暖黄细条
const MOOD_FILL := Color("4fb8a8")       # 心情：青色细条
const HP_FILL := Color("c05a4e")         # 气血：暗红细线
const MP_FILL := Color("5f8fae")         # 真气：青蓝细线
const COIN_TEXT := Color("e8d79a")
const SPIRIT_TEXT := Color("9dc9d8")

const BAR_H := 2.0
const FONT := 7

var provider: Callable = Callable()

var _stam_bar: ProgressBar
var _mood_bar: ProgressBar
var _hp_bar: ProgressBar
var _mp_bar: ProgressBar
var _stam_val: Label
var _mood_val: Label
var _hp_val: Label
var _mp_val: Label
var _coin_val: Label
var _spirit_val: Label
var _coin_icon: TextureRect
var _spirit_icon: TextureRect
var _numbers: Label    # 声望成语文字，沿用 StatusNumbers 节点名


func _ready() -> void:
	layer = 11
	_build()
	# 容器排版完成后再压一次高度，防止主题默认最小高把细条撑粗
	for bar in [_stam_bar, _mood_bar, _hp_bar, _mp_bar]:
		bar.size.y = BAR_H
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
	_stam_val.text = "体力 %d/%d" % [stam, stam_max]

	var hp: float = float(d.get("hp", 0.0))
	var hp_max: float = maxf(1.0, float(d.get("hp_max", 1.0)))
	var mp: float = float(d.get("mp", 0.0))
	var mp_max: float = maxf(1.0, float(d.get("mp_max", 1.0)))
	_hp_bar.max_value = hp_max
	_hp_bar.value = clampf(hp, 0.0, hp_max)
	_hp_val.text = "气血 %d/%d" % [roundi(hp), roundi(hp_max)]
	_mp_bar.max_value = mp_max
	_mp_bar.value = clampf(mp, 0.0, mp_max)
	_mp_val.text = "真气 %d/%d" % [roundi(mp), roundi(mp_max)]

	_mood_bar.max_value = 100.0
	_mood_bar.value = clampf(mood_v, 0, 100)
	_mood_val.text = "%s %d" % [mood_s, mood_v]
	_mood_val.add_theme_color_override("font_color", mood_c)

	_coin_val.text = "%d 文" % coin
	_spirit_val.text = "%d" % spirit
	_numbers.text = rep


# ---------------- 界面搭建 ----------------
func _build() -> void:
	var root := Control.new()
	root.name = "StatusRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var panel := PanelContainer.new()
	panel.name = "StatusPanel"
	panel.position = Vector2(10, 6)
	panel.add_theme_stylebox_override("panel", _box(BG, BORDER, 1, 3))
	root.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 5)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_right", 5)
	margin.add_theme_constant_override("margin_bottom", 3)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	margin.add_child(col)

	# 第一行：体力 / 心情 / 铜钱 / 灵石 / 声望，顶行文字齐平、细条落在同一水平线
	var row_main := HBoxContainer.new()
	row_main.name = "RowMain"
	row_main.add_theme_constant_override("separation", 7)
	col.add_child(row_main)
	row_main.add_child(_bar_cell("体力", "Stam", STAMINA_FILL))
	row_main.add_child(_bar_cell("心情", "Mood", MOOD_FILL))
	row_main.add_child(_icon_cell("铜钱", "Coin", "copper_coin", "%d 文", COIN_TEXT))
	row_main.add_child(_icon_cell("灵石", "Spirit", "spirit_stone", "%d", SPIRIT_TEXT))
	var rep_cell := VBoxContainer.new()
	rep_cell.add_theme_constant_override("separation", 1)
	var rep_lb := _label("默默无闻", FONT, TEXT)
	rep_lb.name = "StatusNumbers"
	rep_cell.add_child(rep_lb)
	rep_cell.add_child(_spacer(BAR_H))
	row_main.add_child(rep_cell)

	# 第二行：气血 / 真气（文字 + 数值 + 等长细线条）
	var row_vitals := HBoxContainer.new()
	row_vitals.name = "RowVitals"
	row_vitals.add_theme_constant_override("separation", 9)
	col.add_child(row_vitals)
	row_vitals.add_child(_bar_cell("气血", "Hp", HP_FILL))
	row_vitals.add_child(_bar_cell("真气", "Mp", MP_FILL))

	_stam_bar = col.find_child("StamBar", true, false) as ProgressBar
	_stam_val = col.find_child("StamVal", true, false) as Label
	_mood_bar = col.find_child("MoodBar", true, false) as ProgressBar
	_mood_val = col.find_child("MoodVal", true, false) as Label
	_hp_bar = col.find_child("HpBar", true, false) as ProgressBar
	_hp_val = col.find_child("HpVal", true, false) as Label
	_mp_bar = col.find_child("MpBar", true, false) as ProgressBar
	_mp_val = col.find_child("MpVal", true, false) as Label
	_coin_val = col.find_child("CoinVal", true, false) as Label
	_spirit_val = col.find_child("SpiritVal", true, false) as Label
	_coin_icon = col.find_child("CoinIcon", true, false) as TextureRect
	_spirit_icon = col.find_child("SpiritIcon", true, false) as TextureRect
	_numbers = col.find_child("StatusNumbers", true, false) as Label


## 一格「文字+数值 / 下方等长细条」：细条随文字宽度自适应，与参考图齐长。
func _bar_cell(title: String, tag: String, color: Color) -> Control:
	var cell := VBoxContainer.new()
	cell.name = tag + "Cell"
	cell.add_theme_constant_override("separation", 1)
	var lb := _label(title, FONT, TEXT)
	lb.name = tag + "Val"
	cell.add_child(lb)
	var bar := ProgressBar.new()
	bar.name = tag + "Bar"
	bar.custom_minimum_size = Vector2(0, BAR_H)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0
	bar.add_theme_stylebox_override("background", _box(TEXT.darkened(0.75), TEXT.darkened(0.75), 0, 1))
	bar.add_theme_stylebox_override("fill", _box(color, color, 0, 1))
	cell.add_child(bar)
	return cell


## 一格「小图标 + 数字」，下方留与细条等高的占位，保证整行文字齐平。
func _icon_cell(title: String, tag: String, item_id: String, text: String, color: Color) -> Control:
	var cell := VBoxContainer.new()
	cell.name = tag + "Cell"
	cell.add_theme_constant_override("separation", 1)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 2)
	var ic := TextureRect.new()
	ic.name = tag + "Icon"
	ic.texture = ItemDB.icon(item_id)
	ic.custom_minimum_size = Vector2(10, 10)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(ic)
	var lb := _label(text, FONT, color)
	lb.name = tag + "Val"
	top.add_child(lb)
	cell.add_child(top)
	cell.add_child(_spacer(BAR_H))
	return cell


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _label(text: String, size: int, color: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	lb.add_theme_color_override("font_outline_color", Color("100f0c"))
	lb.add_theme_constant_override("outline_size", 1)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb

extends Node
## 物品悬停介绍卡（2026-12-16）：锻造 / 烹饪材料格共用，与行囊 HoverTip 同一画风、同一文案口径。
##
## 用法：UI 在 _build_ui 里 `var t := ITEM_TIP_CARD_SCRIPT.new(); root.add_child(t)`，
## 材料格 `p.mouse_entered.connect(t.show.bind(id))` / `p.mouse_exited.connect(t.hide)`。
## 只负责显示，不改任何数据。延迟 0.28s、跟随鼠标、自动避让视口右/下边界、绝不吞鼠标。
##
## 文案口径逐字对齐 inventory_ui._item_tip_text（名字·品质 / 分类·子类 / 属性行 / 描述），
## 唯一差别：材料卡不会是秘籍或可穿装备，故不含武学 detail_rows 与「→ 装备槽」那句。

const ITEM_STATS := preload("res://scripts/item_stats.gd")

const SLOT_BG := Color(0.078, 0.075, 0.059, 0.94)
const SEL_BORDER := Color("d8bb78")
const TEXT := Color("ece2c8")

const TIP_W := 340.0          # Label 锁宽换行
const PANEL_W := 360.0
const DELAY := 0.28

var _panel: Panel
var _label: Label
var _token := 0
## 可选固定锚点：两者 >=0 时卡片左上角 x = anchor_left_x、底边贴 anchor_bottom_y - 8，
## 不再跟随鼠标（战斗技能栏用，避免提示卡盖住技能圆钮）。留 -1 则保持全库默认跟随鼠标。
var anchor_left_x := -1.0
var anchor_bottom_y := -1.0


func _ready() -> void:
	_build()


func _build() -> void:
	var host := get_parent()
	if host == null or not (host is Control):
		return
	_panel = Panel.new()
	_panel.name = "ItemHoverTip"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE   # 绝不吞鼠标，否则遮住的格子点不动
	_panel.z_index = 100
	_panel.add_theme_stylebox_override("panel", _box(SLOT_BG, SEL_BORDER, 1, 3))
	_label = Label.new()
	_label.position = Vector2(10, 7)
	_label.custom_minimum_size = Vector2(TIP_W, 0)
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", TEXT)
	_label.add_theme_constant_override("outline_size", 0)   # 不描边，字才不糊
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_label)
	_panel.visible = false
	host.add_child(_panel)


## 稍延迟再弹：鼠标快速划过时不会闪一片，也不抢格子的点击。
func show(id: String) -> void:
	if id.is_empty() or _panel == null:
		return
	_request_show(text_of(id))


## 非物品文案（如烹饪菜谱详情）也走同一张悬停卡，保持画风/避让一致。
func show_text(text: String) -> void:
	if text.is_empty() or _panel == null:
		return
	_request_show(text)


func _request_show(text: String) -> void:
	_token += 1
	var tk := _token
	_show_later(text, tk)


func _show_later(text: String, token: int) -> void:
	await get_tree().create_timer(DELAY).timeout
	if token != _token or _panel == null or not is_instance_valid(_panel):
		return
	_label.text = text
	_sync_size()
	_panel.visible = true
	call_deferred("_place")


func hide() -> void:
	_token += 1
	if _panel != null and is_instance_valid(_panel):
		_panel.visible = false


## 文案：名字·品质 / 分类·子类 / 属性行 / 描述。与行囊 _item_tip_text 同一拼法。
func text_of(id: String) -> String:
	var head := ItemDB.display_name(id)
	var qfull := QualityDB.full_label(id)
	if qfull != "":
		head += " · " + qfull
	var meta := ItemMeta.full_label_of(id)
	var lines: Array = [head, meta]
	var rows: Array = ITEM_STATS.display_rows(id)
	if not rows.is_empty():
		var parts: Array = []
		for r in rows:
			parts.append("%s %s" % [String(r["label"]), String(r["value"])])
		lines.append("　".join(parts))
	var desc := ItemDB.description(id)
	if not desc.is_empty():
		lines.append("")
		lines.append(desc)
	return "\n".join(lines)


func _sync_size() -> void:
	var h: float = _label.get_combined_minimum_size().y
	_label.size = Vector2(TIP_W, h)
	_panel.size = Vector2(PANEL_W, h + 14.0)


## 弹窗跟随鼠标，自动避让视口右/下边界。
func _place() -> void:
	if _panel == null or not _panel.visible:
		return
	var sz: Vector2 = _panel.size
	var mp: Vector2 = get_viewport().get_mouse_position()
	var vp: Rect2 = get_viewport().get_visible_rect()
	var x: float
	var y: float
	if anchor_left_x >= 0.0 and anchor_bottom_y >= 0.0:
		x = anchor_left_x
		y = anchor_bottom_y - sz.y - 8.0
	else:
		x = mp.x + 18.0
		y = mp.y + 18.0
		if x + sz.x > vp.end.x - 8.0:
			x = mp.x - sz.x - 18.0
		if y + sz.y > vp.end.y - 8.0:
			y = mp.y - sz.y - 18.0
	x = clampf(x, 8.0, maxf(8.0, vp.end.x - sz.x - 8.0))
	y = clampf(y, 8.0, maxf(8.0, vp.end.y - sz.y - 8.0))
	_panel.global_position = Vector2(x, y)


func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb

extends CanvasLayer
## 训练人偶独立界面（2026-12-22）：武夫改「退役镖师」后，三档演武场对手从对话选项
## 抽成独立界面，卡片样式仿背包的「物品」格（深木底 + 边框 + 居中图标 + 名称 + 说明 + 角标）。
## 三档数据直接读 scripts/battle_tiers.gd 的 DEFS / ORDER，不复制数值。
## 全屏不透明底 + 交互根吃点击/滚轮，四层隔绝在 main.gd 接入；Esc / 右上角 × 关闭。

signal tier_selected(tier: String)
signal closed

const BATTLE_TIERS := preload("res://scripts/battle_tiers.gd")

const BG := Color("171512", 1.0)
const BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const BRIGHT_GOLD := Color("f0d27a")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")
const SLOT_BG := Color(0.078, 0.075, 0.059, 0.92)

const CARD_W := 144.0
const CARD_H := 180.0
const CARD_GAP := 20.0
const ICON_SIZE := 64.0

## 三档卡片的图标 item id（沿用物品图标，无新素材）
const ICON_OF := {
	"beast": "gray_wolf_pelt",
	"bandit": "bandit_coat",
	"boss": "bandit_cleaver",
}

var _open := false
var _root: Control
var _close_btn: Button
var _cards: Array = []       # [{tier, panel, hit}]

var _tier_lb: Label
var _hint_lb: Label


func _ready() -> void:
	layer = 20
	visible = false
	_build_ui()
	_layout()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_layout)


func _exit_tree() -> void:
	if get_viewport() != null and get_viewport().size_changed.is_connected(_layout):
		get_viewport().size_changed.disconnect(_layout)


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	_open = true
	visible = true
	_layout()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	closed.emit()


## 自检接口：卡片数量与档位顺序
func card_count() -> int:
	return _cards.size()


func tier_at(i: int) -> String:
	if i < 0 or i >= _cards.size():
		return ""
	return String(_cards[i]["tier"])


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = BG
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	_tier_lb = _label("训练人偶", 18, GOLD)
	_tier_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_tier_lb)
	_hint_lb = _label("演武场切磋 · 无经验、无掉落、不写存档", 11, DIM)
	_hint_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_hint_lb)

	_close_btn = Button.new()
	_close_btn.text = "×"
	_close_btn.custom_minimum_size = Vector2(36, 36)
	_close_btn.add_theme_font_size_override("font_size", 22)
	_close_btn.add_theme_color_override("font_color", GOLD)
	_close_btn.add_theme_color_override("font_hover_color", TEXT)
	_close_btn.add_theme_stylebox_override("normal", _box(Color(0.10, 0.09, 0.07, 0.92), BORDER, 1, 4))
	_close_btn.add_theme_stylebox_override("hover", _box(Color(0.22, 0.19, 0.14, 0.96), GOLD, 1, 4))
	_close_btn.add_theme_stylebox_override("pressed", _box(Color(0.30, 0.22, 0.16, 0.98), BRIGHT_GOLD, 1, 4))
	_close_btn.pressed.connect(close)
	_root.add_child(_close_btn)

	for tid in BATTLE_TIERS.ORDER:
		var id := String(tid)
		var def: Dictionary = BATTLE_TIERS.DEFS.get(id, {})
		var card := Panel.new()
		card.custom_minimum_size = Vector2(CARD_W, CARD_H)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_theme_stylebox_override("panel", _box(SLOT_BG, BORDER, 1, 4))
		_root.add_child(card)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = Vector2((CARD_W - ICON_SIZE) * 0.5, 14.0)
		icon.texture = ItemDB.icon(String(ICON_OF.get(id, "")))
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(icon)

		var name_lb := _label(String(def.get("name", id)), 15, TEXT)
		name_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lb.position = Vector2(4, 86)
		name_lb.custom_minimum_size = Vector2(CARD_W - 8, 22)
		card.add_child(name_lb)

		var desc_lb := _label(String(def.get("desc", "")), 11, DIM)
		desc_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc_lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lb.position = Vector2(8, 112)
		desc_lb.custom_minimum_size = Vector2(CARD_W - 16, 34)
		card.add_child(desc_lb)

		# 右下角标仿物品格数量：显示该档气血
		var badge := _label("气血 %d" % int(def.get("hp", 0)), 10, GOLD)
		badge.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		badge.offset_left = -68
		badge.offset_top = -18
		badge.offset_right = -4
		badge.offset_bottom = -2
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		card.add_child(badge)

		var hit := Control.new()
		hit.set_anchors_preset(Control.PRESET_FULL_RECT)
		hit.mouse_filter = Control.MOUSE_FILTER_STOP
		hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hit.gui_input.connect(_on_card_click.bind(id, card))
		hit.mouse_entered.connect(_on_card_hover.bind(card, true))
		hit.mouse_exited.connect(_on_card_hover.bind(card, false))
		card.add_child(hit)
		_cards.append({"tier": id, "panel": card, "hit": hit})


func _layout() -> void:
	if _root == null or get_viewport() == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var cx: float = vp.x * 0.5
	_tier_lb.position = Vector2(cx - 140.0, 16.0)
	_tier_lb.custom_minimum_size = Vector2(280.0, 24.0)
	_hint_lb.position = Vector2(cx - 180.0, 42.0)
	_hint_lb.custom_minimum_size = Vector2(360.0, 18.0)
	_close_btn.position = Vector2(vp.x - 36.0 - 14.0, 10.0)
	var total_w := CARD_W * float(_cards.size()) + CARD_GAP * float(maxi(0, _cards.size() - 1))
	var x0: float = cx - total_w * 0.5
	var y0: float = maxf(82.0, (vp.y - CARD_H) * 0.5 - 6.0)
	for i in _cards.size():
		var card: Panel = _cards[i]["panel"]
		card.position = Vector2(x0 + float(i) * (CARD_W + CARD_GAP), y0)


func _on_card_hover(card: Panel, on: bool) -> void:
	card.add_theme_stylebox_override("panel", _box(SLOT_BG, BRIGHT_GOLD if on else BORDER, 2 if on else 1, 4))


func _on_card_click(event: InputEvent, tier: String, card: Panel) -> void:
	if not _open:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_card_hover(card, false)
		close()
		tier_selected.emit(tier)
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


static func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb


static func _label(txt: String, size: int, col: Color) -> Label:
	var lb := Label.new()
	lb.text = txt
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", col)
	return lb

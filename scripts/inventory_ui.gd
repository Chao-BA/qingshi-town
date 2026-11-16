extends CanvasLayer
## 行囊界面：B 键开关，固定格数格子 + 物品图标/数量，点击查看说明
## 数据来自 Inventory（slots 数组），界面只负责显示，任何增删都会触发 changed 重绘

const SLOT_SIZE := 56.0
const ICON_SIZE := 32.0
const EMPTY_STYLE := Color("14171c")
const EMPTY_BORDER := Color("3c4350")
const SEL_BORDER := Color("c9b489")

var inventory: Inventory      # 由 main 在 add_child 之前注入（RefCounted 无法 export）

var _open := false
var _selected := -1
var _slots: Array = []          # 每格：{"panel": PanelContainer, "icon": TextureRect, "count": Label}
var _grid: GridContainer
var _hint: Label
var _title: Label


func _ready() -> void:
	visible = false
	_grid = $Root/Center/Panel/Margin/VBox/Grid
	_hint = $Root/Center/Panel/Margin/VBox/Hint
	_title = $Root/Center/Panel/Margin/VBox/Title
	if inventory == null:
		inventory = Inventory.new()
	if not inventory.changed.is_connected(_refresh):
		inventory.changed.connect(_refresh)
	_build_slots()
	_refresh()


func is_open() -> bool:
	return _open


func set_open(v: bool) -> void:
	_open = v
	visible = v
	if v:
		_refresh()


func toggle() -> void:
	set_open(not _open)


func _build_slots() -> void:
	for c in _grid.get_children():
		c.queue_free()
	_slots.clear()
	for i in inventory.capacity:
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		panel.add_theme_stylebox_override("panel", _slot_style(EMPTY_STYLE, EMPTY_BORDER))
		panel.gui_input.connect(_on_slot_input.bind(i))

		var body := Control.new()
		body.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(body)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
		icon.size = Vector2(ICON_SIZE, ICON_SIZE)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		icon.position = (Vector2(SLOT_SIZE, SLOT_SIZE) - Vector2(ICON_SIZE, ICON_SIZE)) * 0.5
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(icon)

		var count := Label.new()
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		count.add_theme_font_size_override("font_size", 11)
		count.add_theme_color_override("font_color", Color("f2e6c8"))
		count.add_theme_color_override("font_outline_color", Color("12140f"))
		count.add_theme_constant_override("outline_size", 3)
		count.anchor_left = 1.0
		count.anchor_top = 1.0
		count.anchor_right = 1.0
		count.anchor_bottom = 1.0
		count.offset_left = -26.0
		count.offset_top = -18.0
		count.offset_right = -4.0
		count.offset_bottom = -2.0
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(count)

		_grid.add_child(panel)
		_slots.append({"panel": panel, "icon": icon, "count": count})


func _slot_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	return sb


func _refresh() -> void:
	if _slots.is_empty():
		return
	for i in _slots.size():
		var s: Dictionary = _slots[i]
		var item: Dictionary = inventory.slots[i] if i < inventory.slots.size() else {}
		var icon: TextureRect = s["icon"]
		var count: Label = s["count"]
		var panel: PanelContainer = s["panel"]
		if item.is_empty():
			icon.texture = null
			count.text = ""
		else:
			var id := String(item["id"])
			icon.texture = ItemDB.icon(id)
			var n := int(item["count"])
			count.text = str(n) if n > 1 else ""
		var selected := i == _selected and not item.is_empty()
		panel.add_theme_stylebox_override("panel", _slot_style(EMPTY_STYLE, SEL_BORDER if selected else EMPTY_BORDER))
	_title.text = "行　囊　　%d / %d" % [inventory.used_slots(), inventory.capacity]
	if _selected >= 0 and _selected < inventory.slots.size():
		var sel: Dictionary = inventory.slots[_selected]
		if not sel.is_empty():
			_hint.text = "%s ×%d：%s" % [ItemDB.display_name(String(sel["id"])), int(sel["count"]), ItemDB.description(String(sel["id"]))]
			return
	_hint.text = "B / Esc 关闭　·　左键点物品看说明"


func _on_slot_input(event: InputEvent, idx: int) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if idx >= inventory.slots.size() or inventory.slots[idx].is_empty():
		_selected = -1
	else:
		_selected = idx
	_refresh()

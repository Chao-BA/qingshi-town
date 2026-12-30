extends CanvasLayer
## 侠客信息面板（点角色页左栏「我的侠客」里的伙伴格弹出）。
## 布局参考主角朱瑶的角色页：头像 + 姓名/身份 → 六维雷达 + 人物介绍（来处/年岁/性格 + 小传）+ 天赋。
## 只做展示，不改任何数据；关闭走关闭按钮 / 点遮罩 / Esc（main 转发）。
##
## 数据全部现成：
##   · 六维 = companion_db.LEINNING_SIX（和出战助战同一份角色卡数值）；
##   · 天赋 id = companion_db.LEINNING_TALENTS，名字/效果/稀有度色查 talent_db；
##   · 姓名/所属/身份/小传 = relationship.DEFS（和送礼页、关系页同源）。

signal closed

const COMPANION_DB := preload("res://scripts/companion_db.gd")
const TALENT_SCRIPT := preload("res://scripts/talent_db.gd")
const ATTRIBUTES_SCRIPT := preload("res://scripts/attributes.gd")
const RADAR_SCRIPT := preload("res://scripts/stat_radar.gd")
const RELATION_SCRIPT := preload("res://scripts/relationship.gd")

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const SLOT_BG := Color(0.078, 0.075, 0.059, 0.62)
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")

## 面板尺寸：比朱瑶角色页略宽，三块（雷达 / 介绍 / 天赋）并排放得下。
const CARD_W := 560.0
const CARD_H := 352.0

var _open := false
var _npc_id := ""
var _root: Control
var _title_lb: Label
var _subtitle_lb: Label
var _portrait: TextureRect
var _six_box: Control
var _profile_box: VBoxContainer
var _talent_box: VBoxContainer


func _init() -> void:
	layer = 31   # 高于行囊(10)/送礼(28)/对话(30)，点侠客格弹在角色页之上


func _ready() -> void:
	visible = false
	_build_ui()


func is_open() -> bool:
	return _open


func open(npc_id: String) -> void:
	if not RELATION_SCRIPT.DEFS.has(npc_id) or not COMPANION_DB.LEINNING_SIX.keys().size() > 0:
		return
	if npc_id != "leinning":
		return   # 目前只有乐绾宁一位可入队伙伴有完整面板数据
	_npc_id = npc_id
	_open = true
	visible = true
	_refresh()


func close() -> void:
	if not _open:
		return
	_open = false
	_npc_id = ""
	visible = false
	closed.emit()


# ---------------- 界面搭建 ----------------
func _build_ui() -> void:
	_root = Control.new()
	_root.name = "CompanionViewRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var shade := ColorRect.new()
	shade.name = "Shade"
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.04, 0.05, 0.74)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.gui_input.connect(_on_shade_input)
	_root.add_child(shade)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var card := PanelContainer.new()
	card.name = "CompanionCard"
	card.custom_minimum_size = Vector2(CARD_W, CARD_H)
	card.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 4))
	center.add_child(card)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_bottom", 10)
	card.add_child(m)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	m.add_child(col)

	# 标题行：头像 + 姓名/身份 + 关闭按钮
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.custom_minimum_size = Vector2(0, 46)
	col.add_child(head)

	_portrait = TextureRect.new()
	_portrait.name = "Portrait"
	_portrait.custom_minimum_size = Vector2(34, 40)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_portrait)

	var name_col := VBoxContainer.new()
	name_col.add_theme_constant_override("separation", 2)
	name_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(name_col)
	_title_lb = _label("侠客", 15, GOLD)
	name_col.add_child(_title_lb)
	_subtitle_lb = _label("", 10, DIM)
	name_col.add_child(_subtitle_lb)

	var close_btn := Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(28, 26)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 14)
	close_btn.add_theme_stylebox_override("normal", _box(Color("24211b"), Color("4b4438"), 1, 3))
	close_btn.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	close_btn.add_theme_color_override("font_color", TEXT)
	close_btn.pressed.connect(close)
	head.add_child(close_btn)

	var line := ColorRect.new()
	line.color = Color("4b4438")
	line.custom_minimum_size = Vector2(0, 1)
	col.add_child(line)

	# 主体三块：左六维雷达 / 中人物介绍 / 右天赋
	var body := HBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 8)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)

	body.add_child(_build_six_block())
	body.add_child(_build_profile_block())
	body.add_child(_build_talent_block())

	var hint := _label("点关闭按钮 / 面板外空白处 / Esc 收起", 9, Color("6f6858"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)


## 左块：只读六维雷达。stat_radar 需要一个带 value()/can_allocate() 的数据源，
## 这里用轻量只读代理包住角色卡六维，加号一律不显、按钮禁用。
func _build_six_block() -> Control:
	var card := PanelContainer.new()
	card.name = "SixCard"
	card.custom_minimum_size = Vector2(268, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box(INNER, Color("4b4438"), 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 6)
	m.add_theme_constant_override("margin_right", 6)
	m.add_theme_constant_override("margin_top", 5)
	m.add_theme_constant_override("margin_bottom", 5)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	m.add_child(v)
	v.add_child(_label("六维", 12, GOLD))
	_six_box = Control.new()
	_six_box.name = "SixHost"
	_six_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_six_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_six_box)
	return card


## 中块：人物介绍（字段 + 小传），排版照 inventory_ui 的 ProfileCard。
func _build_profile_block() -> Control:
	var card := PanelContainer.new()
	card.name = "ProfileCard"
	card.custom_minimum_size = Vector2(170, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box(SLOT_BG, Color("4b4438"), 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	card.add_child(m)
	_profile_box = VBoxContainer.new()
	_profile_box.name = "ProfileRows"
	_profile_box.add_theme_constant_override("separation", 6)
	_profile_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.add_child(_profile_box)
	return card


## 右块：天赋列表（名 + 效果说明），和角色页天赋卡同款。
func _build_talent_block() -> Control:
	var card := PanelContainer.new()
	card.name = "TalentCard"
	card.custom_minimum_size = Vector2(150, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box(SLOT_BG, Color("4b4438"), 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 7)
	m.add_theme_constant_override("margin_right", 7)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	m.add_child(v)
	v.add_child(_label("天赋", 12, GOLD))
	_talent_box = VBoxContainer.new()
	_talent_box.name = "TalentRows"
	_talent_box.add_theme_constant_override("separation", 6)
	v.add_child(_talent_box)
	return card


# ---------------- 刷新 ----------------
func _refresh() -> void:
	if not _open or _npc_id.is_empty():
		return
	var defs: Dictionary = RELATION_SCRIPT.DEFS.get(_npc_id, {})
	var name_txt: String = String(defs.get("name", _npc_id))
	var org_txt: String = String(defs.get("org", ""))
	var note_txt: String = String(defs.get("note", ""))
	var identity_arr: Array = defs.get("identity", [])
	var identity_txt: String = String(identity_arr[identity_arr.size() - 1]) if not identity_arr.is_empty() else ""
	_title_lb.text = name_txt
	_subtitle_lb.text = ("%s · %s" % [org_txt, identity_txt]) if not org_txt.is_empty() else identity_txt
	var ppath: String = String(defs.get("portrait", ""))
	_portrait.texture = load(ppath) as Texture2D if not ppath.is_empty() and ResourceLoader.exists(ppath) else null

	_fill_six()
	_fill_profile(name_txt, org_txt, identity_txt, note_txt)
	_fill_talents()


func _fill_six() -> void:
	for c in _six_box.get_children():
		_six_box.remove_child(c)
		c.queue_free()
	var six: Dictionary = COMPANION_DB.LEINNING_SIX
	var host := CenterContainer.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_six_box.add_child(host)
	var radar := RADAR_SCRIPT.new()
	radar.name = "CompanionRadar"
	radar.custom_minimum_size = Vector2(240, 200)
	radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(radar)
	radar.setup(_ReadOnlySix.new(six), ATTRIBUTES_SCRIPT.ORDER, ATTRIBUTES_SCRIPT.NAMES)


func _fill_profile(name_txt: String, org_txt: String, identity_txt: String, note_txt: String) -> void:
	for c in _profile_box.get_children():
		_profile_box.remove_child(c)
		c.queue_free()
	_profile_box.add_child(_label("人物介绍", 12, GOLD))
	var line := ColorRect.new()
	line.color = Color("4b4438")
	line.custom_minimum_size = Vector2(0, 1)
	_profile_box.add_child(line)
	# 字段照朱瑶：来处 / 年岁 / 性格；乐绾宁角色卡没写年岁，填「—」不编造
	var fields: Array = [
		{"label": "来处", "value": org_txt},
		{"label": "年岁", "value": "—"},
		{"label": "性格", "value": "开朗 · 爱笑 · 出手利落"},
	]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	for f in fields:
		var k := _label(String(f["label"]), 9, Color("8d8676"))
		k.custom_minimum_size = Vector2(26, 0)
		grid.add_child(k)
		var val := _label(String(f["value"]), 9, TEXT)
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		grid.add_child(val)
	_profile_box.add_child(grid)

	var bio_view := Control.new()
	bio_view.custom_minimum_size = Vector2(0, 44)
	bio_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bio_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_profile_box.add_child(bio_view)
	var bio := _label(note_txt, 9, Color("c9c0aa"))
	bio.name = "Bio"
	bio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bio.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	bio.set_anchors_preset(Control.PRESET_FULL_RECT)
	bio_view.add_child(bio)


func _fill_talents() -> void:
	for c in _talent_box.get_children():
		_talent_box.remove_child(c)
		c.queue_free()
	for tid in COMPANION_DB.LEINNING_TALENTS:
		var id := String(tid)
		if not TALENT_SCRIPT.has(id):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		var dot := ColorRect.new()
		dot.color = TALENT_SCRIPT.rarity_color(id)
		dot.custom_minimum_size = Vector2(3, 3)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(dot)
		var nm := _label(TALENT_SCRIPT.name_of(id), 9, TALENT_SCRIPT.rarity_color(id))
		nm.custom_minimum_size = Vector2(52, 0)
		row.add_child(nm)
		var def: Dictionary = TALENT_SCRIPT.def_of(id)
		var desc := _label(String(def.get("desc", "")), 8, Color("8d8676"))
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(desc)
		_talent_box.add_child(row)


func _on_shade_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close()


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.border_width_left = width
	sb.border_width_right = width
	sb.border_width_top = width
	sb.border_width_bottom = width
	return sb


## 只读六维数据源：stat_radar 只调 value()/can_allocate()，这里把角色卡字典喂给它。
class _ReadOnlySix extends RefCounted:
	var six: Dictionary

	func _init(s: Dictionary) -> void:
		six = s

	func value(id: String) -> int:
		return int(six.get(id, 0))

	func can_allocate(_id: String) -> bool:
		return false

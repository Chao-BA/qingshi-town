extends CanvasLayer
## 图鉴「物品录」（P 键 / 右侧第三块木牌打开）。T 键 2026-12-16 起让给任务日志。
##
## 只收「曾经拥有过」的物品：main.discovered 只增不减，卖掉也不撤销。
## 没见过的格子显示问号，名字、描述、价格一律不泄露。
## 风格照 quest_ui / inventory_ui：深木底 + 金边 + 金/灰字，滚轮隐藏但能翻。

signal closed

const ENEMY_DB_SCRIPT := preload("res://scripts/enemy_db.gd")
const MARTIAL_SCRIPT := preload("res://scripts/martial.gd")

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const ROW_BG := Color("14130f")
const ROW_BG_ON := Color("2f2a20")
const BORDER := Color("4b4438")
const SEL_BORDER := Color("d8bb78")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")

const PANEL_W := 620.0
const PANEL_H := 358.0
const ALL := "all"
const TAB_ITEM := "item"
const TAB_MARTIAL := "martial"
const TAB_ENEMY := "enemy"

## 敌人录收录顺序（不含野狗：它是之后驯兽玩法的实验动物，不是敌人）。
const ENEMY_IDS := ["bandit", "wolf", "snake", "heidadafeng",
	"caobang_thug", "caobang_boatman", "quarry_foreman", "caobang_helmsman"]
## 2026-12-24 用户定：敌人录按「势力」分侧栏大类，「实力」分右上角下拉；
## 青蛇与野狼归为野兽；黑山寨=山贼+黑大风；淮水漕帮=打手+船手+沈观澜；淮陵采石场=石大夯。
const ENEMY_FACTIONS := [
	{"id": "beast", "label": "野兽"},
	{"id": "heishan", "label": "黑山寨"},
	{"id": "caobang", "label": "淮水漕帮"},
	{"id": "quarry", "label": "淮陵采石场"},
]
const ENEMY_FACTION_OF := {
	"snake": "beast", "wolf": "beast",
	"bandit": "heishan", "heidadafeng": "heishan",
	"caobang_thug": "caobang", "caobang_boatman": "caobang", "caobang_helmsman": "caobang",
	"quarry_foreman": "quarry",
}
const ENEMY_TIERS := [
	{"id": "mob", "label": "杂兵"},
	{"id": "elite", "label": "精英"},
	{"id": "boss", "label": "头目"},
]
const MARTIAL_GRADES := [
	{"id": "bing", "label": "丙"},
	{"id": "yi", "label": "乙"},
	{"id": "jia", "label": "甲"},
]
## 敌人向右看头像（暂无专属贴图的人类敌人先用同规格人形头像占位，后续换图只改这里）。
const ENEMY_PORTRAIT := {
	"bandit": "bandit", "wolf": "wolf", "snake": "snake", "heidadafeng": "heidadafeng",
	"caobang_thug": "caobang", "caobang_boatman": "caobang",
	"quarry_foreman": "shidahang", "caobang_helmsman": "heidadafeng",
}

var inventory: Inventory
var discovered: Dictionary = {}      # 直接持有 main 的那份（引用），发现一件这里立刻能读到
var enemy_seen: Dictionary = {}      # {敌人id: true} 遭遇即解锁
var enemy_kills: Dictionary = {}     # {敌人id: 次数}

var _open := false
var _tab := TAB_ITEM
var _cat := ALL
var _sel := ""
var _root: Control
var _cat_box: VBoxContainer
var _cat_scroll: ScrollContainer
var _grid_card: PanelContainer
var _grid: GridContainer
var _filter_btn: Button
var _filter_drop: PanelContainer
var _status: Label
var _count_lb: Label
var _d_icon_box: Control
var _d_name: Label
var _d_meta: Label
var _d_desc: Label
var _desc_scroll: ScrollContainer

var _shown: Array = []               # 当前分类下显示的 id（含未发现），供自检读
var _all_ids: Array = []
var _martial_ids: Array = []         # 武学录 21 门（测试版全亮）
var _learned: Array = []             # 主角已习得武学，详情里标「已习得/未习得」
var _tab_btns: Dictionary = {}       # tab -> Button


func _ready() -> void:
	layer = 20                       # 与行囊/任务同层；打开前互相关闭
	visible = false
	_all_ids = ItemMeta.ordered_ids(ItemDB.ITEMS.keys())
	_martial_ids = ItemMeta.ordered_ids(MARTIAL_SCRIPT.MARTIALS.keys())
	_build_ui()


func is_open() -> bool:
	return _open


func selected_id() -> String:
	return _sel


func shown_ids() -> Array:
	return _shown.duplicate()


func category() -> String:
	return _cat


func open(inv: Inventory, found: Dictionary, seen: Dictionary = {}, kills: Dictionary = {},
		learned: Array = []) -> void:
	inventory = inv
	discovered = found
	enemy_seen = seen
	enemy_kills = kills
	_learned = learned.duplicate()
	_open = true
	visible = true
	_sel = ""
	_cat = ALL
	refresh()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	closed.emit()


func refresh() -> void:
	if not _open or _cat_box == null:
		return
	_refresh_categories()
	_refresh_filter_btn()
	_refresh_grid()
	_refresh_detail()


# ---------------- 界面搭建 ----------------
func _build_ui() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	_root = root

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.04, 0.05, 0.68)
	root.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "CodexPanel"
	# 2026-12-24：固定尺寸；介绍再长也只滚不撑框（子容器最小尺寸全部锁死）
	panel.custom_minimum_size = Vector2(PANEL_W, PANEL_H)
	panel.size = Vector2(PANEL_W, PANEL_H)
	panel.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 4))
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 9)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)
	col.add_child(_build_header())

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	body.add_child(_build_categories())
	body.add_child(_build_grid())
	body.add_child(_build_detail())
	col.add_child(_build_bottom())
	_build_filter_dropdown()
	# 等主框排完布局，再把下拉按钮贴到物品格卡片右上角
	call_deferred("_position_filter_btn")


## 物品格右上角「全部 ▾」下拉：照 trade_ui 口径，按钮浮在列表外沿，不占格子区尺寸
func _build_filter_dropdown() -> void:
	var filt := Button.new()
	filt.name = "CodexFilterBtn"
	filt.text = "全部 ▾"
	filt.custom_minimum_size = Vector2(0, 16)
	filt.focus_mode = Control.FOCUS_NONE
	filt.add_theme_font_size_override("font_size", 9)
	filt.add_theme_color_override("font_color", TEXT)
	var fsb := _box(Color("2a251d"), BORDER, 1, 2)
	fsb.content_margin_left = 5
	fsb.content_margin_right = 5
	fsb.content_margin_top = 2
	fsb.content_margin_bottom = 2
	filt.add_theme_stylebox_override("normal", fsb)
	filt.add_theme_stylebox_override("hover", _box(Color("3a3327"), GOLD, 1, 2))
	filt.add_theme_stylebox_override("pressed", _box(Color("3a3327"), GOLD, 1, 2))
	filt.pressed.connect(_on_filter_pressed)
	_root.add_child(filt)
	_filter_btn = filt

	var drop := PanelContainer.new()
	drop.name = "CodexFilterDrop"
	drop.visible = false
	drop.mouse_filter = Control.MOUSE_FILTER_STOP
	drop.add_theme_stylebox_override("panel", _box(Color("201d18"), GOLD, 1, 2))
	_root.add_child(drop)
	_filter_drop = drop


func _position_filter_btn() -> void:
	if _filter_btn == null or _grid_card == null:
		return
	# 按钮右下角贴齐物品格卡片右上角，仅略微压在卡片上沿，不挤占格子也不另起方框
	var x := _grid_card.global_position.x + _grid_card.size.x - _filter_btn.size.x
	var y := _grid_card.global_position.y - _filter_btn.size.y + 2.0
	_filter_btn.global_position = Vector2(x, y)
	if _filter_drop != null and _filter_drop.visible:
		_filter_drop.global_position = _filter_btn.global_position + Vector2(0, _filter_btn.size.y)


func _on_filter_pressed() -> void:
	if _filter_drop == null or _filter_btn == null:
		return
	_rebuild_filter_drop()
	if _filter_drop.visible:
		_filter_drop.visible = false
		return
	_position_filter_btn()
	_filter_drop.custom_minimum_size.x = _filter_btn.size.x
	_filter_drop.global_position = _filter_btn.global_position + Vector2(0, _filter_btn.size.y)
	_filter_drop.visible = true


func _hide_filter_drop() -> void:
	if _filter_drop != null:
		_filter_drop.visible = false


func _rebuild_filter_drop() -> void:
	if _filter_drop == null:
		return
	for c in _filter_drop.get_children():
		_filter_drop.remove_child(c)
		c.queue_free()
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 0)
	_filter_drop.add_child(dv)
	var idx := 0
	for sc in filter_options(_tab, _active_big_cat()):
		var sd: Dictionary = sc
		var sid := String(sd.get("id", ""))
		var label := String(sd.get("label", sid))
		var it := Button.new()
		it.name = "FilterItem_%d" % idx
		idx += 1
		it.text = label
		it.alignment = HORIZONTAL_ALIGNMENT_CENTER
		it.custom_minimum_size = Vector2(0, 16)
		it.focus_mode = Control.FOCUS_NONE
		it.add_theme_font_size_override("font_size", 9)
		it.add_theme_color_override("font_color", GOLD if sid == _cat else TEXT)
		it.add_theme_color_override("font_hover_color", GOLD)
		it.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		it.add_theme_stylebox_override("hover", _box(Color("3a3327"), GOLD, 1, 2))
		it.add_theme_stylebox_override("pressed", _box(Color("3a3327"), GOLD, 1, 2))
		it.pressed.connect(_on_sub_pressed.bind(sid))
		dv.add_child(it)


func _build_header() -> Control:
	var bar := HBoxContainer.new()
	bar.name = "Header"
	bar.custom_minimum_size = Vector2(0, 28)
	bar.add_theme_constant_override("separation", 6)
	# 2026-12-24：顶部「物品录 / 武学录 / 敌人录」页签
	for tab in [TAB_ITEM, TAB_MARTIAL, TAB_ENEMY]:
		var b := Button.new()
		b.name = "CodexTab_" + tab
		b.text = "物品录" if tab == TAB_ITEM else ("武学录" if tab == TAB_MARTIAL else "敌人录")
		b.custom_minimum_size = Vector2(60, 26)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_stylebox_override("normal", _box(Color("24211b"), Color("4b4438"), 1, 3))
		b.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
		b.add_theme_color_override("font_color", TEXT)
		b.pressed.connect(_on_tab_pressed.bind(tab))
		_tab_btns[tab] = b
		bar.add_child(b)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	_count_lb = _label("", 10, DIM)
	_count_lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(_count_lb)
	# 2026-12-23 用户定全局口径：页面退出按钮一律右上角「×」
	var close_btn := Button.new()
	close_btn.name = "CodexClose"
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(28, 26)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 14)
	close_btn.add_theme_stylebox_override("normal", _box(Color("24211b"), Color("4b4438"), 1, 3))
	close_btn.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	close_btn.add_theme_color_override("font_color", TEXT)
	close_btn.pressed.connect(close)
	bar.add_child(close_btn)
	return bar


func _build_categories() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(122, 0)
	card.add_theme_stylebox_override("panel", _box(INNER, BORDER, 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 5)
	m.add_theme_constant_override("margin_top", 5)
	m.add_theme_constant_override("margin_right", 5)
	m.add_theme_constant_override("margin_bottom", 5)
	card.add_child(m)
	var scroll := ScrollContainer.new()
	scroll.name = "CodexCatScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	m.add_child(scroll)
	_cat_scroll = scroll
	_cat_box = VBoxContainer.new()
	_cat_box.name = "CodexCategories"
	_cat_box.add_theme_constant_override("separation", 4)
	_cat_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_cat_box)
	return card


func _build_grid() -> Control:
	var card := PanelContainer.new()
	card.name = "CodexGridCard"
	card.custom_minimum_size = Vector2(230, 0)
	card.add_theme_stylebox_override("panel", _box(INNER, BORDER, 1, 3))
	_grid_card = card
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 6)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_right", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	card.add_child(m)
	var scroll := ScrollContainer.new()
	scroll.name = "CodexScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	m.add_child(scroll)
	_grid = GridContainer.new()
	_grid.name = "CodexGrid"
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 4)
	_grid.add_theme_constant_override("v_separation", 4)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)
	return card


func _build_detail() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(210, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box(INNER, BORDER, 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 9)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_right", 9)
	m.add_theme_constant_override("margin_bottom", 8)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	m.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 7)
	v.add_child(top)
	_d_icon_box = Control.new()
	_d_icon_box.custom_minimum_size = Vector2(32, 32)
	top.add_child(_d_icon_box)
	var namebox := VBoxContainer.new()
	namebox.add_theme_constant_override("separation", 1)
	namebox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(namebox)
	_d_name = _label("", 13, TEXT)
	_d_name.custom_minimum_size = Vector2(150, 0)   # 锁宽，长名字不撑框
	namebox.add_child(_d_name)
	_d_meta = _label("", 9, DIM)
	_d_meta.custom_minimum_size = Vector2(150, 0)
	_d_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	namebox.add_child(_d_meta)

	var line := ColorRect.new()
	line.color = BORDER
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)
	# 介绍再长也只在这块滚动区里滚，不把整张图鉴框撑大
	_desc_scroll = ScrollContainer.new()
	_desc_scroll.name = "CodexDescScroll"
	_desc_scroll.custom_minimum_size = Vector2(0, 40)
	_desc_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_desc_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_desc_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_desc_scroll)
	var desc_box := VBoxContainer.new()
	desc_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desc_scroll.add_child(desc_box)
	_d_desc = _label("", 11, DIM)
	_d_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_desc.custom_minimum_size = Vector2(188, 0)
	desc_box.add_child(_d_desc)
	return card


func _build_bottom() -> Control:
	var bar := HBoxContainer.new()
	bar.custom_minimum_size = Vector2(0, 20)
	_status = _label("", 10, DIM)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_status)
	return bar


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


# ---------------- 刷新 ----------------
## 物品录左栏：全部 → 每个大类 → 该大类下实际有物品的小分类（不显示空小类）。
## 分类 key：大类 "cat:<cat>"（兼容旧裸 id）、小类 "sub:<cat>:<sub>"。
static func item_categories() -> Array:
	var all_ids := ItemMeta.ordered_ids(ItemDB.ITEMS.keys())
	var out: Array = [{"id": ALL, "label": "全部", "indent": 0}]
	for c in ItemMeta.CATEGORIES:
		var cid := String((c as Dictionary).get("id", ""))
		var cname := String((c as Dictionary).get("label", cid))
		out.append({"id": "cat:" + cid, "label": cname, "indent": 0})
		for sg in ItemMeta.subgroups_of(cid):
			var sd: Dictionary = sg
			var sid := String(sd.get("id", ""))
			var total := 0
			for raw in all_ids:
				var iid := String(raw)
				if ItemMeta.category_of(iid) == cid and ItemMeta.sub_of(iid) == sid:
					total += 1
			if total > 0:
				out.append({"id": "sub:" + cid + ":" + sid,
					"label": String(sd.get("label", sid)), "indent": 1})
	return out


## 侧栏大类：物品录=物品大类；武学录=武学类别；敌人录=势力
func _refresh_categories() -> void:
	for c in _cat_box.get_children():
		_cat_box.remove_child(c)
		c.queue_free()

	var cats: Array
	if _tab == TAB_ENEMY:
		cats = [{"id": ALL, "label": "全部"}] as Array
		cats.append_array(ENEMY_FACTIONS)
	elif _tab == TAB_MARTIAL:
		cats = [{"id": ALL, "label": "全部"}] as Array
		cats.append_array(martial_categories())
	else:
		cats = [{"id": ALL, "label": "全部"}] as Array
		for c in ItemMeta.CATEGORIES:
			cats.append(c)
	var on_cat := _active_big_cat()
	for c in cats:
		var cd: Dictionary = c
		var cid := String(cd.get("id", ""))
		var ids := _ids_in(cid if cid != ALL else ALL)
		var got := 0
		for id in ids:
			if _found(String(id)):
				got += 1
		_cat_box.add_child(_build_cat_row(cid, String(cd.get("label", cid)), got, ids.size(),
			0, cid == on_cat))


## 武学录侧栏大类（按 data/martials.json 的 kind_label，只列实际有武学的类别）
func martial_categories() -> Array:
	var out: Array = []
	var labels: Array = []
	for raw in _martial_ids:
		var lb := String(MARTIAL_SCRIPT.MARTIALS.get(String(raw), {}).get("kind_label", ""))
		if not lb.is_empty() and not labels.has(lb):
			labels.append(lb)
	for lb in labels:
		out.append({"id": lb, "label": lb})
	return out


## 当前选中的大类（裸 id 或 ALL，与侧栏行对齐）
func _active_big_cat() -> String:
	if _cat.begins_with("sub:"):
		var parts := _cat.split(":")
		if parts.size() >= 3:
			return parts[1]
	if _cat.begins_with("cat:") or _cat.begins_with("fac:"):
		return _cat.substr(4)
	if _cat.begins_with("kind:"):
		return _cat.substr(5)
	if _cat.begins_with("tier:") or _cat.begins_with("grade:"):
		var parts := _cat.split(":")
		if parts.size() >= 2:
			return parts[1]
	return _cat


## 物品格右上角下拉按钮文字随当前小类变化；三个页签都有这个按钮
func _refresh_filter_btn() -> void:
	_hide_filter_drop()
	if _filter_btn == null:
		return
	_filter_btn.visible = true
	var label := "全部"
	for sc in filter_options(_tab, _active_big_cat()):
		var sd: Dictionary = sc
		if String(sd.get("id", "")) == _cat:
			label = String(sd.get("label", "全部"))
			break
	_filter_btn.text = "%s ▾" % label
	_position_filter_btn()


## 给定页签与大类（裸 id 或 ALL）返回该大类专属的「全部 + 非空次级分类」选项
static func filter_options(tab: String, big_cat: String) -> Array:
	if tab == TAB_ENEMY:
		var eout: Array = [{"id": ("fac:" + big_cat) if big_cat != ALL else ALL, "label": "全部"}]
		for td in ENEMY_TIERS:
			var tid := String((td as Dictionary).get("id", ""))
			var total := 0
			for raw in ENEMY_IDS:
				var eid := String(raw)
				if ENEMY_FACTION_OF.get(eid, "") != big_cat and big_cat != ALL:
					continue
				if String(ENEMY_DB_SCRIPT.DEFS.get(eid, {}).get("tier", "")) == tid:
					total += 1
			if total > 0:
				eout.append({"id": "tier:" + big_cat + ":" + tid,
					"label": String((td as Dictionary).get("label", tid))})
		return eout
	if tab == TAB_MARTIAL:
		var mout: Array = [{"id": ("kind:" + big_cat) if big_cat != ALL else ALL, "label": "全部"}]
		var mids := ItemMeta.ordered_ids(MARTIAL_SCRIPT.MARTIALS.keys())
		for gd in MARTIAL_GRADES:
			var gid := String((gd as Dictionary).get("id", ""))
			var total := 0
			for raw in mids:
				var mid := String(raw)
				var def: Dictionary = MARTIAL_SCRIPT.MARTIALS.get(mid, {})
				if big_cat != ALL and String(def.get("kind_label", "")) != big_cat:
					continue
				var tier := String(QualityDB.tier_of(mid))
				if tier.begins_with(gid):
					total += 1
			if total > 0:
				mout.append({"id": "grade:" + big_cat + ":" + gid,
					"label": String((gd as Dictionary).get("label", gid))})
		return mout
	return sub_categories_of(big_cat)


## 物品录：给定大类（裸 id 或 "cat:<id>"）返回「全部 + 非空小分类」选项定义
static func sub_categories_of(big_cat: String) -> Array:
	var cid := big_cat.substr(4) if big_cat.begins_with("cat:") else big_cat
	var valid := false
	for c in ItemMeta.CATEGORIES:
		if String((c as Dictionary).get("id", "")) == cid:
			valid = true
			break
	if not valid:
		return [{"id": ALL, "label": "全部"}]
	var all_ids := ItemMeta.ordered_ids(ItemDB.ITEMS.keys())
	var out: Array = [{"id": "cat:" + cid, "label": "全部"}]
	for sg in ItemMeta.subgroups_of(cid):
		var sd: Dictionary = sg
		var sid := String(sd.get("id", ""))
		var total := 0
		for raw in all_ids:
			var iid := String(raw)
			if ItemMeta.category_of(iid) == cid and ItemMeta.sub_of(iid) == sid:
				total += 1
		if total > 0:
			out.append({"id": "sub:" + cid + ":" + sid,
				"label": String(sd.get("label", sid))})
	return out


func _found(id: String) -> bool:
	if _tab == TAB_MARTIAL:
		return true   # 2026-12-24 用户定：测试版武学录 21 门全亮
	return enemy_seen.has(id) if _tab == TAB_ENEMY else discovered.has(id)


func _id_list() -> Array:
	if _tab == TAB_ENEMY:
		return ENEMY_IDS
	if _tab == TAB_MARTIAL:
		return _martial_ids
	return _all_ids


func _ids_in(cat: String) -> Array:
	var out: Array = []
	for raw in _id_list():
		var id := String(raw)
		if cat == ALL:
			out.append(id)
		elif _tab == TAB_ENEMY:
			if cat.begins_with("tier:"):
				var parts := cat.split(":")
				if parts.size() >= 3:
					var fac_ok := parts[1] == ALL or String(ENEMY_FACTION_OF.get(id, "")) == parts[1]
					if fac_ok and String(ENEMY_DB_SCRIPT.DEFS.get(id, {}).get("tier", "")) == parts[2]:
						out.append(id)
			elif cat.begins_with("fac:"):
				if String(ENEMY_FACTION_OF.get(id, "")) == cat.substr(4):
					out.append(id)
			elif cat in ["mob", "elite", "boss"]:
				if String(ENEMY_DB_SCRIPT.DEFS.get(id, {}).get("tier", "")) == cat:
					out.append(id)
			elif String(ENEMY_FACTION_OF.get(id, "")) == cat:
				out.append(id)
		elif _tab == TAB_MARTIAL:
			var def: Dictionary = MARTIAL_SCRIPT.MARTIALS.get(id, {})
			if cat.begins_with("grade:"):
				var parts := cat.split(":")
				if parts.size() >= 3:
					var kind_ok := parts[1] == ALL or String(def.get("kind_label", "")) == parts[1]
					if kind_ok and String(QualityDB.tier_of(id)).begins_with(parts[2]):
						out.append(id)
			elif cat.begins_with("kind:"):
				if String(def.get("kind_label", "")) == cat.substr(5):
					out.append(id)
			elif String(def.get("kind_label", "")) == cat:
				out.append(id)
		elif cat.begins_with("sub:"):
			var parts := cat.split(":")
			if parts.size() >= 3 and ItemMeta.category_of(id) == parts[1] \
					and ItemMeta.sub_of(id) == parts[2]:
				out.append(id)
		else:
			var c := cat.substr(4) if cat.begins_with("cat:") else cat
			if ItemMeta.category_of(id) == c:
				out.append(id)
	return out


func _build_cat_row(cid: String, label: String, got: int, total: int,
		indent: int = 0, force_on: bool = false) -> Control:
	var on := force_on
	var is_sub := indent > 0
	var row := PanelContainer.new()
	row.name = "CatRow_" + cid.replace(":", "_")
	row.custom_minimum_size = Vector2(0, 24 if is_sub else 26)
	row.add_theme_stylebox_override("panel", _box(ROW_BG_ON if on else ROW_BG,
		SEL_BORDER if on else BORDER, 1, 2))
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.gui_input.connect(_on_cat_input.bind(cid))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 14 if is_sub else 5)
	m.add_theme_constant_override("margin_top", 1)
	m.add_theme_constant_override("margin_right", 4)
	m.add_theme_constant_override("margin_bottom", 1)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(h)
	var name_lb := _label(("· " if is_sub else "") + label, 11 if not is_sub else 10,
		GOLD if on else (TEXT if not is_sub else DIM))
	name_lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(name_lb)
	var cnt_lb := _label("%d/%d" % [got, total], 9, DIM)
	cnt_lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(cnt_lb)
	return row


func _refresh_grid() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_shown = _ids_in(_cat)

	# 当前选中的不在这一类里就退回第一条（已发现的优先，别一进来就盯着问号）
	if _shown.size() > 0 and not _shown.has(_sel):
		_sel = ""
		if _found(String(_shown[0])):
			_sel = String(_shown[0])
		else:
			for id in _shown:
				if _found(String(id)):
					_sel = String(id)
					break
			if _sel == "":
				_sel = String(_shown[0])

	for id in _shown:
		_grid.add_child(_build_cell(String(id)))

	var ids := _id_list()
	var got := 0
	for id in ids:
		if _found(String(id)):
			got += 1
	_count_lb.text = "已收录 %d / %d" % [got, ids.size()]
	_status.text = ("T / Esc 关闭　·　左键点条目看详情　·　测试版敌人录全收录"
		if _tab == TAB_ENEMY else ("T / Esc 关闭　·　左键点条目看详情　·　测试版武学录全亮"
		if _tab == TAB_MARTIAL else "T / Esc 关闭　·　左键点条目看详情　·　未收录的留白待寻"))
	for tab in _tab_btns.keys():
		var b: Button = _tab_btns[tab] as Button
		if b != null:
			var on := _tab == String(tab)
			b.add_theme_color_override("font_color", GOLD if on else DIM)
			b.add_theme_stylebox_override("normal", _box(Color("3a3327") if on else Color("24211b"),
				SEL_BORDER if on else Color("4b4438"), 1, 3))
	_refresh_detail()


func _cell_border(id: String, on: bool) -> Color:
	# 未发现的格子不泄露品质，一律灰边；已发现的物品按品质色
	if not _found(id):
		return SEL_BORDER if on else BORDER
	if (_tab == TAB_ITEM or _tab == TAB_MARTIAL) and QualityDB.has_quality(id) \
			and QualityDB.tier_of(id) != QualityDB.DEFAULT_TIER:
		return QualityDB.color_of(id)
	return SEL_BORDER if on else BORDER


func _build_cell(id: String) -> Control:
	var found := _found(id)
	var on := id == _sel
	var cell := PanelContainer.new()
	cell.custom_minimum_size = Vector2(40, 40)
	cell.add_theme_stylebox_override("panel", _box(ROW_BG_ON if on else ROW_BG,
		_cell_border(id, on), 1, 2))
	cell.mouse_filter = Control.MOUSE_FILTER_STOP
	cell.gui_input.connect(_on_cell_input.bind(id))
	cell.name = "Cell_" + id

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(center)

	if found:
		var tex := _entry_tex(id)
		if tex != null:
			var icon := TextureRect.new()
			icon.texture = tex
			icon.custom_minimum_size = Vector2(28, 28)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			center.add_child(icon)
	else:
		var q := _label("?", 17, Color("5a5347"))
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		center.add_child(q)
	return cell


func _entry_tex(id: String) -> Texture2D:
	return _load_enemy_portrait(id) if _tab == TAB_ENEMY else ItemDB.icon(id)


## 敌人向右看头像；新 PNG 未走编辑器导入时直接读盘（与 battle_field.gd 同口径）。
static func _load_enemy_portrait(id: String) -> Texture2D:
	var key := String(ENEMY_PORTRAIT.get(id, ""))
	if key.is_empty():
		return null
	var p := "res://assets/portraits_battle/%s_right.png" % key
	if ResourceLoader.exists(p):
		return load(p) as Texture2D
	var abs_p := ProjectSettings.globalize_path(p)
	if not FileAccess.file_exists(abs_p):
		return null
	var img := Image.load_from_file(abs_p)
	if img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


func _refresh_detail() -> void:
	if _desc_scroll != null:
		_desc_scroll.scroll_vertical = 0
	if _status != null:
		_status.text = _status.text.replace("　·　滚轮下滑看完整介绍", "")
	call_deferred("_hint_desc_scroll")
	for c in _d_icon_box.get_children():
		_d_icon_box.remove_child(c)
		c.queue_free()

	if _tab == TAB_ENEMY:
		_refresh_enemy_detail()
		return
	if _tab == TAB_MARTIAL:
		_refresh_martial_detail()
		return

	if _sel == "":
		_d_name.text = "物品录"
		_d_name.add_theme_color_override("font_color", GOLD)
		_d_meta.text = ""
		_d_desc.text = "左键点一格，看看收了什么。"
		return

	if not discovered.has(_sel):
		_d_name.text = "？？？"
		_d_name.add_theme_color_override("font_color", DIM)
		_d_meta.text = ItemMeta.label_of(ItemMeta.category_of(_sel)) + " · 尚未收录"
		_d_desc.text = "还没见过这东西。\n在镇上走走，或买一件、捡一件，就能记进册子。"
		return

	var tex := ItemDB.icon(_sel)
	if tex != null:
		var icon := TextureRect.new()
		icon.texture = tex
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_d_icon_box.add_child(icon)

	_d_name.text = ItemDB.display_name(_sel)
	_d_name.add_theme_color_override("font_color", QualityDB.color_of(_sel))
	var held := 0 if inventory == null else inventory.count_of(_sel)
	var price := ItemDB.buy_price(_sel)
	var sell := ItemDB.sell_price(_sel)
	var meta := ""
	var qfull := QualityDB.full_label(_sel)
	if qfull != "":
		meta += "[%s] " % qfull
	meta += "%s　·　持有 %d" % [ItemMeta.full_label_of(_sel), held]
	if price > 0:
		meta += "　·　买 %d 文" % price
	elif sell > 0:
		meta += "　·　卖 %d 文" % sell
	_d_meta.text = meta
	_d_desc.text = ItemDB.description(_sel)


## 武学录详情：测试版 21 门全亮，显示品阶、类别、是否已习得、效果与数值（不泄露未公开的招式）
func _refresh_martial_detail() -> void:
	if _sel == "":
		_d_name.text = "武学录"
		_d_name.add_theme_color_override("font_color", GOLD)
		_d_meta.text = ""
		_d_desc.text = "左键点一格，看看江湖武学。"
		return
	if not MARTIAL_SCRIPT.MARTIALS.has(_sel):
		return
	var m := MARTIAL_SCRIPT.new()
	var tex := ItemDB.icon(_sel)
	if tex != null:
		var icon := TextureRect.new()
		icon.texture = tex
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_d_icon_box.add_child(icon)
	var def: Dictionary = MARTIAL_SCRIPT.MARTIALS[_sel]
	_d_name.text = m.name_of(_sel)
	_d_name.add_theme_color_override("font_color", QualityDB.color_of(_sel))
	var qfull := QualityDB.full_label(_sel)
	_d_meta.text = ("[%s] " % qfull if qfull != "" else "") \
		+ "%s · %s" % [String(def.get("kind_label", "")),
		"已习得" if _learned.has(_sel) else "未习得"]
	var txt := String(def.get("effect", ""))
	var rows: Array = m.detail_rows(_sel)
	if not rows.is_empty():
		txt += "\n\n"
		for row in rows:
			var rd: Dictionary = row
			txt += "· %s %s\n" % [String(rd.get("label", "")), String(rd.get("value", ""))]
	_d_desc.text = txt


func _refresh_enemy_detail() -> void:
	if _sel == "":
		_d_name.text = "敌人录"
		_d_name.add_theme_color_override("font_color", GOLD)
		_d_meta.text = ""
		_d_desc.text = "左键点一格，看看遭遇过谁。"
		return
	var d: Dictionary = ENEMY_DB_SCRIPT.DEFS.get(_sel, {})
	if not enemy_seen.has(_sel):
		_d_name.text = "？？？"
		_d_name.add_theme_color_override("font_color", DIM)
		_d_meta.text = "尚未遭遇"
		_d_desc.text = "在青石镇周边遭遇此人后，才会记入敌人录。"
		return
	var tex := _load_enemy_portrait(_sel)
	if tex != null:
		var icon := TextureRect.new()
		icon.texture = tex
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_d_icon_box.add_child(icon)
	_d_name.text = String(d.get("name", _sel))
	_d_name.add_theme_color_override("font_color", GOLD)
	var tier := String(d.get("tier", "mob"))
	var tier_name: String = String({"mob": "杂兵", "elite": "精英", "boss": "头目"}.get(tier, tier))
	# 2026-12-23 用户定：敌人录不列具体数值（等级/六维/装备/武学/击杀数），
	# 只写身份、地区、介绍与掉落物；详细数值仍在战斗内的查看信息板里。
	var region_id := String(d.get("region", ""))
	var rdef: Dictionary = ENEMY_DB_SCRIPT.REGIONS.get(region_id, {})
	var region_name := String(rdef.get("name", ""))
	var fac_name := ""
	var fac_id := String(ENEMY_FACTION_OF.get(_sel, ""))
	for f in ENEMY_FACTIONS:
		if String((f as Dictionary).get("id", "")) == fac_id:
			fac_name = String((f as Dictionary).get("label", ""))
			break
	_d_meta.text = fac_name + " · " + tier_name \
		+ ("　·　" + region_name if not region_name.is_empty() else "")
	var txt := String(d.get("desc", ""))
	var drops: Array = []
	for raw in d.get("loot", []):
		if not (raw is Dictionary):
			continue
		var dd: Dictionary = raw
		var did := String(dd.get("id", ""))
		if did.is_empty():
			continue
		var pct := int(round(float(dd.get("chance", 1.0)) * 100.0))
		var amount := ""
		var lo_min := int(dd.get("min", 1))
		var lo_max := int(dd.get("max", lo_min))
		if lo_max > 1:
			amount = "×%d~%d" % [lo_min, lo_max]
		drops.append("· %s%s　%d%%" % [ItemDB.display_name(did), amount, pct])
	if not drops.is_empty():
		txt += "\n\n掉落：\n" + "\n".join(PackedStringArray(drops))
	else:
		txt += "\n\n掉落：无"
	_d_desc.text = txt


## 介绍比详情栏高时，给底栏补一句滚轮提示（不显示滚动条，沿用项目滚动口径）。
func _hint_desc_scroll() -> void:
	if not _open or _desc_scroll == null or _status == null:
		return
	var bar := _desc_scroll.get_v_scroll_bar()
	if bar == null or bar.max_value <= _desc_scroll.size.y + 2.0:
		return
	if not _status.text.contains("滚轮下滑看完整介绍"):
		_status.text += "　·　滚轮下滑看完整介绍"


# ---------------- 交互 ----------------
func _on_tab_pressed(tab: String) -> void:
	if _tab == tab:
		return
	_tab = tab
	_cat = ALL
	_sel = ""
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	# 下拉打开时点别处收起（按钮与下拉本身 STOP 事件，不会走到这里）
	if _filter_drop != null and _filter_drop.visible \
			and event is InputEventMouseButton and event.pressed:
		_hide_filter_drop()


func _on_cat_input(event: InputEvent, cid: String) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _tab == TAB_ITEM and cid != ALL and not cid.begins_with("cat:") and not cid.begins_with("sub:"):
		_cat = "cat:" + cid   # 侧栏裸大类 id 统一成 cat:<id>，与下拉「全部」项对齐
	elif _tab == TAB_ENEMY and cid != ALL and not cid.begins_with("fac:"):
		_cat = "fac:" + cid   # 敌人录侧栏=势力，下拉=实力
	elif _tab == TAB_MARTIAL and cid != ALL and not cid.begins_with("kind:"):
		_cat = "kind:" + cid  # 武学录侧栏=武学类别，下拉=品阶
	else:
		_cat = cid
	_sel = ""
	_refresh_categories()
	_refresh_filter_btn()
	_refresh_grid()


func _on_sub_pressed(cid: String) -> void:
	_cat = cid
	_sel = ""
	_hide_filter_drop()
	_refresh_categories()
	_refresh_filter_btn()
	_refresh_grid()


func _on_cell_input(event: InputEvent, id: String) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	_sel = id
	# 只换边框，不整块重建 —— 重建会把刚点下的格子换掉，也会让滚轮跳回顶部
	for i in _shown.size():
		var e := String(_shown[i])
		var cell: Control = _grid.get_child(i)
		if cell == null:
			continue
		var on := e == _sel
		cell.add_theme_stylebox_override("panel", _box(ROW_BG_ON if on else ROW_BG,
			_cell_border(e, on), 1, 2))
	_refresh_detail()

extends CanvasLayer
## NPC 送礼页（圆盘「送礼」动作）。布局按用户 2026-12-14 给的参考图：
##   左上 = 头像 + 姓名/所属/关系/喜好；
##   左下 = 按好感门槛解锁的功能与奖励（3 条 + 一条结怨提示）；
##   右侧 = 一整格「她喜欢的」物品，只列背包里真正有的，点一下就送。
##
## 数据不在这里改：扣物品 / 加好感 / 发信赖奖励 / 存档全部由 main 接 gift_requested。
## 本页只负责显示与点击，和 shop_ui / relation_ui 同一套深木金皮肤。

signal gift_requested(npc_id: String, item_id: String)
signal closed

const NPC_INTERACT := preload("res://scripts/npc_interact_db.gd")

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const SLOT_BG := Color("14130f")
const SLOT_BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")
const GREEN := Color("8ce06a")
const RED := Color("c8705a")

const GRID_COLS := 4
const GRID_ROWS := 4
const GRID_MAX := GRID_COLS * GRID_ROWS
const ICON_SIZE := 36.0

var rel                      # relationship.gd 实例，由 main 注入
var inventory                # Inventory，由 main 注入

var _npc_id := ""
var _open := false
var _title_lb: Label
var _tier_lb: Label
var _name_lb: Label
var _org_lb: Label
var _rel_lb: Label
var _likes_lb: Label
var _portrait: TextureRect
var _hint_lb: Label
var _perk_box: VBoxContainer
var _grid: GridContainer
var _slot_ids: Array = []     # 每格当前对应的物品 id；空位为 ""
var _status_lb: Label
var _sticky_status := ""     # 送礼结果提示；刷新列表时别被默认说明冲掉


func _ready() -> void:
	visible = false
	_build_ui()


func is_open() -> bool:
	return _open


func open(p_rel, p_inventory, npc_id: String) -> void:
	rel = p_rel
	inventory = p_inventory
	_npc_id = npc_id
	_sticky_status = ""
	_open = true
	visible = true
	if inventory != null and not inventory.changed.is_connected(_refresh):
		inventory.changed.connect(_refresh)
	if rel != null and rel.has_signal("changed") and not rel.changed.is_connected(_refresh):
		rel.changed.connect(_refresh)
	_refresh()


func close() -> void:
	if not _open:
		return
	_open = false
	_npc_id = ""
	visible = false
	if inventory != null and inventory.changed.is_connected(_refresh):
		inventory.changed.disconnect(_refresh)
	if rel != null and rel.has_signal("changed") and rel.changed.is_connected(_refresh):
		rel.changed.disconnect(_refresh)
	closed.emit()


func set_status(msg: String) -> void:
	_sticky_status = msg
	if _status_lb != null:
		_status_lb.text = msg


## main 结算完送礼后强制刷一次（发奖励会改背包/关系，此时状态行已经写好了）
func refresh() -> void:
	_refresh()


# ---------------- 界面搭建 ----------------
func _init() -> void:
	layer = 28    # 高于行囊(10)/商店(20)，低于圆盘(29)/对话(30)


func _build_ui() -> void:
	var root := Control.new()
	root.name = "GiftRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.04, 0.05, 0.68)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(shade)

	var center := CenterContainer.new()
	center.name = "GiftCenter"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "GiftPanel"
	panel.custom_minimum_size = Vector2(616, 376)
	panel.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 4))
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.name = "GiftMargin"
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.name = "GiftCol"
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)

	# 顶栏
	var top := HBoxContainer.new()
	top.custom_minimum_size = Vector2(0, 26)
	top.add_theme_constant_override("separation", 8)
	_title_lb = _label("送礼", 15, GOLD)
	_title_lb.name = "GiftTitle"
	_title_lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title_lb)
	var close_btn := Button.new()
	close_btn.name = "GiftClose"
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(28, 26)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 14)
	close_btn.add_theme_stylebox_override("normal", _box(Color("24211b"), Color("4b4438"), 1, 3))
	close_btn.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	close_btn.add_theme_color_override("font_color", TEXT)
	close_btn.pressed.connect(close)
	top.add_child(close_btn)
	col.add_child(top)

	var body := HBoxContainer.new()
	body.name = "GiftBody"
	body.add_theme_constant_override("separation", 8)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)

	# ---- 左：人物资料 + 信赖奖励 ----
	var left := VBoxContainer.new()
	left.name = "GiftLeft"
	left.custom_minimum_size = Vector2(296, 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 5)
	body.add_child(left)

	var info := PanelContainer.new()
	info.custom_minimum_size = Vector2(0, 72)
	info.add_theme_stylebox_override("panel", _box(INNER, SLOT_BORDER, 1, 3))
	var im := MarginContainer.new()
	im.add_theme_constant_override("margin_left", 6)
	im.add_theme_constant_override("margin_top", 5)
	im.add_theme_constant_override("margin_right", 6)
	im.add_theme_constant_override("margin_bottom", 5)
	info.add_child(im)
	var ih := HBoxContainer.new()
	ih.add_theme_constant_override("separation", 8)
	im.add_child(ih)
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(58, 58)
	frame.add_theme_stylebox_override("panel", _box(SLOT_BG, GOLD, 1, 3))
	ih.add_child(frame)
	_portrait = TextureRect.new()
	_portrait.name = "GiftPortrait"
	_portrait.custom_minimum_size = Vector2(52, 52)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_portrait)

	var info_v := VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.add_theme_constant_override("separation", 1)
	ih.add_child(info_v)
	_tier_lb = _label("陌生（好感 0）", 13, GOLD)
	info_v.add_child(_tier_lb)
	_name_lb = _label("姓名　—", 11, TEXT)
	info_v.add_child(_name_lb)
	_org_lb = _label("所属　—", 11, TEXT)
	info_v.add_child(_org_lb)
	_rel_lb = _label("关系　—", 11, TEXT)
	info_v.add_child(_rel_lb)
	_likes_lb = _label("喜好　—", 10, DIM)
	_likes_lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_v.add_child(_likes_lb)
	left.add_child(info)

	_hint_lb = _label("送礼可以增进关系。", 10, DIM)
	_hint_lb.name = "GiftHint"
	_hint_lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_hint_lb)

	_perk_box = VBoxContainer.new()
	_perk_box.name = "GiftPerks"
	_perk_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_perk_box.add_theme_constant_override("separation", 4)
	left.add_child(_perk_box)

	# ---- 右：只列她喜欢的背包物品 ----
	var right := VBoxContainer.new()
	right.name = "GiftRight"
	right.custom_minimum_size = Vector2(280, 0)
	right.add_theme_constant_override("separation", 5)
	body.add_child(right)
	var head := _label("选择要赠送的物品（点击送出）", 11, GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(head)

	var scroll := ScrollContainer.new()
	scroll.name = "GiftScroll"
	scroll.custom_minimum_size = Vector2(0, 246)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	right.add_child(scroll)
	_grid = GridContainer.new()
	_grid.name = "GiftGrid"
	_grid.columns = GRID_COLS
	_grid.add_theme_constant_override("h_separation", 5)
	_grid.add_theme_constant_override("v_separation", 5)
	scroll.add_child(_grid)
	for i in GRID_MAX:
		_slot_ids.append("")
		_grid.add_child(_make_slot(i))

	_status_lb = _label("", 10, DIM)
	_status_lb.name = "GiftStatus"
	_status_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_status_lb)


func _make_slot(idx: int) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(62, 62)
	panel.add_theme_stylebox_override("panel", _box(SLOT_BG, SLOT_BORDER, 1, 3))
	var btn := Button.new()
	btn.name = "GiftItemBtn"
	btn.custom_minimum_size = Vector2(58, 58)
	btn.add_theme_stylebox_override("normal", _box(Color("201d18"), Color("00000000"), 0, 2))
	btn.add_theme_stylebox_override("hover", _box(Color("3d3629"), GOLD, 1, 2))
	btn.add_theme_stylebox_override("pressed", _box(Color("4d3f2a"), GOLD, 1, 2))
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.disabled = true
	btn.pressed.connect(_on_slot_pressed.bind(idx))
	panel.add_child(btn)
	var c := CenterContainer.new()
	c.name = "IconCenter"
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(c)
	var tex := TextureRect.new()
	tex.name = "GiftItemIcon"
	tex.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(tex)
	var count := _label("", 10, TEXT)
	count.name = "GiftItemCount"
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	count.offset_left = -26.0
	count.offset_top = -16.0
	count.offset_right = -3.0
	count.offset_bottom = -2.0
	btn.add_child(count)
	return panel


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
func _refresh() -> void:
	if not _open or rel == null or _title_lb == null:
		return
	var v: int = rel.value_of(_npc_id)
	var tier: String = rel.tier_of(v)
	var name_text: String = rel.name_of(_npc_id)
	_title_lb.text = name_text + " · 送礼"
	_tier_lb.text = "%s（好感 %+d）" % [tier, v]
	_tier_lb.add_theme_color_override("font_color", rel.tier_color(v))
	_name_lb.text = "姓名　" + name_text
	_org_lb.text = "所属　" + rel.org_of(_npc_id)
	_rel_lb.text = "关系　%s %+d" % [tier, v]
	_rel_lb.add_theme_color_override("font_color", rel.tier_color(v))
	var likes: Array = rel.likes_of(_npc_id)
	var like_names: Array = []
	for it in likes:
		like_names.append(ItemDB.display_name(String(it)))
	_likes_lb.text = "喜好　" + ("、".join(PackedStringArray(like_names)) if not like_names.is_empty() else "暂无记录")
	var ppath: String = rel.portrait_of(_npc_id)
	if ppath != "" and ResourceLoader.exists(ppath):
		_portrait.texture = load(ppath) as Texture2D
		_portrait.visible = _portrait.texture != null
	else:
		_portrait.texture = null
		_portrait.visible = false

	# 左侧提示随档位换一句，和参考图「关系保持得很好…」同位置
	if v >= 80:
		_hint_lb.text = "你们已是至交，最贴心的东西也肯分你。"
	elif v >= 60:
		_hint_lb.text = "你们之间信赖很深，可以获得以下帮助："
	elif v >= 20:
		_hint_lb.text = "关系渐渐熟络，有些好处已经能拿到了："
	elif v >= -20:
		_hint_lb.text = "还算投缘，送礼可以慢慢增进关系："
	else:
		_hint_lb.text = "她对你心存戒意，这些东西未必肯收："
	_refresh_perks(v)
	_refresh_grid(likes, v)


func _refresh_perks(v: int) -> void:
	for c in _perk_box.get_children():
		_perk_box.remove_child(c)
		c.queue_free()
	var perks: Array = NPC_INTERACT.perks_of(_npc_id)
	for i in perks.size():
		var d: Dictionary = perks[i]
		var at: int = int(d.get("at", 999))
		var unlocked: bool = v >= at
		var reward: String = String(d.get("reward", ""))
		var claimed: bool = rel.reward_claimed(_npc_id, i)
		var txt: String = String(d.get("label", ""))
		if reward != "":
			txt += " · 赠 " + ItemDB.display_name(reward)
			if unlocked and claimed:
				txt += "（已收到）"
		var row := PanelContainer.new()
		row.custom_minimum_size = Vector2(0, 32)
		row.add_theme_stylebox_override("panel", _box(
			Color("28241d") if unlocked else Color("1b1915"), SLOT_BORDER, 1, 3))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		row.add_child(h)
		var mark := _label("✓" if unlocked else "锁", 11, GREEN if unlocked else DIM)
		mark.custom_minimum_size = Vector2(20, 0)
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.add_child(mark)
		var lb := _label(txt, 10, TEXT if unlocked else DIM)
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(lb)
		var tl := _label(String(d.get("tier", "")), 10, GOLD if unlocked else DIM)
		tl.custom_minimum_size = Vector2(30, 0)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(tl)
		_perk_box.add_child(row)

	# 参考图最底下的「厌恶」一行：好感低时才亮
	var feud := PanelContainer.new()
	feud.custom_minimum_size = Vector2(0, 28)
	feud.add_theme_stylebox_override("panel", _box(
		Color("2a1e1a") if v <= -20 else Color("1b1915"), SLOT_BORDER, 1, 3))
	var fh := HBoxContainer.new()
	fh.add_theme_constant_override("separation", 6)
	feud.add_child(fh)
	var fmark := _label("!" if v <= -20 else "锁", 11, RED if v <= -20 else DIM)
	fmark.custom_minimum_size = Vector2(20, 0)
	fmark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fh.add_child(fmark)
	var flb := _label("仇人见面分外眼红，会不顾一切向你攻击", 10,
		RED if v <= -20 else DIM)
	flb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fh.add_child(flb)
	var ftl := _label("厌恶", 10, RED if v <= -20 else DIM)
	fh.add_child(ftl)
	_perk_box.add_child(feud)


func _refresh_grid(likes: Array, v: int) -> void:
	# 清掉上一轮动态的格子内容；格子控件本身复用，只改图标/数量/可见性
	var counts: Dictionary = {}
	if inventory != null:
		for s in inventory.slots:
			var slot: Dictionary = s
			if slot.is_empty():
				continue
			var iid := String(slot.get("id", ""))
			if likes.has(iid):
				counts[iid] = int(counts.get(iid, 0)) + int(slot.get("count", 0))
	var ids: Array = []
	for iid in likes:
		if int(counts.get(iid, 0)) > 0:
			ids.append(String(iid))
	var shown: int = mini(ids.size(), GRID_MAX)
	for i in GRID_MAX:
		var panel: Control = _grid.get_child(i)
		var btn: Button = panel.get_node("GiftItemBtn") as Button
		var tex: TextureRect = btn.get_node("IconCenter/GiftItemIcon") as TextureRect
		var cnt: Label = btn.get_node("GiftItemCount") as Label
		if i >= shown:
			# 空位也画出来（参考图是完整格子），但不给图标/数量，点了没反应
			_slot_ids[i] = ""
			btn.disabled = true
			btn.tooltip_text = ""
			tex.texture = null
			tex.visible = false
			cnt.text = ""
			panel.add_theme_stylebox_override("panel", _box(SLOT_BG, SLOT_BORDER, 1, 3))
			continue
		var iid: String = ids[i]
		_slot_ids[i] = iid
		btn.disabled = false
		tex.texture = ItemDB.icon(iid)
		tex.visible = tex.texture != null
		cnt.text = "×" + str(counts[iid])
		btn.tooltip_text = ItemDB.display_name(iid) + "\n" + ItemDB.description(iid)
		var border: Color = QualityDB.color_of(iid)
		panel.add_theme_stylebox_override("panel", _box(SLOT_BG, border, 1, 3))

	if _sticky_status.is_empty():
		if shown == 0:
			_status_lb.text = "背包里暂时没有对方喜欢的物品。"
		elif v >= 80:
			_status_lb.text = "日常相处已到信赖满，再往上须靠专属剧情。"
		else:
			_status_lb.text = "点一件送出；送对喜好好感大幅增加。" + (
				"（只显示前 %d 件）" % GRID_MAX if ids.size() > GRID_MAX else "")


func _on_slot_pressed(idx: int) -> void:
	if not _open or idx < 0 or idx >= _slot_ids.size():
		return
	var iid: String = String(_slot_ids[idx])
	if iid.is_empty():
		return
	gift_requested.emit(_npc_id, iid)

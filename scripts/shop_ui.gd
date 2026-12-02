extends CanvasLayer
## 王婶的铺子 · 独立商店界面。
## 旧做法是把商品塞进对话选项，7 件货一多就超出对话框、看不到图标也看不到价。
## 这里做成和行囊同风格的全屏面板：左边买货（图标+名称+价格），右边卖货（图标+数量+单价），
## 顶部铜钱数、底部状态条。买卖结算通过信号交回 main，界面只负责显示与点击。
##
## 数据接口：open(inv, stock, sell_order) 由 main 调用；buy_requested/sell_requested 由 main 接。

signal buy_requested(id: String)
signal sell_requested(id: String)
signal closed

const ICON_SIZE := 30.0
const CARD_W := 172.0
const CARD_H := 52.0

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const SLOT_BG := Color("14130f")
const SLOT_BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")
const GREEN := Color("8ce06a")
const RED := Color("c8705a")

var inventory: Inventory
var _stock: Array = []          # 可买 id 列表
var _sell_order: Array = []     # 可卖 id 列表
var _open := false

var _coins: Label
var _status: Label
var _buy_hint: Label
var _buy_cards: Array = []      # 每格 {"panel","card","icon","name","price","id"}
var _sell_cards: Array = []     # 每格 {"panel","button","icon","name","price","count","id"}

# 买卖确认弹窗：点卡片先问一句，确认才结算，避免手滑买错/一次卖光。
var _confirm: Control
var _confirm_body: Label
var _pending: Dictionary = {}   # {"kind": "buy"/"sell", "id": "..."}


func _ready() -> void:
	visible = false
	_build_ui()


func is_open() -> bool:
	return _open


## stock/sell_order 可省：省略时从 ItemDB 的 buy_price/sell_price 推默认序。
func open(inv: Inventory, stock: Array, sell_order: Array) -> void:
	inventory = inv
	_stock = stock.duplicate()
	_sell_order = sell_order.duplicate()
	_open = true
	visible = true
	_hide_confirm()
	if not inventory.changed.is_connected(_refresh):
		inventory.changed.connect(_refresh)
	_refresh()
	_status.text = "王婶：看上什么了？"


func close() -> void:
	_hide_confirm()
	_open = false
	visible = false
	closed.emit()


func set_status(msg: String) -> void:
	_status.text = msg


# ---------------- 界面搭建 ----------------
func _build_ui() -> void:
	var root := Control.new()
	root.name = "ShopRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.04, 0.05, 0.68)
	root.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "ShopPanel"
	panel.custom_minimum_size = Vector2(600, 344)
	panel.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 4))
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)

	# 顶部：标题 + 铜钱 + 关闭
	var top := HBoxContainer.new()
	top.custom_minimum_size = Vector2(0, 28)
	top.add_theme_constant_override("separation", 8)
	var title := _label("王婶的铺子", 16, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_coins = _label("铜钱 0 文", 12, GOLD)
	top.add_child(_coins)
	var close_btn := Button.new()
	close_btn.name = "ShopClose"
	close_btn.text = "离开"
	close_btn.custom_minimum_size = Vector2(52, 24)
	close_btn.add_theme_font_size_override("font_size", 11)
	close_btn.add_theme_stylebox_override("normal", _box(Color("3a3327"), GOLD, 1, 3))
	close_btn.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	close_btn.add_theme_color_override("font_color", TEXT)
	close_btn.pressed.connect(_on_close)
	top.add_child(close_btn)
	col.add_child(top)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)

	body.add_child(_build_buy_side())
	body.add_child(_build_sell_side())

	var bottom := HBoxContainer.new()
	bottom.custom_minimum_size = Vector2(0, 18)
	_status = _label("", 10, DIM)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_status)
	col.add_child(bottom)

	_build_confirm(root)


## 二次确认弹窗：盖在整个商店上的一层，两行字 + 确认/取消。
## 面板够小、居中，不遮住要买卖的那件货的上下文。
func _build_confirm(root: Control) -> void:
	_confirm = Control.new()
	_confirm.name = "ShopConfirm"
	_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.visible = false
	root.add_child(_confirm)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.03, 0.04, 0.55)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "ConfirmPanel"
	panel.custom_minimum_size = Vector2(280, 0)
	panel.add_theme_stylebox_override("panel", _box(Color("221f19"), GOLD, 2, 4))
	center.add_child(panel)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 18)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_right", 18)
	m.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(m)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)

	var title := _label("确认", 13, GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	_confirm_body = _label("", 12, TEXT)
	_confirm_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_body.custom_minimum_size = Vector2(244, 0)
	v.add_child(_confirm_body)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)

	var ok := Button.new()
	ok.name = "ConfirmOk"
	ok.text = "确认"
	ok.custom_minimum_size = Vector2(88, 28)
	ok.add_theme_font_size_override("font_size", 12)
	ok.add_theme_stylebox_override("normal", _box(Color("3d5a33"), GREEN, 1, 3))
	ok.add_theme_stylebox_override("hover", _box(Color("4c6f3f"), GREEN, 1, 3))
	ok.add_theme_color_override("font_color", TEXT)
	ok.pressed.connect(_on_confirm_ok)
	row.add_child(ok)

	var cancel := Button.new()
	cancel.name = "ConfirmCancel"
	cancel.text = "取消"
	cancel.custom_minimum_size = Vector2(88, 28)
	cancel.add_theme_font_size_override("font_size", 12)
	cancel.add_theme_stylebox_override("normal", _box(Color("3a3327"), SLOT_BORDER, 1, 3))
	cancel.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	cancel.add_theme_color_override("font_color", TEXT)
	cancel.pressed.connect(_on_confirm_cancel)
	row.add_child(cancel)


func _build_buy_side() -> Control:
	var card := PanelContainer.new()
	card.name = "BuySide"
	card.custom_minimum_size = Vector2(300, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box(INNER, SLOT_BORDER, 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_bottom", 6)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	m.add_child(v)

	var head := _label("— 买 · 铺子里的货 —", 12, GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)

	var scroll := ScrollContainer.new()
	scroll.name = "BuyScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	v.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "BuyGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	scroll.add_child(grid)

	# 按货单最大可能长度建卡片，刷新时只改内容。当前 31 件货，留到 40 张余量。
	# 货一多这里就会撑破（SHOPTEST 有"卡片池不够"的断言兜底），加货时记得同步。
	for i in 40:
		var b := _make_buy_card()
		grid.add_child(b["panel"])
		_buy_cards.append(b)

	# 货比一屏多的时候，玩家不知道还能往下翻（滚动条按项目惯例是隐藏的），
	# 所以底部放一行会自己算件数的提示。货少到一屏放得下时这行自动消失。
	_buy_hint = _label("", 9, DIM)
	_buy_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_buy_hint)
	return card


func _make_buy_card() -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(CARD_W, CARD_H)
	panel.add_theme_stylebox_override("panel", _box(SLOT_BG, SLOT_BORDER, 1, 3))
	var btn := Button.new()
	btn.name = "BuyBtn"
	btn.custom_minimum_size = Vector2(CARD_W - 4, CARD_H - 4)
	btn.add_theme_stylebox_override("normal", _box(Color("24211b"), Color("00000000"), 0, 2))
	btn.add_theme_stylebox_override("hover", _box(Color("3d3629"), GOLD, 1, 2))
	btn.add_theme_stylebox_override("pressed", _box(Color("4d3f2a"), GOLD, 1, 2))
	panel.add_child(btn)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	btn.add_child(h)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(icon)
	var vv := VBoxContainer.new()
	vv.add_theme_constant_override("separation", 1)
	var name_lb := _label("", 11, TEXT)
	var price_lb := _label("", 10, GOLD)
	vv.add_child(name_lb)
	vv.add_child(price_lb)
	h.add_child(vv)

	return {"panel": panel, "button": btn, "icon": icon, "name": name_lb, "price": price_lb, "id": ""}


func _build_sell_side() -> Control:
	var card := PanelContainer.new()
	card.name = "SellSide"
	card.custom_minimum_size = Vector2(240, 0)
	card.add_theme_stylebox_override("panel", _box(INNER, SLOT_BORDER, 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_bottom", 6)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	m.add_child(v)

	var head := _label("— 卖 · 你身上的山货 —", 12, GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)

	var scroll := ScrollContainer.new()
	scroll.name = "SellScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	v.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = "SellList"
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)

	for i in 6:
		var s := _make_sell_card()
		list.add_child(s["panel"])
		_sell_cards.append(s)
	return card


func _make_sell_card() -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 44)
	panel.add_theme_stylebox_override("panel", _box(SLOT_BG, SLOT_BORDER, 1, 3))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	panel.add_child(h)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(icon)
	var vv := VBoxContainer.new()
	vv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vv.add_theme_constant_override("separation", 0)
	var name_lb := _label("", 11, TEXT)
	var price_lb := _label("", 10, DIM)
	vv.add_child(name_lb)
	vv.add_child(price_lb)
	h.add_child(vv)
	var btn := Button.new()
	btn.name = "SellBtn"
	btn.text = "卖"
	btn.custom_minimum_size = Vector2(38, 30)
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_stylebox_override("normal", _box(Color("3a3327"), GREEN, 1, 3))
	btn.add_theme_stylebox_override("hover", _box(Color("4a4030"), GREEN, 1, 3))
	btn.add_theme_color_override("font_color", TEXT)
	h.add_child(btn)

	return {"panel": panel, "button": btn, "icon": icon, "name": name_lb, "price": price_lb, "id": ""}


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
	if inventory == null:
		return
	var coin := inventory.count_of("copper_coin")
	_coins.text = "铜钱 %d 文" % coin

	# 货架一屏放 8 张（4 行 × 2 列），多出来的要靠滚轮 —— 滚动条是隐藏的，
	# 所以这里给一行提示，货少到不用翻时留空。
	if _buy_hint != null:
		_buy_hint.text = ("共 %d 件 · 滚轮上下翻看" % _stock.size()) if _stock.size() > 8 else ""

	# 买货：全部货都摆出来（含买不起的，置灰让人知道有这个东西），已买的显示"已购"
	for i in _buy_cards.size():
		var b: Dictionary = _buy_cards[i]
		var panel: PanelContainer = b["panel"]
		if i >= _stock.size():
			panel.visible = false
			continue
		panel.visible = true
		var id: String = String(_stock[i])
		b["id"] = id
		var price := ItemDB.buy_price(id)
		var owned := inventory.count_of(id) > 0
		b["icon"].texture = ItemDB.icon(id)
		var nm := ItemDB.display_name(id)
		var qsuffix := QualityDB.grade_suffix(id)
		b["name"].text = nm + qsuffix
		b["name"].add_theme_color_override("font_color", QualityDB.color_of(id))
		b["price"].text = ("已购" if owned else "%d 文" % price)
		b["price"].add_theme_color_override("font_color", DIM if owned else (GOLD if coin >= price else RED))
		# 卡片边框按品质（凡品/武学保留默认边）
		var qb := SLOT_BORDER
		if QualityDB.has_quality(id) and QualityDB.tier_of(id) != QualityDB.DEFAULT_TIER:
			qb = QualityDB.color_of(id)
		panel.add_theme_stylebox_override("panel", _box(SLOT_BG, qb, 1, 3))
		var btn: Button = b["button"]
		btn.disabled = owned or coin < price
		# 不 bind id：卡片复用时绑的参数会停留在第一次的 id；handler 现读 b["id"]
		if not btn.pressed.is_connected(_on_buy_pressed):
			btn.pressed.connect(_on_buy_pressed.bind(b))

	# 卖货：只列身上有货且能卖的
	var sellable: Array = []
	for id2 in _sell_order:
		if ItemDB.sell_price(id2) > 0 and inventory.count_of(id2) > 0:
			sellable.append(id2)
	for i in _sell_cards.size():
		var s: Dictionary = _sell_cards[i]
		var panel2: PanelContainer = s["panel"]
		if i >= sellable.size():
			panel2.visible = false
			continue
		panel2.visible = true
		var sid: String = String(sellable[i])
		s["id"] = sid
		var cnt := inventory.count_of(sid)
		var unit := ItemDB.sell_price(sid)
		s["icon"].texture = ItemDB.icon(sid)
		s["name"].text = "%s%s ×%d" % [ItemDB.display_name(sid), QualityDB.grade_suffix(sid), cnt]
		s["name"].add_theme_color_override("font_color", QualityDB.color_of(sid))
		s["price"].text = "%d 文/个 · 共 %d 文" % [unit, unit * cnt]
		var sqb := SLOT_BORDER
		if QualityDB.has_quality(sid) and QualityDB.tier_of(sid) != QualityDB.DEFAULT_TIER:
			sqb = QualityDB.color_of(sid)
		panel2.add_theme_stylebox_override("panel", _box(SLOT_BG, sqb, 1, 3))
		var btn2: Button = s["button"]
		btn2.disabled = false
		# 同上：现读卡片的 id，避免复用时绑到旧值
		if not btn2.pressed.is_connected(_on_sell_pressed):
			btn2.pressed.connect(_on_sell_pressed.bind(s))


# ---------------- 交互 ----------------
## 点买货卡：先弹确认，不直接结算。
func _on_buy_pressed(card: Dictionary) -> void:
	var id := String(card.get("id", ""))
	if id == "":
		return
	var price := ItemDB.buy_price(id)
	_ask_confirm("buy", id, "买下「%s」，花费 %d 文？" % [ItemDB.display_name(id), price])


## 点卖货卡：同样先确认（卖出是整批出手，更要问一句）。
func _on_sell_pressed(card: Dictionary) -> void:
	var id := String(card.get("id", ""))
	if id == "":
		return
	var cnt := inventory.count_of(id) if inventory != null else 0
	var gain := ItemDB.sell_price(id) * cnt
	_ask_confirm("sell", id, "卖出「%s」×%d，可得 %d 文？" % [ItemDB.display_name(id), cnt, gain])


func _ask_confirm(kind: String, id: String, text: String) -> void:
	_pending = {"kind": kind, "id": id}
	_confirm_body.text = text
	_confirm.visible = true


func _hide_confirm() -> void:
	_pending = {}
	if _confirm != null:
		_confirm.visible = false


func is_confirm_open() -> bool:
	return _confirm != null and _confirm.visible


## 当前待确认的内容（自检断言用）。只读。
func pending_confirm() -> Dictionary:
	return _pending


func _on_confirm_ok() -> void:
	if _pending.is_empty():
		return
	var kind := String(_pending.get("kind", ""))
	var id := String(_pending.get("id", ""))
	_hide_confirm()
	if kind == "buy":
		buy_requested.emit(id)
	elif kind == "sell":
		sell_requested.emit(id)


func _on_confirm_cancel() -> void:
	_hide_confirm()
	_status.text = "算了，再想想。"


func _on_close() -> void:
	close()


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		# 确认框开着时：Esc 先关框，别把整个商店关了
		if is_confirm_open():
			if event.keycode == KEY_ESCAPE:
				_on_confirm_cancel()
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
				_on_confirm_ok()
				get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()

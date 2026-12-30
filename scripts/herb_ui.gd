extends CanvasLayer
## 采药小游戏（靠近草药丛按 F 打开），参考砍树小游戏的节奏。
##
## 玩法（2026-12-02 用户定）：
##   · 进界面不预扣体力；按 F 开始 / 再按 F 停止；
##   · 每 PICK_PERIOD 秒采一次，草抖一下、扣 STAMINA_PER_HERB_PICK（3）点体力、亮 1 格收获；
##   · 8 次采完，收获留在格子里看一眼，1.4 秒后入包并复位，可接着采；
##   · 中途 Esc 关闭也照常结算，体力不够就停手提示。
##   · 右侧「本丛掉落」区：采之前就看得见这丛草能出什么，真值在 main 注入的 herb_loot。
##
## 动画全部代码画（HerbView._draw）：草丛 = 茎 + 贴地面线的叶片 + 小白花，
## 三丛等高并排；割草的弯形镰刀从右侧探入（只有木柄+弧刃，不画手），
## 随 pick_t 探向草丛；采完草丛弯腰再复位。不依赖额外美术资源。
##
## 数据由 main 注入：stamina_provider / herb_hit_callback / herb_collect_callback / herb_loot。
## 界面只管演出和展示，真值全在 main。

signal closed

const BG := Color("171512", 0.98)
const BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")

const PANEL_W := 520.0
const PANEL_H := 296.0

const PICKS_PER_HERB := 8     # 一丛草采几次（正好对应 8 个收获格）
const LOOT_SLOTS := 8
const LOOT_ITEM := "herb"
const PICK_PERIOD := 0.85     # 一次的周期（秒），同砍树
const RESPAWN_DELAY := 1.4    # 采完后多久复位

var stamina_provider: Callable
var herb_hit_callback: Callable
var herb_collect_callback: Callable
var pick_toast_callback: Callable  # main 注入：每落一格弹一条实时收获提示 (id: String, count: int)
## main 注入：这丛草的掉落表 [{"id": "herb", "count": 1, "weight": 40}, ...]
var herb_loot: Array = []:
	set(v):
		herb_loot = v
		_refresh_drop_preview()

var _open := false
var _running := false
var _timer := 0.0
var _picks := 0
var _loot: Array = []          # 每次一项 {"id","count"}
var _view: HerbView
var _pick_bar: ProgressBar
var _stam_bar: ProgressBar
var _stam_label: Label
var _hint: Label
var _loot_cells: Array = []
var _drop_row: HFlowContainer
var _drop_note: Label


func _ready() -> void:
	layer = 20
	visible = false
	_build_ui()


func is_open() -> bool:
	return _open


func is_running() -> bool:
	return _running


func open() -> void:
	if _open:
		return
	_open = true
	visible = true
	_reset_herb()
	_refresh_bars()
	_refresh_loot()
	_view.queue_redraw()


func close() -> void:
	if not _open:
		return
	_running = false
	_settle_loot()              # 关了也照常结算，不让玩家白采
	_open = false
	visible = false
	closed.emit()


## 按 F / 空格：开始 / 停止自动采。体力不够时只提示，不进入运行态。
func toggle_run() -> void:
	if not _open:
		return
	if _running:
		_running = false
		_view.pick_t = 0.0
		_hint.text = "已停下 · 按 F 继续"
		return
	if _picks >= PICKS_PER_HERB:
		_reset_herb()
	_running = true
	_timer = 0.0
	_hint.text = "采集中…"


func _process(delta: float) -> void:
	if not _open or _view == null:
		return
	_view.tick(delta)
	if _running:
		_timer += delta
		_view.pick_t = clampf(_timer / PICK_PERIOD, 0.0, 1.0)
		if _timer >= PICK_PERIOD:
			_timer = 0.0
			_hit()
	_view.queue_redraw()


# ---------------- 采集 ----------------
func _hit() -> void:
	var res: Dictionary = {}
	if herb_hit_callback.is_valid():
		res = herb_hit_callback.call()
	if not bool(res.get("ok", false)):
		_running = false
		_view.pick_t = 0.0
		_hint.text = String(res.get("msg", "体力不支，先歇歇"))
		_refresh_bars()
		return
	_picks += 1
	if _loot.size() < LOOT_SLOTS:
		var drop: Dictionary = _next_loot()
		_loot.append(drop)
		# 实时收获提示：这次采到的东西立刻弹一条。
		if pick_toast_callback.is_valid():
			pick_toast_callback.call(
				String(drop.get("id", "")), int(drop.get("count", 1)))
	_view.kick()
	_refresh_bars()
	_refresh_loot()
	_pick_bar.value = float(_picks)
	if _picks >= PICKS_PER_HERB:
		_herb_picked()
	else:
		_hint.text = "采集中…　第 %d / %d 次" % [_picks, PICKS_PER_HERB]


## 按 weight 掷一次；空表退回 LOOT_ITEM；权重全 0 退成等概率轮转。
func _next_loot() -> Dictionary:
	if herb_loot.is_empty():
		return {"id": LOOT_ITEM, "count": 1}
	var total := 0
	for e in herb_loot:
		total += maxi(0, int((e as Dictionary).get("weight", 1)))
	if total <= 0:
		return _loot_at(_picks % herb_loot.size())
	var roll := randi() % total
	var acc := 0
	for i in herb_loot.size():
		acc += maxi(0, int((herb_loot[i] as Dictionary).get("weight", 1)))
		if roll < acc:
			return _loot_at(i)
	return _loot_at(herb_loot.size() - 1)


func _loot_at(i: int) -> Dictionary:
	var e: Dictionary = herb_loot[clampi(i, 0, herb_loot.size() - 1)]
	return {"id": String(e.get("id", LOOT_ITEM)), "count": maxi(1, int(e.get("count", 1)))}


## 最后一采：草弯腰 → 停手 → 收获留在格子里看一眼 → 入包 → 复位。
func _herb_picked() -> void:
	_running = false
	_view.pick_t = 0.0
	_view.fall_to(1.0)
	_hint.text = "这丛采完了"
	await get_tree().create_timer(RESPAWN_DELAY).timeout
	if not _open:
		return                    # 等待期间玩家关了界面：close() 已经结算过
	_settle_loot()
	_view.fall_to(0.0)
	_reset_herb()
	_hint.text = "按 F 再采一丛"


## 把格子里的收获交给 main（add 物品 + toast + 存档都由 main 做）。
func _settle_loot() -> void:
	if _loot.is_empty():
		return
	var items: Array = _loot.duplicate(true)
	_loot.clear()
	_refresh_loot()
	if herb_collect_callback.is_valid():
		herb_collect_callback.call(items)


func _reset_herb() -> void:
	_picks = 0
	_timer = 0.0
	_loot.clear()
	if _view != null:
		_view.pick_t = 0.0
		_view.fall_to(0.0)
	if _pick_bar != null:
		_pick_bar.value = 0.0
	if _hint != null:
		_hint.text = "第 0 / %d 次" % PICKS_PER_HERB


# ---------------- 调试（截图 / 自检用） ----------------
func debug_start() -> void:
	toggle_run()


## 定格镰刀动作（0=镰刀在右上，0.8=探到草丛）
func debug_pose(t: float) -> void:
	_running = false
	_timer = 0.0
	if _view != null:
		_view.pick_t = clampf(t, 0.0, 1.0)
		_view.queue_redraw()


func debug_shake(amount: float) -> void:
	_running = false
	_timer = 0.0
	if _view == null:
		return
	_view.frozen = true
	_view.shake = clampf(amount, 0.0, 1.0)
	_view._shake_phase = PI * 0.5
	_view.queue_redraw()


## 预置 n 次收获（截图用）
func debug_loot(n: int) -> void:
	_loot.clear()
	for i in mini(n, LOOT_SLOTS):
		_loot.append(_next_loot())
	_picks = mini(n, PICKS_PER_HERB)
	if _pick_bar != null:
		_pick_bar.value = float(_picks)
	if _hint != null:
		_hint.text = "第 %d / %d 次" % [_picks, PICKS_PER_HERB]
	_refresh_loot()


# ---------------- 界面搭建 ----------------
func _build_ui() -> void:
	var root := Control.new()
	root.name = "Root"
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
	panel.name = "HerbPanel"
	panel.custom_minimum_size = Vector2(PANEL_W, PANEL_H)
	panel.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 4))
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)

	var header := HBoxContainer.new()
	header.custom_minimum_size = Vector2(0, 26)
	var title := _label("采药", 15, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)
	var key_tip := _label("按 F 开始 / 停止", 10, DIM)
	key_tip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(key_tip)
	col.add_child(header)
	col.add_child(_hr(BORDER))

	var body := HBoxContainer.new()
	body.custom_minimum_size = Vector2(0, 172)
	body.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_theme_constant_override("separation", 10)
	col.add_child(body)

	_view = HerbView.new()
	body.add_child(_view)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 4)
	body.add_child(right)

	right.add_child(_label("草药丛", 10, DIM))
	_hint = _label("按 F 开始采药", 11, TEXT)
	right.add_child(_hint)
	_pick_bar = _bar(Color("c08a3e"), 14)
	_pick_bar.max_value = float(PICKS_PER_HERB)
	right.add_child(_pick_bar)
	_stam_label = _label("体力 150 / 150", 10, TEXT)
	right.add_child(_stam_label)
	_stam_bar = _bar(Color("7fbf5f"), 10)
	right.add_child(_stam_bar)

	right.add_child(_hr(Color("3a3529")))
	right.add_child(_label("本丛掉落", 10, DIM))
	_drop_row = HFlowContainer.new()
	_drop_row.add_theme_constant_override("h_separation", 12)
	_drop_row.add_theme_constant_override("v_separation", 4)
	right.add_child(_drop_row)
	_drop_note = _label("", 9, DIM)
	_drop_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_drop_note)

	col.add_child(_hr(Color("3a3529")))
	col.add_child(_label("收获", 10, DIM))
	var loot_row := HBoxContainer.new()
	loot_row.add_theme_constant_override("separation", 6)
	col.add_child(loot_row)
	for i in LOOT_SLOTS:
		var cell := _loot_cell()
		_loot_cells.append(cell)
		loot_row.add_child(cell["panel"])

	var bottom := HBoxContainer.new()
	bottom.custom_minimum_size = Vector2(0, 16)
	var foot := _label("Esc 关闭 · 关掉也会把已采到的收进行囊", 9, DIM)
	foot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(foot)
	col.add_child(bottom)

	_refresh_drop_preview()


## 只列会掉什么：图标 + 名字，不写概率/倍率（和伐木、采矿同一口径）。
func _refresh_drop_preview() -> void:
	if _drop_row == null:
		return
	for c in _drop_row.get_children():
		_drop_row.remove_child(c)
		c.queue_free()
	var rows := herb_loot
	if rows.is_empty():
		rows = [{"id": LOOT_ITEM, "count": 1}]
	for e in rows:
		var d: Dictionary = e
		var id := String(d.get("id", LOOT_ITEM))
		var n := maxi(1, int(d.get("count", 1)))
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 4)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(24, 24)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = ItemDB.icon(id)
		item.add_child(icon)
		var txt := ItemDB.display_name(id)
		if n > 1:
			txt = "%s ×%d" % [txt, n]
		var lb := _label(txt, 10, TEXT)
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		item.add_child(lb)
		_drop_row.add_child(item)
	if _drop_note != null:
		_drop_note.text = "每采一次掷一次 · 采完一丛 %d 次" % PICKS_PER_HERB


func _loot_cell() -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(34, 34)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", _box(Color("241f18"), Color("4b4438"), 1, 3))
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(32, 32)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(holder)
	var icon := TextureRect.new()
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(icon)
	var cnt := _label("", 9, TEXT)
	cnt.set_anchors_preset(Control.PRESET_FULL_RECT)
	cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cnt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	holder.add_child(cnt)
	return {"panel": panel, "icon": icon, "count": cnt}


func _refresh_loot() -> void:
	for i in _loot_cells.size():
		var cell: Dictionary = _loot_cells[i]
		var icon: TextureRect = cell["icon"]
		var cnt: Label = cell["count"]
		var panel: PanelContainer = cell["panel"]
		if i < _loot.size():
			var e: Dictionary = _loot[i]
			icon.texture = ItemDB.icon(String(e["id"]))
			var n := int(e["count"])
			cnt.text = str(n) if n > 1 else ""
			cnt.add_theme_color_override("font_color", GOLD if n > 1 else TEXT)
			panel.add_theme_stylebox_override("panel", _box(Color("2f2a20"), Color("6b6047"), 1, 3))
		else:
			icon.texture = null
			cnt.text = ""
			cnt.add_theme_color_override("font_color", TEXT)
			panel.add_theme_stylebox_override("panel", _box(Color("241f18"), Color("4b4438"), 1, 3))


func _refresh_bars() -> void:
	if _stam_bar == null:
		return
	var st: Dictionary = {}
	if stamina_provider.is_valid():
		st = stamina_provider.call()
	var cur := int(st.get("cur", 0))
	var mx := maxi(1, int(st.get("max", 1)))
	_stam_label.text = "体力 %d / %d" % [cur, mx]
	_stam_bar.max_value = float(mx)
	_stam_bar.value = float(cur)
	var fill := Color("7fbf5f") if cur * 10 > mx * 3 else Color("d97a6a")
	_stam_bar.add_theme_stylebox_override("fill", _box(fill, fill, 0, 3))


# ---------------- 小工具 ----------------
func _label(text: String, size: int, color: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	lb.add_theme_color_override("font_outline_color", Color("100f0c"))
	lb.add_theme_constant_override("outline_size", 2)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


func _hr(color: Color) -> ColorRect:
	var line := ColorRect.new()
	line.color = color
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _bar(fill: Color, height: int) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, height)
	pb.add_theme_stylebox_override("background", _box(Color("2a241b"), Color("4b4438"), 1, 3))
	pb.add_theme_stylebox_override("fill", _box(fill, fill, 0, 3))
	return pb


func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb


# ---------------- 纯代码绘制的草药丛 + 采摘手 ----------------
class HerbView extends Control:
	var pick_t := 0.0
	var shake := 0.0
	var fall := 0.0
	var _shake_phase := 0.0
	var _fall_target := 0.0
	var frozen := false

	const STEM := Color("55763c")
	const LEAF_A := Color("375d33")
	const LEAF_B := Color("46743d")
	const LEAF_C := Color("5c8b4b")
	const PETAL := Color("e9e3cc")
	const CENTER := Color("c8a94e")
	const STEEL := Color("b9bcc0")      # 镰刀刀刃
	const STEEL_EDGE := Color("e4e6e2")
	const HANDLE := Color("6b533c")     # 镰刀木柄
	const GROUND := Color("3d3729")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(210, 172)

	func kick() -> void:
		shake = 1.0
		_shake_phase = 0.0

	func fall_to(v: float) -> void:
		_fall_target = v

	func tick(delta: float) -> void:
		if frozen:
			return
		if shake > 0.0:
			shake = maxf(0.0, shake - delta * 3.4)
			_shake_phase += delta * 40.0
		if not is_equal_approx(fall, _fall_target):
			fall = move_toward(fall, _fall_target, delta * 2.4)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 2.0 or h <= 2.0:
			return
		var ground := h - 14.0
		var cx := w * 0.42
		draw_line(Vector2(6, ground), Vector2(w - 4, ground), GROUND, 2.0)
		draw_circle(Vector2(cx, ground), 13.0, Color(0, 0, 0, 0.16))

		# 草丛：采完弯腰（fall），被采中时叶片摆动（lean）
		var lean := sin(_shake_phase) * shake * 7.0
		draw_set_transform(Vector2(cx, ground), -fall * 0.16, Vector2.ONE)
		_plant(lean)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		_sickle(Vector2(cx + 52.0, ground - 40.0))

	func _plant(lean: float) -> void:
		# 2026-12-03 用户要求：三丛等高、等距并排，叶尖压在地面横线上。
		# 地面线在 y=0（_draw 里 draw_line 到 ground），所以叶片下缘统一 y=-1。
		var tops := -44.0
		_tuft(-28.0, tops, 20.0, lean * 0.9, LEAF_A)
		_tuft(0.0, tops, 20.0, lean * 0.9, LEAF_B)
		_tuft(28.0, tops, 20.0, lean * 0.9, LEAF_C)

	func _tuft(x: float, top: float, half: float, lean: float, col: Color) -> void:
		# 主茎从地面线直上到花
		draw_line(Vector2(x, 0), Vector2(x + lean, top), STEM, 2.0)
		# 2026-12-03 用户要求：两片侧叶呈倒八字（上宽下窄），窄端角度小、在茎脚贴地面线。
		# 茎脚共用一点，叶片向外上方张开，左右对称。
		var root := Vector2(x + lean * 0.1, -1.0)
		var root_r := Vector2(x + 2.0 + lean * 0.1, -1.0)
		draw_colored_polygon(PackedVector2Array([
			root,
			Vector2(x - half * 0.42 + lean * 0.6, -25.0),
			Vector2(x - half * 1.18 + lean * 0.6, -19.0),
		]), col)
		draw_colored_polygon(PackedVector2Array([
			root_r,
			Vector2(x + half * 1.18 + lean * 0.6, -19.0),
			Vector2(x + half * 0.42 + lean * 0.6, -25.0),
		]), col)
		# 花托下方一片小叶，保持竖向层次
		draw_colored_polygon(PackedVector2Array([
			Vector2(x + lean, top + 4.0),
			Vector2(x - half * 0.5 + lean * 0.9, top - 2.0),
			Vector2(x + half * 0.5 + lean * 0.9, top - 2.0),
		]), col.lightened(0.08))
		# 小白花：四片花瓣 + 黄花心
		var fx := x + lean
		var fy := top - 3.0
		for a in [0.0, PI * 0.5, PI, PI * 1.5]:
			var d := Vector2(cos(a), sin(a)) * 4.0
			draw_circle(Vector2(fx, fy) + d, 2.6, PETAL)
		draw_circle(Vector2(fx, fy), 2.0, CENTER)

	func _sickle(pivot: Vector2) -> void:
		# 2026-12-03 用户要求：换成专门割草的弯形镰刀，不画手。
		# pick_t 0→0.8 镰刀从右上探到草丛上方，0.8→1 收回。
		var k := 0.0
		if pick_t < 0.8:
			k = pick_t / 0.8
		else:
			k = 1.0 - (pick_t - 0.8) / 0.2
		var from := Vector2(20.0, -30.0)
		var to := Vector2(-38.0, -8.0)
		var p := pivot + from.lerp(to, k)
		# 木柄：从右上握把斜向左下接刀根
		var grip_a := p + Vector2(12.0, -11.0)
		var grip_b := p + Vector2(-3.0, 1.0)
		draw_line(grip_a, grip_b, HANDLE, 7.0)
		draw_line(grip_b, grip_a, Color("95724c"), 2.0)
		# 弯刀刃：以刀根外侧为圆心画一段圆弧，开口朝向草丛（左下）
		var c := p + Vector2(-14.0, -16.0)
		draw_arc(c, 17.0, deg_to_rad(-145.0), deg_to_rad(65.0), 16, STEEL, 5.0, true)
		draw_arc(c, 15.0, deg_to_rad(-140.0), deg_to_rad(60.0), 16, STEEL_EDGE, 1.5, true)

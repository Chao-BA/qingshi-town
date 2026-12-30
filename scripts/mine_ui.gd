extends CanvasLayer
## 采矿小游戏（靠近矿脉按 F 打开）。
##
## 玩法（2026-12-02 用户定，参考砍树小游戏）：
##   · 按 F 开始 / 再按 F 停止；每 DIG_PERIOD 秒自动挖一镐，扣 MINE_STAMINA_PER_HIT 体力；
##   · 挖够 MINE_GOAL 份即胜，体力不够再挖即止；两种结局都直接收起界面回到地图，
##     收获由 main 入包并弹提示（2026-12-02 用户定：不要遮挡式结算画面）；
##   · 想再挖就重新走到矿脉按 F；中途 Esc 关闭也照常结算，不会白挖。
##   · 工具升级按用户要求先不做；如果以后做，只需 main 把 tool_level 影响注入这里。
##
## 数据真值全在 main：stamina_provider（读体力）/ mine_hit_callback（扣体力）/
## mine_collect_callback（收获入包）/ mine_loot（掉落表）/ mine_goal（本局目标）。
## 界面只管演出和展示，不持有真值。
##
## 动画全部代码画（MineView._draw）：矿堆 + 矿点 + 随进度增加的裂纹 + 镐头挥动 + 抖动。

signal closed
## 一局结束（达标 / 体力见底）时发：win 是否达标，count 本局收获份数。
## 只用于「零收获时给一句提示」，有收获时 main 的入包回调已经弹过 toast。
signal finished(win: bool, count: int)

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")

const PANEL_W := 520.0
const PANEL_H := 332.0

const LOOT_SLOTS := 10         # 一局目标 10 份，格子数与目标一致
const LOOT_ITEM := "raw_stone"

var stamina_provider: Callable
var mine_hit_callback: Callable
var mine_collect_callback: Callable
var pick_toast_callback: Callable  # main 注入：每落一格弹一条实时收获提示 (id: String, count: int)
## main 注入的掉落表：[{"id": "raw_stone", "weight": 40}, ...]
var mine_loot: Array = []:
	set(v):
		mine_loot = v
		_refresh_drop_preview()
var mine_goal: int = 10
var mine_cost: int = 5
var dig_period: float = 0.75
## 挖矿暴击率（0~1）：穿戴「小凿子」时由 main 注入 +8%，每镐独立掷一次，中了这一镐多出 1 份。
var crit_chance: float = 0.0

var _open := false
var _phase := "ready"          # ready / running（挖完直接 close，不留 result 态）
var _timer := 0.0
var _chops := 0
var _loot: Array = []          # 每镐一项 {"id","count"}
var _settled := false
var _view: MineView
var _goal_bar: ProgressBar
var _goal_label: Label
var _stam_bar: ProgressBar
var _stam_label: Label
var _hint: Label
var _loot_cells: Array = []
var _drop_row: HFlowContainer


func _ready() -> void:
	layer = 20                  # 与行囊 / 伐木 / 任务记事同层，打开前互相关闭
	visible = false
	_build_ui()


func is_open() -> bool:
	return _open


func is_running() -> bool:
	return _phase == "running"


func open() -> void:
	if _open:
		return
	_open = true
	visible = true
	_reset_run()
	_refresh_bars()
	_view.queue_redraw()


## 关界面一定结算：玩家挖到一半退出，收获也算数。
func close() -> void:
	if not _open:
		return
	_settle_loot()
	_phase = "ready"
	_open = false
	visible = false
	closed.emit()


## F / 空格：开始、停止。挖完界面已收起，再挖要重新靠近矿脉按 F。
func toggle_run() -> void:
	if not _open:
		return
	if _phase == "running":
		_phase = "ready"
		_view.chop_t = 0.0
		_hint.text = "已停下 · 按 F 继续"
		return
	var st := _stamina()
	if int(st.get("cur", 0)) < mine_cost:
		_hint.text = "体力不支，先歇歇（打坐 M / 歇息 R）"
		return
	_phase = "running"
	_timer = 0.0
	_hint.text = "挖掘中…"


func _process(delta: float) -> void:
	if not _open or _view == null:
		return
	_view.tick(delta)
	if _phase == "running":
		_timer += delta
		_view.chop_t = clampf(_timer / maxf(0.05, dig_period), 0.0, 1.0)
		if _timer >= dig_period:
			_timer = 0.0
			_hit()
	_view.queue_redraw()


# ---------------- 结算 ----------------
func _hit() -> void:
	var res: Dictionary = {}
	if mine_hit_callback.is_valid():
		res = mine_hit_callback.call()
	if not bool(res.get("ok", false)):
		_phase = "ready"
		_view.chop_t = 0.0
		_hint.text = String(res.get("msg", "体力不支，先歇歇"))
		_refresh_bars()
		return
	_chops += 1
	if _loot.size() < LOOT_SLOTS:
		var drop: Dictionary = _next_loot()
		_loot.append(drop)
		# 实时收获提示：这一镐落到格子里的东西立刻弹一条。
		if pick_toast_callback.is_valid():
			pick_toast_callback.call(
				String(drop.get("id", "")), int(drop.get("count", 1)))
	_view.kick()
	_refresh_bars()
	_refresh_loot()
	_goal_bar.value = float(_loot.size())
	_goal_label.text = "目标 %d / %d 份" % [_loot.size(), mine_goal]
	var got := _loot.size()
	if got >= mine_goal:
		_finish(true)
	elif int(res.get("cur", 0)) < mine_cost:
		_finish(false)
	else:
		_hint.text = "挖掘中…　第 %d 镐" % _chops


## 按 weight 掷一次；再按 crit_chance 掷「暴击多 1 份」（小凿子副手效果）。
## 暴击只加 count、不另开格子，保证每镐一格一一对应，结算不会丢件。
func _next_loot() -> Dictionary:
	var picked: Dictionary
	if mine_loot.is_empty():
		picked = {"id": LOOT_ITEM, "count": 1}
	else:
		var total := 0
		for e in mine_loot:
			total += maxi(0, int((e as Dictionary).get("weight", 1)))
		if total <= 0:
			picked = _loot_at(_loot.size() % mine_loot.size())
		else:
			var roll := randi() % total
			var acc := 0
			picked = _loot_at(mine_loot.size() - 1)
			for i in mine_loot.size():
				acc += maxi(0, int((mine_loot[i] as Dictionary).get("weight", 1)))
				if roll < acc:
					picked = _loot_at(i)
					break
	if crit_chance > 0.0 and randf() < crit_chance:
		picked["count"] = int(picked.get("count", 1)) + 1
	return picked


func _loot_at(i: int) -> Dictionary:
	var e: Dictionary = mine_loot[clampi(i, 0, mine_loot.size() - 1)]
	return {"id": String(e.get("id", LOOT_ITEM)), "count": maxi(1, int(e.get("count", 1)))}


func _finish(win: bool) -> void:
	# 不弹结算页：先结算入包，再收起界面。收获提示由 main 的入包回调给出；
	# 一份都没挖到时 main 靠 finished 信号补一句「体力不支」。
	var count := _loot.size()
	_view.chop_t = 0.0
	close()
	finished.emit(win, count)


## 把格子里的收获交给 main（add 物品 + toast + 存档都由 main 做）。
func _settle_loot() -> void:
	if _settled or _loot.is_empty():
		return
	var items: Array = _loot.duplicate(true)
	_settled = true
	if mine_collect_callback.is_valid():
		mine_collect_callback.call(items)


func _reset_run() -> void:
	_settle_loot()              # 上一局没结算的先入包，绝不吞掉
	_phase = "ready"
	_timer = 0.0
	_chops = 0
	_loot.clear()
	_settled = false
	_view.chop_t = 0.0
	_view.shake = 0.0
	_view.fall_to(0.0)
	_goal_bar.value = 0.0
	_goal_label.text = "目标 0 / %d 份" % mine_goal
	_hint.text = "按 F 开始挖掘"
	_refresh_loot()


func _stamina() -> Dictionary:
	if stamina_provider.is_valid():
		return stamina_provider.call()
	return {"cur": 0, "max": 0}


# ---------------- 调试（截图 / 自检用） ----------------
## quick=run / win / lose，直接定格到某个阶段截图；只改界面状态，不改真值表。
func debug_preset(kind: String) -> void:
	# win/lose 只定格格子与进度条，不调 _finish（那样会直接收起界面，截不到图）。
	if kind == "win":
		_reset_run()
		for i in mine_goal:
			if _loot.size() >= LOOT_SLOTS:
				break
			_loot.append(_next_loot())
		_refresh_loot()
		_goal_bar.value = float(_loot.size())
		_goal_label.text = "目标 %d / %d 份" % [_loot.size(), mine_goal]
		_hint.text = "挖到目标"
	elif kind == "lose":
		_reset_run()
		for i in mini(6, LOOT_SLOTS):
			_loot.append(_next_loot())
		_refresh_loot()
		_goal_bar.value = float(_loot.size())
		_goal_label.text = "目标 %d / %d 份" % [_loot.size(), mine_goal]
		_hint.text = "体力不支"
	elif kind == "run":
		_reset_run()
		for i in mini(6, LOOT_SLOTS):
			_loot.append(_next_loot())
		_phase = "running"
		_chops = 6
		_hint.text = "挖掘中…　第 6 镐"
		_refresh_loot()
		_goal_bar.value = float(_loot.size())
		_goal_label.text = "目标 %d / %d 份" % [_loot.size(), mine_goal]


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
	panel.name = "MinePanel"
	panel.custom_minimum_size = Vector2(PANEL_W, PANEL_H)
	panel.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 6))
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
	var title := _label("采矿", 15, GOLD)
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

	_view = MineView.new()
	body.add_child(_view)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 4)
	body.add_child(right)

	right.add_child(_label("矿脉", 10, DIM))
	_hint = _label("按 F 开始挖掘", 11, TEXT)
	right.add_child(_hint)
	_goal_label = _label("目标 0 / %d 份" % mine_goal, 10, TEXT)
	right.add_child(_goal_label)
	_goal_bar = _bar(Color("c08a3e"), 14)
	_goal_bar.max_value = float(maxi(1, mine_goal))
	right.add_child(_goal_bar)
	_stam_label = _label("体力 150 / 150", 10, TEXT)
	right.add_child(_stam_label)
	_stam_bar = _bar(Color("7fbf5f"), 10)
	right.add_child(_stam_bar)

	right.add_child(_hr(Color("3a3529")))
	right.add_child(_label("本矿掉落", 10, DIM))
	_drop_row = HFlowContainer.new()
	_drop_row.add_theme_constant_override("h_separation", 12)
	_drop_row.add_theme_constant_override("v_separation", 4)
	right.add_child(_drop_row)
	right.add_child(_label("每镐掷一次 · 挖够 %d 份收工" % mine_goal, 9, DIM))

	col.add_child(_hr(Color("3a3529")))
	col.add_child(_label("收获", 10, DIM))
	var loot_row := HBoxContainer.new()
	loot_row.add_theme_constant_override("separation", 4)
	col.add_child(loot_row)
	for i in LOOT_SLOTS:
		var cell := _loot_cell()
		_loot_cells.append(cell)
		loot_row.add_child(cell["panel"])

	var bottom := HBoxContainer.new()
	bottom.custom_minimum_size = Vector2(0, 16)
	var foot := _label("Esc 关闭 · 关掉也会把已挖到的收进行囊", 9, DIM)
	foot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(foot)
	col.add_child(bottom)

	_refresh_drop_preview()
	_refresh_loot()


## 只列会掉什么：图标 + 名字，不写概率/倍率（和伐木界面同一口径）。
func _refresh_drop_preview() -> void:
	if _drop_row == null:
		return
	for c in _drop_row.get_children():
		_drop_row.remove_child(c)
		c.queue_free()
	var rows := mine_loot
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


func _loot_cell() -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(30, 30)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", _box(Color("241f18"), Color("4b4438"), 1, 3))
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(28, 28)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(holder)
	var icon := TextureRect.new()
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(icon)
	var cnt := _label("", 8, TEXT)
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
			# 暴击多出来的那一份用金色数字标出来（与伐木小游戏同款）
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
	var st := _stamina()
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


# ---------------- 纯代码绘制的矿堆 + 镐 ----------------
class MineView extends Control:
	var chop_t := 0.0
	var shake := 0.0
	var fall := 0.0
	var _shake_phase := 0.0
	var _fall_target := 0.0

	const ROCK := Color("716f68")
	const ROCK_DARK := Color("4c4a45")
	const ROCK_LIGHT := Color("939087")
	const GROUND := Color("3d3729")
	const HANDLE := Color("8a5a34")
	const IRON := Color("d2cfc5")
	const IRON_DARK := Color("8f8c83")
	const ORE_COPPER := Color("b8794a")
	const ORE_IRON := Color("9aa7ad")
	const GEM := Color("79b7c9")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(210, 172)

	func kick() -> void:
		shake = 1.0
		_shake_phase = 0.0

	func fall_to(v: float) -> void:
		_fall_target = v

	func tick(delta: float) -> void:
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
		draw_circle(Vector2(cx, ground), 14.0, Color(0, 0, 0, 0.16))

		var lean := sin(_shake_phase) * shake * 5.0
		draw_set_transform(Vector2(cx, ground), -fall * 0.2, Vector2.ONE)
		# 矿堆：三层石块，底下宽、顶上窄
		draw_colored_polygon(PackedVector2Array([
			Vector2(-44, 0), Vector2(44, 0), Vector2(34, -18), Vector2(-34, -18),
		]), ROCK_DARK)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-34 + lean * 0.3, -14), Vector2(36 + lean * 0.3, -14),
			Vector2(26 + lean * 0.6, -42), Vector2(-20 + lean * 0.6, -42),
		]), ROCK)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-20 + lean, -38), Vector2(24 + lean, -38),
			Vector2(8 + lean * 1.2, -62), Vector2(-8 + lean * 1.2, -62),
		]), ROCK_LIGHT)
		# 矿点（铜色 / 铁灰 / 青玉），只是装饰，不代表实际掉落
		draw_circle(Vector2(-22 + lean * 0.5, -22), 3.2, ORE_COPPER)
		draw_circle(Vector2(16 + lean * 0.5, -32), 2.8, ORE_IRON)
		draw_circle(Vector2(-4 + lean, -50), 3.0, GEM)
		# 裂纹随本局进度增加
		var cracks := int(fall * 5.0)
		for i in cracks:
			var ypos := -12.0 - float(i) * 9.0
			draw_line(Vector2(-16 + lean * 0.5, ypos), Vector2(-2 + lean * 0.5, ypos - 6),
				Color("2b2723"), 1.5)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		_pick(Vector2(cx + 52.0, ground - 42.0))

	func _pick(pivot: Vector2) -> void:
		var ang := deg_to_rad(_pick_deg(chop_t))
		var dir := Vector2(cos(ang), sin(ang))
		var tip := pivot + dir * 46.0
		draw_line(pivot - dir * 8.0, tip, HANDLE, 5.0)
		draw_line(pivot - dir * 8.0, tip, HANDLE.lightened(0.18), 2.0)
		var n := Vector2(dir.y, -dir.x)
		draw_colored_polygon(PackedVector2Array([
			tip + n * 2.0 - dir * 8.0, tip + n * 12.0 - dir * 2.0,
			tip + n * 12.0 + dir * 12.0, tip + n * 2.0 + dir * 14.0,
		]), IRON)
		draw_colored_polygon(PackedVector2Array([
			tip + n * 3.0 + dir * 10.0, tip + n * 12.0 + dir * 8.0,
			tip + n * 12.0 + dir * 12.0, tip + n * 3.0 + dir * 14.0,
		]), IRON_DARK)

	func _pick_deg(t: float) -> float:
		if t < 0.32:
			return lerpf(200.0, 235.0, t / 0.32)
		if t < 0.80:
			var k := (t - 0.32) / 0.48
			return lerpf(235.0, 160.0, k * k)
		return lerpf(160.0, 200.0, (t - 0.80) / 0.20)

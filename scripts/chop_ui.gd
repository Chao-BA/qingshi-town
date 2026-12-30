extends CanvasLayer
## 伐木小游戏（靠近圆冠树按 F 打开）。
##
## 玩法（用户 2026-12-01 定：全自动循环 + 每刀扣体力 + 树留着能反复砍）：
##   · 进界面**不预扣体力**；按 F 开始 / 再按 F 停止；
##   · 斧头每 0.85 秒挥一刀，砍中那一帧树抖一下，扣 STAMINA_PER_CHOP（5）点体力、掉 1 格东西；
##   · 下面 8 个格子按刀累加，满 8 刀树被放倒、东西一次性进行囊，树留在场景里，1.4 秒后复位可再砍；
##   · 中途 Esc 关界面也照常结算（已砍到的不会白砍），体力不够就停手提示。
##   · 右侧「本树掉落」区（2026-12-02 用户要求）：砍之前就看得见这棵树能出什么，
##     数据来自 main 注入的 tree_loot（真值在 main），和底部「收获」区分开——
##     上面是预告，下面是已经砍到手的。
##
## 动画全部是代码画的（ChopView 里 _draw）：树 = 树干 + 三层三角冠，
## 斧 = 木柄 + 铁头。挥砍是角度曲线，树抖是"衰减正弦 × 每层不同权重"的横向偏移，
## 放倒是整棵绕树根旋转 —— 不依赖任何美术资源，也不碰真树干。
##
## 数据由 main 注入：stamina_provider（读体力）/ chop_hit_callback（砍一刀，扣体力）/
## chop_collect_callback（收获入包 + 存档）/ tree_loot（这棵树的掉落表）。界面只管演出和展示。

signal closed

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")

const PANEL_W := 520.0
const PANEL_H := 296.0

const CHOPS_PER_TREE := 8      # 一棵树砍几刀放倒（正好对应下面 8 个收获格）
const LOOT_SLOTS := 8
const LOOT_ITEM := "wood"
const CHOP_PERIOD := 0.85      # 一刀的周期（秒）
const RESPAWN_DELAY := 1.4     # 放倒后多久复位（树留着，能接着砍）

var stamina_provider: Callable     # main 注入：{"cur": int, "max": int}
var chop_hit_callback: Callable    # main 注入：砍一刀（扣体力），返回 {"ok", "msg", "cur", "max"}
var chop_collect_callback: Callable # main 注入：收获入包 [{id, count}]
var pick_toast_callback: Callable  # main 注入：每落一格弹一条实时收获提示 (id: String, count: int)
## main 注入：这棵树的掉落表 [{"id": "wood", "count": 1}, ...]
## count = 一刀出几份；多件时按顺序轮着掉。空表时退回 LOOT_ITEM 兜底。
var tree_loot: Array = []:
	set(v):
		tree_loot = v
		_refresh_drop_preview()
## main 注入：砍中时「多掉 1 份」的概率（0~1，真值在 main 的 TREE_CRIT_CHANCE）。
## 暴击不另占格子：把这一刀那件的 count +1，格子右下角数字变金色，结算不会丢件。
var crit_chance: float = 0.0

var _open := false
var _running := false
var _timer := 0.0
var _chops := 0
var _loot: Array = []             # 每刀一项：{"id":.., "count":n}
var _view: ChopView
var _chop_bar: ProgressBar
var _stam_bar: ProgressBar
var _stam_label: Label
var _hint: Label
var _loot_cells: Array = []       # {"panel","icon","count"}
var _drop_row: HFlowContainer     # 本树掉落：一行小图标 + 名字
var _drop_note: Label             # 「砍倒一棵共 N 刀 · 合计 M 份」


func _ready() -> void:
	layer = 20                  # 与行囊 / 任务记事同层；打开前互相关闭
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
	_reset_tree()
	_refresh_bars()
	_refresh_loot()
	_view.queue_redraw()


func close() -> void:
	if not _open:
		return
	_running = false
	_settle_loot()              # 关了也照常结算，不让玩家白砍
	_open = false
	visible = false
	closed.emit()


## 按 F（或空格）：开始 / 停止自动砍。体力不够时只提示，不进入运行态。
func toggle_run() -> void:
	if not _open:
		return
	if _running:
		_running = false
		_view.chop_t = 0.0
		_hint.text = "已停下 · 按 F 继续"
		return
	if _chops >= CHOPS_PER_TREE:   # 上一棵刚放倒、还没复位
		_reset_tree()
	_running = true
	_timer = 0.0
	_hint.text = "砍伐中…"


func _process(delta: float) -> void:
	if not _open or _view == null:
		return
	_view.tick(delta)
	if _running:
		_timer += delta
		_view.chop_t = clampf(_timer / CHOP_PERIOD, 0.0, 1.0)
		if _timer >= CHOP_PERIOD:
			_timer = 0.0
			_hit()
	_view.queue_redraw()


# ---------------- 结算 ----------------
## 一刀砍下去：问 main 要体力，够了才算砍中。
func _hit() -> void:
	var res: Dictionary = {}
	if chop_hit_callback.is_valid():
		res = chop_hit_callback.call()
	if not bool(res.get("ok", false)):
		_running = false
		_view.chop_t = 0.0
		_hint.text = String(res.get("msg", "体力不支，先歇歇"))
		_refresh_bars()
		return
	_chops += 1
	if _loot.size() < LOOT_SLOTS:
		var drop: Dictionary = _next_loot()
		_loot.append(drop)
		# 实时收获提示：这一刀落到格子里的东西立刻弹一条（暴击多份时 count 一起报）。
		if pick_toast_callback.is_valid():
			pick_toast_callback.call(
				String(drop.get("id", "")), int(drop.get("count", 1)))
	_view.kick()                  # 砍中：树抖一下
	_refresh_bars()
	_refresh_loot()
	_chop_bar.value = float(_chops)
	if _chops >= CHOPS_PER_TREE:
		_tree_down()
	else:
		_hint.text = "砍伐中…　第 %d / %d 刀" % [_chops, CHOPS_PER_TREE]


## 这一刀掉什么：先按 weight 掷一件，再按 crit_chance 掷「暴击多 1 份」。
## 暴击只加 count、不另开格子，保证 8 刀 8 格一一对应，结算不会丢件。
func _next_loot() -> Dictionary:
	var picked := _pick_loot()
	if crit_chance > 0.0 and randf() < crit_chance:
		picked["count"] = int(picked.get("count", 1)) + 1
	return picked


## 按 tree_loot 的 weight 掷一次（每刀独立，不看上一刀）。
## 表空 → 退回 LOOT_ITEM；权重全为 0 或没写 weight → 退成等概率轮转，
## 保证界面永远能砍出东西，也不会因为表配错就卡死。
func _pick_loot() -> Dictionary:
	if tree_loot.is_empty():
		return {"id": LOOT_ITEM, "count": 1}
	var total := _loot_weight_total()
	if total <= 0:
		return _loot_at(_loot.size() % tree_loot.size())
	var roll := randi() % total
	var acc := 0
	for i in tree_loot.size():
		acc += maxi(0, int((tree_loot[i] as Dictionary).get("weight", 1)))
		if roll < acc:
			return _loot_at(i)
	return _loot_at(tree_loot.size() - 1)


## 表里 total 权重（没写 weight 的按 1 算，和 _next_loot 口径一致）
func _loot_weight_total() -> int:
	var total := 0
	for e in tree_loot:
		total += maxi(0, int((e as Dictionary).get("weight", 1)))
	return total


## 取第 i 项的 {id, count}，count 至少 1
func _loot_at(i: int) -> Dictionary:
	var e: Dictionary = tree_loot[clampi(i, 0, tree_loot.size() - 1)]
	return {"id": String(e.get("id", LOOT_ITEM)), "count": maxi(1, int(e.get("count", 1)))}


## 最后一刀：树倒 → 停手 → 让收获留在格子里看一眼 → 入包 → 树复位。
func _tree_down() -> void:
	_running = false
	_view.chop_t = 0.0
	_view.fall_to(1.0)
	_hint.text = "树已放倒"
	await get_tree().create_timer(RESPAWN_DELAY).timeout
	if not _open:
		return                    # 这期间玩家关了界面：close() 已经结算过了
	_settle_loot()
	_view.fall_to(0.0)
	_reset_tree()
	_hint.text = "按 F 再砍一棵"


## 把格子里的收获交给 main（add 物品 + toast + 存档都由 main 做）。
func _settle_loot() -> void:
	if _loot.is_empty():
		return
	var items: Array = _loot.duplicate(true)
	_loot.clear()
	_refresh_loot()
	if chop_collect_callback.is_valid():
		chop_collect_callback.call(items)


func _reset_tree() -> void:
	_chops = 0
	_timer = 0.0
	_loot.clear()
	if _view != null:
		_view.chop_t = 0.0
		_view.fall_to(0.0)
	if _chop_bar != null:
		_chop_bar.value = 0.0
	if _hint != null:
		_hint.text = "第 0 / %d 刀" % CHOPS_PER_TREE


# ---------------- 调试（截图 / 自检用） ----------------
## 立即开砍（等价按一次 F）
func debug_start() -> void:
	toggle_run()


## 定格在某一刀的某个进度（0=举斧 0.8=劈到底），用来截图看斧头姿态
func debug_pose(t: float) -> void:
	_running = false
	_timer = 0.0
	if _view != null:
		_view.chop_t = clampf(t, 0.0, 1.0)
		_view.queue_redraw()


## 定格树被砍中的抖动（截图用）。冻住 shakes 衰减，才拍得到"歪着"的那一帧
func debug_shake(amount: float) -> void:
	_running = false
	_timer = 0.0
	if _view == null:
		return
	_view.frozen = true
	_view.shake = clampf(amount, 0.0, 1.0)
	_view._shake_phase = PI * 0.5
	_view.queue_redraw()


## 预置 n 份收获（截图用：格子里先有几份木头）
func debug_loot(n: int) -> void:
	_loot.clear()
	for i in mini(n, LOOT_SLOTS):
		_loot.append(_next_loot())
	_chops = mini(n, CHOPS_PER_TREE)
	if _chop_bar != null:
		_chop_bar.value = float(_chops)
	if _hint != null:
		_hint.text = "第 %d / %d 刀" % [_chops, CHOPS_PER_TREE]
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
	panel.name = "ChopPanel"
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

	# 顶栏：标题 + 操作提示（参考图右上角那行）
	var header := HBoxContainer.new()
	header.custom_minimum_size = Vector2(0, 26)
	var title := _label("伐木", 15, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)
	var key_tip := _label("按 F 开始 / 停止", 10, DIM)
	key_tip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(key_tip)
	col.add_child(header)
	col.add_child(_hr(BORDER))

	# 主体：左树+斧，右进度/体力（高度定死，别把下面收获区顶到面板最底）
	var body := HBoxContainer.new()
	body.custom_minimum_size = Vector2(0, 172)
	body.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_theme_constant_override("separation", 10)
	col.add_child(body)

	_view = ChopView.new()
	body.add_child(_view)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER   # 竖向居中，和左边的树/斧大致齐平
	right.add_theme_constant_override("separation", 4)
	body.add_child(right)

	right.add_child(_label("圆冠树", 10, DIM))
	_hint = _label("按 F 开始砍伐", 11, TEXT)
	right.add_child(_hint)
	_chop_bar = _bar(Color("c08a3e"), 14)
	_chop_bar.max_value = float(CHOPS_PER_TREE)
	right.add_child(_chop_bar)
	_stam_label = _label("体力 150 / 150", 10, TEXT)
	right.add_child(_stam_label)
	_stam_bar = _bar(Color("7fbf5f"), 10)
	right.add_child(_stam_bar)

	# 本树掉落（2026-12-02 用户要求）：砍之前就能看见这棵树会出什么。
	# 数据是 main 注入的 tree_loot，这里只画图标 + 名字，不改任何平衡数值。
	right.add_child(_hr(Color("3a3529")))
	var drop_head := _label("本树掉落", 10, DIM)
	right.add_child(drop_head)
	_drop_row = HFlowContainer.new()
	_drop_row.add_theme_constant_override("h_separation", 12)
	_drop_row.add_theme_constant_override("v_separation", 4)
	right.add_child(_drop_row)
	_drop_note = _label("", 9, DIM)
	_drop_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_drop_note)

	col.add_child(_hr(Color("3a3529")))

	# 收获：8 个格子，砍一刀亮一格
	col.add_child(_label("收获", 10, DIM))
	var loot_row := HBoxContainer.new()
	loot_row.add_theme_constant_override("separation", 6)
	col.add_child(loot_row)
	for i in LOOT_SLOTS:
		var cell := _loot_cell()
		_loot_cells.append(cell)
		loot_row.add_child(cell["panel"])

	# 底栏
	var bottom := HBoxContainer.new()
	bottom.custom_minimum_size = Vector2(0, 16)
	var foot := _label("Esc 关闭 · 关掉也会把已砍到的收进行囊", 9, DIM)
	foot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(foot)
	col.add_child(bottom)

	_refresh_drop_preview()


## 画「本树掉落」：每件一个小图标 + 名字，底下一行说明砍倒一棵要几刀。
## 只读 tree_loot，不改它。件数多了 HFlowContainer 自己换行。
## 2026-12-02 用户定：界面上不写概率/倍率，只列会掉什么；weight 仍留在真值表里管掷骰。
func _refresh_drop_preview() -> void:
	if _drop_row == null:
		return
	for c in _drop_row.get_children():
		_drop_row.remove_child(c)     # 同帧重建：先摘下来再 free，避免残留一帧
		c.queue_free()
	var rows := tree_loot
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
		# 只写名字；count>1 时才补 ×N（当前三件都是单份，界面上不出现任何数字）
		var txt := ItemDB.display_name(id)
		if n > 1:
			txt = "%s ×%d" % [txt, n]
		var lb := _label(txt, 10, TEXT)
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		item.add_child(lb)
		_drop_row.add_child(item)
	if _drop_note != null:
		# 每刀独立掷一次，所以不写"合计几份"（会随运气变），只说节奏
		_drop_note.text = "每刀掷一次 · 砍倒一棵 %d 刀" % CHOPS_PER_TREE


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
			# 暴击多出来的那一份用金色数字标出来（不加文字，避免面板塞满）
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
	# 低于三成变红：还能砍几刀一眼看得出来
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


# ---------------- 纯代码绘制的树 + 斧 ----------------
## 全部用 _draw 画，不依赖美术资源：
##   chop_t 单刀进度 0..1 → 斧头角度曲线（抬斧→劈下→收回）
##   shake  抖动强度 1→0  → 树每层的横向偏移（越靠树冠摆得越多，读起来才像被砍到）
##   fall   倒树进度 0..1  → 整棵绕树根旋转
class ChopView extends Control:
	var chop_t := 0.0
	var shake := 0.0
	var fall := 0.0
	var _shake_phase := 0.0
	var _fall_target := 0.0
	var frozen := false          # 截图用：冻住抖动衰减

	const TRUNK := Color("6b4a2f")
	const CROWN_A := Color("2f5334")
	const CROWN_B := Color("396342")
	const CROWN_C := Color("43764a")
	const IRON := Color("d2cfc5")
	const IRON_DARK := Color("8f8c83")
	const HANDLE := Color("8a5a34")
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

		# 树：绕树根旋转（倒树）+ 每层衰减正弦偏移（被砍中）
		var lean := sin(_shake_phase) * shake * 11.0
		draw_set_transform(Vector2(cx, ground), -fall * 0.42, Vector2.ONE)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-5, 0), Vector2(5, 0),
			Vector2(3.4 + lean * 0.35, -30), Vector2(-3.4 + lean * 0.35, -30),
		]), TRUNK)
		_crown(-28.0, 26.0, 24.0, lean * 0.55, CROWN_A)
		_crown(-48.0, 21.0, 21.0, lean * 0.80, CROWN_B)
		_crown(-66.0, 16.0, 18.0, lean * 1.00, CROWN_C)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		_axe(Vector2(cx + 54.0, ground - 42.0))

	func _crown(base_y: float, half_w: float, height: float, lean: float, col: Color) -> void:
		draw_colored_polygon(PackedVector2Array([
			Vector2(-half_w + lean * 0.25, base_y),
			Vector2(half_w + lean * 0.25, base_y),
			Vector2(lean, base_y - height),
		]), col)

	func _axe(pivot: Vector2) -> void:
		var ang := deg_to_rad(_axe_deg(chop_t))
		var dir := Vector2(cos(ang), sin(ang))
		var tip := pivot + dir * 48.0
		draw_line(pivot - dir * 8.0, tip, HANDLE, 5.0)
		draw_line(pivot - dir * 8.0, tip, HANDLE.lightened(0.18), 2.0)
		var n := Vector2(dir.y, -dir.x)
		draw_colored_polygon(PackedVector2Array([
			tip + n * 2.0 - dir * 6.0,
			tip + n * 12.0 - dir * 2.0,
			tip + n * 13.0 + dir * 13.0,
			tip + n * 3.0 + dir * 15.0,
		]), IRON)
		draw_colored_polygon(PackedVector2Array([
			tip + n * 3.0 + dir * 11.0,
			tip + n * 13.0 + dir * 9.0,
			tip + n * 13.0 + dir * 13.0,
			tip + n * 3.0 + dir * 15.0,
		]), IRON_DARK)

	## 一刀之内的斧头角度：举到 235°（左上，离树最远）→ 劈到 160°（左下，砍进树干上部）。
	## 角度走 180° 附近而不是 0° 附近，这样斧刃是从右上方抡向左下，不是水平横着捅。
	func _axe_deg(t: float) -> float:
		if t < 0.32:
			return lerpf(200.0, 235.0, t / 0.32)
		if t < 0.80:
			var k := (t - 0.32) / 0.48
			return lerpf(235.0, 160.0, k * k)      # 越劈越快
		return lerpf(160.0, 200.0, (t - 0.80) / 0.20)

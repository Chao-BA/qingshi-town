extends CanvasLayer
## D 阶段偷窃小游戏（2026-12-22）：靠近老师傅按 E 进入。
## 全屏隔绝界面：铺满视口的不透明深木底 + 交互根（吃点击/滚轮，不穿透到地图）；
## 上=时机条（两端红警觉区、中央绿可偷窗口、绿区正中金暴击区，指针匀速往返）；
## 中=NPC 行囊图标（取该 NPC 装备的 bag 槽图标，缺则回落通用袋图，鼠标变白色小手）；下=一行 6 格战利品（同物品合并 ×N）。
## 只有点行囊图标才判定：绿区偷 1 件、金区偷 2 件、中性失手可重试、红区被发现。
## 右上角 × 与 Esc 同义：主动收手，所得入玩家行囊；命中后不会自动踢出，由玩家自己权衡何时收手。
## 六维差 (我方敏捷+福缘) − (对方悟性+定力) 决定绿区宽度与往返周期；
## 每点击一次警觉 +1，红区加宽、指针加快、绿区收窄，越贪越险。
## 成功偷取时行囊图标旋转晃动（普通 ±10°/0.3s，暴击 ±18°/0.45s + scale 1.12 回弹）。
## 物品逐件转移、归还、好感声望扣减、冷却与存档全在 main.gd；本面板只管时机与表现。

signal steal_attempt()          # 每次点击判定（含失手、被发现）都发，main 据此涨警觉
signal steal_hit(crit: bool)
signal steal_caught()
signal closed

const BG := Color("171512", 1.0)   # 全屏不透明深木底，彻底隔绝地图
const BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")
const RED := Color("c85548")
const GREEN := Color("6ea85a")
const BRIGHT_GOLD := Color("f0d27a")
const SLOT_BG := Color(0.078, 0.075, 0.059, 0.62)
const INNER := Color("201d18")

const BAR_W := 360.0
const BAR_H := 30.0
const BAG_SIZE := 224.0
const BAG_ICON := 192.0
const LOOT_SLOT := 52.0
const LOOT_ICON := 40.0
const LOOT_GAP := 10.0
const LOOT_MAX := 6

## 白色小手光标：优先用外部生成的素材；没有时用 32×32 自绘点阵兜底
const HAND_CURSOR_PATH := "res://assets/icons/hand_cursor.png"
const ACTOR_PROFILE_SCRIPT := preload("res://scripts/actor_profile.gd")
const FALLBACK_BAG_PATH := "res://assets/icons_slots/bag.png"

## 六维差 → 难度系数（与 main 口径一致）
const RED_W := 0.10         # 基础两端红区宽度
const RED_PER_ALERT := 0.025  # 每点警觉，两端红区各加宽
const RED_MAX := 0.38       # 红区上限（保证绿区始终可及）
const GREEN_BASE := 16.0
const GREEN_PER_DIFF := 0.8
const GREEN_MIN := 7.0
const GREEN_MAX := 38.0
const PERIOD_BASE := 1.8
const PERIOD_PER_DIFF := 0.05
const PERIOD_PER_ALERT := 0.25  # 每点警觉，往返周期缩短（指针加快）
const PERIOD_MIN := 0.45
const PERIOD_MAX := 2.6
const GOLD_RATIO := 0.2

var _open := false
var _display := ""          # 当前目标显示名（状态文案随目标变化，不写死）
var _diff := 0.0
var _alert := 0
var _red_w := RED_W
var _green_w := 0.16
var _gold_w := 0.032
var _period := 1.8
var _speed := 1.1
var _pointer := 0.5
var _dir := 1.0
var _loot: Dictionary = {}          # id -> count（按获得顺序）
var _wobble_tween = null
var _wobble_scale_tween = null
var _wobble_calls := 0

var _root: Control
var _title_lb: Label
var _close_btn: Button
var _status_lb: Label
var _bar = null                      # TimingBar
var _bag_pivot: Control
var _bag_icon: TextureRect
var _bag_hit: Control
var _loot_row: HBoxContainer
var _hand_cursor: Texture2D
var _hand_hotspot := Vector2(8, 2)

## 时机条：自绘红/绿/金分区与往返指针
class TimingBar extends Control:
	var pointer: float = 0.5
	var red_w: float = 0.10
	var green_w: float = 0.16
	var gold_w: float = 0.032
	var c_red := RED
	var c_green := GREEN
	var c_gold := BRIGHT_GOLD
	var c_bg := INNER
	var c_border := BORDER
	var c_fg := TEXT

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var gl := (0.5 - green_w * 0.5) * w
		var gr := (0.5 + green_w * 0.5) * w
		var yl := (0.5 - gold_w * 0.5) * w
		var yr := (0.5 + gold_w * 0.5) * w
		var rw := red_w * w
		draw_rect(Rect2(0, 0, w, h), c_bg)
		draw_rect(Rect2(0, 0, rw, h), c_red)
		draw_rect(Rect2(w - rw, 0, rw, h), c_red)
		draw_rect(Rect2(gl, 0, gr - gl, h), c_green)
		draw_rect(Rect2(yl, 0, yr - yl, h), c_gold)
		draw_rect(Rect2(0, 0, w, h), c_border, false, 1.0)
		var px: float = clampf(pointer, 0.0, 1.0) * w
		draw_line(Vector2(px, -5.0), Vector2(px, h + 5.0), c_fg, 2.0)
		draw_colored_polygon(PackedVector2Array([
			Vector2(px, -6.0), Vector2(px - 5.0, -13.0), Vector2(px + 5.0, -13.0)]), c_fg)


func _ready() -> void:
	layer = 20
	visible = false
	_hand_cursor = _load_hand_cursor()
	_build_ui()
	_layout()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_layout)


func _exit_tree() -> void:
	if get_viewport() != null and get_viewport().size_changed.is_connected(_layout):
		get_viewport().size_changed.disconnect(_layout)
	_set_hand_cursor(false)


func is_open() -> bool:
	return _open


func open(npc_id: String, display: String, diff: float, alert: int = 0) -> void:
	_display = display
	_set_params(diff, alert)
	_pointer = 0.5
	_dir = 1.0
	_loot.clear()
	_wobble_calls = 0
	if _wobble_tween != null and _wobble_tween.is_valid():
		_wobble_tween.kill()
	if _wobble_scale_tween != null and _wobble_scale_tween.is_valid():
		_wobble_scale_tween.kill()
	_bag_pivot.rotation_degrees = 0.0
	_bag_pivot.scale = Vector2.ONE
	_open = true
	visible = true
	_apply_bag_icon(npc_id)
	_title_lb.text = "偷窃 · %s" % display
	_status_lb.text = "看准绿区下手，正中金区能一次摸到两件 · 别碰两端红区"
	_status_lb.add_theme_color_override("font_color", DIM)
	_bar.pointer = _pointer
	_bar.green_w = _green_w
	_bar.gold_w = _gold_w
	_bar.red_w = _red_w
	_bar.queue_redraw()
	_layout()
	_rebuild_loot()
	_set_hand_cursor(true)


func _set_params(diff: float, alert: int) -> void:
	_diff = clampf(diff, -30.0, 30.0)
	_alert = maxi(0, alert)
	_green_w = clampf((GREEN_BASE + GREEN_PER_DIFF * _diff) / 100.0, GREEN_MIN / 100.0, GREEN_MAX / 100.0)
	_gold_w = _green_w * GOLD_RATIO
	# 警觉越高：两端红区加宽（不吞掉绿区）、指针往返越快
	_red_w = minf(minf(RED_W + RED_PER_ALERT * float(_alert), RED_MAX),
			0.5 - _green_w * 0.5 - 0.02)
	_period = clampf(PERIOD_BASE - PERIOD_PER_DIFF * _diff - PERIOD_PER_ALERT * float(_alert),
			PERIOD_MIN, PERIOD_MAX)
	_speed = 2.0 / _period   # 一次完整往返 = 0→1→0，走两个单程


## 警觉每点击上涨后，main 传入更新后的等效难度刷新时机条（本次判定已结束，影响下一圈）
func set_difficulty(diff: float, alert: int) -> void:
	if not _open:
		return
	_set_params(diff, alert)
	_bar.green_w = _green_w
	_bar.gold_w = _gold_w
	_bar.red_w = _red_w
	_bar.queue_redraw()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	_set_hand_cursor(false)
	closed.emit()


func _process(delta: float) -> void:
	if not _open:
		return
	_pointer += _dir * _speed * delta
	if _pointer >= 1.0:
		_pointer = 1.0 - (_pointer - 1.0)
		_dir = -1.0
	elif _pointer <= 0.0:
		_pointer = -_pointer
		_dir = 1.0
	_pointer = clampf(_pointer, 0.0, 1.0)
	_bar.pointer = _pointer
	_bar.queue_redraw()


## 自检接口：返回本轮难度参数
func difficulty() -> Dictionary:
	return {
		"diff": _diff, "alert": _alert, "green_w": _green_w, "gold_w": _gold_w,
		"period": _period, "speed": _speed, "red_w": _red_w,
	}


## 自检接口：本轮已得手物品 [{id, count}]
func loot_items() -> Array:
	var out: Array = []
	for id in _loot:
		out.append({"id": String(id), "count": int(_loot[id])})
	return out


func wobble_count() -> int:
	return _wobble_calls


func set_pointer(p: float) -> void:
	_pointer = clampf(p, 0.0, 1.0)
	_bar.pointer = _pointer
	_bar.queue_redraw()


## 判定入口：点行囊或自检直接调。返回 crit / hit / miss / caught
func attempt_at(pos: float) -> String:
	if not _open:
		return ""
	var p := clampf(pos, 0.0, 1.0)
	var gl := 0.5 - _green_w * 0.5
	var gr := 0.5 + _green_w * 0.5
	var yl := 0.5 - _gold_w * 0.5
	var yr := 0.5 + _gold_w * 0.5
	var res := "miss"
	if p < RED_W or p > 1.0 - RED_W:
		res = "caught"
	elif p >= yl and p <= yr:
		res = "crit"
	elif p >= gl and p <= gr:
		res = "hit"
	steal_attempt.emit()   # 本次按点击时的窗口判定，警觉涨幅影响下一次
	match res:
		"crit":
			_set_status("正中金区 —— 手快！一次摸两件", BRIGHT_GOLD)
			steal_hit.emit(true)
		"hit":
			_set_status("时机刚好 —— 摸到一件", GREEN)
			steal_hit.emit(false)
		"miss":
			_set_status("失手了，手别抖，再等一圈", DIM)
		"caught":
			_set_status("碰到了警觉区 —— 被发现了！", RED)
			steal_caught.emit()
	return res


## main 完成逐件转移后回调：刷新战利品行 + 成功旋转晃动
func on_hit_result(gained: Array, crit: bool) -> void:
	if gained.is_empty():
		_set_status("没摸到东西", DIM)
		return
	var names: Array = []
	for it in gained:
		var id := String(it["id"])
		_loot[id] = int(_loot.get(id, 0)) + 1
		names.append(ItemDB.display_name(id))
	_rebuild_loot()
	var joined := "、".join(names)
	if crit:
		_set_status("暴击！摸到 %s" % joined, BRIGHT_GOLD)
	else:
		_set_status("得手 · %s" % joined, GREEN)
	_play_wobble(crit)


## NPC 行囊已空（不是玩家背包满）：显示名跟随当前偷窃目标
func on_empty_bag(display: String = "") -> void:
	var who := display if not display.is_empty() else _display
	if who.is_empty():
		who = "对方"
	_set_status("%s的行囊已经空了，摸不出东西" % who, DIM)


## 玩家背包对应分类确实满了：点明是哪一类，免得与「行囊空」混淆
func on_bag_full(id: String) -> void:
	var cat := ItemMeta.category_of(id)
	var label := "行囊"
	for c in ItemMeta.CATEGORIES:
		if String(c["id"]) == cat:
			label = String(c["label"])
			break
	_set_status("背包的「%s」格满了，这一件没带走" % label, RED)


func _set_status(txt: String, col: Color) -> void:
	_status_lb.text = txt
	_status_lb.add_theme_color_override("font_color", col)


func _play_wobble(crit: bool) -> void:
	if _wobble_tween != null and _wobble_tween.is_valid():
		_wobble_tween.kill()
	if _wobble_scale_tween != null and _wobble_scale_tween.is_valid():
		_wobble_scale_tween.kill()
	var amp := 18.0 if crit else 10.0
	var dur := 0.45 if crit else 0.30
	_bag_pivot.rotation_degrees = 0.0
	_bag_pivot.scale = Vector2.ONE
	_wobble_tween = create_tween()
	_wobble_tween.set_trans(Tween.TRANS_SINE)
	_wobble_tween.set_ease(Tween.EASE_OUT)
	_wobble_tween.tween_property(_bag_pivot, "rotation_degrees", amp, dur * 0.25)
	_wobble_tween.tween_property(_bag_pivot, "rotation_degrees", -amp, dur * 0.45)
	_wobble_tween.tween_property(_bag_pivot, "rotation_degrees", amp * 0.45, dur * 0.20)
	_wobble_tween.tween_property(_bag_pivot, "rotation_degrees", 0.0, dur * 0.10)
	if crit:
		_wobble_scale_tween = create_tween()
		_wobble_scale_tween.set_trans(Tween.TRANS_SINE)
		_wobble_scale_tween.set_ease(Tween.EASE_OUT)
		_wobble_scale_tween.tween_property(_bag_pivot, "scale", Vector2(1.12, 1.12), dur * 0.30)
		_wobble_scale_tween.tween_property(_bag_pivot, "scale", Vector2.ONE, dur * 0.70)
	_wobble_calls += 1


func _rebuild_loot() -> void:
	if _loot_row == null:
		return
	for c in _loot_row.get_children():
		c.queue_free()
	var ids: Array = []
	for id in _loot:
		if int(_loot[id]) > 0:
			ids.append(String(id))
	for i in range(LOOT_MAX):
		_loot_row.add_child(_make_loot_slot(String(ids[i]) if i < ids.size() else "", int(_loot[ids[i]]) if i < ids.size() else 0))


func _make_loot_slot(id: String, count: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(LOOT_SLOT, LOOT_SLOT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 与行囊同口径：良品及以上按 QualityDB 七档品质色描边，凡品/空槽保持默认棕边
	var border := BORDER
	if id != "" and QualityDB.has_quality(id) and QualityDB.tier_of(id) != QualityDB.DEFAULT_TIER:
		border = QualityDB.color_of(id)
	panel.add_theme_stylebox_override("panel", _box(SLOT_BG, border, 2 if id != "" else 1, 3))
	var body := Control.new()
	body.custom_minimum_size = Vector2(LOOT_SLOT, LOOT_SLOT)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(body)
	if not id.is_empty():
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(LOOT_ICON, LOOT_ICON)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = (Vector2(LOOT_SLOT, LOOT_SLOT) - Vector2(LOOT_ICON, LOOT_ICON)) * 0.5
		icon.texture = ItemDB.icon(id)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(icon)
		if count > 1:
			var num := _label("×%d" % count, 12, TEXT)
			num.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
			num.offset_left = -32
			num.offset_top = -14
			num.offset_right = -2
			num.offset_bottom = -1
			num.add_theme_color_override("font_outline_color", Color("12140f"))
			num.add_theme_constant_override("outline_size", 3)
			num.mouse_filter = Control.MOUSE_FILTER_IGNORE
			body.add_child(num)
	return panel


func _build_ui() -> void:
	# 全屏不透明底：铺满视口，彻底隔绝地图，吃点击/滚轮，防止穿透寻路与缩放
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = BG
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	_title_lb = _label("偷窃", 16, GOLD)
	_title_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_title_lb)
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

	# 时机条（中央固定 360px）
	_bar = TimingBar.new()
	_bar.custom_minimum_size = Vector2(BAR_W, BAR_H)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bar)

	# 行囊图标 + 旋转枢轴 + 点击热区
	_bag_pivot = Control.new()
	_bag_pivot.custom_minimum_size = Vector2(BAG_SIZE, BAG_SIZE)
	_bag_pivot.pivot_offset = Vector2(BAG_SIZE * 0.5, BAG_SIZE * 0.5)
	_bag_pivot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bag_pivot)
	_bag_icon = TextureRect.new()
	_bag_icon.custom_minimum_size = Vector2(BAG_ICON, BAG_ICON)
	_bag_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bag_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bag_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_bag_icon.position = (Vector2(BAG_SIZE, BAG_SIZE) - Vector2(BAG_ICON, BAG_ICON)) * 0.5
	_bag_icon.texture = load(FALLBACK_BAG_PATH) as Texture2D
	_bag_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bag_pivot.add_child(_bag_icon)

	_bag_hit = Control.new()
	_bag_hit.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bag_hit.mouse_filter = Control.MOUSE_FILTER_STOP
	_bag_hit.gui_input.connect(_on_bag_click)
	_bag_pivot.add_child(_bag_hit)

	_status_lb = _label("", 14, DIM)
	_status_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_status_lb)

	_loot_row = HBoxContainer.new()
	_loot_row.add_theme_constant_override("separation", LOOT_GAP)
	_loot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_loot_row)


## 行囊图标取该 NPC 装备的 bag 槽（如老师傅的竹编筐）；没穿或找不到图标时回落通用袋图
func _apply_bag_icon(npc_id: String) -> void:
	if _bag_icon == null:
		return
	var bag_id := ""
	var unit: Dictionary = ACTOR_PROFILE_SCRIPT.npc_unit(npc_id)
	var prof: Dictionary = unit.get("profile", {})
	var eq: Dictionary = prof.get("equipment", {})
	bag_id = String(eq.get("bag", ""))
	var tex: Texture2D = ItemDB.icon(bag_id) if not bag_id.is_empty() else null
	if tex == null:
		tex = load(FALLBACK_BAG_PATH) as Texture2D
	_bag_icon.texture = tex


## 全屏自适应排布（逻辑视口 640×400，显示 2× 拉伸）：
## 避开左上血条与右上按钮，标题居中 → 时机条 → 中大行囊 → 状态 → 下战利品一行
func _layout() -> void:
	if _root == null or get_viewport() == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var cx: float = vp.x * 0.5
	_title_lb.position = Vector2(cx - 90.0, 10.0)
	_title_lb.custom_minimum_size = Vector2(180.0, 20.0)
	_close_btn.position = Vector2(vp.x - 36.0 - 14.0, 10.0)
	_bar.position = Vector2(cx - BAR_W * 0.5, 48.0)
	_bag_pivot.position = Vector2(cx - BAG_SIZE * 0.5, 90.0)
	var status_w: float = minf(vp.x - 40.0, 560.0)
	_status_lb.position = Vector2(cx - status_w * 0.5, 318.0)
	_status_lb.custom_minimum_size = Vector2(status_w, 20.0)
	var loot_w: float = LOOT_MAX * LOOT_SLOT + (LOOT_MAX - 1) * LOOT_GAP
	_loot_row.position = Vector2(cx - loot_w * 0.5, 342.0)


func _on_bag_click(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		attempt_at(_pointer)
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


## 白色小手光标：2026-12-26 用户给 finger1.png 裁成 32×32 后 2× 整数倍放大到 64×64
## （指尖热点同步 ×2 = (8,2)）；缺失时用 32×32 自绘点阵（16×16 每像素放大 2×2）兜底
func _load_hand_cursor() -> Texture2D:
	if ResourceLoader.exists(HAND_CURSOR_PATH):
		var tex := load(HAND_CURSOR_PATH) as Texture2D
		if tex != null:
			_hand_hotspot = Vector2(8.0, 2.0)   # 食指尖，鼠标点击点对齐指尖
			return tex
	var art := [
		"....KK..........",
		"...KWWK.........",
		"...KWWK.........",
		"...KWWK.........",
		"...KWWK.........",
		"...KWWKK........",
		"...KWWKWKKK.....",
		"...KWWKWWWWK....",
		"...KWWKWWWWK....",
		"...KWWKWWWWK....",
		"...KWWKWWWWK....",
		"..KWWWKWWWWK....",
		"..KWWWWWWWWK....",
		"...KWWWWWWWK....",
		"....KKKKKKK.....",
		"................",
	]
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in art.size():
		var row: String = String(art[y])
		for x in row.length():
			var ch := row[x]
			if ch == "W":
				img.set_pixel(x, y, Color(1, 1, 1, 1))
			elif ch == "K":
				img.set_pixel(x, y, Color(0.10, 0.09, 0.07, 1))
	var big := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			big.set_pixel(x, y, img.get_pixel(int(x / 2), int(y / 2)))
	_hand_hotspot = Vector2(8, 2)
	return ImageTexture.create_from_image(big)


func _set_hand_cursor(on: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if on and _hand_cursor != null:
		Input.set_custom_mouse_cursor(_hand_cursor, Input.CURSOR_ARROW, _hand_hotspot)
	else:
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)


# ---------------- 静态小工具 ----------------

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

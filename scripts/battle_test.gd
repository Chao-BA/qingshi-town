extends CanvasLayer
## 训练人偶战斗演练（独立战斗场景，K 键 / --battle 进入）。
##
## 这是"验证战斗本体"的试验台，不是镇上的敌人编排：
##   · 战斗数据由 main 注入 hero_provider（主角六维/装备/武学/等级/体力仍在 main），
##     这里只持有一场战斗的模拟快照，不改背包、不写存档；
##   · 人偶不还手、不发经验、不掉物品；打完按 Esc 回青石镇；
##   · 点击金格移动（一次行动只能移动一次），点人偶出招；MOVE_THEN_ATTACK=true；
##     空格调息（回 20% 真气 + 5% 气血，花掉一次行动）。

signal closed

const CORE := preload("res://scripts/battle_core.gd")
const BOARD := preload("res://scripts/battle_board.gd")
const AI := preload("res://scripts/enemy_ai.gd")   ## 只借 pos_of 读坐标，不改 AI 口径

const BG := Color("171512", 0.97)
const INNER := Color("201d18")
const BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")

var hero_provider: Callable     # main 注入：返回主角战斗单位 Dictionary
var state: Dictionary = {}

var _open := false
var _board
var _title: Label
var _hero_lb: Label
var _dummy_lb: Label
var _log_lb: Label
var _hint_lb: Label
var _result_lb: Label
var _rest_btn: Button
var _close_btn: Button


func _ready() -> void:
	layer = 20
	visible = false
	_build_ui()


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	if not hero_provider.is_valid():
		push_warning("战斗演练没有 hero_provider，无法开局")
		return
	_open = true
	visible = true
	state = CORE.new_battle(hero_provider.call(), CORE.make_dummy())
	_hint_lb.text = "点金色格移动，再点人偶出招（空格调息）"
	_after_turn()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	state = {}
	closed.emit()


## 截图/验收用：开局直接演一遍「走到相邻格 → 必中一拳」，看日志与血条是否同步。
func debug_scripted_turn() -> void:
	if not _open or state.is_empty():
		return
	var hero_id := String(state.get("hero_id", "hero"))
	var dummy_id := String(state.get("dummy_id", "dummy"))
	if CORE.active_id(state) != hero_id:
		return
	CORE.move_to(state, hero_id, 4, 3)
	CORE.attack(state, hero_id, dummy_id,
		{"hit": "hit", "crit": "none", "parry": "none", "effect": "none"})
	_after_turn()


## main 在战斗界面打开时把所有键盘事件转过来；返回后 main 一律吃掉输入。
func handle_key(event: InputEvent) -> void:
	if not _open or not (event is InputEventKey):
		return
	var e := event as InputEventKey
	if not e.pressed or e.echo:
		return
	if e.keycode == KEY_ESCAPE:
		close()
	elif e.keycode == KEY_SPACE:
		_do_rest()


func _build_ui() -> void:
	var shade := ColorRect.new()
	shade.color = BG
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	_board = BOARD.new()
	_board.host = self
	_board.cell_clicked.connect(_on_cell_clicked)
	add_child(_board)

	_title = _mk_label("战斗演练 · 训练人偶（K / --battle 进入）", 15, GOLD)
	_title.position = Vector2(20, 18)
	add_child(_title)

	_panel(346, 58, 276, 228)
	_hero_lb = _mk_label("", 10, TEXT)
	_hero_lb.position = Vector2(358, 70)
	_hero_lb.size = Vector2(254, 22)
	add_child(_hero_lb)
	_dummy_lb = _mk_label("", 10, TEXT)
	_dummy_lb.position = Vector2(358, 98)
	_dummy_lb.size = Vector2(254, 22)
	add_child(_dummy_lb)
	_log_lb = _mk_label("", 11, DIM)
	_log_lb.position = Vector2(358, 132)
	_log_lb.size = Vector2(254, 146)
	add_child(_log_lb)

	_result_lb = _mk_label("", 17, GOLD)
	_result_lb.position = Vector2(20, 302)
	_result_lb.size = Vector2(310, 26)
	add_child(_result_lb)
	_hint_lb = _mk_label("", 12, DIM)
	_hint_lb.position = Vector2(20, 332)
	_hint_lb.size = Vector2(310, 24)
	add_child(_hint_lb)

	_rest_btn = _mk_button("调息（空格）", 360, 330, 122, 30, _do_rest)
	_close_btn = _mk_button("返回镇上（Esc）", 490, 330, 130, 30, close)
	add_child(_rest_btn)
	add_child(_close_btn)


func _panel(x: int, y: int, w: int, h: int) -> void:
	var outer := ColorRect.new()
	outer.color = BORDER
	outer.position = Vector2(x, y)
	outer.size = Vector2(w, h)
	add_child(outer)
	var inner := ColorRect.new()
	inner.color = INNER
	inner.position = Vector2(x + 2, y + 2)
	inner.size = Vector2(w - 4, h - 4)
	add_child(inner)


func _mk_label(text: String, size: int, color: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	return lb


func _mk_button(text: String, x: int, y: int, w: int, h: int, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = Vector2(x, y)
	b.size = Vector2(w, h)
	b.add_theme_color_override("font_color", TEXT)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("302b22")
	normal.border_color = BORDER
	normal.set_border_width_all(1)
	b.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate()
	hover.bg_color = Color("433a2c")
	b.add_theme_stylebox_override("hover", hover)
	b.pressed.connect(cb)
	return b


func _on_cell_clicked(x: int, y: int) -> void:
	if not _open or state.is_empty():
		return
	var phase := CORE.outcome(state)
	if phase != "ongoing":
		_hint_lb.text = "战斗已结束，按 Esc 返回镇上"
		return
	var hero_id := String(state.get("hero_id", "hero"))
	if CORE.active_id(state) != hero_id:
		_hint_lb.text = "轮到人偶行动，它不会还手"
		return
	var dummy_id := String(state.get("dummy_id", "dummy"))
	var dp := AI.pos_of(CORE.unit_of(state, dummy_id))
	if x == dp.x and y == dp.y and CORE.can_attack(state, hero_id, dummy_id):
		var r: Dictionary = CORE.attack(state, hero_id, dummy_id)
		if not bool(r.get("ok", false)):
			_hint_lb.text = String(r.get("msg", ""))
		_after_turn()
		return
	var mv: Dictionary = CORE.move_to(state, hero_id, x, y)
	if not bool(mv.get("ok", false)):
		_hint_lb.text = String(mv.get("msg", ""))
	_after_turn()


func _do_rest() -> void:
	if not _open or state.is_empty() or CORE.outcome(state) != "ongoing":
		return
	var hero_id := String(state.get("hero_id", "hero"))
	if CORE.active_id(state) != hero_id:
		return
	CORE.rest(state, hero_id)
	_after_turn()


## 人偶的"行动"只有跳过；这一步也保证状态 DOT 在它身上按行动次数结算。
func _after_turn() -> void:
	var guard := 0
	while CORE.outcome(state) == "ongoing" and not CORE.active_id(state).is_empty() \
			and CORE.active_id(state) != String(state.get("hero_id", "hero")) and guard < 8:
		guard += 1
		CORE.passive_turn(state, CORE.active_id(state))
	_refresh()


func _refresh() -> void:
	if state.is_empty():
		return
	var hero_id := String(state.get("hero_id", "hero"))
	var dummy_id := String(state.get("dummy_id", "dummy"))
	_hero_lb.text = CORE.unit_line(state, hero_id)
	_dummy_lb.text = CORE.unit_line(state, dummy_id)
	var lines := CORE.log_lines(state, 6)
	var s := ""
	for line in lines:
		s += String(line) + "\n"
	_log_lb.text = s
	var phase := CORE.outcome(state)
	if phase == "victory":
		_result_lb.text = "演练结束 · 击倒人偶（无经验、无掉落）"
		_hint_lb.text = "按 Esc 返回青石镇"
	elif phase == "defeat":
		_result_lb.text = "演练结束 · 少侠力竭"
		_hint_lb.text = "按 Esc 返回青石镇，歇一晚再来"
	else:
		_result_lb.text = "第 %d 次行动 · 当前：%s" % [
			int(state.get("turn", 0)),
			"少侠" if CORE.active_id(state) == hero_id else "训练人偶",
		]
		if CORE.active_id(state) == hero_id:
			_hint_lb.text = "已移动，点人偶出招" if bool(state.get("moved", false)) \
				else "点金色格移动，或直接点人偶出招（空格调息）"
	_rest_btn.disabled = phase != "ongoing" or CORE.active_id(state) != hero_id
	_board.queue_redraw()

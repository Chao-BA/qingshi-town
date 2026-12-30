extends CanvasLayer
## 垂钓小游戏（站在河岸渔点按 F 打开，需持有钓鱼竿、不耗饵，只扣体力）。
##
## 玩法（2026-12-25 用户定）：
##   · 岸边按 F 进入 → 按 F / 空格 / 点水面抛竿（扣一次体力，进界面不预扣）；
##   · 浮漂入水静候 0.7~1.9 秒后咬钩，浮漂下沉、时机条指针开始来回摆动；
##   · 看准绿区按 F / 空格 / 点时机条提竿：绿区上钩、正中金区为「正口」额外加成，
##     红区或过早提竿空钩；成功按「打猎等级 + 鱼竿品质上限 + 水域」三因素掷鱼，
##     先落到下面 8 个收获格（不立即入包）；打猎等级越高，绿区越宽；
##   · 每局最多 8 条：满格自动收竿并一次性入包、给 hunt 经验；按 × / Esc 中途关闭
##     也会把已钓到的结算进包，重开才能钓下一局（2026-12-25 用户定，同砍树小游戏）。
##
## 数据与 main 同口径：全部通过注入的 Callable 读写，UI 不碰背包/存档。
##   stamina_provider → {"cur", "max"}
##   cast_callback    → {"ok", "msg", "cur", "max"}（扣一次抛竿体力）
##   catch_callback   → {"ok", "msg", "id", "count", "tier", "gold"}（只掷鱼，不入包）
##   collect_callback → ([{id, count, tier}])（满格/关界面时一次性入包 + 经验 + 存档）
##   status_provider  → {"lv", "rod", "rod_name", "rod_cap", "zone_name", "green_w", "spots"}

signal closed

const BG := Color("171512", 1.0)
const INNER := Color("201d18")
const BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")
const GREEN := Color("6fbf5a")
const RED := Color("a24a3a")
const WATER := Color("2e4a54")
const WATER_HI := Color("446a76")

const BAR_W := 380.0
const BAR_H := 26.0
const MAX_SLOTS := 8       # 一局最多 8 条渔获（与砍树小游戏 8 格同口径）

var stamina_provider: Callable
var cast_callback: Callable
var catch_callback: Callable
var collect_callback: Callable
var status_provider: Callable

var _open := false
var _full := false         # 本局 8 格已满，等关界面开新局
var _phase := 0            # 0=待抛竿 1=等咬钩 2=咬钩摆针 3=结果
var _wait_t := 0.0
var _wait_dur := 1.2
var _pointer := 0.0
var _dir := 1.0
var _speed := 0.95
var _green_w := 0.22
var _gold_w := 0.05
var _red_w := 0.14
var _ripple_t := 0.0
var _bob_t := 0.0
var _loot: Array = []      # [{"id":..., "count":int, "tier":int}]

var _root: Control
var _title_lb: Label
var _close_btn: Button
var _view: Control
var _bar: Control
var _status_lb: Label
var _hint_lb: Label
var _stam_lb: Label
var _loot_title_lb: Label
var _loot_cells: Array = []


class FishingView extends Control:
	var phase: int = 0
	var bob: float = 0.0
	var ripple: float = 0.0
	var cast_t: float = 0.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		# 等距河面：上下两条斜岸线之间铺水
		var water_top := h * 0.30
		var water_bot := h * 0.78
		draw_rect(Rect2(0, water_top, w, water_bot - water_top), WATER)
		# 横向波纹（错落短线，纯代码画，不依赖美术资源）
		for i in 7:
			var yy := water_top + 10.0 + i * ((water_bot - water_top - 20.0) / 6.0)
			var off := fposmod(ripple * (14.0 + float(i % 3) * 6.0) + float(i) * 47.0, 82.0)
			var xx := 12.0 + off
			while xx < w - 34.0:
				draw_line(Vector2(xx, yy), Vector2(xx + 22.0, yy), WATER_HI, 1.0)
				xx += 82.0
		# 岸线
		draw_line(Vector2(0, water_top), Vector2(w, water_top), Color("6b5e46"), 2.0)
		draw_line(Vector2(0, water_bot), Vector2(w, water_bot), Color("6b5e46"), 2.0)
		# 鱼影（咬钩前向浮漂游近）
		if phase >= 1:
			var fx := w * 0.5 + sin(ripple * 1.1) * 24.0
			var fy := water_top + (water_bot - water_top) * 0.56
			draw_colored_polygon(PackedVector2Array([
				Vector2(fx - 9, fy), Vector2(fx + 5, fy - 4), Vector2(fx + 12, fy),
				Vector2(fx + 5, fy + 4)]), Color("1a2c33"))
		# 浮漂与钓线
		if phase >= 1:
			var px := w * 0.5
			var py := water_top + (water_bot - water_top) * 0.50
			var sink := 0.0
			if phase == 2:
				sink = 4.0 + sin(bob * 16.0) * 2.5
			elif phase == 1:
				sink = sin(bob * 3.0) * 1.2
			draw_line(Vector2(px, 0), Vector2(px, py + sink), Color("d9cba8"), 1.0)
			draw_rect(Rect2(px - 2.0, py - 9.0 + sink, 4.0, 12.0), Color("e8e0c8"))
			draw_rect(Rect2(px - 2.0, py - 9.0 + sink, 4.0, 4.0), Color("c0503a"))
			if phase == 2:
				# 咬钩水花圈
				var r := 8.0 + fposmod(bob * 22.0, 16.0)
				draw_arc(Vector2(px, py), r, 0.0, TAU, 16, WATER_HI, 1.0)


class TimingBar extends Control:
	var pointer: float = 0.5
	var green_w: float = 0.22
	var gold_w: float = 0.05
	var red_w: float = 0.14

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var gl := (0.5 - green_w * 0.5) * w
		var gr := (0.5 + green_w * 0.5) * w
		var yl := (0.5 - gold_w * 0.5) * w
		var yr := (0.5 + gold_w * 0.5) * w
		draw_rect(Rect2(0, 0, w, h), INNER)
		draw_rect(Rect2(0, 0, red_w * w, h), RED)
		draw_rect(Rect2(w - red_w * w, 0, red_w * w, h), RED)
		draw_rect(Rect2(gl, 0, gr - gl, h), GREEN)
		draw_rect(Rect2(yl, 0, yr - yl, h), GOLD)
		draw_rect(Rect2(0, 0, w, h), BORDER, false, 1.0)
		var px := clampf(pointer, 0.0, 1.0) * w
		draw_line(Vector2(px, -5.0), Vector2(px, h + 5.0), TEXT, 2.0)
		draw_colored_polygon(PackedVector2Array([
			Vector2(px, -6.0), Vector2(px - 5.0, -13.0), Vector2(px + 5.0, -13.0)]), TEXT)


func _ready() -> void:
	layer = 20
	visible = false
	_build_ui()


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	_open = true
	_full = false
	_phase = 0
	_loot.clear()
	_refresh()
	visible = true


func close() -> void:
	if not _open:
		return
	_settle_loot()          # 关了也照常结算，不让玩家白钓
	_open = false
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey and not event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
		elif k == KEY_F or k == KEY_SPACE or k == KEY_ENTER:
			_action()
			get_viewport().set_input_as_handled()


func _action() -> void:
	if _full:
		_hint_lb.text = "本局鱼篓已满（%d/%d）· 按 × / Esc 关闭后重新下竿" % [MAX_SLOTS, MAX_SLOTS]
		return
	if _phase == 0 or _phase == 3:
		_cast()
	elif _phase == 1:
		# 咬钩前提竿：空钩，但已扣的体力不退
		_phase = 3
		_hint_lb.text = "提得太早，鱼还没咬钩 · 按 F 再抛一竿"
		_refresh()
	elif _phase == 2:
		_hook()


func _cast() -> void:
	var res: Dictionary = {}
	if cast_callback.is_valid():
		res = cast_callback.call()
	if not bool(res.get("ok", false)):
		_hint_lb.text = String(res.get("msg", "体力不够，先歇歇"))
		_refresh()
		return
	_phase = 1
	_wait_t = 0.0
	_wait_dur = randf_range(0.7, 1.9)
	_bob_t = 0.0
	_hint_lb.text = "浮漂入水，静候鱼讯…"
	_refresh()


func _hook() -> void:
	var d := absf(_pointer - 0.5)
	var gold := d <= _gold_w * 0.5
	var in_green := d <= _green_w * 0.5
	if not in_green:
		_phase = 3
		_hint_lb.text = "提竿偏了，鱼脱钩了 · 按 F 再抛一竿"
		_refresh()
		return
	var res: Dictionary = {}
	if catch_callback.is_valid():
		res = catch_callback.call(gold)
	_phase = 3
	if bool(res.get("ok", false)):
		var fid := String(res.get("id", ""))
		var cnt := int(res.get("count", 1))
		_loot.append({"id": fid, "count": cnt, "tier": int(res.get("tier", 0))})
		if _loot.size() >= MAX_SLOTS:
			_settle_loot()
			_full = true
			_hint_lb.text = "鱼篓满了（%d/%d），渔获已收进行囊 · 按 × / Esc 关闭后重新下竿" % [MAX_SLOTS, MAX_SLOTS]
		else:
			_hint_lb.text = ("正口！" if gold else "上钩！") + String(res.get("msg", ""))
	else:
		_hint_lb.text = String(res.get("msg", "这一竿空了"))
	_refresh()


## 把 8 格里的渔获一次性交给 main（入包 + 经验 + 菜谱 + 存档都由 main 做）。
func _settle_loot() -> void:
	if _loot.is_empty():
		return
	var items := _loot.duplicate(true)
	_loot.clear()
	_refresh_loot()
	if collect_callback.is_valid():
		collect_callback.call(items)


## 截图/调试用：仅内存预置 n 格渔获，不触发入包、不写存档。
func preset_loot(n: int, full: bool = false) -> void:
	_loot.clear()
	var pool := ["crucian_carp", "grass_carp", "crucian_carp", "silver_bream"]
	for i in mini(maxi(0, n), MAX_SLOTS):
		_loot.append({"id": pool[i % pool.size()], "count": 2 if i == 0 else 1, "tier": 0})
	_full = full
	if full:
		_hint_lb.text = "鱼篓满了（%d/%d），渔获已收进行囊 · 按 × / Esc 关闭后重新下竿" % [MAX_SLOTS, MAX_SLOTS]
	_refresh()


func _process(delta: float) -> void:
	if not _open:
		return
	_ripple_t += delta
	_bob_t += delta
	if _phase == 1:
		_wait_t += delta
		if _wait_t >= _wait_dur:
			_phase = 2
			_pointer = randf() * 0.24 + 0.02
			_dir = 1.0 if randf() < 0.5 else -1.0
			_hint_lb.text = "咬钩了！看准绿区按 F / 空格 / 点条提竿"
			_refresh()
	elif _phase == 2:
		_pointer += _dir * _speed * delta
		if _pointer >= 0.98:
			_pointer = 0.98
			_dir = -1.0
		elif _pointer <= 0.02:
			_pointer = 0.02
			_dir = 1.0
	_bar.pointer = _pointer
	_bar.queue_redraw()
	_view.ripple = _ripple_t
	_view.bob = _bob_t
	_view.phase = _phase
	_view.queue_redraw()


func _refresh() -> void:
	var st: Dictionary = status_provider.call() if status_provider.is_valid() else {}
	var stam: Dictionary = stamina_provider.call() if stamina_provider.is_valid() else {"cur": 0, "max": 0}
	var lv := int(st.get("lv", 0))
	var spots: Array = st.get("spots", [])
	var spot_txt := "、".join(PackedStringArray(spots)) if not spots.is_empty() else "无（需更好的钓竿或水域）"
	var rod_name := String(st.get("rod_name", "无钓竿"))
	var cap := String(st.get("rod_cap", "无"))
	var zname := String(st.get("zone_name", "浅滩"))
	_title_lb.text = "垂钓 · 青石河（%s）" % zname
	_status_lb.text = "%s · %s上限 · %s Lv%d · 可钓：%s" % [rod_name, cap, zname, lv, spot_txt]
	_stam_lb.text = "体力 %d / %d" % [int(stam.get("cur", 0)), int(stam.get("max", 0))]
	# 打猎等级越高，咬钩绿区略宽（手感收益）
	_green_w = clampf(float(st.get("green_w", 0.22)), 0.08, 0.34)
	_view.phase = _phase
	_bar.green_w = _green_w
	_bar.gold_w = _gold_w
	_bar.red_w = _red_w
	_bar.pointer = _pointer
	_bar.queue_redraw()
	_view.queue_redraw()
	_loot_title_lb.text = "本局收获 %d / %d" % [_loot.size(), MAX_SLOTS]
	_refresh_loot()


func _loot_cell() -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(34, 34)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", _box(Color("241f18"), BORDER, 1, 3))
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
	if _loot_title_lb != null:
		_loot_title_lb.text = "本局收获 %d / %d" % [_loot.size(), MAX_SLOTS]
	for i in _loot_cells.size():
		var cell: Dictionary = _loot_cells[i]
		var icon: TextureRect = cell["icon"]
		var cnt: Label = cell["count"]
		var panel: PanelContainer = cell["panel"]
		if i < _loot.size():
			var e: Dictionary = _loot[i]
			icon.texture = _icon_of(String(e.get("id", "")))
			var n := int(e.get("count", 1))
			cnt.text = str(n) if n > 1 else ""
			cnt.add_theme_color_override("font_color", GOLD if n > 1 else TEXT)
			panel.add_theme_stylebox_override("panel", _box(Color("2f2a20"), Color("6b6047"), 1, 3))
		else:
			icon.texture = null
			cnt.text = ""
			cnt.add_theme_color_override("font_color", TEXT)
			panel.add_theme_stylebox_override("panel", _box(Color("241f18"), BORDER, 1, 3))


func _icon_of(id: String) -> Texture2D:
	if id.is_empty():
		return null
	return load("res://assets/icons/%s.png" % id) as Texture2D


func _box(bg: Color, border: Color, w: int, r: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(w)
	s.set_corner_radius_all(r)
	return s


func _label(txt: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = BG
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	# 顶栏：标题 + 右上角统一 ×（28×26、14号、FOCUS_NONE）
	var top := HBoxContainer.new()
	top.position = Vector2(18, 10)
	top.custom_minimum_size = Vector2(604, 26)
	_root.add_child(top)
	var title_lb := _label("垂钓 · 青石河", 16, GOLD)
	_title_lb = title_lb
	_title_lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_title_lb)
	_close_btn = Button.new()
	_close_btn.name = "FishingClose"
	_close_btn.text = "×"
	_close_btn.custom_minimum_size = Vector2(28, 26)
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.add_theme_font_size_override("font_size", 14)
	_close_btn.add_theme_color_override("font_color", GOLD)
	_close_btn.add_theme_color_override("font_hover_color", TEXT)
	_close_btn.add_theme_stylebox_override("normal", _box(Color("24211b"), BORDER, 1, 3))
	_close_btn.add_theme_stylebox_override("hover", _box(Color("24211b"), GOLD, 1, 3))
	_close_btn.add_theme_stylebox_override("pressed", _box(Color("24211b"), GOLD, 1, 3))
	_close_btn.pressed.connect(close)
	top.add_child(_close_btn)

	_status_lb = _label("", 11, DIM)
	_status_lb.position = Vector2(20, 42)
	_root.add_child(_status_lb)
	_stam_lb = _label("", 11, TEXT)
	_stam_lb.position = Vector2(470, 42)
	_root.add_child(_stam_lb)

	_view = FishingView.new()
	_view.name = "FishingView"
	_view.position = Vector2(20, 64)
	_view.custom_minimum_size = Vector2(600, 186)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(_on_view_input)
	_root.add_child(_view)

	_bar = TimingBar.new()
	_bar.name = "FishingTimingBar"
	_bar.position = Vector2((640.0 - BAR_W) * 0.5, 262)
	_bar.custom_minimum_size = Vector2(BAR_W, BAR_H)
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_bar.gui_input.connect(_on_bar_input)
	_root.add_child(_bar)

	_hint_lb = _label("按 F / 空格 / 点水面抛竿", 12, TEXT)
	_hint_lb.position = Vector2(20, 302)
	_hint_lb.custom_minimum_size = Vector2(600, 22)
	_hint_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_hint_lb)

	_loot_title_lb = _label("本局收获 0 / %d" % MAX_SLOTS, 10, DIM)
	_loot_title_lb.position = Vector2(20, 334)
	_root.add_child(_loot_title_lb)
	var loot_row := HBoxContainer.new()
	loot_row.position = Vector2(20, 350)
	loot_row.add_theme_constant_override("separation", 6)
	_root.add_child(loot_row)
	for i in MAX_SLOTS:
		var cell := _loot_cell()
		_loot_cells.append(cell)
		loot_row.add_child(cell["panel"])
	var foot := _label("Esc 关闭 · 关掉也会把渔获收进行囊", 9, DIM)
	foot.position = Vector2(350, 360)
	foot.size = Vector2(275, 18)
	_root.add_child(foot)


func _on_view_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed \
			and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_action()


func _on_bar_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).pressed \
			and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if _phase == 2:
			_hook()
		else:
			_action()

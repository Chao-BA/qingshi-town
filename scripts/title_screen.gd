extends Control
## 独立开局场景（《开局页面与存档读档.md》§3~§5.4，2026-12-11 重构）。
##
## 启动即进本场景，青石镇（main.tscn）**完全不加载**；玩家三选一后：
##   · 继续游戏 → 切 main.tscn，main 读档恢复；
##   · 新游戏 → 进建卡页（单屏四区块），确认后把建卡结果写 user://newchar.json，
##     切 main.tscn，main 应用结果并删临时文件；
##   · 删除存档 → 二次确认后 erase，留标题页。
##
## 自检/截图参数（--xxx-test / --shot / --at= 等）在 _ready 里自动转发到 main.tscn，
## 保证原有 25 套自检照常跑；--title-test / --title-shot 是本场景专属，不转发。
##
## 数据流不依赖 main 的信号：本场景直接 change_scene_to_file，用 newchar.json 传结果。
## 保留三个 signal 供测试/外部监听。

signal continue_game
signal new_game(result: Dictionary)
signal delete_save

const SAVE := preload("res://scripts/save_game.gd")
const TALENT := preload("res://scripts/talent_db.gd")
const ATTR := preload("res://scripts/attributes.gd")
const MASTERY := preload("res://scripts/weapon_mastery.gd")
const ITEM_DB := preload("res://scripts/item_db.gd")

# ---- 美术（沿用项目 GOLD/DIM 配色）----
const BG := Color("14110e", 1.0)
const PANEL := Color("1a1713", 0.97)
const INNER := Color("26221c")
const BORDER := Color("4b4438")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")
const DIMMER := Color("5d584c")
const GOOD := Color("8fc27a")
const BAD := Color("c05a4a")

# ---- 建卡常量（文档 §5.4）----
const ATTR_POINTS := 15          # 六维自由点数（基准 0）
const ATTR_BUILD_CAP := 6        # 建卡单项上限（硬上限 30 不受此限）
const WEAPONS := [
	{"id": "sword", "name": "剑"}, {"id": "blade", "name": "刀"},
	{"id": "long", "name": "长兵"}, {"id": "short", "name": "短兵"},
	{"id": "bow", "name": "弓"}, {"id": "soft", "name": "软兵"},
	{"id": "music", "name": "音律"}, {"id": "fist", "name": "拳掌"},
]
const GIFTS := [
	"bamboo_hat", "wooden_gloves", "cord_pendant", "white_jade", "basket",
	"map", "firestarter", "qi_pill", "dry_ration", "bundle",
]
## 抽天赋概率 5 档（2026-12-13 定）：凡35/良30/优20/珍10/极5；绝/神不进池。
## 与 talent_db.DRAW_WEIGHTS 一致，改权重时两边同步。
const RARITY_WEIGHTS := {"fan": 35, "liang": 30, "you": 20, "zhen": 10, "ji": 5}

var _open := false
var _title_page: Control
var _char_page: Control
var _confirm: PanelContainer
var _confirm_text: Label
var _confirm_yes: Button
var _confirm_no: Button
var _pending: String = ""        # "new" / "delete" / "back"
var _has_save := false
var _digest: Label

# 建卡状态
var _attr_values := {}           # {id: int}
var _attr_points := ATTR_POINTS
var _weapon := ""
var _gifts: Array = []           # 最多 2 件
var _talent_choices: Array = []  # 抽出的 3 个
var _talent_selected: Array = [] # 选中的 2 个
var _refresh_left := 2
var _attr_rows := {}             # id -> {minus, value, plus}
var _weapon_btns := {}
var _gift_btns := {}
var _talent_btns: Array = []
var _point_label: Label
var _gift_count: Label
var _refresh_btn: Button
var _selected_label: Label

# 自检用：newchar.json 路径可改；false 时确认后不切场景（只看写档结果）
var newchar_path := "user://newchar.json"
var _auto_advance := true

const MAIN_SCENE := "res://main.tscn"


func _ready() -> void:
	# 自检/截图参数转发给 main.tscn（main_scene 已改成本场景）
	if _should_forward():
		get_tree().change_scene_to_file(MAIN_SCENE)
		return
	if "--fullscreen" in OS.get_cmdline_user_args():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_build_ui()
	_refresh_save_state()
	if "--title-ui-test" in OS.get_cmdline_user_args():
		_title_ui_test()
	elif _has_title_shot_arg():
		_title_shot()


## 正常启动（无参数）留标题；调试参数转发给 main，只有 --title-* 留在本地。
func _should_forward() -> bool:
	for a in OS.get_cmdline_user_args():
		if a == "--fullscreen":
			continue
		if a == "--title-ui-test" or a.begins_with("--title-shot"):
			continue
		return true
	return false


func _has_title_shot_arg() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--title-shot"):
			return true
	return false


# ---------------- 存档状态 ----------------
func _refresh_save_state() -> void:
	_has_save = SAVE.exists()
	var digest := ""
	if _has_save:
		var d := SAVE.load_data()
		var day := maxi(1, int(d.get("day", 1)))
		var ck := float(d.get("clock", 8 * 60.0))
		digest = "第 %d 天 · %02d:%02d" % [day, int(ck) / 60, int(ck) % 60]
	if _digest != null:
		_digest.text = digest
	var cb := _find("ContinueBtn") as Button
	var db := _find("DeleteBtn") as Button
	if cb != null:
		cb.disabled = not _has_save
	if db != null:
		db.disabled = not _has_save


# ---------------- UI 构建 ----------------
func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# 标题页
	_title_page = Control.new()
	_title_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_page.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_title_page)
	_build_title_page()

	# 建卡页（初始隐藏）
	_char_page = Control.new()
	_char_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_char_page.mouse_filter = Control.MOUSE_FILTER_STOP
	_char_page.visible = false
	add_child(_char_page)
	_build_char_page()

	# 二次确认层（叠在最上）
	_confirm = PanelContainer.new()
	_confirm.set_anchors_preset(Control.PRESET_CENTER)
	_confirm.offset_left = -190
	_confirm.offset_top = -70
	_confirm.offset_right = 190
	_confirm.offset_bottom = 70
	_confirm.add_theme_stylebox_override("panel", _box(Color("241f18"), GOLD, 2, 6))
	add_child(_confirm)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	_confirm.add_child(cv)
	_confirm_text = _label("", 13, TEXT)
	_confirm_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(_confirm_text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	cv.add_child(row)
	_confirm_yes = _btn("确定", 120)
	_confirm_yes.name = "ConfirmYes"
	_confirm_no = _btn("取消", 120)
	_confirm_no.name = "ConfirmNo"
	row.add_child(_confirm_yes)
	row.add_child(_confirm_no)
	_confirm_yes.pressed.connect(_on_confirm_yes)
	_confirm_no.pressed.connect(_on_confirm_no)
	_confirm.visible = false


func _build_title_page() -> void:
	# 底层纯黑（仅标题页；建卡页沿用深棕 BG）
	var pure_bg := ColorRect.new()
	pure_bg.color = Color(0, 0, 0, 1)
	pure_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	pure_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_page.add_child(pure_bg)

	# 居中标题区：高度贴合内容，避免标题顶到画面上沿被裁切
	var side := PanelContainer.new()
	side.set_anchors_preset(Control.PRESET_CENTER)
	side.offset_left = -170
	side.offset_right = 170
	side.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.35), Color(0, 0, 0, 0), 0, 0))
	_title_page.add_child(side)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	side.add_child(v)
	var t := _label("青 石 镇", 28, GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := _label("—— 且从青石镇起 ——", 11, DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	v.add_child(_hr(BORDER))
	_digest = _label("", 10, DIM)
	_digest.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_digest)
	var cb := _btn("继续游戏", 200)
	cb.name = "ContinueBtn"
	var nb := _btn("新游戏", 200)
	nb.name = "NewGameBtn"
	var db := _btn("删除存档", 200)
	db.name = "DeleteBtn"
	v.add_child(cb)
	v.add_child(nb)
	v.add_child(db)
	for b in [cb, nb, db]:
		(b as Button).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cb.pressed.connect(_on_continue)
	nb.pressed.connect(_on_new)
	db.pressed.connect(_on_delete)
	var foot := _label("存档 · user://save.json", 8, DIM)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(foot)

	# 按内容实际高度精确居中：把面板上下偏移设成内容高度的一半
	var half := side.get_combined_minimum_size().y / 2.0
	side.offset_top = -half
	side.offset_bottom = half


func _build_char_page() -> void:
	# 顶部条
	var head := PanelContainer.new()
	head.set_anchors_preset(Control.PRESET_TOP_WIDE)
	head.offset_bottom = 24
	head.add_theme_stylebox_override("panel", _box(Inner(), BORDER, 0, 0))
	_char_page.add_child(head)
	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", 12)
	head.add_child(hh)
	hh.add_child(_label("创建角色", 13, GOLD))
	_point_label = _label("可用点数：15", 11, TEXT)
	hh.add_child(_point_label)

	# 左栏：立绘 + 武器 + 六维 + 道具
	var left := PanelContainer.new()
	left.set_anchors_preset(Control.PRESET_FULL_RECT)
	left.offset_left = 4
	left.offset_top = 27
	left.offset_right = -330
	left.offset_bottom = -28
	left.add_theme_stylebox_override("panel", _box(PANEL, BORDER, 1, 3))
	_char_page.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 4)
	left.add_child(lv)

	# 立绘 + 武器倾向（同一行）
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	lv.add_child(top_row)
	var portrait := TextureRect.new()
	var tex: Texture2D = load("res://assets/portraits/hero_bust.png")
	if tex != null:
		portrait.texture = tex
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.custom_minimum_size = Vector2(64, 88)
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(portrait)
	var weapon_box := VBoxContainer.new()
	weapon_box.add_theme_constant_override("separation", 2)
	top_row.add_child(weapon_box)
	weapon_box.add_child(_label("武器倾向（选 1 · 熟练 +10，不发武器）", 9, GOLD))
	var wgrid := GridContainer.new()
	wgrid.columns = 4
	wgrid.add_theme_constant_override("h_separation", 3)
	wgrid.add_theme_constant_override("v_separation", 3)
	weapon_box.add_child(wgrid)
	for w in WEAPONS:
		var b := _btn(String(w["name"]), 0)
		b.custom_minimum_size = Vector2(56, 20)
		b.name = "Weapon_" + String(w["id"])
		wgrid.add_child(b)
		_weapon_btns[String(w["id"])] = b
		b.pressed.connect(_on_weapon.bind(String(w["id"])))

	# 六维加点
	lv.add_child(_hr(BORDER))
	lv.add_child(_label("六维加点（基准 0 · 单项 ≤ 6）", 9, GOLD))
	for id in ATTR.ORDER:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		lv.add_child(row)
		row.add_child(_label(ATTR.NAMES[id], 10, TEXT))
		var minus := _btn("−", 20)
		minus.custom_minimum_size = Vector2(20, 18)
		var val := _label("0", 11, GOLD)
		val.custom_minimum_size = Vector2(24, 18)
		var plus := _btn("+", 20)
		plus.custom_minimum_size = Vector2(20, 18)
		row.add_child(minus)
		row.add_child(val)
		row.add_child(plus)
		_attr_rows[id] = {"minus": minus, "value": val, "plus": plus}
		minus.pressed.connect(_on_attr.bind(id, -1))
		plus.pressed.connect(_on_attr.bind(id, 1))

	# 初始道具 10 选 2
	lv.add_child(_hr(BORDER))
	_gift_count = _label("初始道具（0/2）", 9, GOLD)
	lv.add_child(_gift_count)
	var ggrid := GridContainer.new()
	ggrid.columns = 5
	ggrid.add_theme_constant_override("h_separation", 3)
	ggrid.add_theme_constant_override("v_separation", 3)
	lv.add_child(ggrid)
	for gid in GIFTS:
		var b := _btn(ItemName(gid), 0)
		b.custom_minimum_size = Vector2(54, 22)
		b.name = "Gift_" + gid
		ggrid.add_child(b)
		_gift_btns[gid] = b
		b.pressed.connect(_on_gift.bind(gid))

	# 右栏：天赋
	var right := PanelContainer.new()
	right.set_anchors_preset(Control.PRESET_FULL_RECT)
	right.offset_left = 318
	right.offset_top = 27
	right.offset_right = -4
	right.offset_bottom = -28
	right.add_theme_stylebox_override("panel", _box(PANEL, BORDER, 1, 3))
	_char_page.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 4)
	right.add_child(rv)
	rv.add_child(_label("人物特征（抽三选二）", 11, GOLD))
	_refresh_btn = _btn("刷新（剩 2 次）", 0)
	_refresh_btn.custom_minimum_size = Vector2(0, 22)
	rv.add_child(_refresh_btn)
	_refresh_btn.pressed.connect(_on_refresh)
	rv.add_child(_hr(BORDER))
	for i in range(3):
		var b := _btn("", 0)
		b.custom_minimum_size = Vector2(0, 46)
		b.name = "Talent_%d" % i
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		rv.add_child(b)
		_talent_btns.append(b)
		b.pressed.connect(_on_talent.bind(i))
	rv.add_child(_hr(BORDER))
	_selected_label = _label("已选：无", 10, TEXT)
	rv.add_child(_selected_label)

	# 底部按钮
	var foot := PanelContainer.new()
	foot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -28
	foot.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0.3), Color(0, 0, 0, 0), 0, 0))
	_char_page.add_child(foot)
	var fh := HBoxContainer.new()
	fh.alignment = BoxContainer.ALIGNMENT_CENTER
	fh.add_theme_constant_override("separation", 20)
	foot.add_child(fh)
	var back := _btn("返回", 100)
	back.name = "CharBack"
	fh.add_child(back)
	back.pressed.connect(_on_char_back)
	var enter := _btn("进入青石镇", 140)
	enter.name = "CharEnter"
	fh.add_child(enter)
	enter.pressed.connect(_on_char_enter)


# ---------------- 标题页回调 ----------------
func _on_continue() -> void:
	var cb := _find("ContinueBtn") as Button
	if cb != null and cb.disabled:
		return
	_open = false
	continue_game.emit()
	_advance_to_game()


func _on_new() -> void:
	if _has_save:
		_ask("重新开始会覆盖当前存档，确定吗？", "new")
	else:
		_enter_char_page()


func _on_delete() -> void:
	if not _has_save:
		return
	_ask("删除存档？此操作不可恢复，确定吗？", "delete")


# ---------------- 建卡回调 ----------------
func _enter_char_page() -> void:
	_reset_char_state()
	_title_page.visible = false
	_char_page.visible = true
	_open = true


func _reset_char_state() -> void:
	_attr_values.clear()
	for id in ATTR.ORDER:
		_attr_values[id] = 0
	_attr_points = ATTR_POINTS
	_weapon = ""
	_gifts.clear()
	_talent_selected.clear()
	_refresh_left = 2
	_talent_choices = _roll_talents()
	_refresh_char_ui()


func _on_attr(id: String, delta: int) -> void:
	if delta > 0:
		if _attr_points <= 0 or int(_attr_values[id]) >= ATTR_BUILD_CAP:
			return
		_attr_values[id] = int(_attr_values[id]) + 1
		_attr_points -= 1
	else:
		if int(_attr_values[id]) <= 0:
			return
		_attr_values[id] = int(_attr_values[id]) - 1
		_attr_points += 1
	_refresh_char_ui()


func _on_weapon(id: String) -> void:
	_weapon = id
	_refresh_char_ui()


func _on_gift(id: String) -> void:
	if _gifts.has(id):
		_gifts.erase(id)
	elif _gifts.size() < 2:
		_gifts.append(id)
	_refresh_char_ui()


func _on_refresh() -> void:
	if _refresh_left <= 0 or _talent_selected.size() > 0:
		return
	_refresh_left -= 1
	_talent_choices = _roll_talents()
	_refresh_char_ui()


func _on_talent(idx: int) -> void:
	if idx < 0 or idx >= _talent_choices.size():
		return
	var id := String(_talent_choices[idx])
	if _talent_selected.has(id):
		_talent_selected.erase(id)
	elif _talent_selected.size() < 2:
		_talent_selected.append(id)
	_refresh_char_ui()


func _on_char_back() -> void:
	_char_page.visible = false
	_title_page.visible = true
	_refresh_save_state()
	_open = false


func _on_char_enter() -> void:
	if _attr_points > 0 or _weapon.is_empty() or _gifts.size() != 2 or _talent_selected.size() != 2:
		_show_toast_local("请把六维点数分配完，并选好武器 / 天赋×2 / 道具×2")
		return
	_write_newchar()
	new_game.emit(_build_result())
	_advance_to_game()


# ---------------- 确认层 ----------------
func _ask(text: String, action: String) -> void:
	_pending = action
	_confirm_text.text = text
	_confirm.visible = true


func _on_confirm_yes() -> void:
	var action := _pending
	_pending = ""
	_confirm.visible = false
	if action == "new":
		_enter_char_page()
	elif action == "delete":
		SAVE.erase()
		delete_save.emit()
		_refresh_save_state()


func _on_confirm_no() -> void:
	_pending = ""
	_confirm.visible = false


# ---------------- 建卡数据 ----------------
func _roll_talents() -> Array:
	# 血脉/异火不进池（文档 §5.4③）；按品阶权重抽 3 个不重复。
	# 池由 talent_db.draw_pool() 统一给出（66 普通天赋），避免两处口径漂移。
	var pool: Array = TALENT.draw_pool()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var picked: Array = []
	var guard := 0
	while picked.size() < 3 and not pool.is_empty() and guard < 100:
		guard += 1
		var rarity := _roll_rarity(rng)
		var candidates: Array = []
		for id in pool:
			if TALENT.rarity_of(id) == rarity:
				candidates.append(id)
		if candidates.is_empty():
			continue
		var choice := String(candidates[rng.randi_range(0, candidates.size() - 1)])
		picked.append(choice)
		pool.erase(choice)
	# 兜底：若某些品阶没抽够，从剩余池补满
	while picked.size() < 3 and not pool.is_empty():
		picked.append(pool.pop_back())
	return picked


func _roll_rarity(rng: RandomNumberGenerator) -> String:
	var total := 0
	for r in RARITY_WEIGHTS:
		total += int(RARITY_WEIGHTS[r])
	var roll := rng.randi_range(0, total - 1)
	var acc := 0
	for r in TALENT.RARITIES:
		acc += int(RARITY_WEIGHTS.get(r, 0))
		if roll < acc:
			return String(r)
	return "fan"


func _build_result() -> Dictionary:
	return {
		"version": 1,
		"attributes": _attr_values.duplicate(),
		"weapon": _weapon,
		"talents": _talent_selected.duplicate(),
		"gifts": _gifts.duplicate(),
	}


func _write_newchar() -> void:
	var f := FileAccess.open(newchar_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_build_result()))
		f.close()


func _advance_to_game() -> void:
	if not _auto_advance:
		return
	# 2026-12-18：切场景前先盖上全局加载层（autoload）。这样从点「继续游戏」到
	# main 场景 _ready() 跑完（建地图/读档那段停顿）全程被动画盖住。
	# 等两帧让加载层真正绘制出来，再切场景；否则同步切场景会把它一起吞掉看不到。
	var lo := get_node_or_null("/root/LoadingOverlay")
	if lo != null:
		lo.call("hold")
		await get_tree().process_frame
		await get_tree().process_frame
	get_tree().change_scene_to_file(MAIN_SCENE)


# ---------------- UI 刷新 ----------------
func _refresh_char_ui() -> void:
	_point_label.text = "可用点数：%d" % _attr_points
	for id in ATTR.ORDER:
		var r: Dictionary = _attr_rows[id]
		(r["value"] as Label).text = str(int(_attr_values[id]))
		(r["plus"] as Button).disabled = _attr_points <= 0 or int(_attr_values[id]) >= ATTR_BUILD_CAP
		(r["minus"] as Button).disabled = int(_attr_values[id]) <= 0
	for wid in _weapon_btns:
		_style_select(_weapon_btns[wid] as Button, _weapon == wid)
	_gift_count.text = "初始道具（%d/2）" % _gifts.size()
	for gid in _gift_btns:
		_style_select(_gift_btns[gid] as Button, _gifts.has(gid))
	_refresh_btn.text = "刷新（剩 %d 次）" % _refresh_left
	_refresh_btn.disabled = _refresh_left <= 0 or _talent_selected.size() > 0
	for i in range(_talent_btns.size()):
		var b := _talent_btns[i] as Button
		if i < _talent_choices.size():
			var tid := String(_talent_choices[i])
			b.text = "  %s · %s　%s" % [TALENT.rarity_name(tid), TALENT.name_of(tid), TALENT.def_of(tid).get("desc", "")]
		else:
			b.text = ""
		# 2026-12-12 修：原条件 `_talent_selected.size() > i` 是错的——选了 idx0+idx2 时
		# size=2 使 idx2 的 `2 > 2` 为 false，第三个天赋选中却不亮。直接按 id 判断即可。
		_style_select(b, i < _talent_choices.size() and _talent_selected.has(String(_talent_choices[i])))
	var names: Array = []
	for tid in _talent_selected:
		names.append(TALENT.name_of(String(tid)))
	_selected_label.text = "已选：%s" % ("、".join(PackedStringArray(names)) if not names.is_empty() else "无")


func _style_select(b: Button, on: bool) -> void:
	if on:
		b.add_theme_stylebox_override("normal", _box(Color("3a3324"), GOLD, 1, 3))
		b.add_theme_color_override("font_color", GOLD)
	else:
		b.add_theme_stylebox_override("normal", _box(INNER, BORDER, 1, 3))
		b.add_theme_color_override("font_color", TEXT)


func _show_toast_local(msg: String) -> void:
	_confirm_text.text = msg
	_pending = ""
	_confirm.visible = true


# ---------------- 小工具 ----------------
func _find(n: String) -> Node:
	return _title_page.find_child(n, true, false)


func _label(text: String, size: int, color: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	lb.add_theme_color_override("font_outline_color", Color("100f0c"))
	lb.add_theme_constant_override("outline_size", 1)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


func _btn(text: String, min_w: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 22)
	b.add_theme_font_size_override("font_size", 10)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.add_theme_color_override("font_disabled_color", DIMMER)
	b.add_theme_stylebox_override("normal", _box(INNER, BORDER, 1, 3))
	b.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	b.add_theme_stylebox_override("pressed", _box(Color("5a4020"), GOLD, 1, 3))
	b.add_theme_stylebox_override("disabled", _box(Color("1d1a15"), Color("332e26"), 1, 3))
	return b


func _hr(color: Color) -> ColorRect:
	var line := ColorRect.new()
	line.color = color
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb


func Inner() -> Color:
	return INNER


func ItemName(id: String) -> String:
	# 建卡道具显示名：优先读 ItemDB.display_name，回退到 id
	var n := String(ITEM_DB.display_name(id))
	if not n.is_empty() and n != id:
		return n
	var names := {
		"bamboo_hat": "斗笠", "wooden_gloves": "木手套", "cord_pendant": "绳佩",
		"white_jade": "白玉牌", "basket": "背篓", "map": "地图",
		"firestarter": "火折子", "qi_pill": "回气丹", "dry_ration": "干粮", "bundle": "布包袱",
	}
	return String(names.get(id, id))


# ---------------- 自检 / 截图 ----------------
## --title-ui-test：标题/建卡 UI 自检（不切场景、不写真档）。
func _title_ui_test() -> void:
	var fails := 0
	SAVE.override_path = "user://__title_ui_test.json"
	SAVE.erase()
	_refresh_save_state()   # 切临时档后重刷按钮：_ready 里那次用的是真档状态
	var cb := _find("ContinueBtn") as Button
	var db := _find("DeleteBtn") as Button
	var nb := _find("NewGameBtn") as Button
	if cb == null or db == null or nb == null:
		print("TITLEUITEST FAIL 三按钮没建齐")
		get_tree().quit(1)
		return
	# 无档：继续/删除灰，新游戏亮
	if not cb.disabled or not db.disabled or nb.disabled:
		fails += 1
		print("TITLEUITEST FAIL 无档按钮置灰不对")
	# 有档：三按钮都亮
	SAVE.write_data({"map": "qing_shi", "day": 3, "clock": 600.0})
	_refresh_save_state()
	if cb.disabled or db.disabled or nb.disabled:
		fails += 1
		print("TITLEUITEST FAIL 有档按钮置灰不对")
	if not _digest.text.contains("第 3 天"):
		fails += 1
		print("TITLEUITEST FAIL 摘要不对 ", _digest.text)
	# 新游戏（有档）弹确认；取消无副作用
	nb.pressed.emit()
	if not _confirm.visible:
		fails += 1
		print("TITLEUITEST FAIL 覆盖没弹确认")
	_confirm_no.pressed.emit()
	if _confirm.visible or not SAVE.exists():
		fails += 1
		print("TITLEUITEST FAIL 取消覆盖有副作用")
	# 确认覆盖 → 进建卡页（不切场景）
	_auto_advance = false
	newchar_path = "user://__title_ui_test_newchar.json"
	nb.pressed.emit()
	_confirm_yes.pressed.emit()
	if not _char_page.visible or _title_page.visible:
		fails += 1
		print("TITLEUITEST FAIL 没进建卡页")
	# 六维：+1 / 上限 6 / 减回
	_on_attr("strength", 1)
	if int(_attr_values["strength"]) != 1 or _attr_points != 14:
		fails += 1
		print("TITLEUITEST FAIL 六维加点不对")
	for i in range(10):
		_on_attr("strength", 1)
	if int(_attr_values["strength"]) != ATTR_BUILD_CAP:
		fails += 1
		print("TITLEUITEST FAIL 六维超过建卡上限 ", _attr_values["strength"])
	_on_attr("strength", -1)
	if int(_attr_values["strength"]) != ATTR_BUILD_CAP - 1:
		fails += 1
		print("TITLEUITEST FAIL 六维减点不对")
	# 武器 / 道具 / 天赋
	_on_weapon("fist")
	if _weapon != "fist":
		fails += 1
		print("TITLEUITEST FAIL 武器没选中")
	_on_gift("bamboo_hat")
	_on_gift("qi_pill")
	_on_gift("map")   # 第三个应被拒
	if _gifts.size() != 2:
		fails += 1
		print("TITLEUITEST FAIL 道具没限制 2 件 ", _gifts)
	if _talent_choices.size() != 3:
		fails += 1
		print("TITLEUITEST FAIL 天赋没抽 3 个")
	for id in _talent_choices:
		if TALENT.rarity_of(id) in ["bloodline", "exotic_fire"] or TALENT.category_of(id) in ["bloodline", "exotic_fire"]:
			fails += 1
			print("TITLEUITEST FAIL 血脉/异火进池 ", id)
	_on_talent(0)
	_on_talent(1)
	_on_talent(2)   # 第三个应被拒
	if _talent_selected.size() != 2:
		fails += 1
		print("TITLEUITEST FAIL 天赋没限制 2 个 ", _talent_selected)
	# 2026-12-12 回归：选 idx0+idx2 的组合（旧条件 `_talent_selected.size()>i` 会让 idx2 漏亮）。
	# 先取消 idx0、改选 idx2，此时 selected=[idx1,idx2]，两个按钮都应是 GOLD 高亮。
	_on_talent(0)
	_on_talent(2)
	for hi in [1, 2]:
		var hb := _talent_btns[hi] as Button
		if hb.get_theme_color("font_color") != GOLD:
			fails += 1
			print("TITLEUITEST FAIL 天赋 idx", hi, " 选中却没高亮")
	# 恢复成 idx0+idx1，不影响后面写档断言。
	_on_talent(2)
	_on_talent(0)
	# 分配完剩余点数 → 确认进游戏写 newchar.json（分散到多维，避开单项≤6 上限）
	var order := ["agility", "constitution", "wisdom", "fortune", "will", "strength"]
	var oi := 0
	var guard := 0
	while _attr_points > 0 and guard < 100:
		guard += 1
		_on_attr(order[oi % order.size()], 1)
		oi += 1
	_on_char_enter()
	if not FileAccess.file_exists(newchar_path):
		fails += 1
		print("TITLEUITEST FAIL 没写 newchar.json")
	else:
		var f := FileAccess.open(newchar_path, FileAccess.READ)
		var d: Dictionary = JSON.parse_string(f.get_as_text())
		f.close()
		if int((d.get("attributes", {}) as Dictionary).get("strength", -1)) != ATTR_BUILD_CAP:
			fails += 1
			print("TITLEUITEST FAIL newchar 六维不对 ", d.get("attributes", {}))
		if String(d.get("weapon", "")) != "fist" or (d.get("gifts", []) as Array).size() != 2 \
				or (d.get("talents", []) as Array).size() != 2:
			fails += 1
			print("TITLEUITEST FAIL newchar 内容不对 ", d)
	# 刷新次数：重抽应减 1，选了天赋后不能刷新
	_on_char_back()
	_auto_advance = false
	_on_new()
	_confirm_yes.pressed.emit()
	var before := _refresh_left
	_on_refresh()
	if _refresh_left != before - 1:
		fails += 1
		print("TITLEUITEST FAIL 刷新次数没减")
	_on_talent(0)
	_on_refresh()
	if _refresh_left != before - 1:
		fails += 1
		print("TITLEUITEST FAIL 选了天赋还能刷新")

	SAVE.erase()   # 先删临时档（override_path 仍指向它）；顺序反了会误删玩家真档 save.json
	SAVE.override_path = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(newchar_path))
	print("TITLEUITEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


## --title-shot[=saved]：带窗口模式跑，截标题页/建卡页。
func _title_shot() -> void:
	var saved := "--title-shot=saved" in OS.get_cmdline_user_args()
	var charpage := "--title-shot=char" in OS.get_cmdline_user_args()
	SAVE.override_path = "user://__title_shot.json"
	SAVE.erase()
	if saved:
		SAVE.write_data({"map": "qing_shi", "day": 7, "clock": 1230.0})
		_refresh_save_state()
	await get_tree().create_timer(0.4).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	if charpage:
		_auto_advance = false
		_enter_char_page()
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://render")
	var fname := "title_screen.png"
	if saved:
		fname = "title_screen_saved.png"
	elif charpage:
		fname = "title_charcreate.png"
	var err := img.save_png("res://render/" + fname)
	print("TITLE SHOT err=", err, " path=res://render/", fname)
	SAVE.erase()   # 先删临时档；顺序反了会误删玩家真档 save.json
	SAVE.override_path = ""
	get_tree().quit()

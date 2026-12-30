class_name DialogueUI
extends CanvasLayer
## 对话 UI：左下正方形头像框 + 右下长条文字框（两块分离、中间不连接），
## 名字独立成小框贴在长框上方，选项在屏幕正中央。逻辑视口恒 640×400。
## 布局对应 2026-12-13 用户草图：左大方框(立绘) / 右长框(对话) / 上边小框(名字) / 屏幕中间(选项)。
##
## 为什么自己搭 UI 而不是拖个 .tscn：项目里 HUD/背包提示都是代码建的，
## 这里跟着走，改字号/边距不用开编辑器；逻辑视口恒 640×400，用锚点就够定位。
##
## 用法：
##   dialogue.open("王婶", ["第一句", "第二句"], "accept_baozi")
##   dialogue.advance()          # 空格 / F
##   dialogue.closed → 连接，收到 action（"" 表示只是闲聊）

signal closed(action: String)
## 2026-12-19 NPC 对话动作：每显示一句新台词发一次（含开屏第一句），
## main 收到后让当前对话的 NPC 播一遍说话动作，播完停住。
signal page_shown()
## 2026-12-16 任务日志·剧情回放：每次开一屏对话就发一次（speaker + 该屏台词数组）。
signal opened(speaker: String, lines: Array)
## 玩家点了第 index 个选项（0 基）。选项走这个信号，不走 closed ——
## 这样 main 可以在"选完一项"之后原地再 open_choices() 一次（连着买两样），
## 不会触发"对话关闭 → 结算 → 重开"那一套。
signal chosen(index: int, action: String)

const CHARS_PER_SEC := 45.0
const HINT_TEXT := "空格 / F 继续"
const HINT_CHOICE := "按数字键选择"

## 底部两块框：高 108、离底 18；头像框是 108×108 正方形，文字框顶/底与它齐平。
const BOTTOM_MARGIN := 18.0
const BOX_H := 108.0
const SQUARE := 108.0
const SIDE_MARGIN := 40.0
const BOX_GAP := 14.0            # 头像框与文字框之间的空隙（中间不连接）

## 名字框：独立小框，贴在长框上方（长框顶再往上 NAME_H + NAME_GAP）
## 宽度随名字字数自适应：每字约 NAME_CHAR_W，左右各 TEXT_PAD，最短 NAME_W_MIN。
const NAME_W_MIN := 56.0
const NAME_CHAR_W := 14.0
const NAME_H := 24.0
const NAME_GAP := 5.0

## 文字框内部排版（名字已移出到框外，正文从框顶直接起）
const TEXT_PAD := 14.0
const TEXT_TOP := 12.0
const TEXT_BOTTOM := -22.0       # 正文底（给底部 hint 让位）
const HINT_TOP := -20.0
const HINT_BOTTOM := -4.0

## 屏幕中央的选项框：每项一个独立小横框。整体水平居中；
## 垂直上移到「刚好不挡名字框」——选项组底边最高到名字框顶再留 CHOICE_TOP_PAD 间隙。
const CHOICE_W := 220.0
const CHOICE_H := 26.0
const CHOICE_GAP := 6.0
const CHOICE_TOP_PAD := 8.0      # 选项组底边与名字框顶的最小间隙
const NAME_TOP_Y := 245.0        # 名字框顶的屏幕 y（= VIEW_H - BOTTOM_MARGIN - BOX_H - NAME_GAP - NAME_H）
const CHOICE_MIN_TOP := 8.0      # 选项组顶最小留白（项多时不再上移）
const VIEW_W := 640.0            # 逻辑视口宽（选项水平居中用）
const VIEW_H := 400.0            # 逻辑视口高
const CHOICE_MAX := 8

## 人物头像：按说话人名字查表。没配头像的人（如树下老者）头像框留空。
const PORTRAITS := {
	"少侠": "res://assets/portraits/hero.png",
	"我": "res://assets/portraits/hero.png",
	"陈婆婆": "res://assets/portraits/chenpopo.png",
	"王婶": "res://assets/portraits/wangshe.png",
	"武夫": "res://assets/portraits/wufu.png",
	"乐绾宁": "res://assets/portraits/leinning.png",
	"树下老者": "res://assets/portraits/laozhe.png",
	"老师傅": "res://assets/portraits/shifu.png",
	# 2026-12-28：陈大山（猎户/杀敌委托人），从 npc_dashan.png 正面帧裁成同规格 72×88。
	"陈大山": "res://assets/portraits/dashan.png",
}

var _ui_root: Control             # 全屏容器：显隐只切它
var _portrait_panel: Panel        # 左下正方形框
var _text_panel: Panel            # 右下长条框
var _name_panel: Panel            # 长框上方独立名字小框
var _portrait: TextureRect
var _name_lb: Label
var _text_lb: Label
var _hint: Label
var _choice_root: Control         # 画面上方居中的选项区
var _choice_rows: Array = []      # 已建好的选项框，便于整批清理
var _choices: Array = []          # [{label, action}]
var _choices_shown := false
var _pages: Array = []
var _idx := 0
var _chars := 0.0
var _is_open := false
var _action := ""
var _blink := 0.0


func _init() -> void:
	layer = 30
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.07, 0.05, 0.97)
	sb.border_color = Color("b79b62")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)

	_ui_root = Control.new()
	_ui_root.name = "UIRoot"
	_ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.visible = false
	add_child(_ui_root)

	# ---- 左下：正方形头像框（108×108，始终显示，无头像则空框）----
	_portrait_panel = Panel.new()
	_portrait_panel.name = "PortraitBox"
	_portrait_panel.add_theme_stylebox_override("panel", sb)
	_portrait_panel.anchor_left = 0.0
	_portrait_panel.anchor_top = 1.0
	_portrait_panel.anchor_right = 0.0
	_portrait_panel.anchor_bottom = 1.0
	_portrait_panel.offset_left = SIDE_MARGIN
	_portrait_panel.offset_right = SIDE_MARGIN + SQUARE
	_portrait_panel.offset_top = -(BOTTOM_MARGIN + BOX_H)
	_portrait_panel.offset_bottom = -BOTTOM_MARGIN
	_portrait_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_portrait_panel)

	_portrait = TextureRect.new()
	_portrait.name = "Portrait"
	_portrait.anchor_left = 0.0
	_portrait.anchor_top = 0.0
	_portrait.anchor_right = 1.0
	_portrait.anchor_bottom = 1.0
	_portrait.offset_left = 6.0
	_portrait.offset_right = -6.0
	_portrait.offset_top = 6.0
	_portrait.offset_bottom = -6.0
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.visible = false
	_portrait_panel.add_child(_portrait)

	# ---- 右下：长条文字框（顶/底与头像框齐平）----
	_text_panel = Panel.new()
	_text_panel.name = "TextBox"
	_text_panel.add_theme_stylebox_override("panel", sb)
	_text_panel.anchor_left = 0.0
	_text_panel.anchor_top = 1.0
	_text_panel.anchor_right = 1.0
	_text_panel.anchor_bottom = 1.0
	_text_panel.offset_left = SIDE_MARGIN + SQUARE + BOX_GAP
	_text_panel.offset_right = -SIDE_MARGIN
	_text_panel.offset_top = -(BOTTOM_MARGIN + BOX_H)
	_text_panel.offset_bottom = -BOTTOM_MARGIN
	_text_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_text_panel)

	# ---- 长框上方：独立名字小框（带边框），左对齐长框 ----
	_name_panel = Panel.new()
	_name_panel.name = "NameBox"
	_name_panel.add_theme_stylebox_override("panel", sb)
	_name_panel.anchor_left = 0.0
	_name_panel.anchor_top = 1.0
	_name_panel.anchor_right = 0.0
	_name_panel.anchor_bottom = 1.0
	_name_panel.offset_left = SIDE_MARGIN + SQUARE + BOX_GAP
	_name_panel.offset_right = SIDE_MARGIN + SQUARE + BOX_GAP + NAME_W_MIN
	_name_panel.offset_top = -(BOTTOM_MARGIN + BOX_H + NAME_GAP + NAME_H)
	_name_panel.offset_bottom = -(BOTTOM_MARGIN + BOX_H + NAME_GAP)
	_name_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_name_panel)

	_name_lb = _make_label(_name_panel, 12, Color("f0d79a"))
	_name_lb.anchor_right = 1.0
	_name_lb.offset_left = TEXT_PAD
	_name_lb.offset_right = -TEXT_PAD
	_name_lb.offset_top = 0.0
	_name_lb.offset_bottom = float(NAME_H)
	_name_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_text_lb = _make_label(_text_panel, 12, Color("f2e6c8"))
	_text_lb.anchor_right = 1.0
	_text_lb.anchor_bottom = 1.0
	_text_lb.offset_left = TEXT_PAD
	_text_lb.offset_right = -TEXT_PAD
	_text_lb.offset_top = TEXT_TOP
	_text_lb.offset_bottom = TEXT_BOTTOM
	_text_lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_lb.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	_hint = _make_label(_text_panel, 9, Color(0.78, 0.72, 0.55, 1.0))
	_hint.text = HINT_TEXT
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = TEXT_PAD
	_hint.offset_right = -TEXT_PAD
	_hint.offset_top = HINT_TOP
	_hint.offset_bottom = HINT_BOTTOM
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# ---- 上方居中的选项区（独立小框，不挂在文字框里）----
	_choice_root = Control.new()
	_choice_root.name = "ChoiceArea"
	_choice_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_choice_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choice_root.visible = false
	_ui_root.add_child(_choice_root)


func _make_label(parent: Control, fsize: int, col: Color) -> Label:
	var lb := Label.new()
	lb.add_theme_font_size_override("font_size", fsize)
	lb.add_theme_color_override("font_color", col)
	lb.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	lb.add_theme_constant_override("outline_size", 2)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lb)
	return lb


func is_open() -> bool:
	return _is_open


## 按说话人切换头像；头像框始终保留，没图就是空框。文字排版固定在文字框里。
func _apply_portrait(speaker: String) -> void:
	var path := String(PORTRAITS.get(speaker, ""))
	var tex: Texture2D = null
	if path != "" and ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_portrait.texture = tex
	_portrait.visible = tex != null


## 当前这屏的选项（自检用来断言"买不起的不该摆出来"）。只读，别改它。
func current_choices() -> Array:
	return _choices


func open(speaker: String, pages: Array, action: String = "") -> void:
	if pages.is_empty():
		return
	_pages = pages
	_idx = 0
	_action = action
	_clear_choices()
	_text_lb.visible = true
	_hint.text = HINT_TEXT
	_name_lb.text = speaker
	_fit_name_box()
	_apply_portrait(speaker)
	_is_open = true
	_ui_root.visible = true
	_show_page()
	opened.emit(speaker, pages.duplicate())


## 名字框宽度随字数自适应：每字 NAME_CHAR_W + 左右 TEXT_PAD，最短 NAME_W_MIN。
## 名字框左边缘固定（对齐长框），只动右边缘；名字 Label 居中对齐。
func _fit_name_box() -> void:
	var n := _name_lb.text.length()
	var w := maxf(NAME_W_MIN, float(n) * NAME_CHAR_W + TEXT_PAD * 2.0)
	_name_panel.offset_right = SIDE_MARGIN + SQUARE + BOX_GAP + w


## 选项屏：一句提示 + 若干条可选项，玩家按数字键选。
## 选完走 chosen 信号（不走 closed），main 可以原地再开一屏继续买卖。
func open_choices(speaker: String, prompt: String, choices: Array) -> void:
	if choices.is_empty():
		open(speaker, [prompt])
		return
	_pages = [prompt]
	_idx = 0
	_action = ""
	_clear_choices()
	_choices = choices
	_name_lb.text = speaker
	_fit_name_box()
	_apply_portrait(speaker)
	_is_open = true
	_ui_root.visible = true
	_apply_choice_layout(choices.size())
	_hint.text = HINT_CHOICE
	_show_page()
	opened.emit(speaker, [prompt])


## 选项框布局：水平居中；垂直上移到「刚好不挡名字框」——
## 选项组底边顶到名字框顶留 CHOICE_TOP_PAD 间隙，整组从那里往上排；
## 项数多到顶边上不去时退到 CHOICE_MIN_TOP 留白（此时可能贴着名字框，但优先保证不越出屏幕）。
func _apply_choice_layout(n: int) -> void:
	var rows := mini(maxi(1, n), CHOICE_MAX)
	var group_h := float(rows) * CHOICE_H + float(rows - 1) * CHOICE_GAP
	var bottom_y := NAME_TOP_Y - CHOICE_TOP_PAD   # 选项组底边最高到这
	var start_y := maxf(CHOICE_MIN_TOP, bottom_y - group_h)
	for i in rows:
		var row := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.07, 0.07, 0.05, 0.97)
		sb.border_color = Color("b79b62")
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(3)
		row.add_theme_stylebox_override("panel", sb)
		row.anchor_left = 0.5
		row.anchor_right = 0.5
		row.anchor_top = 0.0
		row.anchor_bottom = 0.0
		row.offset_left = -CHOICE_W / 2.0
		row.offset_right = CHOICE_W / 2.0
		row.offset_top = start_y + float(i) * (CHOICE_H + CHOICE_GAP)
		row.offset_bottom = row.offset_top + CHOICE_H
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lb := Label.new()
		lb.text = "%d. %s" % [i + 1, String((_choices[i] as Dictionary).get("label", ""))]
		lb.add_theme_font_size_override("font_size", 11)
		lb.add_theme_color_override("font_color", Color("f2e6c8"))
		lb.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		lb.add_theme_constant_override("outline_size", 2)
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lb.set_anchors_preset(Control.PRESET_FULL_RECT)
		lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(lb)
		_choice_root.add_child(row)
		_choice_rows.append(row)


## 玩家按了第 index 项（0 基）。只有选项已经显出来才认，防止字还没出完就盲按。
func choose(index: int) -> void:
	if not _is_open or _choices.is_empty() or not _choices_shown:
		return
	if index < 0 or index >= _choices.size():
		return
	var a := String((_choices[index] as Dictionary).get("action", ""))
	_is_open = false
	_ui_root.visible = false
	_pages = []
	_action = ""
	_clear_choices()
	chosen.emit(index, a)


func _clear_choices() -> void:
	_choices = []
	_choices_shown = false
	_hint.text = HINT_TEXT
	_choice_root.visible = false
	for r in _choice_rows:
		_choice_root.remove_child(r)
		r.queue_free()
	_choice_rows = []


func _reveal_choices() -> void:
	if _choices.is_empty() or _choices_shown:
		return
	_choices_shown = true
	_choice_root.visible = true


func _show_page() -> void:
	var txt := String(_pages[_idx])
	_text_lb.text = txt
	_text_lb.visible_characters = 0
	_chars = 0.0
	page_shown.emit()   # 每句新台词触发一次：NPC 播一遍说话动作


## 一次 advance：正在出字 → 立刻出全；已出全 → 下一句；最后一句 → 关闭并抛出 action
## 有选项时不推进：那一屏是等玩家按数字的，空格乱按不该关掉菜单
func advance() -> void:
	if not _is_open:
		return
	var total := _text_lb.text.length()
	if int(_chars) < total:
		_chars = float(total)
		_text_lb.visible_characters = total
		_reveal_choices()
		return
	if not _choices.is_empty():
		return
	_idx += 1
	if _idx >= _pages.size():
		close(true)
		return
	_show_page()


## emit_action=false 用于 Esc 中途退出：任务/给付不能因为半路关框而生效
func close(emit_action: bool = true) -> void:
	if not _is_open:
		return
	_is_open = false
	_ui_root.visible = false
	_pages = []
	var a := _action if emit_action else ""
	_action = ""
	_clear_choices()
	closed.emit(a)


func _process(delta: float) -> void:
	if not _is_open:
		return
	var total := _text_lb.text.length()
	if int(_chars) < total:
		_chars = minf(float(total), _chars + CHARS_PER_SEC * delta)
		_text_lb.visible_characters = int(_chars)
	elif not _choices.is_empty():
		_reveal_choices()
	# 出完字后让"继续"提示轻轻呼吸，玩家一眼知道该按键了
	_hint.modulate.a = 0.55 + 0.45 * absf(sin(_blink)) if int(_chars) >= total else 0.0
	_blink += delta * 3.0

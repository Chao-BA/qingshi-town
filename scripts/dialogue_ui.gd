class_name DialogueUI
extends CanvasLayer
## 对话条：底部一块木板样式的框，上面一行说话人、下面逐字出字。
##
## 为什么自己搭 UI 而不是拖个 .tscn：项目里 HUD/背包提示都是代码建的，
## 这里跟着走，改字号/边距不用开编辑器；逻辑视口恒 640×400，用锚点就够定位。
##
## 用法：
##   dialogue.open("王婶", ["第一句", "第二句"], "accept_baozi")
##   dialogue.advance()          # 空格 / F
##   dialogue.closed → 连接，收到 action（"" 表示只是闲聊）

signal closed(action: String)
## 玩家点了第 index 个选项（0 基）。选项走这个信号，不走 closed ——
## 这样 main 可以在"选完一项"之后原地再 open_choices() 一次（连着买两样），
## 不会触发"对话关闭 → 结算 → 重开"那一套。
signal chosen(index: int, action: String)

const CHARS_PER_SEC := 45.0
const HINT_TEXT := "空格 / F 继续"
const HINT_CHOICE := "按数字键选择"
## 对话框外框高度统一：普通对话和选项屏共用 PANEL_H_PLAIN 下限，
## 这样王婶说完话弹出选项菜单时，框不会从 108px 缩到 96px 往上跳一下。
## 只有选项多到放不下时才继续增高。（早期把选项屏写死 158，2 项时下半截全空，已废弃。）
const PANEL_H_PLAIN := 126.0
const CHOICE_ROW_H := 18.0     # 每个选项占的行高
const CHOICE_HINT_H := 22.0    # 底部"按数字键选择"提示占的高度
const TEXT_TOP := 30.0         # 正文起始 y（名字下方）
const TEXT_BOTTOM_PLAIN := -22.0

## 对话框左上角的人物头像：按说话人名字查表。主角备用（当前对话都是 NPC 说话），
## 树下老者没图 → 不显示头像，文字回到左侧，不留一块空白。
const PORTRAITS := {
	"少侠": "res://assets/portraits/hero.png",
	"我": "res://assets/portraits/hero.png",
	"陈婆婆": "res://assets/portraits/chenpopo.png",
	"王婶": "res://assets/portraits/wangshe.png",
}
const PORTRAIT_X := 88.0   # 有头像时名字/正文/选项从这里起，避开左侧头像列
const TEXT_X := 16.0       # 无头像时保持原来的左边距

var _panel: Panel
var _portrait: TextureRect
var _name_lb: Label
var _text_lb: Label
var _hint: Label
var _choice_box: VBoxContainer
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

	_panel = Panel.new()
	_panel.name = "Panel"
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.anchor_left = 0.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 40.0
	_panel.offset_right = -40.0
	_panel.offset_top = -PANEL_H_PLAIN
	_panel.offset_bottom = -18.0
	_panel.visible = false
	add_child(_panel)

	# 人物头像：贴面板左上角内侧。72×88 的图，放在 126 高的面板里，
	# 顶部留 6px、底部还剩 32px，不挡底部的"继续"提示。
	_portrait = TextureRect.new()
	_portrait.name = "Portrait"
	_portrait.anchor_left = 0.0
	_portrait.anchor_top = 0.0
	_portrait.offset_left = 6.0
	_portrait.offset_top = 6.0
	_portrait.custom_minimum_size = Vector2(72, 88)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.visible = false
	_panel.add_child(_portrait)

	_name_lb = _make_label(12, Color("f0d79a"))
	_name_lb.anchor_right = 1.0
	_name_lb.offset_left = 16.0
	_name_lb.offset_right = -16.0
	_name_lb.offset_top = 8.0
	_name_lb.offset_bottom = 26.0

	_text_lb = _make_label(12, Color("f2e6c8"))
	_text_lb.anchor_right = 1.0
	_text_lb.anchor_bottom = 1.0
	_text_lb.offset_left = 16.0
	_text_lb.offset_right = -16.0
	_text_lb.offset_top = 30.0
	_text_lb.offset_bottom = TEXT_BOTTOM_PLAIN
	_text_lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_lb.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	# 选项列表：贴在面板底部，出完字才显出来（不然字还没出完就能盲按）
	_choice_box = VBoxContainer.new()
	_choice_box.anchor_left = 0.0
	_choice_box.anchor_right = 1.0
	_choice_box.anchor_top = 1.0
	_choice_box.anchor_bottom = 1.0
	_choice_box.offset_left = 18.0
	_choice_box.offset_right = -18.0
	_choice_box.offset_top = -84.0
	_choice_box.offset_bottom = -22.0
	_choice_box.add_theme_constant_override("separation", 1)
	_choice_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choice_box.visible = false
	_panel.add_child(_choice_box)

	_hint = _make_label(9, Color(0.78, 0.72, 0.55, 1.0))
	_hint.text = HINT_TEXT
	_hint.anchor_right = 1.0
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = 16.0
	_hint.offset_right = -16.0
	_hint.offset_top = -22.0
	_hint.offset_bottom = -4.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _make_label(fsize: int, col: Color) -> Label:
	var lb := Label.new()
	lb.add_theme_font_size_override("font_size", fsize)
	lb.add_theme_color_override("font_color", col)
	lb.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	lb.add_theme_constant_override("outline_size", 2)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(lb)
	return lb


func is_open() -> bool:
	return _is_open


## 按说话人切换头像 + 调整文字排布。没配头像的人（如树下老者）文字回到左边。
func _apply_portrait(speaker: String) -> void:
	var path := String(PORTRAITS.get(speaker, ""))
	var tex: Texture2D = null
	if path != "" and ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_portrait.texture = tex
	_portrait.visible = tex != null
	var left := PORTRAIT_X if tex != null else TEXT_X
	_name_lb.offset_left = left
	_text_lb.offset_left = left
	_choice_box.offset_left = left + 2.0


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
	_panel.offset_top = -PANEL_H_PLAIN
	_text_lb.offset_bottom = TEXT_BOTTOM_PLAIN
	_hint.text = HINT_TEXT
	_name_lb.text = speaker
	_apply_portrait(speaker)
	_is_open = true
	_panel.visible = true
	_show_page()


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
	_apply_portrait(speaker)
	_is_open = true
	_panel.visible = true
	_apply_choice_layout(choices.size())
	_hint.text = HINT_CHOICE
	_show_page()


## 选项屏布局：面板高度、选项框、正文区都随选项行数走，内容有多少占多少，不留空。
func _apply_choice_layout(n: int) -> void:
	var rows := maxi(1, n)
	var opts_h := rows * CHOICE_ROW_H
	# 没有提示文本（如王婶主菜单）就不给正文留空位，面板只包住头像+选项+提示。
	# 有提示时只留一行（实际正文区也只有一行高）；34 是刻意凑到"2 项+提示"仍=126，
	# 让带提示的菜单和普通对话顶边齐平，不跳。
	var has_prompt := String(_pages[0]).strip_edges() != ""
	var text_h := 34.0 if has_prompt else 0.0
	_text_lb.visible = has_prompt
	# 上面按内容算，下限取 PANEL_H_PLAIN（=普通对话高度），保证在"对话页 → 选项页"
	# 之间切换时外框顶边不动。头像从 y=6 起、88 高，这个下限也足够容下。
	# offset_bottom=-18，所以实际高度=panel_h-18。
	var panel_h := maxf(TEXT_TOP + text_h + opts_h + CHOICE_HINT_H + 4.0, PANEL_H_PLAIN)
	_panel.offset_top = -panel_h
	_choice_box.offset_bottom = -CHOICE_HINT_H - 2.0
	_choice_box.offset_top = -(CHOICE_HINT_H + 2.0 + opts_h)
	# 正文在选项区上方收住
	_text_lb.offset_bottom = -(CHOICE_HINT_H + 4.0 + opts_h)


## 玩家按了第 index 项（0 基）。只有选项已经显出来才认，防止字还没出完就盲按。
func choose(index: int) -> void:
	if not _is_open or _choices.is_empty() or not _choices_shown:
		return
	if index < 0 or index >= _choices.size():
		return
	var a := String((_choices[index] as Dictionary).get("action", ""))
	_is_open = false
	_panel.visible = false
	_pages = []
	_action = ""
	_clear_choices()
	chosen.emit(index, a)


func _clear_choices() -> void:
	_choices = []
	_choices_shown = false
	_hint.text = HINT_TEXT
	if _choice_box == null:
		return
	for c in _choice_box.get_children():
		_choice_box.remove_child(c)
		c.queue_free()
	_choice_box.visible = false


func _reveal_choices() -> void:
	if _choices.is_empty() or _choices_shown:
		return
	_choices_shown = true
	var i := 0
	for c in _choices:
		i += 1
		var lb := Label.new()
		# 序号由 UI 统一加：main 只负责给"卖 野菜 ×2（2 文）"这种纯文本
		lb.text = "%d. %s" % [i, String((c as Dictionary).get("label", ""))]
		lb.add_theme_font_size_override("font_size", 11)
		lb.add_theme_color_override("font_color", Color("f2e6c8"))
		lb.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		lb.add_theme_constant_override("outline_size", 2)
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_choice_box.add_child(lb)
	_choice_box.visible = true


func _show_page() -> void:
	var txt := String(_pages[_idx])
	_text_lb.text = txt
	_text_lb.visible_characters = 0
	_chars = 0.0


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
	_panel.visible = false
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

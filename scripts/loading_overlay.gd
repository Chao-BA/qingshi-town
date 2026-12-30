extends CanvasLayer
## 加载过场（用户 2026-12-18 定）：
##   - 屏幕中央一行古风小点「・○ ◎ ○・」循环点亮滚动；
##   - 下方小字随机切换武侠短句（正在赶路…/整理行囊…/推演招式…）；
##   - 不透明蒙层盖住旧画面，配色沿用 UI 深木+金。
## autoload 全局单例（LoadingOverlay），layer 99 盖住一切 UI（现有最高 31）。
## 两种用法：
##   - play(duration)：定时过场，duration 秒后自动淡出（切地图、启动读档用）；
##   - hold()→release()：保持模式，标题切场景前 hold 盖住真正加载，主场景就绪后 release 淡出。
## 本层只负责画与计时，不阻塞主线程；自检/截图场景不调用，保持隐藏。

const BG := Color("171512", 1.0)        # 全屏蒙层：UI 底色，不透明完全盖住切换过程（用户 12-18 要求）
const GOLD := Color("d8bb78")           # 点亮/文字：UI 主金色
const TEXT := Color("ece2c8")           # 短句：米金字
const DIM := Color("6f6858")            # 未点亮的小点：暗棕

const DOT_GLYPHS := ["・", "○", "◎", "○", "・"]
const PHRASES := ["正在赶路…", "整理行囊…", "推演招式…"]
const DOT_INTERVAL := 0.18              # 高亮每 0.18 秒前进一个点（一轮 0.9 秒）
const PHRASE_INTERVAL := 1.3            # 每 1.3 秒换一句短句

var _active := false
var _hold := false                         # true=保持模式，不自动淡出，等 release()
var _elapsed := 0.0
var _dot_t := 0.0
var _phrase_t := 0.0
var _dot_idx := 0
var _dots: Array[Label] = []
var _phrase_label: Label
var _last_phrase := -1
var _root: Control

func _init() -> void:
	layer = 99
	process_mode = Node.PROCESS_MODE_ALWAYS   # 切图/读档时世界可能暂停，过场动画照走

func _ready() -> void:
	_build()
	visible = false

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP  # 盖住期间吞掉误触
	add_child(_root)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = BG
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)

	var center := VBoxContainer.new()
	# 覆盖全屏，靠 BoxContainer 的 alignment 做垂直居中；子节点横向 FILL 后再各自水平居中。
	# 之前用 PRESET_CENTER：VBox 尺寸被内容撑开、锚点计算偏移，导致整体偏上/偏左不居中。
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var dot_row := HBoxContainer.new()
	dot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dot_row.set_v_size_flags(Control.SIZE_SHRINK_CENTER)   # 不垂直撑满，交给 VBox 的 alignment 居中
	dot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(dot_row)
	# 左右留白撑开，让点阵整体居中且点间不挤
	for i in DOT_GLYPHS.size():
		var lb := Label.new()
		lb.text = DOT_GLYPHS[i]
		lb.add_theme_font_size_override("font_size", 34)
		lb.add_theme_color_override("font_color", DIM)
		lb.add_theme_color_override("font_outline_color", Color("100f0c"))
		lb.add_theme_constant_override("outline_size", 2)
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot_row.add_child(lb)
		_dots.append(lb)

	_phrase_label = Label.new()
	_phrase_label.text = ""
	_phrase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER   # 短句水平居中
	_phrase_label.add_theme_font_size_override("font_size", 14)
	_phrase_label.add_theme_color_override("font_color", TEXT)
	_phrase_label.add_theme_color_override("font_outline_color", Color("100f0c"))
	_phrase_label.add_theme_constant_override("outline_size", 2)
	_phrase_label.set_v_size_flags(Control.SIZE_SHRINK_CENTER)
	_phrase_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_phrase_label)
	# 点阵与短句之间留点呼吸间距
	center.add_theme_constant_override("separation", 14)

## 播一次定时过场；duration 秒后自动淡出。重复调用会重置计时。
func play(duration: float = 1.6) -> void:
	_hold = false
	_active = true
	_elapsed = 0.0
	_dot_t = 0.0
	_phrase_t = PHRASE_INTERVAL   # 立刻选第一句
	_dot_idx = 0
	_apply_dot()
	_pick_phrase()
	visible = true
	(_root.get_child(0) as ColorRect).color = BG   # 复位蒙层（上次淡出可能压暗过）
	_duration = maxf(0.2, duration)

## 保持模式：持续显示，不自动淡出。标题切场景前调用，盖住真正的加载期。
func hold() -> void:
	_hold = true
	_active = true
	_elapsed = 0.0
	_dot_t = 0.0
	_phrase_t = PHRASE_INTERVAL
	_dot_idx = 0
	_apply_dot()
	_pick_phrase()
	visible = true
	(_root.get_child(0) as ColorRect).color = BG

## 释放保持模式：开始计时淡出。主场景就绪后调用。
## 会保证至少显示 _min_hold 秒，避免加载太快时一闪而过。
func release() -> void:
	if not _hold:
		return
	_hold = false
	# 显示不足 _min_hold 秒时，把剩余时间补进淡出前，避免一闪而过
	var remain := maxf(0.0, _min_hold - _elapsed)
	_duration = remain + 0.35
	_elapsed = 0.0

var _duration := 1.6
const _min_hold := 0.8              # 保持模式最短显示时长（含淡出）

func is_active() -> bool:
	return _active

func is_holding() -> bool:
	return _hold

func _process(delta: float) -> void:
	if not _active:
		return
	_elapsed += delta
	_dot_t += delta
	_phrase_t += delta
	if _dot_t >= DOT_INTERVAL:
		_dot_t -= DOT_INTERVAL
		_dot_idx = (_dot_idx + 1) % _dots.size()
		_apply_dot()
	if _phrase_t >= PHRASE_INTERVAL:
		_phrase_t -= PHRASE_INTERVAL
		_pick_phrase()
	if _hold:
		return   # 保持模式：只滚动动画，不淡出
	# 尾段淡出：最后 0.25 秒把蒙层与主色一起压暗，避免硬切
	if _elapsed >= _duration - 0.25:
		var k := clampf((_duration - _elapsed) / 0.25, 0.0, 1.0)
		(_root.get_child(0) as ColorRect).color = Color(BG.r, BG.g, BG.b, BG.a * k)
	if _elapsed >= _duration:
		_active = false
		visible = false
		(_root.get_child(0) as ColorRect).color = BG

func _apply_dot() -> void:
	for i in _dots.size():
		# 高亮点用金色，其余暗棕；◎ 那一格即使没轮到也稍亮一点，突出"核心"
		if i == _dot_idx:
			_dots[i].add_theme_color_override("font_color", GOLD)
			_dots[i].add_theme_font_size_override("font_size", 40)
		else:
			_dots[i].add_theme_color_override("font_color", DIM)
			_dots[i].add_theme_font_size_override("font_size", 34)

func _pick_phrase() -> void:
	var idx := randi() % PHRASES.size()
	if idx == _last_phrase:              # 不连续重复同一句
		idx = (idx + 1) % PHRASES.size()
	_last_phrase = idx
	_phrase_label.text = PHRASES[idx]

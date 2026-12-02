extends ScrollContainer
## 分页滚动容器：一次滚轮 = 翻一整屏，带 0.16s 短动画，视觉上就是"刷"一下到下一屏。
## 用于角色页属性视图（基础属性 / 其他属性两屏）。不声明 class_name，preload 注入。
## 覆盖 _gui_input 消费滚轮事件（不调父类实现），避免 ScrollContainer 默认的逐像素小步滚动叠加。

const FLIP_SEC := 0.16   # 短到像"刷"一下，又不至于瞬移看不清

var _target_page := 0
var _tween: Tween

func _ready() -> void:
	_target_page = int(round(float(scroll_vertical) / maxf(size.y, 1.0)))

## 可滚动的最大距离：这个 Godot 版本没有 get_v_scroll_range()，从垂直滚动条读。
func _scroll_max() -> float:
	var sb: VScrollBar = get_v_scroll_bar()
	return 0.0 if sb == null else float(sb.max_value)

## 每屏的起始 y：累加前面各屏卡片的 minimum 高 + separation。
## 不用 position.y（headless 未布局时全是 0），也不用 page×视口高（漏算 separation 会露上一屏边）。
func _page_start(page: int) -> float:
	var sections := get_child(0)
	if sections == null or page <= 0:
		return 0.0
	var sep := 0.0
	if sections is VBoxContainer:
		sep = float(sections.get_theme_constant("separation"))
	var y := 0.0
	for i in range(page):
		if i >= sections.get_child_count():
			break
		var c := sections.get_child(i) as Control
		if c != null:
			y += c.custom_minimum_size.y + sep
	return y

## 总屏数 = 直接子级个数（每个子级一屏）。
func page_count() -> int:
	var sections := get_child(0)
	return maxi(1, sections.get_child_count()) if sections != null else 1

## 纯计算：从 from_page 翻 dir 页的目标滚动位置（自检可直接调，不依赖 tween 帧）。
func page_target(dir: int, from_page: int) -> float:
	var h := size.y
	if h <= 0.0:
		return float(scroll_vertical)
	var p := clampi(from_page + dir, 0, page_count() - 1)
	return clampf(_page_start(p), 0.0, _scroll_max())

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			accept_event()
			flip(1)
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			accept_event()
			flip(-1)
			return
	# 不调父类 _gui_input（这个版本不允许 super 调用虚方法）：滚轮已自己处理，
	# 其余输入（点击等）交给子节点，滚动条本身隐藏，不需要默认行为。

## 直接跳到某一屏（无动画）：调试/截图用，按卡片实际高度定位，不依赖 tween 帧。
func jump_to(page: int) -> void:
	var p := clampi(page, 0, page_count() - 1)
	scroll_vertical = clampf(_page_start(p), 0.0, _scroll_max())

func flip(dir: int) -> void:
	var h := size.y
	if h <= 0.0:
		return
	# 没在动画中时按当前位置重新对齐页码（兼容外部直接设 scroll_vertical 的调试开关/读档）
	if _tween == null or not _tween.is_running():
		_target_page = int(round(float(scroll_vertical) / h))
	var target := page_target(dir, _target_page)
	_target_page = clampi(_target_page + dir, 0, page_count() - 1)
	if absf(target - float(scroll_vertical)) < 1.0:
		return
	if _tween != null and _tween.is_running():
		_tween.kill()   # 连续滚轮可打断，从当前位置接着翻，不卡手
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_CUBIC)
	_tween.set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "scroll_vertical", target, FLIP_SEC)

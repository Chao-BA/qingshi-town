class_name PickupItem
extends Node2D
## 地上长着的东西：野菜 / 柴火 / 山菇。
##
## 为什么单独一个脚本、不塞进 IsoProp：IsoProp 是"贴图 + mox/moy 锚点 + 多精灵 +
## 空洞 shader"那一套重型物件，为了一株 8×8 字符画的野菜去养一张贴图、量一次锚点，
## 成本和收益完全不成比例。这里直接拿 ItemDB 的 32×32 图标当世界贴图，
## 和背包里看到的是同一张图 —— 捡起来前后不会"变成另一样东西"。
##
## 对外接口和 Npc 完全对齐（set_prompt / set_name_visible / set_glow / cell / data），
## 这样 main 的"最近交互目标"循环可以同时扫物件、NPC 和地面物，不用分三套分支。

## 世界里的图标比背包里小一号：ItemDB 的图标是 8×8 放大 4 倍 = 32px，
## 直接在场上用等于半个人高（一格菱形也才 64×32），读起来像浮在半空的方块。
## 0.75 = 每字符像素 3×3，仍是整数倍，不会糊。
const PIC_SCALE := 0.75
const PIC_H := 32.0 * PIC_SCALE     # 实际屏幕高度 = 24
const PROMPT_GAP := 6.0
const LABEL_W := 140.0

var data: Dictionary = {}       # {x, y, item, prompt}
var sprite: Sprite2D
var shadow: Node2D
var ring: Node2D
var prompt_label: Label
var _glow := 0.0
var _pulse := 0.0


func setup(cfg: Dictionary) -> void:
	data = cfg
	var id := String(cfg.get("item", ""))
	var tex: Texture2D = ItemDB.icon(id)
	if tex == null:
		push_error("采集物物品表里没有这个 id：" + id)
		return

	shadow = Shadow.new()
	shadow.z_index = -1
	add_child(shadow)

	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.texture = tex
	sprite.scale = Vector2(PIC_SCALE, PIC_SCALE)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.position = Vector2(0.0, -PIC_H * 0.5)   # 底边正好落在格心上 = 长在地上
	add_child(sprite)

	ring = Ring.new()
	ring.visible = false
	add_child(ring)

	prompt_label = _label(String(cfg.get("prompt", "按 F 拾取")))
	prompt_label.position = Vector2(-LABEL_W * 0.5, -PIC_H - PROMPT_GAP - 12.0)
	prompt_label.visible = false
	add_child(prompt_label)


func cell() -> Vector2i:
	return Vector2i(int(data.get("x", 0)), int(data.get("y", 0)))


# ---- 与 IsoProp / Npc 对齐的鸭子类型接口 ----
func set_prompt(v: bool) -> void:
	if prompt_label != null:
		prompt_label.visible = v


## 地面物不做"随距离显示名字"：全图飘着六个小字太脏，
## 走近有提示、捡完有 toast 就够了。
func set_name_visible(_v: bool) -> void:
	pass


func set_glow(v: float) -> void:
	_glow = clampf(v, 0.0, 1.0)
	if ring != null:
		ring.visible = _glow > 0.01


func _process(delta: float) -> void:
	if ring == null or not ring.visible:
		return
	# 呼吸：让"这里能捡"在静止画面里也看得出来，不然一株草和背景草丛没区别
	_pulse += delta * 2.4
	ring.modulate.a = (0.45 + 0.35 * absf(sin(_pulse))) * _glow


func _label(text: String) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	lb.add_theme_font_size_override("font_size", 8)
	lb.add_theme_color_override("font_color", Color("ffe9b0"))
	lb.add_theme_color_override("font_outline_color", Color(0.07, 0.08, 0.05, 0.9))
	lb.add_theme_constant_override("outline_size", 3)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lb.size = Vector2(LABEL_W, 14.0)
	return lb


## 内部类拿不到外层 const（GDScript 的限制），尺寸就地写字面量。
## 两层：外圈淡暖光（让东西从草地里"浮"出来，走近之前也能看出这儿有货）
##      + 内圈影子（不然像贴在纸上的贴纸）。
class Shadow extends Node2D:
	func _draw() -> void:
		var base := PackedVector2Array()
		for i in 14:
			var a := TAU * float(i) / 14.0
			base.append(Vector2(cos(a) * 16.0, sin(a) * 8.0))
		draw_colored_polygon(base, Color(1.0, 0.94, 0.74, 0.13))

		var sh := PackedVector2Array()
		for i in 12:
			var a2 := TAU * float(i) / 12.0
			sh.append(Vector2(cos(a2) * 9.0, sin(a2) * 3.8))
		draw_colored_polygon(sh, Color(0, 0, 0, 0.22))


## 脚下的暖色光圈（可交互时亮起）
class Ring extends Node2D:
	func _draw() -> void:
		var pts := PackedVector2Array()
		for i in 20:
			var a := TAU * float(i) / 20.0
			pts.append(Vector2(cos(a) * 21.0, sin(a) * 10.0))
		pts.append(pts[0])
		draw_polyline(pts, Color("ffe9b0"), 1.0)

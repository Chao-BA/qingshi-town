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

## 交互泛光：和 IsoProp 同一套「只描白轮廓、内部保持原色」shader。
## shader 可共用，但每个实例必须各自建 ShaderMaterial（坑见 iso_prop.gd:424）。
static var _glow_shader: Shader = null
var glow_mat: ShaderMaterial = null

var data: Dictionary = {}       # {x, y, item, prompt}
var sprite: Sprite2D
var prompt_label: Label         # 保留变量以兼容鸭子类型接口；2026-12-12 起不再显示"按 F 采…"
var name_label: Label           # 物件名（靠近 3 格内显示，2026-12-12 用户定：地面物只显示名字）


func setup(cfg: Dictionary) -> void:
	data = cfg
	var id := String(cfg.get("item", ""))
	var tex: Texture2D = ItemDB.icon(id)
	if tex == null:
		push_error("采集物物品表里没有这个 id：" + id)
		return

	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.texture = tex
	sprite.scale = Vector2(PIC_SCALE, PIC_SCALE)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# 2026-12-03 用户定：物品落在**网格菱形的中间**，即把图案的不透明包围盒中心
	# （不是底边）对齐格心。Sprite2D 默认 centered，精灵框中心就是格心；再按实际
	# alpha 包围盒中心回推偏移，抵消 PNG 四周的透明留白（柴火图案 y=4..27 偏上）。
	var cx := 16.0
	var cy := 16.0
	var img: Image = tex.get_image()
	if img != null and img.get_width() > 0:
		var min_x := img.get_width()
		var max_x := -1
		var min_y := img.get_height()
		var max_y := -1
		for y in range(img.get_height()):
			for x in range(img.get_width()):
				if img.get_pixel(x, y).a > 0.1:
					min_x = mini(min_x, x)
					max_x = maxi(max_x, x)
					min_y = mini(min_y, y)
					max_y = maxi(max_y, y)
		if max_x >= 0:
			cx = float(min_x + max_x + 1) * 0.5
			cy = float(min_y + max_y + 1) * 0.5
	sprite.position = Vector2((16.0 - cx) * PIC_SCALE, (16.0 - cy) * PIC_SCALE)
	add_child(sprite)

	# 交互泛光：靠近时才描白边，材质每个实例单独一份
	_apply_glow_material()

	# 2026-12-12 用户定：地面采集物只显示名字、不再显示"按 F 采…"提示。
	# 名字贴近精灵顶部（比原来的 prompt 低一截），靠近 3 格内由 main._update_name_labels 点亮。
	name_label = _label(ItemDB.display_name(id))
	name_label.position = Vector2(-LABEL_W * 0.5,
			sprite.position.y - PIC_H * 0.5 - PROMPT_GAP)
	name_label.visible = false
	add_child(name_label)
	# prompt_label 保留为 null：set_prompt 对它空操作，交互泛光仍会提示可拾取。
	prompt_label = null


func cell() -> Vector2i:
	return Vector2i(int(data.get("x", 0)), int(data.get("y", 0)))


# ---- 与 IsoProp / Npc 对齐的鸭子类型接口 ----
func set_prompt(v: bool) -> void:
	if prompt_label != null:
		prompt_label.visible = v


## 2026-12-12：地面物改为随距离显示名字（3 格内），不再靠"按 F 采…"提示。
func set_name_visible(v: bool) -> void:
	if name_label != null:
		name_label.visible = v


func set_glow(v: float) -> void:
	if glow_mat != null:
		glow_mat.set_shader_parameter("glow", clampf(v, 0.0, 1.0))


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


## 交互描边材质：和 IsoProp._apply_glow_material() 同一套算法——只把轮廓像素染白，
## 内部保持原色，shader 自带呼吸。用户 2026-12-03 明定：地面光圈去掉，改用砍树那种
## "物的边变白"；脚下不再画任何椭圆/线圈。
func _apply_glow_material() -> void:
	if _glow_shader == null:
		_glow_shader = Shader.new()
		_glow_shader.code = """
shader_type canvas_item;
uniform float glow : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec4 col = texture(TEXTURE, UV);
	float g = glow * (0.82 + 0.18 * sin(TIME * 3.2));
	vec3 white = vec3(1.0, 0.99, 0.94);
	vec2 px = TEXTURE_PIXEL_SIZE;
	float a0 = col.a;
	float an = texture(TEXTURE, UV + vec2(px.x, 0.0)).a;
	float as_ = texture(TEXTURE, UV - vec2(px.x, 0.0)).a;
	float ae = texture(TEXTURE, UV + vec2(0.0, px.y)).a;
	float aw = texture(TEXTURE, UV - vec2(0.0, px.y)).a;
	float ane = texture(TEXTURE, UV + vec2(px.x, px.y)).a;
	float anw = texture(TEXTURE, UV + vec2(-px.x, px.y)).a;
	float ase = texture(TEXTURE, UV + vec2(px.x, -px.y)).a;
	float asw = texture(TEXTURE, UV + vec2(-px.x, -px.y)).a;
	float amin = min(min(min(an, as_), min(ae, aw)), min(min(ane, anw), min(ase, asw)));
	float edge = a0 * (1.0 - amin);
	float k = clamp(g * edge, 0.0, 1.0);
	COLOR = vec4(mix(col.rgb, white, k), col.a);
}
"""
	glow_mat = ShaderMaterial.new()
	glow_mat.shader = _glow_shader
	glow_mat.set_shader_parameter("glow", 0.0)
	sprite.material = glow_mat

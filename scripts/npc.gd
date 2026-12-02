class_name Npc
extends Node2D
## 镇上的 NPC：站桩 + 可对话。
##
## 素材与主角同规格（武侠修仙免费包：384×832、6 列 × 13 行、单帧 64×64），
## 这里只用第 0 帧当站姿——没有待机动画是故意的：这包动作表只有行走循环，
## 硬播走循环会让站着的人一直原地踏步，反而穿帮。
##
## 约定与主角完全一致：节点原点 = 所站格的中心，精灵脚底线落在原点上，
## 所以直接进 entity_layer 参与 y-sort，和房子/树的遮挡关系自动正确。

const FRAME := 64
const ROWS := {"down": 7, "left": 8, "up": 9}   # 0 基行号：正面 / 侧面（朝左）/ 背面
const SCALE := 2.0
const FEET_Y := 63.0                            # 帧内脚底线下沿

## 名字颜色按"身份"分三档（参考用户给的样图）：
##   路人 = 白，普通 NPC = 绿，敌人 = 红；不认识的 kind 一律按普通 NPC 绿。
const KIND_COLORS := {
	"passerby": Color("f4f4ee"),
	"npc": Color("8ce06a"),
	"enemy": Color("f0574a"),
}
const NAME_GAP := 2.0        # 名字底边与头顶之间留的像素（字框底边，实际字底还要再低几像素）
const PROMPT_GAP := 2.0      # "按 F 交谈" 与名字之间的间距
const LABEL_W := 160.0       # 标签按固定宽度居中，长名字（4 个字以上）也不会被裁

var data: Dictionary = {}      # {id, name, sheet, x, y, facing, prompt}
var sprite: Sprite2D
var shadow: Node2D
var name_label: Label
var prompt_label: Label
var frames := {}
var facing := "down"
var flip := false


func setup(cfg: Dictionary) -> void:
	data = cfg
	var sheet: Texture2D = load(String(cfg.get("sheet", "")))
	if sheet == null:
		push_error("NPC 动作表读不到：" + String(cfg.get("sheet", "")))
		return
	for dir_name in ROWS:
		var at := AtlasTexture.new()
		at.atlas = sheet
		at.region = Rect2(0, int(ROWS[dir_name]) * FRAME, FRAME, FRAME)
		frames[dir_name] = at

	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.centered = false
	sprite.scale = Vector2(SCALE, SCALE)
	# 锚点与主角同一套：帧内脚底 (32,63) 落到节点原点（= 格心）
	sprite.position = Vector2(-FRAME * 0.5 * SCALE, -FEET_Y * SCALE)
	add_child(sprite)

	shadow = Shadow.new()
	shadow.z_index = -1
	add_child(shadow)

	facing = String(cfg.get("facing", "down"))
	_apply_frame()
	_build_labels(String(cfg.get("name", "")), String(cfg.get("prompt", "按 F 交谈")),
		_measure_head_top(sheet), String(cfg.get("kind", "npc")))


## 量"头"在哪：帧是 64×64，但小人只有 ~38px 高、脚底贴着 y=63，
## 头顶上方留了 20 多 px 空白。标签若按整帧高度摆，会飘在人头上一大截。
##
## 取**三个朝向里最高的那个头顶**，不是当前朝向：对话时会转头，若按正面量，
## 换成朝左/朝上那帧头顶更高，名字就会压到发髻上（王婶的发髻就是这么被压的）。
func _measure_head_top(sheet: Texture2D) -> float:
	var img: Image = sheet.get_image()
	if img == null or img.is_empty():
		return FRAME * 0.25          # 量不到就按"上面留 1/4 帧"估
	var best := float(FRAME)
	for dir_name in ROWS:
		var row := int(ROWS[dir_name])
		for y in FRAME:
			var hit := false
			for x in FRAME:
				if img.get_pixel(x, row * FRAME + y).a > 0.3:
					best = minf(best, float(y))
					hit = true
					break
			if hit:
				break
	return best if best < FRAME else FRAME * 0.25


func _apply_frame() -> void:
	var tex: Texture2D = frames.get(facing, null)
	if tex == null or sprite == null:
		return
	sprite.texture = tex
	sprite.flip_h = flip


func cell() -> Vector2i:
	return Vector2i(int(data.get("x", 0)), int(data.get("y", 0)))


## 转头看向某格（对话时叫一声，站桩也会有人味）
func face_toward(target: Vector2i) -> void:
	var d := target - cell()
	if absi(d.x) > absi(d.y):
		facing = "left"
		flip = d.x > 0          # 侧面那行素材画的是朝左，向右才镜像
	elif d.y < 0:
		facing = "up"
		flip = false
	else:
		facing = "down"
		flip = false
	_apply_frame()


# ---- 与 IsoProp 对齐的接口（main 的交互/标签逻辑是同一个循环，鸭子类型） ----
func set_prompt(v: bool) -> void:
	if prompt_label != null:
		prompt_label.visible = v


func set_name_visible(_v: bool) -> void:
	pass                        # NPC 名字常显，不随距离隐藏


func set_glow(_v: float) -> void:
	pass                        # NPC 不做泛光（泛光材质是可拾取物用的）


## 名字摆在头顶上方、整块让开人物；"按 F 交谈"再叠在名字上方。
## 摆法：标签底边贴着头顶上方 NAME_GAP 像素（`VERTICAL_ALIGNMENT_BOTTOM` + 底边定位），
## 这样换字号、换动作表都不会压到人，也不会像"垂直居中"那样凭空多出半行空白。
func _build_labels(nm: String, prompt: String, head_top: float, kind: String) -> void:
	# ⚠️ head_top 是**帧内像素坐标**（0 在帧顶），必须先换算到节点坐标：
	#    帧内 y → 节点 y = -FEET_Y*SCALE + y*SCALE
	#    之前少加这一项，算出来的"头顶"比真实头顶低 26*2=52px，名字就压在发髻上，
	#    靠一个 -22 的魔法数硬顶也顶不准。
	var head_y := (-FEET_Y + head_top) * SCALE
	name_label = _label(nm, 10, KIND_COLORS.get(kind, KIND_COLORS["npc"]))
	add_child(name_label)
	var nh := _text_h(name_label)
	name_label.position = Vector2(-LABEL_W * 0.5, head_y - NAME_GAP - nh)

	prompt_label = _label(prompt, 8, Color("ffe9b0"))   # 用暖黄，跟白色的"路人名"区分开
	add_child(prompt_label)
	var ph := _text_h(prompt_label)
	prompt_label.position = Vector2(-LABEL_W * 0.5, name_label.position.y - PROMPT_GAP - ph)
	prompt_label.visible = false


func _label(text: String, fsize: int, col: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.position = Vector2(-LABEL_W * 0.5, 0.0)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	lb.add_theme_font_size_override("font_size", fsize)
	lb.add_theme_color_override("font_color", col)
	lb.add_theme_color_override("font_outline_color", Color(0.07, 0.08, 0.05, 0.9))
	lb.add_theme_constant_override("outline_size", 3)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lb.size = Vector2(LABEL_W, fsize + 6.0)
	return lb


## 文字实际占多高：别用 Label.size / get_minimum_size()。
## Label 的最小高度会被主题行距和默认字号残留撑到 23，而字只有 14 高，
## 一旦拿 rect 高度定位，位置就跟着"看不见的留白"漂 —— 名字离头顶忽高忽低就是这么来的。
## 直接问字体本身要 ascent+descent，才是真正墨迹占的高度。
func _text_h(lb: Label) -> float:
	var font: Font = lb.get_theme_font("font")
	var fsize: int = lb.get_theme_font_size("font_size")
	if font == null:
		return float(fsize)
	return font.get_ascent(fsize) + font.get_descent(fsize)


## 脚下影子：和主角同一形状（8×3.4 的扁椭圆、22% 黑），少这一块人会像浮在地上
class Shadow extends Node2D:
	func _draw() -> void:
		var pts := PackedVector2Array()
		for i in 12:
			var a := TAU * float(i) / 12.0
			pts.append(Vector2(cos(a) * 8.0, sin(a) * 3.4))
		draw_colored_polygon(pts, Color(0, 0, 0, 0.22))

class_name IsoProp
extends Node2D
## 等距独立物件：数据驱动实例化，底边对齐网格，被角色遮挡时自动渐隐
##
## 渐隐判定（重写版）：逐格判定，只有角色确实在建筑“背面”时才渐隐
##   1. 角色躯干必须落在贴图包围盒内（保证真的有重叠）
##   2. 遍历 footprint 每一格：该格在屏幕上的水平范围要覆盖角色
##   3. 且该格的等轴深度 (gx+gy) 明显大于角色深度 —— 即格子在角色“前方”（靠镜头一侧）
##   → 三条同时满足才算被遮挡，站正面/侧面靠近都不会误触发

const TH := 32.0
const HW := 32.0
const HOLE_LIFT := 36.0           # 渐隐"洞"的圆心相对脚点抬高多少（≈角色身体中段）
const CHAR_HW := 20.0             # 角色可见半宽（人形约 40px）
const CHAR_H := 74.0              # 角色可见高度（脚点在底部）
const HH := 16.0

var data: Dictionary = {}
var sprite: Sprite2D              # 主精灵（决定包围盒基准、数据驱动模式的唯一精灵）
var sprites: Array[Sprite2D] = [] # 全部精灵：预制体可含多个（如民居 = 墙体 + 屋顶）
var cells: Array[Vector2i] = []   # footprint 占用的格（世界网格坐标）
var open_set := {}                # 可站人的格（廊下/门洞）：不挡路，也不参与遮挡判定
var disp_w: float = 0.0           # 显示宽度（逻辑像素）
var disp_h: float = 0.0           # 显示高度（按贴图比例）
var sort_depth: float = 0.0       # 底部接地点 y（深度排序基准）
var fade_alpha: float = 0.42      # 遮挡时的目标透明度
var fade_speed: float = 9.0       # 渐隐/恢复速度

# 径向空洞渐隐（参考《大侠立志传》：只有角色周围一圈半透明，而非整栋建筑）
static var _hole_shader: Shader = null
var mat: ShaderMaterial = null            # 空洞材质（主精灵，兼容旧引用）
var mats: Array[ShaderMaterial] = []      # 与 sprites 一一对应的空洞材质
var hole_strength := 0.0                  # 当前强度（动画过渡）
var target_strength := 0.0                # 目标强度（由遮挡判定驱动）
var last_player_pos := Vector2.ZERO       # 角色世界坐标（每帧更新空洞中心）
var hole_radius := 60.0                   # 空洞半径（逻辑像素，约1.7倍角色高）
var occluded: bool = false

# 贴图 alpha 掩膜（降采样，1 = 实心像素）：判断"这块贴图到底有没有压在角色身上"。
#   只靠包围矩形会把大量透明区算成"遮挡"：
#   民居贴图 460×561，站在它北侧 8 格外的草地上也会落进这个矩形里，
#   被判成"人在房子后面"→ 玩家 z_index 被压到 -1 → 沉到石头/树所有物件下面。
#   实测就是这么个 bug：石头明明在人身后，人却被石头盖住。
const MASK_STEP := 2              # 每 2px 采一个点，够用且省内存（民居约 230×280）
var masks: Array = []             # 每个精灵一份 PackedByteArray（与 sprites 一一对应）
var mask_dims: Array = []         # 每份掩膜的 (宽, 高)（掩膜格数，不是像素）

# 交互泛光：可拾取物靠近时整体泛白（shader 内自带呼吸），与空洞互斥（同一 sprite.material）
static var _glow_shader: Shader = null
var glow_mat: ShaderMaterial = null
var name_label: Label = null              # 物件名（常显白色小字）
var prompt_label: Label = null            # 交互提示（靠近时显示，如"按 F 拾取"）


func setup(d: Dictionary, anchor: Vector2i) -> void:
	data = d
	var tex: Texture2D = d["tex"]

	# footprint 展开：锚点格 (anchor) 是最南格，向西北扩 fw×fh
	#   openCells 是相对坐标 (i,j)：i 从西北角往东、j 往南；命中的格子记进 open_set，
	#   后面两条判定（能不能挡路、算不算遮挡）都要跳过它们
	var fw := int(d.get("fw", 1))
	var fh := int(d.get("fh", 1))
	var open_rel := {}
	for c in d.get("openCells", []):
		open_rel[Vector2i(int(c[0]), int(c[1]))] = true
	for yy in fh:
		for xx in fw:
			var cell := Vector2i(anchor.x - fw + 1 + xx, anchor.y - fh + 1 + yy)
			cells.append(cell)
			if open_rel.has(Vector2i(xx, yy)):
				open_set[cell] = true

	var multi := fw * fh > 1

	# 预制体模式：场景里已经摆好 Sprite2D（贴图/缩放/锚点都在编辑器里），直接复用
	#   一个预制体可以含多个精灵（民居 = 墙体 + 屋顶合为一体），全部纳入包围盒与渐隐
	# 数据驱动模式：运行时按参数新建 Sprite2D
	var from_prefab := has_node("Sprite")
	if from_prefab:
		sprite = $Sprite
		sprites = [sprite]
		for c in get_children():
			if c is Sprite2D and c != sprite:
				sprites.append(c)
		disp_w = float(sprite.texture.get_width()) * absf(sprite.scale.x)
		disp_h = float(sprite.texture.get_height()) * absf(sprite.scale.y)
	else:
		_build_sprite(d, tex, multi)
		sprites = [sprite]

	sort_depth = position.y + (HH if multi else 0.0)
	fade_alpha = float(d.get("fadeAlpha", 0.42))

	# 可选微调偏移（双层建筑的上层精灵用，单位：逻辑像素）
	#   数据驱动模式：直接叠加 xOff/yOff
	#   预制体模式：偏移已烘进场景精灵，只叠加关卡布局带来的增量 layoutDX/layoutDY
	if not from_prefab:
		if d.has("sprite_x"):
			# 布局快照优先：编辑器里精灵长什么样，这里就长什么样（像素级一致）。
			# sx/sy 已包含节点内偏移 + 关卡微调，xOff 是节点相对格心的横向残差。
			sprite.position = Vector2(float(d["sprite_x"]), float(d["sprite_y"]))
			if d.has("sprite_msx"):
				sprite.scale = Vector2(float(d["sprite_msx"]), float(d["sprite_msy"]))
			disp_w = float(sprite.texture.get_width()) * absf(sprite.scale.x)
			disp_h = float(sprite.texture.get_height()) * absf(sprite.scale.y)
		else:
			sprite.position += Vector2(float(d.get("xOff", 0.0)), float(d.get("yOff", 0.0)))
	else:
		var ldx := float(d.get("layoutDX", 0.0))
		var ldy := float(d.get("layoutDY", 0.0))
		if ldx != 0.0 or ldy != 0.0:
			for s in sprites:
				s.position += Vector2(ldx, ldy)

	# 径向空洞渐隐材质（hole=true 的建筑部件：墙/屋顶/巨石）
	#   半径可逐物件配置：holeRadius（逻辑像素），默认 60 ≈ 1.7 倍角色高；
	#   小地物（如 2×2 巨石）用较小半径，避免整块透明
	if d.get("hole", false):
		hole_radius = float(d.get("holeRadius", 60.0))
		_apply_hole_material()

	# 交互标签：物件名（常显）与交互提示（靠近时显示），白色小字挂在精灵上方
	if d.has("label") or d.has("prompt"):
		_build_labels(d)

	# 交互泛光（与空洞互斥：共用 sprite.material）
	if d.get("glow", false):
		_apply_glow_material()

	# solid = true：预制体已带 StaticBody2D 时沿用；否则运行时生成 footprint 菱形碰撞体
	# （走格移动用格子阻挡，这个碰撞体留给将来的自由移动/抛射物）
	if d.get("solid", false) and not has_node("Body"):
		var body := StaticBody2D.new()
		body.name = "Body"
		var col := CollisionPolygon2D.new()
		col.polygon = _footprint_polygon(anchor, fw, fh)
		body.add_child(col)
		add_child(body)

	# 实心像素掩膜：遮挡/层级判定统一用它，别再拿包围矩形当"东西在这里"
	_build_alpha_masks()


## 为每个精灵生成降采样 alpha 掩膜（一次性，实例化时算）
func _build_alpha_masks() -> void:
	masks.clear()
	mask_dims.clear()
	for s in sprites:
		var img: Image = null
		if s != null and s.texture != null:
			img = s.texture.get_image()
		if img == null or img.is_empty():
			masks.append(PackedByteArray())      # 拿不到像素就退化回矩形判定
			mask_dims.append(Vector2i.ZERO)
			continue
		var mw := int(ceil(float(img.get_width()) / float(MASK_STEP)))
		var mh := int(ceil(float(img.get_height()) / float(MASK_STEP)))
		var m := PackedByteArray()
		m.resize(mw * mh)
		for my in mh:
			for mx in mw:
				if img.get_pixel(mx * MASK_STEP, my * MASK_STEP).a > 0.35:
					m[my * mw + mx] = 1
		masks.append(m)
		mask_dims.append(Vector2i(mw, mh))


## 世界矩形里有多少比例被第 i 个精灵的"实心像素"覆盖（0..1）
##   分母是矩形面积（按掩膜格数折算），所以角色一半身子被墙压住 ≈ 0.5
func _covered_ratio(i: int, world_rect: Rect2) -> float:
	if i >= masks.size() or i >= sprites.size():
		return 0.0
	var m: PackedByteArray = masks[i]
	var dims: Vector2i = mask_dims[i]
	if dims == Vector2i.ZERO or m.is_empty():
		return 0.0
	var s: Sprite2D = sprites[i]
	var sx := absf(s.scale.x)
	var sy := absf(s.scale.y)
	if sx < 0.0001 or sy < 0.0001:
		return 0.0
	# 世界坐标 → 贴图像素 → 掩膜格
	var step := float(MASK_STEP)
	var x0 := (world_rect.position.x - s.global_position.x) / sx / step
	var y0 := (world_rect.position.y - s.global_position.y) / sy / step
	var x1 := (world_rect.end.x - s.global_position.x) / sx / step
	var y1 := (world_rect.end.y - s.global_position.y) / sy / step
	var mx0 := maxi(0, int(floor(x0)))
	var my0 := maxi(0, int(floor(y0)))
	var mx1 := mini(dims.x - 1, int(ceil(x1)) - 1)
	var my1 := mini(dims.y - 1, int(ceil(y1)) - 1)
	if mx1 < mx0 or my1 < my0:
		return 0.0
	var total := 0
	var hit := 0
	for my in range(my0, my1 + 1):
		var row := my * dims.x
		for mx in range(mx0, mx1 + 1):
			total += 1
			if m[row + mx] == 1:
				hit += 1
	if total == 0:
		return 0.0
	return float(hit) / float(total)


## 角色矩形与这个物件实心像素的最大重叠比例（多精灵取最大，够用且不重复计面积）
func pixel_overlap(p_foot: Vector2) -> float:
	var cr := char_rect(p_foot)
	var best := 0.0
	for i in sprites.size():
		best = maxf(best, _covered_ratio(i, cr))
	return best


## 数据驱动模式：按解析映射参数新建精灵并挂到节点上
func _build_sprite(d: Dictionary, tex: Texture2D, multi: bool) -> void:
	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.texture = tex
	sprite.centered = false

	if d.has("msx"):
		# 解析映射模式：贴图坐标系 → 世界坐标系的仿射（轴对齐缩放+平移）
		#   msx/msy = 贴图px → 逻辑px 的缩放；(mox,moy) = 贴图中须落在
		#   “footprint 南顶点”（格中心 + (0,HH)）的那个点
		var msx := float(d["msx"])
		var msy := float(d.get("msy", msx))
		var mox := float(d.get("mox", 0.0))
		var moy := float(d.get("moy", 0.0))
		disp_w = tex.get_width() * msx
		disp_h = tex.get_height() * msy
		sprite.scale = Vector2(msx, msy)
		sprite.position = Vector2(-mox * msx, (HH if multi else 0.0) - moy * msy)
	else:
		# 传统模式：等比缩放，底尖/底边对齐
		disp_w = float(d["W"])
		disp_h = disp_w * float(tex.get_height()) / float(tex.get_width())
		sprite.scale = Vector2(disp_w / float(tex.get_width()), disp_h / float(tex.get_height()))
		# 多格物件（建筑）底边落在 footprint 南顶点；单格物件底边落在格中心
		var ax := float(d.get("alignX", 0.5))
		sprite.position = Vector2(-ax * disp_w, (HH - disp_h) if multi else -disp_h)

	add_child(sprite)


## footprint 菱形四角（节点局部坐标）
func _footprint_polygon(anchor: Vector2i, fw: int, fh: int) -> PackedVector2Array:
	var gx0 := anchor.x - fw + 1
	var gy0 := anchor.y - fh + 1
	var o := Vector2(float(anchor.x - anchor.y) * HW, float(anchor.x + anchor.y) * HH)
	var n := Vector2(float(gx0 - gy0) * HW, float(gx0 + gy0) * HH) - o + Vector2(0, -HH)
	var e := Vector2(float(anchor.x - gy0) * HW, float(anchor.x + gy0) * HH) - o + Vector2(HW, 0)
	var s := Vector2(float(anchor.x - anchor.y) * HW, float(anchor.x + anchor.y) * HH) - o + Vector2(0, HH)
	var w := Vector2(float(gx0 - anchor.y) * HW, float(gx0 + anchor.y) * HH) - o + Vector2(-HW, 0)
	return PackedVector2Array([n, e, s, w])


## 物件在屏幕上的包围矩形（世界坐标）：所有精灵的并集
##   合体建筑（墙体 + 屋顶）用并集做遮挡判定，任一部件与角色重叠都算重叠
func screen_rect() -> Rect2:
	if sprites.size() <= 1:
		return Rect2(global_position + sprite.position, Vector2(disp_w, disp_h))
	var r := Rect2()
	for i in sprites.size():
		var s := sprites[i]
		var sr := Rect2(s.global_position, Vector2(
			float(s.texture.get_width()) * absf(s.scale.x),
			float(s.texture.get_height()) * absf(s.scale.y)))
		r = sr if i == 0 else r.merge(sr)
	return r


## 主精灵（实体基座）的矩形：动态层级只用它判定
##   屋顶檐口向外挑出 20+px，若参与层级判定会让站在檐下侧边的角色被误判为“在建筑后面”
func base_rect() -> Rect2:
	return Rect2(global_position + sprite.position, Vector2(disp_w, disp_h))


## 角色可见矩形（脚点在底部中点）。贴图 64×64、scale 2、人形约 40px 宽 74px 高。
## 遮挡判定、前后层级判定**共用**这一个矩形：以前一个用单点、一个用 24×36 的旧尺寸，
## 站在墙角/石边时就会出现"半个身子被压住但判定说没挡"。
func char_rect(p_foot: Vector2) -> Rect2:
	return Rect2(p_foot + Vector2(-CHAR_HW, -CHAR_H), Vector2(CHAR_HW * 2.0, CHAR_H))


## 头肩是否被这块贴图"压住"（按实心像素算，不含透明区）。
## 用于"角色明明在物件后面"时（player_layer=-1）决定要不要渐隐：
## 逐格列判定对**宽建筑带出檐**不够灵 —— 人站在墙角斜后一格，最深的覆盖列可能
## 只比他深 1 格（<fadeGap 1.5）就判成"没挡"，可墙角的像素实实在在盖住了半张脸。
func covers_char(p_foot: Vector2, min_cover: float = 0.15) -> bool:
	for i in sprites.size():
		if _covered_ratio(i, _head_rect(p_foot)) >= min_cover:
			return true
	return false


## 角色头肩矩形（头顶往下 40px、宽 32）：渐隐只需护住这一块，不用整个身子
func _head_rect(p_foot: Vector2) -> Rect2:
	var cr := char_rect(p_foot)
	return Rect2(cr.position + Vector2(CHAR_HW - 16.0, 0.0), Vector2(32.0, 40.0))


## 角色是否被此物件遮挡（角色在物件背面）
## p_foot: 角色脚点（世界坐标）
func is_blocking_view(p_foot: Vector2) -> bool:
	if not (data.get("fade", false) or data.get("hole", false)):
		return false

	# 1) 门槛只留"实心像素真的压住角色"这一条。
	#    包围矩形含大片透明区：站在房子北侧 3 格外的草地上，头顶的屏幕位置落在
	#    贴图矩形里、却一个实心像素都没有 —— 那就不是遮挡，不该渐隐。
	#    （反过来，真压住了就必须渐隐：屋顶挑檐能伸到几格之外，靠"格距离"筛会漏。）
	if pixel_overlap(p_foot) <= 0.01:
		return false
	var cr := char_rect(p_foot)

	# 角色的等轴深度：屏幕 y / HH = gx + gy
	var p_depth := p_foot.y / HH

	# 2)+3) 逐格：水平覆盖 + 格子确实在角色前方
	#   fadeGap = 触发渐隐所需的深度差（默认 1.5）。占地小的物件（如 2×2 巨石）
	#   深度跨度只有 2 格，用 1.0 才能在贴背站立时触发
	var gap := float(data.get("fadeGap", 1.5))
	for cell in cells:
		if open_set.has(cell):
			continue        # 廊下这类能站人的格：不算"挡在角色前面"
		var sx := float(cell.x - cell.y) * HW
		# 水平判定用"角色的宽度"而不是躯干单点：站在墙角时躯干点可能正好落在
		# 列边界外，但半个身子还在墙里 —— 单点会判成"没挡"，人就被墙压住不动了
		if cr.end.x < sx - HW or cr.position.x > sx + HW:
			continue
		if float(cell.x + cell.y) >= p_depth + gap:
			return true
	return false


func set_occluded(v: bool, player_pos: Vector2 = Vector2.ZERO) -> void:
	occluded = v
	target_strength = 1.0 if v else 0.0
	last_player_pos = player_pos


## 交互提示显隐（由 main 的交互目标切换调用）
func set_prompt(v: bool) -> void:
	if prompt_label != null:
		prompt_label.visible = v


## 名字标签显隐（由 main 按角色距离控制：走近才显示）
func set_name_visible(v: bool) -> void:
	if name_label != null:
		name_label.visible = v


## 泛光开关：1.0 = 泛白（shader 内自带呼吸），0.0 = 恢复本色
func set_glow(v: float) -> void:
	if glow_mat != null:
		glow_mat.set_shader_parameter("glow", v)


## 物件名 + 交互提示标签（白色小字，位于精灵上方；名字在下、提示在上）
## 名字默认隐藏，由 main 按角色距离（3 格内）显示
func _build_labels(d: Dictionary) -> void:
	# 标签字号可按物件缩放（默认 1）：桌面小摆件用较小字号，避免盖住自身
	var ls := float(d.get("labelScale", 1.0))
	if d.has("label"):
		name_label = _make_label(String(d["label"]), maxi(4, int(round(8.0 * ls))), Color(1, 1, 1, 0.95))
		name_label.position = Vector2(-60.0, -disp_h - 14.0 + float(d.get("labelLift", 0.0)))
		name_label.visible = false
		add_child(name_label)
	if d.has("prompt"):
		prompt_label = _make_label(String(d["prompt"]), maxi(4, int(round(9.0 * ls))), Color(1, 1, 1))
		prompt_label.position = Vector2(-60.0, -disp_h - 27.0 + float(d.get("labelLift", 0.0)))
		prompt_label.visible = false
		add_child(prompt_label)


func _make_label(text: String, fsize: int, col: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.size = Vector2(120.0, 14.0)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.add_theme_font_size_override("font_size", fsize)
	lb.add_theme_color_override("font_color", col)
	lb.add_theme_color_override("font_outline_color", Color(0.07, 0.08, 0.05, 0.9))
	lb.add_theme_constant_override("outline_size", 3)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


## 交互高亮材质：靠近可交互物时只把轮廓边描白，内部保持原色，自带呼吸
##   2026-11-29 改：原来 k = g*(0.45 + 0.55*edge)，内部像素也吃 45% 白，
##   整棵树/物件都被染白。用户要的是"只有边变白"，改成内部系数为 0，
##   用 2 纹素邻域采样把描边加宽，缩放后仍看得清。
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
	// 四个正方向 + 四个斜方向，取邻域最小 alpha；只要有一个方向是空的，当前像素就算轮廓
	float an = texture(TEXTURE, UV + vec2(px.x, 0.0)).a;
	float as_ = texture(TEXTURE, UV - vec2(px.x, 0.0)).a;
	float ae = texture(TEXTURE, UV + vec2(0.0, px.y)).a;
	float aw = texture(TEXTURE, UV - vec2(0.0, px.y)).a;
	float ane = texture(TEXTURE, UV + vec2(px.x, px.y)).a;
	float anw = texture(TEXTURE, UV + vec2(-px.x, px.y)).a;
	float ase = texture(TEXTURE, UV + vec2(px.x, -px.y)).a;
	float asw = texture(TEXTURE, UV + vec2(-px.x, -px.y)).a;
	float amin = min(min(min(an, as_), min(ae, aw)), min(min(ane, anw), min(ase, asw)));
	float edge = a0 * (1.0 - amin);          // 只有"自己不透明、邻居有空"的像素才是边
	float k = clamp(g * edge, 0.0, 1.0);      // 内部 edge=0 → 原色；轮廓 edge=1 → 白
	COLOR = vec4(mix(col.rgb, white, k), col.a);
}
"""
		glow_mat = ShaderMaterial.new()
		glow_mat.shader = _glow_shader
		glow_mat.set_shader_parameter("glow", 0.0)
		sprite.material = glow_mat


## 径向空洞材质：以角色为中心挖一圈半透明，洞外平滑回到不透明
##   ⚠️ 2026-11-21 修：原来梯度的终点写成了 radius_px（`mix(hole_alpha, 1.0,
##   smoothstep(0.0, radius_px, d))`），于是"洞"其实只有一个点透明 —— 半径一半处
##   已经 0.65 不透明、到半径就完全实心。房子够大，肉眼看它"整体淡了"还以为正常；
##   巨石这种小物件半径只有 34px，人一站到它后面，离脚 10px 以外就恢复实心，
##   整个人被压住。现在梯度只发生在 radius → radius+edge 这条边上，洞内恒为
##   hole_alpha，才是真正的"挖洞"。
func _apply_hole_material() -> void:
	if _hole_shader == null:
		_hole_shader = Shader.new()
		_hole_shader.code = """
shader_type canvas_item;
uniform vec2 hole_px = vec2(-99999.0);
uniform float radius_px = 120.0;
uniform float edge_px = 30.0;
uniform float hole_alpha = 0.3;
uniform float strength = 0.0;
void fragment() {
	vec4 col = texture(TEXTURE, UV);
	float d = distance(UV / TEXTURE_PIXEL_SIZE, hole_px);
	float k = smoothstep(radius_px, radius_px + edge_px, d);  // 0=洞内 1=洞外
	float target = mix(hole_alpha, 1.0, k);
	COLOR = vec4(col.rgb, col.a * mix(1.0, target, strength));
}
"""
	# 每个精灵一份材质：空洞中心要按各自的贴图坐标换算（墙体和屋顶画布不同）
	#   半径 uniform 用的是“贴图像素”，按该精灵的缩放折算
	mats.clear()
	for s in sprites:
		var m := ShaderMaterial.new()
		m.shader = _hole_shader
		var sc := maxf(absf(s.scale.x), 0.0001)
		m.set_shader_parameter("radius_px", hole_radius / sc)
		m.set_shader_parameter("hole_alpha", fade_alpha)
		m.set_shader_parameter("strength", 0.0)
		m.set_shader_parameter("hole_px", Vector2(-99999.0, -99999.0))
		s.material = m
		mats.append(m)
	mat = mats[0]


func _process(delta: float) -> void:
	if mats.is_empty():
		return
	if not is_equal_approx(hole_strength, target_strength):
		hole_strength = lerpf(hole_strength, target_strength, minf(1.0, fade_speed * delta))
		for m in mats:
			m.set_shader_parameter("strength", hole_strength)
	# 空洞中心跟随角色（按各精灵自己的贴图坐标换算）
	#   中心抬到"身体中段"而不是脚点：角色 76px 高，以脚点为圆心只能护住小腿，
	#   头肩正好落在洞外 → 看着就是"人还在石头后面"。抬 36px 后半径 34 的洞
	#   从头顶到脚底都盖得住。
	for i in sprites.size():
		var s := sprites[i]
		mats[i].set_shader_parameter("hole_px",
			(last_player_pos + Vector2(0.0, -HOLE_LIFT) - s.global_position) / s.scale)


## 角色与建筑（实体基座）的前后层关系（动态 z 排序用）
## 宽建筑的 y-sort 单锚点会误盖站在其侧前方墙段的角色，需要按重叠列逐格判定：
##   1 = 角色在建筑前方（应画在建筑之上）→ z_index = 1
##  -1 = 角色在建筑后方（应画在建筑之下）→ z_index = -1
##   0 = 无屏幕重叠（交给默认 y-sort）
func player_layer(p_foot: Vector2) -> int:
	# ★ 门控换成"实心像素重叠"：包围矩形里有大片透明区（屋顶外的天空、瓦顶挑檐外的空地），
	#   只看矩形会让 8 格之外的房子把角色判成"在它后面"，把玩家 z_index 拉成 -1，
	#   于是人被站在身后的石头压住 —— 这正是"石头放一边就正常"的原因。
	if pixel_overlap(p_foot) <= 0.01:
		return 0
	var r := base_rect()
	# 用角色整个可见矩形判定重叠——单点判定会漏掉"躯干点已出包围盒、但手臂仍与山墙重叠"的情况
	var cr := char_rect(p_foot)
	if not cr.intersects(r):
		return 0
	# 角色等轴深度 = 屏幕 y / HH = gx + gy
	var p_depth := p_foot.y / HH
	var maxd := -1e9
	var covered := false
	for cell in cells:
		if open_set.has(cell):
			continue        # 站进廊子时这人是在房子"前面"，不能被廊下格判成后面
		var sx := float(cell.x - cell.y) * HW
		if cr.end.x < sx - HW or cr.position.x > sx + HW:
			continue
		covered = true
		maxd = maxf(maxd, float(cell.x + cell.y))
	if not covered:
		return 0
	# 严格深度判定：角色深度 > 覆盖列最大深度才算前景（贴墙角斜邻格正确地被墙角遮挡）
	if p_depth > maxd:
		return 1
	return -1

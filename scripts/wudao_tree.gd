extends Control
## 武道行迹节点树：底图保持原比例、放大顶满左侧；右侧是选中节点的属性说明框。
## 领悟点和「重修」都收在说明框顶部。只负责显示 + 转发点击，规则在 wudao.gd。

signal node_pressed(id: String)      # 只是选中，不再直接加点
signal allocate_pressed(id: String)  # 说明框里的「领悟」按钮
signal respec_pressed                # 说明框顶部的「重修」按钮：清当前派、退点、回六门

## 每派一张底图 + 一套调色板。新增派时两边都挂一条，_refresh_data 自动切换。
## 六派底图已齐；若某派没配底图则不画图，改用 pal["bg"] 铺纯色，节点区照样按整块算。
## 调色板字段：line 未亮连线 / line_on 已亮连线 / s,m,b 三档节点 /
## s_off,m_off,b_off 三档锁定色 / glyph 大节点符号（亮底）/ glyph_off 同左（暗底）/ accent 强调色 /
## veil 底图压暗罩（山派底图有亮米色山体，未点亮标签会糊在上面）与 veil_a 强度 / bg 无底图时的底色 /
## dim 未加点标签的专属色（缺省回落全局暖灰 COL_DIM）/ shadow 标签是否先垫一层黑暗影。
const BG_TEX := {
	"风": preload("res://assets/wudao_bg_wind.png"),
	"山": preload("res://assets/wudao_bg_mountain.png"),
	"火": preload("res://assets/wudao_bg_fire.png"),
	"林": preload("res://assets/wudao_bg_forest.png"),
	# 雷两张底图都留着：_solid 是实心金属徽标版（块面，压暗后 60~83），
	# 不加后缀的是只留轮廓线的版本（线 92 / 内部 40 / 底 25）。当前用实心版。
	"雷": preload("res://assets/wudao_bg_thunder_solid.png"),
	# 阴：用户给的弯月 C 形 + 自加的圆球，右下角「豆包AI生成」水印已裁；
	# 原符号亮度 161 会跟中节点 #a98fd0（L≈155）撞色，出图时压到 L≈70（底色 35）。
	"阴": preload("res://assets/wudao_bg_moon.png"),
}
const PALETTES := {
	# 风：底图实测主色 #202040 / #303060、亮部旋风 #606090，纯蓝紫族。
	# 原来的 s 中性白 + b 暖金 #e8c46a + 暖白描边 COL_TEXT 都是外族色，整派改到蓝紫族：
	# 三档只靠明度分层（小 冷白 / 中 天蓝 / 大 亮紫），锁定态 *_off 用带紫的蓝灰而不是中性灰
	# （中性灰压在紫底上会显脏）。ink 是该派的正文/描边色，缺省回落全局暖白 COL_TEXT。
	"风": {
		"line": Color("8fa8cf", 0.72), "line_on": Color("d0dcff", 0.95),
		"s": Color("dce4f8"), "m": Color("8fc0e8"), "b": Color("c8b8ff"),
		"s_off": Color("8a90b8"), "m_off": Color("5c6ea0"), "b_off": Color("7a6fa8"),
		"glyph": Color("1a1f3a"), "glyph_off": Color("c4d0ea"), "accent": Color("8ee8d8"),
		"ink": Color("d8e0ff"), "panel_edge": Color("3a4068"),
		"veil": Color("000000"), "veil_a": 0.0, "gap": 5.0, "bg": Color("202040"),
		"dim": Color("b9c3d4"), "shadow": true,
	},
	"山": {
		"line": Color("c9a878", 0.70), "line_on": Color("f0cf92", 0.95),
		"s": Color("efe6d2"), "m": Color("cf9a68"), "b": Color("e8c88a"),
		"s_off": Color("8e8577"), "m_off": Color("7d5a3c"), "b_off": Color("8a7245"),
		"glyph": Color("3a2c18"), "glyph_off": Color("dec195"), "accent": Color("dfa566"),
		"veil": Color("241c12"), "veil_a": 0.40, "gap": 7.0, "bg": Color("2a231a"),
		"dim": Color("d2c1a0"), "shadow": true,
	},
	# 火：底图还没出，先用提示词文档里定的深褐红铺底（docs/prompts_wudao_bg.md）
	"火": {
		"line": Color("d99a6a", 0.78), "line_on": Color("ffd08a", 0.95),
		"s": Color("f7e6d8"), "m": Color("f0a268"), "b": Color("ffcf8a"),
		"s_off": Color("9c887c"), "m_off": Color("8a5a42"), "b_off": Color("9c6d48"),
		"glyph": Color("3a1c10"), "glyph_off": Color("e8b58c"), "accent": Color("ff9160"),
		"veil": Color("140806"), "veil_a": 0.55, "gap": 6.0, "bg": Color("321411"),
		"dim": Color("deb69a"), "shadow": true,
	},
	# 林：底色取自底图实测 #1e2820；叶面本身偏亮（明度 ~140），压暗罩 0.48
	"林": {
		"line": Color("7d9a6a", 0.72), "line_on": Color("dbe8b0", 0.95),
		"s": Color("eef4e2"), "m": Color("a8c98a"), "b": Color("dfe08a"),
		"s_off": Color("79816f"), "m_off": Color("55634c"), "b_off": Color("6d6a45"),
		"glyph": Color("232c1c"), "glyph_off": Color("cfdcc0"), "accent": Color("cfe08a"),
		"veil": Color("0b120a"), "veil_a": 0.48, "gap": 6.0, "bg": Color("1e2820"),
		"dim": Color("c2cba8"), "shadow": true,
	},
	# 雷：底图 #191a1f。原图是金属质感的实心大白符号（亮 201、占画面 13%），直接当底图
	# 会盖过节点和标签；出图时已转成"只留轮廓线"（线 92 / 内部 40 / 底 25），这里不用再压暗。
	"雷": {
		"line": Color("8d98ad", 0.70), "line_on": Color("e8f0ff", 0.95),
		"s": Color("f2f5fa"), "m": Color("a8bcd8"), "b": Color("dfe6f2"),
		"s_off": Color("7c8291"), "m_off": Color("556072"), "b_off": Color("6a7280"),
		"glyph": Color("1c2230"), "glyph_off": Color("cdd6e4"), "accent": Color("dfe6f2"),
		"veil": Color("000000"), "veil_a": 0.0, "gap": 6.0, "bg": Color("191a1f"),
		"dim": Color("ccd4e4"), "shadow": true,
	},
	# 阴：弯月底图实测底色 (41,30,47)，符号压到 L≈70；三档同族只靠明度分层
	# （冷白紫 / 淡紫 / 亮紫），锁定态用带紫的暗灰，压在淡紫弧上才分得开。
	# 说明框的 ink / panel_edge 也跟派走，免得暖白暖褐压在紫底上发脏。
	"阴": {
		"line": Color("8e7ca8", 0.72), "line_on": Color("e0d0ff", 0.95),
		"s": Color("dcd4f0"), "m": Color("a98fd0"), "b": Color("c9a8ff"),
		"s_off": Color("7a708c"), "m_off": Color("5a4f74"), "b_off": Color("6e5c8c"),
		"glyph": Color("2a1e3a"), "glyph_off": Color("cdbce0"), "accent": Color("cba8ff"),
		"ink": Color("e4dcf5"), "panel_edge": Color("3a3048"),
		"veil": Color("000000"), "veil_a": 0.0, "gap": 6.0, "bg": Color("291e2f"),
		"dim": Color("bdb0d0"), "shadow": true,
	},
}

const MIN_DETAIL_W := 120.0             # 说明框最小宽度，底图再大也不能把它挤没
const ALLOC_H := 24.0                   # 「领悟」按钮高度
const COL_PANEL := Color("1e1c24", 0.86)
const COL_PANEL_EDGE := Color("4b4438")
const COL_BTN := Color("24211b")
const COL_BTN_HOVER := Color("4a4030")
const COL_TEXT := Color("ece2c8")
const COL_DIM := Color("9a9280")
const COL_WARN := Color("d98a7a")

var wudao
var path := ""
var selected_id := ""
var _nodes: Array = []
var _edges: Array = []
var _ridges: Array = []                 # 山体轮廓装饰线（不参与加点），按派取
var _bg: Texture2D
var pal: Dictionary = PALETTES["风"]
var _font: Font
var _respec_rect := Rect2()            # 说明框顶部的「重修」按钮
var _respec_hover := false
var _alloc_rect := Rect2()              # 说明框里的「领悟」按钮；空选中时为空矩形，不响应
var _alloc_hover := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = get_theme_default_font()
	_refresh_data()


func setup(w) -> void:
	wudao = w
	if w != null and not w.changed.is_connected(_refresh_data):
		w.changed.connect(_refresh_data)
	_refresh_data()


func set_path(p: String) -> void:
	if path == p:
		return
	path = p
	# 换派默认选中该派的起点（数据表第一个就是中心起点）；没数据的派留空
	var list: Array = []
	if wudao != null:
		list = wudao.nodes_for(p)
	selected_id = String(list[0]["id"]) if not list.is_empty() else ""
	_respec_hover = false
	_alloc_hover = false
	_alloc_rect = Rect2()
	_refresh_data()


## 外部指定选中节点（调试/截图用）；点节点仍走 _gui_input
func select_node(id: String) -> void:
	if id.is_empty() or selected_id == id:
		return
	selected_id = id
	_alloc_hover = false
	queue_redraw()


func _refresh_data() -> void:
	if wudao == null:
		_nodes = []
		_edges = []
		_ridges = []
	else:
		_nodes = wudao.nodes_for(path)
		_edges = wudao.edges_for(path)
		_ridges = wudao.ridges_for(path)
	# 底图与配色跟着派走；没配过底图的派（火等）图留空、只走调色板里的纯色底
	_bg = BG_TEX.get(path, null) as Texture2D
	pal = PALETTES.get(path, PALETTES["风"])
	if not _nodes.is_empty() and selected_id.is_empty():
		selected_id = String(_nodes[0]["id"])
	queue_redraw()


func _bg_rect() -> Rect2:
	# 等比例放大到顶满高度，右边的说明框跟着往右缩；说明框不够宽时才反过来压底图。
	# 没有底图的派（火还没出图）：节点区直接用整块可用宽度，不能让 rect 归零 ——
	# 归零会让所有节点叠在左上角。
	var max_w := maxf(40.0, size.x - MIN_DETAIL_W - 12.0)
	if _bg == null:
		# 没底图也按 1.05 的宽高比铺，跟有底图的派（风 1.075 / 山 1.067）差不多宽，
		# 切派时右侧说明框的位置就不会忽左忽右跳。
		return Rect2(0, 0, maxf(40.0, minf(max_w, maxf(1.0, size.y) * 1.05)), maxf(1.0, size.y))
	var tex_size := Vector2(_bg.get_width(), _bg.get_height())
	if tex_size.x <= 0 or tex_size.y <= 0 or size.y <= 0:
		return Rect2(Vector2.ZERO, Vector2.ZERO)
	var sc := minf(size.y / tex_size.y, max_w / tex_size.x)
	return Rect2(Vector2.ZERO, tex_size * sc)


func _radius(tier: String) -> float:
	# 大节点画符号要留出内径，13 才塞得下两笔；中/小不变
	return 13.0 if tier == "b" else (8.0 if tier == "m" else 6.0)


## 大节点圆内符号：只用 2~3 笔、按半径比例缩放，换半径/分辨率都不变形。
## speed 速度线（集气）、veil 开口环+点（闪避）、combo 上下背向弧（连击）、diamond 备用。
func _draw_glyph(kind: String, c: Vector2, r: float, col: Color) -> void:
	var w := 2.0
	match kind:
		"speed":
			draw_line(c + Vector2(-0.50 * r, -0.30 * r), c + Vector2(0.18 * r, -0.30 * r), col, w, true)
			draw_line(c + Vector2(-0.50 * r, 0.0), c + Vector2(0.44 * r, 0.0), col, w, true)
			draw_line(c + Vector2(-0.50 * r, 0.30 * r), c + Vector2(0.04 * r, 0.30 * r), col, w, true)
		"veil":
			draw_arc(c, 0.46 * r, deg_to_rad(40.0), deg_to_rad(320.0), 22, col, w, true)
			draw_circle(c + Vector2(-0.04 * r, 0.0), 0.11 * r, col)
		"combo":
			draw_arc(c, 0.40 * r, deg_to_rad(200.0), deg_to_rad(340.0), 12, col, w, true)
			draw_arc(c, 0.40 * r, deg_to_rad(20.0), deg_to_rad(160.0), 12, col, w, true)
		"diamond":
			draw_polyline(PackedVector2Array([
				c + Vector2(0.0, -0.5 * r), c + Vector2(0.5 * r, 0.0),
				c + Vector2(0.0, 0.5 * r), c + Vector2(-0.5 * r, 0.0),
				c + Vector2(0.0, -0.5 * r)]), col, w, true)
		# 山派：盾（免伤）、山峰（气血）、砖墙（防御）
		"shield":
			draw_polyline(PackedVector2Array([
				c + Vector2(0.0, -0.52 * r), c + Vector2(0.44 * r, -0.30 * r),
				c + Vector2(0.34 * r, 0.24 * r), c + Vector2(0.0, 0.54 * r),
				c + Vector2(-0.34 * r, 0.24 * r), c + Vector2(-0.44 * r, -0.30 * r),
				c + Vector2(0.0, -0.52 * r)]), col, w, true)
		"peak":
			draw_polyline(PackedVector2Array([
				c + Vector2(-0.52 * r, 0.34 * r), c + Vector2(-0.16 * r, -0.44 * r),
				c + Vector2(0.14 * r, 0.06 * r), c + Vector2(0.30 * r, -0.12 * r),
				c + Vector2(0.52 * r, 0.34 * r)]), col, w, true)
		"wall":
			draw_line(c + Vector2(-0.46 * r, -0.28 * r), c + Vector2(0.46 * r, -0.28 * r), col, w, true)
			draw_line(c + Vector2(-0.46 * r, 0.02 * r), c + Vector2(0.46 * r, 0.02 * r), col, w, true)
			draw_line(c + Vector2(-0.46 * r, 0.32 * r), c + Vector2(0.46 * r, 0.32 * r), col, w, true)
		# 火派：上行箭头（攻击）、火苗（会心伤害）、放射（溅射）
		"up":
			draw_line(c + Vector2(0.0, 0.46 * r), c + Vector2(0.0, -0.36 * r), col, w, true)
			draw_polyline(PackedVector2Array([
				c + Vector2(-0.30 * r, -0.10 * r), c + Vector2(0.0, -0.46 * r),
				c + Vector2(0.30 * r, -0.10 * r)]), col, w, true)
		"flame":
			# 单尖火舌（山峰是双尖，别让两个符号撞形）
			draw_polyline(PackedVector2Array([
				c + Vector2(-0.30 * r, 0.44 * r), c + Vector2(-0.20 * r, 0.08 * r),
				c + Vector2(0.0, -0.46 * r), c + Vector2(0.16 * r, 0.04 * r),
				c + Vector2(0.30 * r, 0.44 * r)]), col, w, true)
		"burst":
			draw_circle(c, 0.13 * r, col)
			for i in 6:
				var ang := TAU * float(i) / 6.0
				var dir := Vector2(cos(ang), sin(ang))
				draw_line(c + dir * 0.28 * r, c + dir * 0.48 * r, col, w, true)
		# 林派：嫩叶（恢复）、血滴（吸血）、回旋箭头（反伤）
		"leaf":
			draw_polyline(PackedVector2Array([
				c + Vector2(0.00, -0.50 * r), c + Vector2(0.19 * r, -0.26 * r),
				c + Vector2(0.30 * r, 0.00 * r), c + Vector2(0.26 * r, 0.22 * r),
				c + Vector2(0.10 * r, 0.38 * r), c + Vector2(0.00, 0.44 * r),
				c + Vector2(-0.10 * r, 0.38 * r), c + Vector2(-0.26 * r, 0.22 * r),
				c + Vector2(-0.30 * r, 0.00 * r), c + Vector2(-0.19 * r, -0.26 * r),
				c + Vector2(0.00, -0.50 * r)]), col, w, true)
			draw_line(c + Vector2(0.0, 0.42 * r), c + Vector2(0.0, -0.40 * r), col, w, true)
		"drop":
			draw_polyline(PackedVector2Array([
				c + Vector2(0.0, -0.50 * r), c + Vector2(0.30 * r, -0.06 * r),
				c + Vector2(0.26 * r, 0.24 * r), c + Vector2(0.0, 0.46 * r),
				c + Vector2(-0.26 * r, 0.24 * r), c + Vector2(-0.30 * r, -0.06 * r),
				c + Vector2(0.0, -0.50 * r)]), col, w, true)
		"rebound":
			draw_arc(c, 0.36 * r, deg_to_rad(-30.0), deg_to_rad(215.0), 20, col, w, true)
			var tip := c + Vector2(cos(deg_to_rad(215.0)), sin(deg_to_rad(215.0))) * 0.36 * r
			draw_line(tip, tip + Vector2(0.24 * r, -0.06 * r), col, w, true)
			draw_line(tip, tip + Vector2(0.04 * r, 0.22 * r), col, w, true)
		# 雷派：四角星（会心伤害）、闪电（增伤）
		"spark":
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0.00, -0.50 * r), c + Vector2(0.15 * r, -0.15 * r),
				c + Vector2(0.50 * r, 0.00 * r), c + Vector2(0.15 * r, 0.15 * r),
				c + Vector2(0.00, 0.50 * r), c + Vector2(-0.15 * r, 0.15 * r),
				c + Vector2(-0.50 * r, 0.00 * r), c + Vector2(-0.15 * r, -0.15 * r)]), col)
		"bolt":
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0.20 * r, -0.52 * r), c + Vector2(-0.32 * r, 0.10 * r),
				c + Vector2(-0.02 * r, 0.10 * r), c + Vector2(-0.20 * r, 0.52 * r),
				c + Vector2(0.32 * r, -0.10 * r), c + Vector2(0.02 * r, -0.10 * r)]), col)
		# 阴派：弯月抱球（真气）。C 形月牙开口朝右，圆心右侧一点小圆球。
		"moon":
			draw_arc(c, 0.44 * r, deg_to_rad(55.0), deg_to_rad(305.0), 20, col, w, true)
			draw_circle(c + Vector2(0.11 * r, 0.0), 0.11 * r, col)


func _node_pos(id: String, rect: Rect2) -> Vector2:
	for n in _nodes:
		if String(n["id"]) == id:
			var p: Vector2 = n["pos"]
			return rect.position + Vector2(p.x * rect.size.x, p.y * rect.size.y)
	return rect.position + rect.size * 0.5


## 贪心标签避让：大节点先挑位置；候选方位按"右左上下+四斜角"排，
## 逐个算「压节点圆 / 压已排标签 / 出界 / 偏离首选方位」的代价，取最小的。
func _layout_labels(rect: Rect2) -> Array:
	var out: Array = []
	if _font == null or _nodes.is_empty():
		return out
	var occupied: Array[Rect2] = []
	var mid := rect.position + rect.size * 0.5
	var order: Array = _nodes.duplicate()
	order.sort_custom(func(a, b):
		return _radius(String(a["tier"])) > _radius(String(b["tier"])))
	for n in order:
		var id := String(n["id"])
		var name := String(n["name"])
		var p := _node_pos(id, rect)
		var ts := _font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
		# 实际绘制宽度比 get_string_size 略胖 1~3px（字距 hinting），框宽补 3 才不贴边
		ts.x += 3.0
		# 每派一个基础间隙：山派名字多为 3~4 字，5 会让"泰山崩"这类贴到圆边
		var r := _radius(String(n["tier"])) + float(pal["gap"])
		var h := 12.0
		# 远近两档 × 八方位：近处挤不下时还有外一圈可退，避免只能压在圆上
		var candidates: Array = []
		for extra in [0.0, 10.0, 20.0]:
			var rr: float = r + float(extra)
			candidates.append(Vector2(rr, -h * 0.5))
			candidates.append(Vector2(-rr - ts.x, -h * 0.5))
			candidates.append(Vector2(-ts.x * 0.5, -rr - h))
			candidates.append(Vector2(-ts.x * 0.5, rr + 2))
			candidates.append(Vector2(rr, -rr - h))
			candidates.append(Vector2(-rr - ts.x, -rr - h))
			candidates.append(Vector2(rr, rr + 2))
			candidates.append(Vector2(-rr - ts.x, rr + 2))
		var best_pos: Vector2 = p + Vector2(candidates[0])
		var best_rect := Rect2(best_pos, Vector2(ts.x, h))
		var best_cost := 1e9
		# 首选"往外放"：偏离节点→中心方向的候选加代价，中心附近的标签才不会被夹在圆上
		var away := p - mid
		away = away.normalized() if away.length() > 1.0 else Vector2.RIGHT
		for i in candidates.size():
			var pos: Vector2 = p + Vector2(candidates[i])
			# 候选先收进底图边界，再算遮挡；越界不再是"只能压圆"的理由
			pos.x = clampf(pos.x, rect.position.x + 2.0, rect.end.x - ts.x - 2.0)
			pos.y = clampf(pos.y, rect.position.y + 2.0, rect.end.y - h - 2.0)
			var lr := Rect2(pos, Vector2(ts.x, h))
			var cost := float(i) * 1.0
			# 被边界 clamp 推出的候选会离圆很远，标签看起来"无人认领"，按超出量计代价
			var far := (pos - p).length() - r
			if far > 0.0:
				cost += far * 2.5
			var cv: Vector2 = Vector2(candidates[i])
			if cv.length() > 1.0:
				cost += (1.0 - (cv.normalized().dot(away) + 1.0) * 0.5) * 9.0
			for other in _nodes:
				var op := _node_pos(String(other["id"]), rect)
				if _rect_hits_circle(lr, op, _radius(String(other["tier"])) + float(pal["gap"])):
					cost += 200.0
			# 压在连线上同样难看（山派折返多，标签很容易横跨一条边），给个次级代价
			for e in _edges:
				var ea := _node_pos(String(e[0]), rect)
				var eb := _node_pos(String(e[1]), rect)
				if _seg_hits_rect(ea, eb, lr.grow(1.0)):
					cost += 70.0
			for occ in occupied:
				var inter := lr.intersection(occ)
				if inter.get_area() > 0.0:
					cost += inter.get_area() * 8.0
			if cost < best_cost:
				best_cost = cost
				best_pos = pos
				best_rect = lr
		occupied.append(best_rect)
		# pos 存的是基线位置：占用框按左上角算，绘制按基线画，两者差 0.8×行高
		out.append({"id": id, "name": name, "pos": best_pos + Vector2(0.0, h * 0.8)})
	return out


func _rect_hits_circle(r: Rect2, c: Vector2, radius: float) -> bool:
	var nx := clampf(c.x, r.position.x, r.end.x)
	var ny := clampf(c.y, r.position.y, r.end.y)
	return Vector2(nx, ny).distance_to(c) < radius


## 线段是否穿过（或落进）矩形：先看两端，再拿四条边做相交测试。
func _seg_hits_rect(a: Vector2, b: Vector2, r: Rect2) -> bool:
	if r.has_point(a) or r.has_point(b):
		return true
	var p1 := r.position
	var p2 := Vector2(r.end.x, r.position.y)
	var p3 := r.end
	var p4 := Vector2(r.position.x, r.end.y)
	if Geometry2D.segment_intersects_segment(a, b, p1, p2) != null:
		return true
	if Geometry2D.segment_intersects_segment(a, b, p2, p3) != null:
		return true
	if Geometry2D.segment_intersects_segment(a, b, p3, p4) != null:
		return true
	return Geometry2D.segment_intersects_segment(a, b, p4, p1) != null


func _draw() -> void:
	var rect := _bg_rect()
	# 先按调色板底色铺满整块，再贴底图：窄底图（林，宽高比 1.56）右侧才不会露一条竖向接缝
	if pal.has("bg") and size.x > 0 and size.y > 0:
		draw_rect(Rect2(Vector2.ZERO, size), pal["bg"], true)
	if _bg != null and rect.size.x > 0 and rect.size.y > 0:
		draw_texture_rect(_bg, rect, false)
		# 亮底图的派（山）压一层暗罩，未点亮的灰标签才读得出来
		var veil_a := float(pal["veil_a"])
		if veil_a > 0.0:
			var veil: Color = pal["veil"]
			draw_rect(rect, Color(veil.r, veil.g, veil.b, veil_a), true)
	elif rect.size.x > 0 and rect.size.y > 0:
		# 没底图的派：铺调色板里的纯色底，等底图出来直接换掉这一支
		draw_rect(rect, pal["bg"], true)
	if path.is_empty():
		_draw_text("尚未选择流派", Vector2(12, size.y * 0.5 - 8), 12, COL_DIM)
		return
	if _nodes.is_empty():
		_draw_text("「%s」派路线图制作中" % path, Vector2(12, size.y * 0.5 - 8), 12, COL_DIM)
		return
	if _font == null:
		return

	# 山体轮廓先铺在连线下面：暗一档，和真正的前置连线区分开
	for poly in _ridges:
		var pts := PackedVector2Array()
		for pt in poly:
			var v: Vector2 = pt
			pts.append(rect.position + Vector2(v.x * rect.size.x, v.y * rect.size.y))
		var rc: Color = pal["line"]
		draw_polyline(pts, Color(rc.r, rc.g, rc.b, rc.a * 0.45), 1.0, true)

	for e in _edges:
		var a_id := String(e[0])
		var b_id := String(e[1])
		var a := _node_pos(a_id, rect)
		var b := _node_pos(b_id, rect)
		var lit: bool = wudao != null and int(wudao.level(a_id)) > 0 and int(wudao.level(b_id)) > 0
		draw_line(a, b, pal["line_on"] if lit else pal["line"], 1.0)

	# 标签位置先算好再画：避开所有节点圆和已排标签，避免放大底图后文字糊成一团
	for lab in _layout_labels(rect):
		var id := String(lab["id"])
		var lv: int = int(wudao.level(id)) if wudao != null else 0
		var name_color: Color = pal.get("ink", COL_TEXT) if lv > 0 or wudao.can_allocate(id) else pal.get("dim", COL_DIM)
		# 叶面是有纹理的底图，字压在叶脉上会糊，先垫一层暗影（只有标了 shadow 的派才画）
		if bool(pal.get("shadow", false)):
			draw_string(_font, lab["pos"] + Vector2(1.0, 1.0), String(lab["name"]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.0, 0.0, 0.0, 0.55))
		draw_string(_font, lab["pos"], String(lab["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, name_color)

	for n in _nodes:
		var id := String(n["id"])
		var tier := String(n["tier"])
		var p := _node_pos(id, rect)
		var r := _radius(tier)
		var lv: int = int(wudao.level(id)) if wudao != null else 0
		var fill: Color = pal["b"] if tier == "b" else (pal["m"] if tier == "m" else pal["s"])
		var is_off: bool = lv <= 0 and not wudao.can_allocate(id)
		if is_off:
			fill = pal["b_off"] if tier == "b" else (pal["m_off"] if tier == "m" else pal["s_off"])
		draw_circle(p, r, fill)
		draw_arc(p, r, 0.0, TAU, 20, pal.get("ink", COL_TEXT), 1.0)
		if tier == "b":
			draw_arc(p, r + 2.0, 0.0, TAU, 24, pal.get("ink", COL_TEXT), 1.0)
			# 大节点圆内的极简符号；锁定时换米色，免得深棕在暗底圆上糊成一片
			var glyph := String(n.get("glyph", ""))
			var gcol: Color = pal["glyph_off"] if is_off else pal["glyph"]
			_draw_glyph(glyph, p, r, gcol)
		# 等级不画在节点上（数字太小、糊在圆里），看右侧说明框的「当前/上限」
		if id == selected_id:
			draw_arc(p, r + 4.0, 0.0, TAU, 28, pal["accent"], 2.0)

	_draw_detail(rect)


func _draw_detail(rect: Rect2) -> void:
	var x := rect.size.x + 8.0
	var w := maxf(100.0, size.x - x - 4.0)
	var panel := Rect2(x, 0, w, size.y)
	draw_rect(panel, COL_PANEL, true)
	draw_rect(panel, pal.get("panel_edge", COL_PANEL_EDGE), false, 1.0)

	# 框内上边一行：左边领悟点，右边「重修」小按钮。
	# 有已点节点时用 accent 描边提示「有得退」；没有时灰着，但点下去仍退回六门（退 0 点），
	# 免得玩家点了没反应、又找不到回六门的入口。
	var refund := int(wudao.respec_refund()) if wudao != null else 0
	var bw := 56.0
	_respec_rect = Rect2(x + w - bw - 5.0, 6.0, bw, 19.0)
	draw_rect(_respec_rect, COL_BTN_HOVER if _respec_hover else COL_BTN, true)
	draw_rect(_respec_rect, pal["accent"] if refund > 0 else pal.get("panel_edge", COL_PANEL_EDGE), false, 1.0)
	if _font != null:
		var bt := "重修"
		var bs := _font.get_string_size(bt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
		draw_string(_font, Vector2(_respec_rect.position.x + (bw - bs.x) * 0.5,
			_respec_rect.position.y + 13), bt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
			pal["accent"] if refund > 0 else pal.get("dim", COL_DIM))
	_draw_text("领悟点 %d" % (wudao.points if wudao != null else 0), Vector2(x + 5, 19), 10, pal["accent"])

	var y := 33.0
	draw_line(Vector2(x + 4, y), Vector2(x + w - 4, y), pal.get("panel_edge", COL_PANEL_EDGE), 1.0)
	var inner_w := w - 10.0

	if selected_id.is_empty() or wudao == null:
		_alloc_rect = Rect2()
		_draw_wrapped("点击节点查看详情", x + 5, y + 20.0, inner_w, 10, COL_DIM)
		return
	var def: Dictionary = wudao.node_def(selected_id)
	if def.is_empty():
		_alloc_rect = Rect2()
		_draw_wrapped("点击节点查看详情", x + 5, y + 20.0, inner_w, 10, COL_DIM)
		return

	var lv: int = int(wudao.level(selected_id))
	var max_lv := int(def["max"])

	# 名字与上边空一行，等级同理排在同一行右端，颜色和「效果」一致
	y += 22.0
	_draw_text(String(def["name"]), Vector2(x + 5, y), 13, pal["accent"])
	var lv_text := "%d/%d" % [lv, max_lv]
	var lv_w := _font.get_string_size(lv_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	_draw_text(lv_text, Vector2(x + w - 5 - lv_w, y - 1), 10, pal.get("ink", COL_TEXT))
	y += 20.0

	# 效果
	y = _draw_wrapped("效果：%s" % String(def.get("desc", "")), x + 5, y, inner_w, 10, pal.get("ink", COL_TEXT))

	# 前置节点（只列名字，不加等级/状态后缀）
	var pre: Array = def["prereq"]
	if pre.is_empty():
		y = _draw_wrapped("前置：无", x + 5, y, inner_w, 9, pal.get("dim", COL_DIM))
	else:
		var names: Array[String] = []
		for p in pre:
			names.append(String(p))
		y = _draw_wrapped("前置：%s" % "、".join(names), x + 5, y, inner_w, 9, pal.get("dim", COL_DIM))

	# 「领悟」按钮 + 按钮下方一行消耗点数（不可加点时换成原因）
	var reason := String(wudao.allocate_block_reason(selected_id))
	var ok := reason.is_empty()
	y += 8.0
	_alloc_rect = Rect2(x + 5, y, inner_w, ALLOC_H)
	draw_rect(_alloc_rect, COL_BTN_HOVER if (ok and _alloc_hover) else COL_BTN, true)
	draw_rect(_alloc_rect, pal["accent"] if ok else pal.get("panel_edge", COL_PANEL_EDGE), false, 1.0)
	var bt := "领悟"
	var bs := _font.get_string_size(bt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	_draw_text(bt, Vector2(_alloc_rect.position.x + (inner_w - bs.x) * 0.5,
		_alloc_rect.position.y + 17.0), 11, pal["accent"] if ok else pal.get("dim", COL_DIM))
	y += ALLOC_H + 13.0   # baseline 要再往下让出字高，否则小字会压在按钮底边上
	if ok:
		_draw_wrapped("本次消耗 %d 点" % int(def["cost"]), x + 5, y, inner_w, 8, pal.get("dim", COL_DIM))
	else:
		_draw_wrapped(reason, x + 5, y, inner_w, 8, COL_WARN)


## 说明框窄，按字宽自动换行，避免文字画出框外。
func _draw_wrapped(text: String, x: float, y: float, max_w: float, font_size: int, color: Color) -> float:
	if _font == null:
		return y
	var line := ""
	for ch in text:
		var test := line + String(ch)
		if _font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_w and not line.is_empty():
			_draw_text(line, Vector2(x, y), font_size, color)
			y += font_size + 6
			line = String(ch)
		else:
			line = test
	if not line.is_empty():
		_draw_text(line, Vector2(x, y), font_size, color)
		y += font_size + 6
	return y


func _draw_text(text: String, pos: Vector2, font_size: int, color: Color) -> void:
	if _font == null:
		return
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var respec_h := _respec_rect.has_point(event.position)
		var alloc_h := _alloc_rect.get_area() > 0.0 and _alloc_rect.has_point(event.position)
		if respec_h != _respec_hover or alloc_h != _alloc_hover:
			_respec_hover = respec_h
			_alloc_hover = alloc_h
			queue_redraw()
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
		return
	if not path.is_empty() and _respec_rect.has_point(mb.position):
		respec_pressed.emit()
		accept_event()
		return
	# 「领悟」按钮优先于节点：点在按钮上只加点，不改选中
	if _alloc_rect.get_area() > 0.0 and _alloc_rect.has_point(mb.position):
		allocate_pressed.emit(selected_id)
		accept_event()
		return
	# 按数据走而不是按派名白名单：哪天加了火/林/雷/阴，这里不用再改
	if _nodes.is_empty() or wudao == null:
		return
	var rect := _bg_rect()
	var best := ""
	var best_dist := 1e9
	for n in _nodes:
		var id := String(n["id"])
		var p := _node_pos(id, rect)
		var d := mb.position.distance_to(p)
		if d <= _radius(String(n["tier"])) + 6.0 and d < best_dist:
			best_dist = d
			best = id
	if not best.is_empty():
		# 只选中，不再直接加点；加点走说明框里的「领悟」按钮
		selected_id = best
		queue_redraw()
		node_pressed.emit(best)
		accept_event()

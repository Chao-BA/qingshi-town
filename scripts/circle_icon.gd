extends Control
## 武学页的圆形图标：用 _draw 画"暗底 + 细环"，中间贴武学技能图标（assets/icons_skill/）。
## 2026-11-28：四门武学有了 32×32 技能图标，texture 设上就叠在暗底圆上；
## 没设 texture 时保持原来的空圈（画"＋"）。
## 画序很重要：暗底 → 内圈虚线 → 图标 → 外环 → ＋。外环最后画，
## 否则图标的近黑描边会盖住环、圆边看着发毛；内圈虚线在图标之前画，不然会横穿图标。
## 不声明 class_name，用 preload 实例化（避全局类缓存坑）。

var texture: Texture2D = null
var ring_color := Color("6b6352")
var fill_color := Color("14130f")
var plus_color := Color("d8bb78")   # 空槽中间的"＋"颜色；设成透明就不画

var _radius := 0.0


func _ready() -> void:
	# 图标是 32×32 像素图 1:1 直贴，必须 NEAREST，否则面板坐标落在半点上就糊（全库同规矩）
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)


func _draw() -> void:
	var c := size / 2.0
	_radius = minf(size.x, size.y) / 2.0 - 2.0
	if _radius <= 0:
		return
	# 暗底恒画：图标是深的土色，没有这块暗底就贴在木纹面板上，看着发脏
	draw_circle(c, _radius, fill_color)
	# 内圈虚线感（0.5 不透明度的同心圆）：只在空槽画。
	# 有图标时必须跳过——实测它会横穿拳头/草鞋的底部，像一道脏线。
	if texture == null:
		draw_arc(c, _radius * 0.78, 0, TAU, 48, Color(ring_color.r, ring_color.g, ring_color.b, 0.5), 1.0)
	# 有图标就 1:1 居中贴（不做缩放：32×32 非整数倍放大就糊，这是全库统一的铁律）
	if texture != null:
		draw_texture_rect(texture, Rect2(c - texture.get_size() / 2.0, texture.get_size()), false)
	# 外环最后画，压在图标描边外面，圆边才干净
	draw_arc(c, _radius, 0, TAU, 48, ring_color, 1.0)
	# 空槽的"＋"（有图标就不画）
	if texture == null and plus_color.a > 0:
		var arm := _radius * 0.42
		var w := 2.0
		draw_line(c + Vector2(-arm, 0), c + Vector2(arm, 0), plus_color, w, true)
		draw_line(c + Vector2(0, -arm), c + Vector2(0, arm), plus_color, w, true)

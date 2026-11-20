extends SceneTree
func _init() -> void:
	var t: Texture2D = load("res://assets/tiles_ground.png")
	if t == null:
		print("NULL")
		quit(1); return
	var im: Image = t.get_image()
	im.convert(Image.FORMAT_RGBA8)
	print("size=", im.get_width(), "x", im.get_height())
	# 取草地中央与几个点，打印色值
	for p in [Vector2i(32,16), Vector2i(20,14), Vector2i(42,18)]:
		var c := im.get_pixel(p.x, p.y)
		print(p, " = #%02x%02x%02x" % [int(c.r*255), int(c.g*255), int(c.b*255)])
	# 统计前 6 格里两档圆点颜色像素数
	var cols := [Color("5f8f42"), Color("547f39")]
	for i in range(6):
		var n := 0
		for y in range(32):
			for x in range(64):
				var c := im.get_pixel(i*64+x, y)
				for k in cols:
					if abs(c.r-k.r)<0.01 and abs(c.g-k.g)<0.01 and abs(c.b-k.b)<0.01: n += 1
		print("grass ", i, " dots=", n)
	quit(0)

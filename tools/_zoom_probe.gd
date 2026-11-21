extends SceneTree
## 一次性验收：全景模式能不能"看着整张图照常走路"、滚轮/键位能不能调缩放。
## 用法：Godot --path . --script res://tools/_zoom_probe.gd
## 打印 [zoom] 行 + 存 render/_zoom_probe.png（全景 + 走两步之后）

var game

func _key(code: int, pressed: bool = true) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _wheel(up: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	ev.pressed = true
	ev.position = Vector2(320, 200)
	Input.parse_input_event(ev)


func _state(tag: String) -> void:
	print("[probe] ", tag,
		" overview=", game.overview,
		" cam.zoom=", "%.3f" % game.cam.zoom.x,
		" play_zoom=", "%.3f" % game.play_zoom,
		" 格=", game.px, ",", game.py)


func _init() -> void:
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 30:
		await process_frame
	_state("初始")

	_key(KEY_TAB)
	for i in 6:
		await process_frame
	_state("按 Tab 之后")

	# 全景里按 W 走一格，看是否被踢回跟随
	var before := Vector2i(game.px, game.py)
	_key(KEY_W, true)
	for i in 40:
		await process_frame
	_key(KEY_W, false)
	for i in 20:
		await process_frame
	_state("全景里按 W 之后（起点 %s → 现在）" % before)
	print("[probe] 全景未被踢出=", game.overview, "  位置变了=", before != Vector2i(game.px, game.py))

	var img := root.get_texture().get_image()
	if img != null:
		img.save_png("res://render/_zoom_probe.png")
		print("[probe] 截图 ", img.get_width(), "x", img.get_height())

	# 滚轮拉近：应该自动退出全景并落到某个档位
	_wheel(true)
	for i in 6:
		await process_frame
	_state("滚轮上一档")
	_wheel(false)
	for i in 6:
		await process_frame
	_state("滚轮下一档")
	quit()

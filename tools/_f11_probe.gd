extends SceneTree
## 一次性诊断：加载 main.tscn，注入 F11，打印窗口模式/缩放，并存一张全屏后的截图。
## 用法：Godot --path . --script res://tools/_f11_probe.gd

func _init() -> void:
	var scn: PackedScene = load("res://main.tscn")
	var game := scn.instantiate()
	root.add_child(game)
	for i in 30:
		await process_frame
	print("[f11] 前 mode=", DisplayServer.window_get_mode(),
		" 缩放=", root.get_final_transform().get_scale().x,
		" 可见区=", root.get_visible_rect().size)
	var ev := InputEventKey.new()
	ev.keycode = KEY_F11
	ev.physical_keycode = KEY_F11
	ev.pressed = true
	Input.parse_input_event(ev)
	for i in 20:
		await process_frame
	print("[f11] 后 mode=", DisplayServer.window_get_mode(),
		" 缩放=", root.get_final_transform().get_scale().x,
		" 可见区=", root.get_visible_rect().size)
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png("res://render/_f11_fullscreen.png")
		print("[f11] 截图 ", img.get_width(), "x", img.get_height())
	quit()

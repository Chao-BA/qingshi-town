extends SceneTree
## 一次性诊断脚本：打印屏幕 / 窗口 / 视口 / 拉伸变换，窗口态与全屏态各一次。
## 用法：Godot --path . --script res://tools/_win_probe.gd

func _init() -> void:
	var scr := DisplayServer.screen_get_size()
	print("[probe] screen=", scr, "  usable=", DisplayServer.screen_get_usable_rect())
	print("[probe] window=", DisplayServer.window_get_size(),
		"  mode=", DisplayServer.window_get_mode())
	await process_frame
	await process_frame
	_report("窗口态")
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	for i in 6:
		await process_frame
	print("[probe] --- 切全屏后 ---")
	print("[probe] window=", DisplayServer.window_get_size(),
		"  mode=", DisplayServer.window_get_mode())
	_report("全屏态")
	quit()


func _report(tag: String) -> void:
	var r := root
	var vis := r.get_visible_rect().size
	var ft := r.get_final_transform()
	print("[probe] ", tag, " 可见区=%.1fx%.1f" % [vis.x, vis.y],
		"  最终缩放=%.3f" % ft.get_scale().x,
		"  视口像素=%d" % DisplayServer.window_get_size().x)

extends SceneTree
## 用磁盘上的 level_editor.tscn 重新导出 layout.json（等同在编辑器里勾"导出布局"）。
## 用法：Godot --path . --script res://tools/_regen_layout.gd
func _initialize() -> void:
	call_deferred("_run")

func _scene_path() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scene="):
			return a.substr(8)
	return "res://scenes/editor/level_editor.tscn"

func _run() -> void:
	var path := _scene_path()
	var ps: PackedScene = load(path)
	if ps == null:
		push_error("无法加载场景 " + path)
		quit(1)
		return
	var n: Node2D = ps.instantiate()
	root.add_child(n)
	await process_frame
	await process_frame
	print("[regen] 场景 ", path, " → layout_path=", n.get("layout_path"))
	n.call("do_export")
	await process_frame
	quit()

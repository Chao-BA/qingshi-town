extends SceneTree
## 用磁盘上的 level_editor.tscn 重新导出 layout.json（等同在编辑器里勾"导出布局"）。
## 用法：Godot --path . --script res://tools/_regen_layout.gd
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ps: PackedScene = load("res://scenes/editor/level_editor.tscn")
	var n: Node2D = ps.instantiate()
	root.add_child(n)
	await process_frame
	await process_frame
	n.call("do_export")
	await process_frame
	quit()

extends SceneTree
## 把 level_editor.tscn 里每个物件的精灵世界坐标导成 JSON（含归一化平移），
## 供 tools/_check_align.js 与游戏侧 [GAME] 输出逐项对账。
## 用法：Godot --path . --script res://tools/_dump_editor.gd -- --scene=res://scenes/editor/level_editor_v2.tscn --layout=res://assets/layout_v2.json

const HW := 32.0
const HH := 16.0


func _initialize() -> void:
	call_deferred("_run")


func _arg(key: String, def: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + key + "="):
			return a.substr(key.length() + 3)
	return def


func _run() -> void:
	var ps: PackedScene = load(_arg("scene", "res://scenes/editor/level_editor.tscn"))
	var n: Node2D = ps.instantiate()
	root.add_child(n)
	await process_frame
	await process_frame

	var props: Node2D = n.get_node_or_null("Props")
	if props == null:
		print("[ED] []")
		quit()
		return
	props.y_sort_enabled = true

	# 归一化平移：与 do_export 一致（layout 里的 ox/oy）
	var min_x := 0
	var min_y := 0
	var txt := FileAccess.get_file_as_string(_arg("layout", "res://assets/layout.json"))
	var d: Variant = JSON.parse_string(txt)
	if d is Dictionary and d.has("ox"):
		min_x = int(d["ox"])
		min_y = int(d["oy"])
	var delta := Vector2(float(min_y - min_x) * HW, -float(min_x + min_y) * HH)

	var out: Array = []
	for c in props.get_children():
		if not (c is Node2D):
			continue
		var sp: Sprite2D = c.get_node_or_null("Sprite")
		if sp == null:
			continue
		var p2 := c as Node2D
		# 与 level_editor.gd::_prop_anchor 同口径：按精灵落点反推格
		var pn := String(c.get_meta("proto_name", c.name))
		var multi := false
		var mox := 0.0
		var moy := 0.0
		var base_yoff := 0.0
		var d0: Variant = n.call("_find_default", pn)
		if d0 != null:
			multi = bool(d0.get("multi", false))
			mox = float(d0.get("mox", 0.0))
			moy = float(d0.get("moy", 0.0))
			base_yoff = float(d0.get("yOff", 0.0))
		var lx := p2.position.x + sp.position.x + mox * sp.scale.x
		var ly := p2.position.y + sp.position.y + moy * sp.scale.y
		var fy := ly - (HH if multi else 0.0) - base_yoff
		var gx := int(round((lx / HW + fy / HH) / 2.0)) - min_x
		var gy := int(round((fy / HH - lx / HW) / 2.0)) - min_y
		var gp: Vector2 = sp.global_position + delta
		out.append({
			"name": pn,
			"grid": [gx, gy],
			"sprite": [gp.x, gp.y],
			"scale": [sp.scale.x, sp.scale.y],
		})
	print("[ED] ", JSON.stringify(out))
	quit()

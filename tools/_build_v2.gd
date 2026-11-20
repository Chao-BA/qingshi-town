extends SceneTree
## 给 level_editor_v2.tscn 铺新地表，并用 Godot 自己编码二进制存回 tscn，
## 最后导一次 layout_v2.json。
## 用法：Godot --headless --path . --script res://tools/_build_v2.gd

const SCENE := "res://scenes/editor/level_editor_v2.tscn"
const W := 26
const H := 20
# 工坊民居的锚点格（footprint 最南格）。房前院子按它相对铺，房子挪了院子跟着走。
const HX := 19
const HY := 8


func _initialize() -> void:
	call_deferred("_run")


## 与 tools/_make_v2_tscn.py 的 ground() 保持一致
func _char_at(gx: int, gy: int) -> String:
	if gx >= HX - 4 and gx <= HX + 1 and gy >= HY and gy <= HY + 1:
		return "l"
	if gx >= HX - 2 and gx <= HX - 1 and gy == HY + 2:
		return "l"
	if gx >= 3 and gx <= 23 and (gy == 11 or gy == 12):
		return "m"
	if gx >= 3 and gx <= 23 and (gy == 10 or gy == 13):
		return "p"
	var h := ((gx * 73856093) ^ (gy * 19349663)) & 0xffffffff
	if h % 5 == 0:
		return "w"
	return "g"


func _atlas_of(ch: String, gx: int, gy: int) -> Vector2i:
	match ch:
		"w":
			return Vector2i(4 + ((gx + gy) % 2), 1)
		"p":
			return Vector2i((gx + gy) % 2, 1)
		"l":
			return Vector2i(2 + ((gx * 2 + gy) % 2), 2)
		"m":
			return Vector2i(6 + (gx % 2), 0)
		_:
			return Vector2i((gx * 3 + gy * 5) % 6, 0)


func _run() -> void:
	var ps: PackedScene = load(SCENE)
	if ps == null:
		push_error("无法加载 " + SCENE)
		quit(1)
		return
	var scene: Node2D = ps.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var tiles: TileMapLayer = scene.get_node_or_null("GroundTiles")
	if tiles == null:
		push_error("找不到 GroundTiles")
		quit(1)
		return

	# _ready 可能已经铺了内置默认地图（48×48），先清干净再铺 v2 的
	tiles.clear()
	for gy in H:
		for gx in W:
			tiles.set_cell(Vector2i(gx, gy), 0, _atlas_of(_char_at(gx, gy), gx, gy))

	var used := tiles.get_used_rect()
	print("[v2] 已铺 ", tiles.get_used_cells().size(), " 格，used_rect=", used)

	# 存回场景（二进制由引擎编码）
	var packed := PackedScene.new()
	var err := packed.pack(scene)
	if err != OK:
		push_error("pack 失败 " + str(err))
		quit(1)
		return
	err = ResourceSaver.save(packed, SCENE)
	print("[v2] 场景已保存 err=", err)

	# 导布局
	scene.call("do_export")
	await process_frame
	quit()

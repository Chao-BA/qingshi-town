extends SceneTree
## 一次性校验：good7 那批物品的 PNG 是否真被 Godot 导入、且 ItemDB.icon() 拿得到。
## 木头用的是老 id `wood`（用户定"木头替换木材"），所以这里查 wood 而不是 wood_log。
## 跑法：godot --headless --path . --script tools/_check_good7_icons.gd

func _init() -> void:
	var ids := [
		"wood", "twig_branch", "raw_stone", "pine_wood", "brick",
		"iron_ore", "copper_ore", "spirit_stone", "whetstone",
		"gray_wolf_pelt", "wolf_fang", "wolf_bone",
		"bandit_coat", "bandit_pants", "long_whip", "white_jade",
	]
	var bad := 0
	for id in ids:
		var path := "res://assets/icons/%s.png" % id
		var exists := ResourceLoader.exists(path)
		var tex: Texture2D = ItemDB.icon(id) if ItemDB.has_item(id) else null
		var sz := Vector2i(-1, -1)
		if tex != null:
			sz = Vector2i(tex.get_width(), tex.get_height())
		var ok := exists and tex != null and sz == Vector2i(32, 32)
		if not ok:
			bad += 1
		print("%-14s %s exists=%s tex=%s size=%s" % [
			id, "OK " if ok else "BAD", exists, tex != null, sz])
	print("CHECK fails=", bad)
	quit(1 if bad > 0 else 0)

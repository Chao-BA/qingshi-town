extends SceneTree

## 导出包验证：从导出的 .pck 启动（--main-pack），确认 data/*.json 被打进包、
## 且九个 db 脚本在「导出环境」下都能从 JSON 正常加载。
## 用法：godot --headless --main-pack <pck> --script res://tools/verify_export_pack.gd

const FILES := [
	"res://data/items.json", "res://data/martials.json", "res://data/npcs.json",
	"res://data/enemies.json", "res://data/talents.json", "res://data/item_stats.json",
	"res://data/craft.json", "res://data/quality.json", "res://data/shops.json",
]

func _initialize() -> void:
	var fails := 0
	for path in FILES:
		var ok := FileAccess.file_exists(path)
		var size := FileAccess.get_file_as_string(path).length() if ok else 0
		print("PACKCHECK file %s exists=%s bytes=%d" % [path, ok, size])
		if not ok or size == 0:
			fails += 1

	# 抽查各表加载器在导出环境是否读到真实数据（不是回退空表）
	var checks := {
		"item": preload("res://scripts/item_db.gd").ITEMS.size(),
		"martial": preload("res://scripts/martial.gd").MARTIALS.size(),
		"npc": preload("res://scripts/relationship.gd").DEFS.size(),
		"enemy": preload("res://scripts/enemy_db.gd").DEFS.size(),
		"talent": preload("res://scripts/talent_db.gd").TALENTS.size(),
		"item_stats": preload("res://scripts/item_stats.gd").STATS.size(),
		"recipe": preload("res://scripts/craft_db.gd").RECIPE_LIST.size(),
		"quality": preload("res://scripts/quality_db.gd").ITEM_QUALITY.size(),
		"shop": preload("res://scripts/shop_db.gd").SHOPS.size(),
	}
	print("PACKCHECK loaded sizes=", checks)
	var expect := {"item": 115, "martial": 9, "npc": 5, "enemy": 6, "talent": 72,
		"item_stats": 62, "recipe": 2, "quality": 39, "shop": 3}
	for k in expect.keys():
		if int(checks.get(k, 0)) != int(expect[k]):
			print("PACKCHECK FAIL %s got=%s want=%s" % [k, checks.get(k, 0), expect[k]])
			fails += 1
	print("PACKCHECK fails=%d" % fails)
	quit(1 if fails > 0 else 0)

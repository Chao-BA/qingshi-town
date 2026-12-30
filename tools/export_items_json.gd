extends SceneTree
## 从 ItemDB.ITEMS 原样导出完整数据表到 data/items.json。
## 只在迁移时手动跑一次；之后数据以 JSON 为准，本脚本留作"从备份表重新导出"的工具。
##   godot --headless --path . --script tools/export_items_json.gd

const OUT := "res://data/items.json"

func _initialize() -> void:
	# 迁移前 ITEMS 还是 const 旧表；切换后如需从备份表重导，改成 ItemDB.LEGACY_ITEMS。
	var data: Dictionary = ItemDB.ITEMS
	var text := JSON.stringify(data, "  ", false)
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	if f == null:
		print("EXPORT FAIL: 打不开 ", OUT, " err=", FileAccess.get_open_error())
		quit(1)
		return
	f.store_string(text)
	f.close()
	print("EXPORT OK: ", data.size(), " 件物品 → ", OUT, " (", text.length(), " 字符)")
	quit()

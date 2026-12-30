extends SceneTree
## 迁移期一次性工具：从 martial.MARTIALS / relationship.DEFS 原样导出到
## data/martials.json 与 data/npcs.json。切换后若要从备份表重导，
## 把下面的 MARTIALS / DEFS 改成 LEGACY_MARTIALS / LEGACY_DEFS。
##   godot --headless --path . --script tools/export_martial_npc_json.gd

const MARTIAL_SCRIPT := preload("res://scripts/martial.gd")
const RELATIONSHIP_SCRIPT := preload("res://scripts/relationship.gd")

const MARTIAL_OUT := "res://data/martials.json"
const NPC_OUT := "res://data/npcs.json"

func _initialize() -> void:
	var fails := 0
	fails += _dump(MARTIAL_SCRIPT.MARTIALS, MARTIAL_OUT, "武学")
	fails += _dump(RELATIONSHIP_SCRIPT.DEFS, NPC_OUT, "NPC")
	quit(1 if fails > 0 else 0)

func _dump(data: Dictionary, path: String, label: String) -> int:
	var text := JSON.stringify(data, "  ", false)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("EXPORT FAIL: 打不开 ", path, " err=", FileAccess.get_open_error())
		return 1
	f.store_string(text)
	f.close()
	print("EXPORT OK: ", label, " ", data.size(), " 条 → ", path, " (", text.length(), " 字符)")
	return 0

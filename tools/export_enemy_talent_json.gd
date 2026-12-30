extends SceneTree
## 迁移期一次性工具：从 enemy_db / talent_db 原样导出数据表到 JSON。
## 切换后若要从备份表重导，把 ENEMY_DB.* / TALENT_DB.TALENTS 改成对应的 LEGACY_*。
##   godot --headless --path . --script tools/export_enemy_talent_json.gd

const ENEMY_DB := preload("res://scripts/enemy_db.gd")
const TALENT_DB := preload("res://scripts/talent_db.gd")

const ENEMY_OUT := "res://data/enemies.json"
const TALENT_OUT := "res://data/talents.json"

func _initialize() -> void:
	var fails := 0
	# 敌人：四张表打包成一个文件，顶层键对应原常量名
	var enemy_payload := {
		"DEFS": ENEMY_DB.DEFS,
		"SKILLS": ENEMY_DB.SKILLS,
		"ENCOUNTERS": ENEMY_DB.ENCOUNTERS,
		"DUNGEONS": ENEMY_DB.DUNGEONS,
	}
	fails += _dump(enemy_payload, ENEMY_OUT, "敌人(4表)")
	fails += _dump(TALENT_DB.TALENTS, TALENT_OUT, "天赋")
	quit(1 if fails > 0 else 0)

func _dump(data: Dictionary, path: String, label: String) -> int:
	var text := JSON.stringify(data, "  ", false)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("EXPORT FAIL: 打不开 ", path, " err=", FileAccess.get_open_error())
		return 1
	f.store_string(text)
	f.close()
	print("EXPORT OK: ", label, " ", data.size(), " 顶层项 → ", path, " (", text.length(), " 字符)")
	return 0

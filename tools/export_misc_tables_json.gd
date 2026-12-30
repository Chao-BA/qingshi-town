extends SceneTree

## 一次性导出 item_stats / craft / quality / shops 四张表到 data/*.json。
## 必须在四个脚本仍是 const 表时运行（切换后若要重导，改读 LEGACY_*）。

const IS := preload("res://scripts/item_stats.gd")
const CD := preload("res://scripts/craft_db.gd")
const QD := preload("res://scripts/quality_db.gd")
const SD := preload("res://scripts/shop_db.gd")

func _initialize() -> void:
	_dump("res://data/item_stats.json", {"STATS": IS.STATS})
	_dump("res://data/craft.json", {
		"FAMILY_IDS": CD.FAMILY_IDS,
		"FAMILY_LABEL": CD.FAMILY_LABEL,
		"RECIPE_LIST": CD.RECIPE_LIST,
	})
	_dump("res://data/quality.json", {
		"ITEM_QUALITY": QD.ITEM_QUALITY,
		"BOOK_TIERS_MAP": QD.BOOK_TIERS_MAP,
	})
	_dump("res://data/shops.json", {
		"WANGSHE_STOCK": SD.WANGSHE_STOCK,
		"CHENPOPO_STOCK": SD.CHENPOPO_STOCK,
		"SHIFU_STOCK": SD.SHIFU_STOCK,
		"CITY_PENDING": SD.CITY_PENDING,
		"WANGSHE_BUYS": SD.WANGSHE_BUYS,
		"CHENPOPO_BUYS": SD.CHENPOPO_BUYS,
		"SHIFU_BUYS": SD.SHIFU_BUYS,
		"SHOPS": SD.SHOPS,
		"NPC_OF_SHOP": SD.NPC_OF_SHOP,
	})
	print("MISCEXPORT done")
	quit()


func _dump(path: String, data: Variant) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("MISCEXPORT FAIL open ", path)
		return
	f.store_string(JSON.stringify(data, "  ", false))
	f.close()
	print("MISCEXPORT wrote ", path, " bytes=", FileAccess.get_file_as_string(path).length())

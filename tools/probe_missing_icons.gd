## 探针：列出物品表里每一件的图标状态
##   有 PNG（assets/icons/<id>.png）= 真图标
##   无 PNG + 自定义字符画 px     = 只有字符画占位
##   无 PNG + 无 px               = 兜底布包占位（等于没图标）
## 另查 assets/icons_spare/ 里是否有同名备选图
extends SceneTree

func _init() -> void:
	var ids: Array = ItemDB.ITEMS.keys()
	ids.sort()
	var png := 0
	var charart := 0
	var blank := 0
	print("ID\tNAME\tCAT\tSUB\tPNG\tPX\tSPARE")
	for id in ids:
		var sid := String(id)
		var def: Dictionary = ItemDB.ITEMS[sid]
		var has_png := ResourceLoader.exists("res://assets/icons/" + sid + ".png")
		var has_px := def.has("px")
		var spare := ResourceLoader.exists("res://assets/icons_spare/" + sid + ".png")
		if has_png:
			png += 1
		elif has_px:
			charart += 1
		else:
			blank += 1
		print("%s\t%s\t%s\t%s\t%s\t%s\t%s" % [
			sid, String(def.get("name", "")),
			String(ItemMeta.category_of(sid)), String(ItemMeta.sub_of(sid)),
			"1" if has_png else "0", "1" if has_px else "0", "1" if spare else "0"])
	print("TOTAL=%d PNG=%d CHARART=%d BLANK=%d" % [ids.size(), png, charart, blank])
	quit(0)

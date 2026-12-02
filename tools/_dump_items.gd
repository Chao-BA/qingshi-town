extends SceneTree
## 一次性小工具：把所有物品连同分类 / 子类 / 槽位 / 现有数值字段打成一行一条，
## 用来盘点"哪些物品还缺数值"。只读，不改任何数据。
## 用法：godot --headless --path . --script res://tools/_dump_items.gd
## 输出：制表符分隔，直接丢进表格里就是一列一列。

func _init() -> void:
	var eq_script := preload("res://scripts/equipment.gd")
	var slots: Dictionary = eq_script.ITEM_SLOT
	print("id\tname\tcat\tcat_label\tsub\tsub_label\tslot\tbuy\tsell\tharvest\tquality\tfields")
	for id in ItemDB.ITEMS.keys():
		var d: Dictionary = ItemDB.ITEMS[id]
		var cat := ItemMeta.category_of(String(id))
		var sub := ItemMeta.sub_of(String(id))
		var slot := String(slots.get(id, ""))
		var fields: Array = []
		for k in d.keys():
			fields.append(String(k))
		print("%s\t%s\t%s\t%s\t%s\t%s\t%s\t%d\t%d\t%s\t%s\t%s" % [
			id, String(d.get("name", "")), cat, ItemMeta.label_of(cat),
			sub, ItemMeta.sub_label_of(cat, sub) if not sub.is_empty() else "",
			slot,
			int(d.get("buy", 0)),
			int(d.get("sell", 0)),
			"Y" if bool(d.get("harvest", false)) else "",
			QualityDB.full_label(String(id)),
			",".join(PackedStringArray(fields)),
		])
	quit()

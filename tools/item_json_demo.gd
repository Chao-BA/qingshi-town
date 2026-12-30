extends SceneTree
## 数据驱动样板演示：从 data/items_sample.json 读表，逐项对比 ItemDB 老代码表。
## 不改动任何现有脚本——纯只读验证。用法：
##   godot --headless --path . --script tools/item_json_demo.gd
## 通过则打印 ITEMJSON fails=0 并退出。

const PATH := "res://data/items_sample.json"

func _initialize() -> void:
	var fails := 0
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		print("ITEMJSON FAIL: 打不开 ", PATH, " err=", FileAccess.get_open_error())
		quit(1)
		return
	var raw := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		print("ITEMJSON FAIL: JSON 解析失败")
		quit(1)
		return
	var samples: Dictionary = parsed
	print("ITEMJSON: 从 JSON 读入 ", samples.size(), " 件物品")

	# 逐件对比：JSON 表字段 vs ItemDB.ITEMS 老表字段
	for id in samples.keys():
		var jd: Dictionary = samples[id]
		var od: Dictionary = ItemDB.ITEMS.get(id, {})
		if od.is_empty():
			print("ITEMJSON FAIL: 老表缺 id=", id)
			fails += 1
			continue
		var checked := ["name", "buy", "sell", "desc", "harvest", "px"]
		for k in checked:
			var jv: Variant = jd.get(k, null)
			var ov: Variant = od.get(k, null)
			# 缺省键视为 0/false/空：两边都缺省也算一致
			if _norm(k, jv) != _norm(k, ov):
				print("ITEMJSON FAIL: ", id, ".", k, " JSON=", jv, " 老表=", ov)
				fails += 1
		var tag := "OK" if _all_match(jd, od) else "DIFF"
		print("  [%s] %-16s %s" % [tag, id, jd.get("name", "?")])

	# 演示查询接口：像 ItemDB 那样用，但数据源换成 JSON
	var t := ItemTable.new()
	t.load_from(PATH)
	print("ITEMJSON: 查询演示 → healing_salve 名称=", t.display_name("healing_salve"),
		" 买价=", t.buy_price("healing_salve"), " 卖价=", t.sell_price("healing_salve"))

	print("ITEMJSON fails=", fails)
	quit(1 if fails > 0 else 0)

func _norm(k: String, v: Variant) -> Variant:
	if v == null:
		return 0 if (k == "buy" or k == "sell") else (false if k == "harvest" else ([] if k == "px" else ""))
	return v

func _all_match(jd: Dictionary, od: Dictionary) -> bool:
	for k in ["name", "buy", "sell", "desc", "harvest", "px"]:
		if _norm(k, jd.get(k, null)) != _norm(k, od.get(k, null)):
			return false
	return true


## 一个轻量加载器样板：把查询逻辑从"写死 const"换成"读 JSON"，接口保持不变。
class ItemTable extends RefCounted:
	var _items: Dictionary = {}

	func load_from(path: String) -> void:
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			push_error("打不开 " + path)
			return
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		f.close()
		if typeof(parsed) == TYPE_DICTIONARY:
			_items = parsed

	func has_item(id: String) -> bool:
		return _items.has(id)

	func display_name(id: String) -> String:
		return String(_items.get(id, {}).get("name", id))

	func description(id: String) -> String:
		return String(_items.get(id, {}).get("desc", ""))

	func sell_price(id: String) -> int:
		return int(_items.get(id, {}).get("sell", 0))

	func buy_price(id: String) -> int:
		return int(_items.get(id, {}).get("buy", 0))

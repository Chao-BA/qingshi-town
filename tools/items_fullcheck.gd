extends SceneTree
## 全量校验：运行时表 ItemDB.ITEMS（来自 data/items.json）必须与备份旧表
## ItemDB.LEGACY_ITEMS 逐字段完全一致。用于确认 JSON 迁移没有丢数据。
##   godot --headless --path . --script tools/items_fullcheck.gd

func _initialize() -> void:
	var fails := 0
	var live: Dictionary = ItemDB.ITEMS
	var legacy: Dictionary = ItemDB.LEGACY_ITEMS
	print("ITEMFULL: 运行时表 ", live.size(), " 件 / 旧表 ", legacy.size(), " 件")

	if live.size() != legacy.size():
		print("ITEMFULL FAIL: 件数不一致")
		fails += 1

	# 键集合双向检查
	for id in legacy.keys():
		if not live.has(id):
			print("ITEMFULL FAIL: 运行时表缺 id=", id)
			fails += 1
	for id in live.keys():
		if not legacy.has(id):
			print("ITEMFULL FAIL: 运行时表多出 id=", id)
			fails += 1

	# 逐字段比对（只比两边实际存在的键，避免缺省键误报）
	var fields := ["name", "buy", "sell", "desc", "harvest", "wear", "px"]
	for id in legacy.keys():
		if not live.has(id):
			continue
		var a: Dictionary = legacy[id]
		var b: Dictionary = live[id]
		for k in fields:
			if a.has(k) != b.has(k):
				print("ITEMFULL FAIL: ", id, ".", k, " 键存在性不同 old=", a.has(k), " new=", b.has(k))
				fails += 1
				continue
			if not a.has(k):
				continue
			var av: Variant = a[k]
			var bv: Variant = b[k]
			# JSON 把整数读成 float，数值统一按字符串归一后比
			var same: bool = _eq(av, bv)
			if not same:
				print("ITEMFULL FAIL: ", id, ".", k, " old=", av, " new=", bv)
				fails += 1

	# 顺带验证核心查询函数（走的是运行时表）
	if ItemDB.display_name("healing_salve") != "金疮药":
		print("ITEMFULL FAIL: display_name 异常")
		fails += 1
	if ItemDB.buy_price("wood") != 4 or ItemDB.sell_price("wood") != 2:
		print("ITEMFULL FAIL: 木头价格异常")
		fails += 1
	if not ItemDB.has_item("poison_palm") or ItemDB.has_item("__not_exist__"):
		print("ITEMFULL FAIL: has_item 异常")
		fails += 1

	print("ITEMFULL fails=", fails)
	quit(1 if fails > 0 else 0)

func _eq(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_FLOAT or typeof(a) == TYPE_INT:
		if typeof(b) == TYPE_FLOAT or typeof(b) == TYPE_INT:
			return float(a) == float(b)
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		if (a as Array).size() != (b as Array).size():
			return false
		for i in (a as Array).size():
			if not _eq(a[i], b[i]):
				return false
		return true
	return a == b

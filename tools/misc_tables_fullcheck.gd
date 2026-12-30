extends SceneTree

## 全量校验：从 JSON 加载的四张表 vs LEGACY_* 原表，递归逐字段比对（含类型）。
## 并冒烟测试外部直接访问的入口（CraftDB.RECIPE_LIST / SHOP_DB.CITY_PENDING / 查询函数）。

const IS := preload("res://scripts/item_stats.gd")
const CD := preload("res://scripts/craft_db.gd")
const QD := preload("res://scripts/quality_db.gd")
const SD := preload("res://scripts/shop_db.gd")

var fails := 0

func _initialize() -> void:
	_check("item_stats.STATS", IS.STATS, IS.LEGACY_STATS)
	_check("craft.FAMILY_IDS", CD.FAMILY_IDS, CD.LEGACY_FAMILY_IDS)
	_check("craft.FAMILY_LABEL", CD.FAMILY_LABEL, CD.LEGACY_FAMILY_LABEL)
	_check("craft.RECIPE_LIST", CD.RECIPE_LIST, CD.LEGACY_RECIPE_LIST)
	_check("quality.ITEM_QUALITY", QD.ITEM_QUALITY, QD.LEGACY_ITEM_QUALITY)
	_check("quality.BOOK_TIERS_MAP", QD.BOOK_TIERS_MAP, QD.LEGACY_BOOK_TIERS_MAP)
	_check("shop.WANGSHE_STOCK", SD.WANGSHE_STOCK, SD.LEGACY_WANGSHE_STOCK)
	_check("shop.CHENPOPO_STOCK", SD.CHENPOPO_STOCK, SD.LEGACY_CHENPOPO_STOCK)
	_check("shop.SHIFU_STOCK", SD.SHIFU_STOCK, SD.LEGACY_SHIFU_STOCK)
	_check("shop.CITY_PENDING", SD.CITY_PENDING, SD.LEGACY_CITY_PENDING)
	_check("shop.WANGSHE_BUYS", SD.WANGSHE_BUYS, SD.LEGACY_WANGSHE_BUYS)
	_check("shop.CHENPOPO_BUYS", SD.CHENPOPO_BUYS, SD.LEGACY_CHENPOPO_BUYS)
	_check("shop.SHIFU_BUYS", SD.SHIFU_BUYS, SD.LEGACY_SHIFU_BUYS)
	_check("shop.SHOPS", SD.SHOPS, SD.LEGACY_SHOPS)
	_check("shop.NPC_OF_SHOP", SD.NPC_OF_SHOP, SD.NPC_OF_SHOP_LEGACY)

	_smoke()
	print("MISCFAIL fails=%d" % fails)
	quit(1 if fails > 0 else 0)


func _check(label: String, got: Variant, want: Variant) -> void:
	var diffs: Array = []
	_diff(got, want, label, diffs)
	if diffs.is_empty():
		print("  [OK] %s" % label)
	else:
		fails += diffs.size()
		for d in diffs:
			print("  [FAIL] %s" % d)


func _diff(got: Variant, want: Variant, path: String, out: Array) -> void:
	if typeof(got) != typeof(want):
		out.append("%s type %s != %s (got=%s want=%s)" % [path, typeof(got), typeof(want), got, want])
		return
	if got is Dictionary:
		var g := got as Dictionary
		var w := want as Dictionary
		if g.size() != w.size():
			out.append("%s dict size %d != %d" % [path, g.size(), w.size()])
		for k in w.keys():
			if not g.has(k):
				out.append("%s missing key %s" % [path, k])
			else:
				_diff(g[k], w[k], path + "." + str(k), out)
	elif got is Array:
		var ga := got as Array
		var wa := want as Array
		if ga.size() != wa.size():
			out.append("%s array size %d != %d" % [path, ga.size(), wa.size()])
		for i in range(mini(ga.size(), wa.size())):
			_diff(ga[i], wa[i], "%s[%d]" % [path, i], out)
	elif got != want:
		out.append("%s value %s != %s" % [path, got, want])


func _smoke() -> void:
	if IS.value("wooden_sword", "atk", -1) != 15:
		print("  [FAIL] smoke item_stats atk"); fails += 1
	if IS.value("wine", "buff", {}).get("value", 0) != 5.0:
		print("  [FAIL] smoke item_stats float buff"); fails += 1
	if not CD.RECIPE_LIST.has("wooden_sword"):
		print("  [FAIL] smoke craft RECIPE_LIST"); fails += 1
	if CD.slot_count("wooden_gloves") != 3:
		print("  [FAIL] smoke craft slot_count"); fails += 1
	if QD.tier_of("gold_ingot") != "blue":
		print("  [FAIL] smoke quality tier_of"); fails += 1
	if QD.shop_daily_cap("gold_ingot") != 3:
		print("  [FAIL] smoke quality daily cap"); fails += 1
	if SD.CITY_PENDING.is_empty() or not SD.SHOPS.has("wangshe"):
		print("  [FAIL] smoke shop direct access"); fails += 1
	if SD.stock_of("wangshe").size() != SD.LEGACY_WANGSHE_STOCK.size():
		print("  [FAIL] smoke shop stock_of"); fails += 1
	if not SD.buys("chenpopo", "herb") or SD.buys("chenpopo", "qi_pill"):
		print("  [FAIL] smoke shop buys"); fails += 1
	print("  [OK] smoke queries")

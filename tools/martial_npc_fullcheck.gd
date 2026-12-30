extends SceneTree
## 全量校验：运行时武学表/人物表（来自 JSON）必须与备份旧表逐字段完全一致。
##   godot --headless --path . --script tools/martial_npc_fullcheck.gd

const MARTIAL_SCRIPT := preload("res://scripts/martial.gd")
const RELATIONSHIP_SCRIPT := preload("res://scripts/relationship.gd")

func _initialize() -> void:
	var fails := 0
	fails += _check("武学", MARTIAL_SCRIPT.MARTIALS, MARTIAL_SCRIPT.LEGACY_MARTIALS,
		["kind", "kind_label", "effect", "status", "chance"])
	fails += _check("人物", RELATIONSHIP_SCRIPT.DEFS, RELATIONSHIP_SCRIPT.LEGACY_DEFS,
		["name", "org", "portrait", "likes", "note", "identity"])

	# 查询函数冒烟（走运行时表）
	var m := MARTIAL_SCRIPT.new()
	if m.kind_of("poison_palm") != "skill" or m.effect_of("jinli_fire").is_empty():
		print("MNPFAIL: 武学查询函数异常")
		fails += 1
	if not MARTIAL_SCRIPT.has_martial("youxu_ice") or MARTIAL_SCRIPT.has_martial("__none__"):
		print("MNPFAIL: has_martial 异常")
		fails += 1
	var r := RELATIONSHIP_SCRIPT.new()
	if r.name_of("leinning") != "乐绾宁" or r.likes_of("wangshe").size() != 3:
		print("MNPFAIL: 人物查询函数异常")
		fails += 1
	if r.identity_of("laozhe").is_empty():
		print("MNPFAIL: identity_of 异常")
		fails += 1

	print("MNPFULL fails=", fails)
	quit(1 if fails > 0 else 0)

func _check(label: String, live: Dictionary, legacy: Dictionary, fields: Array) -> int:
	var fails := 0
	print("MNPFULL ", label, ": 运行时 ", live.size(), " 条 / 旧表 ", legacy.size(), " 条")
	if live.size() != legacy.size():
		print("MNPFAIL ", label, " 条数不一致")
		fails += 1
	for id in legacy.keys():
		if not live.has(id):
			print("MNPFAIL ", label, " 缺 id=", id)
			fails += 1
			continue
		var a: Dictionary = legacy[id]
		var b: Dictionary = live[id]
		for k in fields:
			if a.has(k) != b.has(k):
				print("MNPFAIL ", label, " ", id, ".", k, " 键存在性不同")
				fails += 1
				continue
			if not a.has(k):
				continue
			if not _eq(a[k], b[k]):
				print("MNPFAIL ", label, " ", id, ".", k, " old=", a[k], " new=", b[k])
				fails += 1
	for id in live.keys():
		if not legacy.has(id):
			print("MNPFAIL ", label, " 多出 id=", id)
			fails += 1
	return fails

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

extends SceneTree
## 全量校验：运行时敌人表/天赋表（来自 JSON）必须与备份旧表逐字段完全一致。
## 递归比对嵌套结构，数值按 float 归一（JSON 把整数读成 float）。
##   godot --headless --path . --script tools/enemy_talent_fullcheck.gd

const ENEMY_DB := preload("res://scripts/enemy_db.gd")
const TALENT_DB := preload("res://scripts/talent_db.gd")

var fails := 0

func _initialize() -> void:
	# 敌人四张表
	_check("DEFS", ENEMY_DB.DEFS, ENEMY_DB.LEGACY_DEFS)
	_check("SKILLS", ENEMY_DB.SKILLS, ENEMY_DB.LEGACY_SKILLS)
	_check("ENCOUNTERS", ENEMY_DB.ENCOUNTERS, ENEMY_DB.LEGACY_ENCOUNTERS)
	_check("DUNGEONS", ENEMY_DB.DUNGEONS, ENEMY_DB.LEGACY_DUNGEONS)
	# 天赋主表
	_check("TALENTS", TALENT_DB.TALENTS, TALENT_DB.LEGACY_TALENTS)

	# 查询函数冒烟（走运行时表）
	var bandit := ENEMY_DB.make("bandit")
	if bandit.is_empty() or int(bandit.get("hp", 0)) <= 0:
		print("ETFAIL: make(bandit) 异常")
		fails += 1
	if ENEMY_DB.skills_of(bandit).is_empty():
		print("ETFAIL: skills_of 异常")
		fails += 1
	if ENEMY_DB.encounter("road_ambush", 1).get("waves", []).is_empty():
		print("ETFAIL: encounter 异常")
		fails += 1
	if ENEMY_DB.dungeon("bandit_trail").get("waves", []).is_empty():
		print("ETFAIL: dungeon 异常")
		fails += 1
	if not ENEMY_DB.has_enemy("snake"):
		print("ETFAIL: has_enemy 异常")
		fails += 1
	if TALENT_DB.name_of("root_fire_2") != "上品火灵根":
		print("ETFAIL: 天赋 name_of 异常")
		fails += 1
	if not TALENT_DB.has("gold_fire") or TALENT_DB.has("__none__"):
		print("ETFAIL: 天赋 has 异常")
		fails += 1
	if TALENT_DB.effects_of("poison_immunity").get("immune", []).size() != 1:
		print("ETFAIL: 天赋 effects_of 异常")
		fails += 1
	if TALENT_DB.ORDER.size() != 72:
		print("ETFAIL: ORDER 异常 size=", TALENT_DB.ORDER.size())
		fails += 1

	print("ETFULL fails=", fails)
	quit(1 if fails > 0 else 0)

func _check(label: String, live: Dictionary, legacy: Dictionary) -> void:
	print("ETFULL ", label, ": 运行时 ", live.size(), " / 旧表 ", legacy.size())
	if live.size() != legacy.size():
		print("ETFAIL ", label, " 条数不一致")
		fails += 1
	for id in legacy.keys():
		if not live.has(id):
			print("ETFAIL ", label, " 缺 id=", id)
			fails += 1
			continue
		_cmp(label, String(id), legacy[id], live[id])
	for id in live.keys():
		if not legacy.has(id):
			print("ETFAIL ", label, " 多出 id=", id)
			fails += 1

func _cmp(label: String, path: String, a: Variant, b: Variant) -> void:
	if (typeof(a) == TYPE_FLOAT or typeof(a) == TYPE_INT) and (typeof(b) == TYPE_FLOAT or typeof(b) == TYPE_INT):
		if float(a) != float(b):
			print("ETFAIL ", label, " ", path, " old=", a, " new=", b)
			fails += 1
		return
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		var ad: Dictionary = a
		var bd: Dictionary = b
		if ad.size() != bd.size():
			print("ETFAIL ", label, " ", path, " 字典键数不同 old=", ad.size(), " new=", bd.size())
			fails += 1
		for k in ad.keys():
			if not bd.has(k):
				print("ETFAIL ", label, " ", path, ".", k, " 缺键")
				fails += 1
				continue
			_cmp(label, path + "." + String(k), ad[k], bd[k])
		return
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		var aa: Array = a
		var ba: Array = b
		if aa.size() != ba.size():
			print("ETFAIL ", label, " ", path, " 数组长度不同 old=", aa.size(), " new=", ba.size())
			fails += 1
			return
		for i in aa.size():
			_cmp(label, path + "[%d]" % i, aa[i], ba[i])
		return
	if a != b:
		print("ETFAIL ", label, " ", path, " old=", a, " new=", b)
		fails += 1

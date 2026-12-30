extends RefCounted
## NPC 交互文案表：小传（NPC设定.md §7「查看 / 打量」）与送礼页左下角的
## 信赖解锁列表。数据放 data/npc_interact.json，和 items.json 等走同一套导出过滤。
##
## 不声明 class_name，沿用 main/UI 的 preload 注入套路。
## 每条：{intro, intro_late, perks:[{at, tier, label, reward, count}]}
## at = 好感门槛；reward 为空表示只列功能，不发现金。奖励发放在 main 里做。

const DATA_PATH := "res://data/npc_interact.json"
static var DATA: Dictionary = _load_data()

static func _load_data() -> Dictionary:
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_warning("npc_interact_db: 打不开 %s，查看/送礼页会退回关系册备注" % DATA_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("npc_interact_db: %s 解析失败" % DATA_PATH)
		return {}
	return parsed


static func has_npc(id: String) -> bool:
	return DATA.has(id)


static func intro_of(id: String) -> String:
	if not DATA.has(id):
		return ""
	return String((DATA[id] as Dictionary).get("intro", ""))


## 主线解锁后才追加的那一段（目前只有树下老者有）。
static func late_intro_of(id: String) -> String:
	if not DATA.has(id):
		return ""
	return String((DATA[id] as Dictionary).get("intro_late", ""))


static func perks_of(id: String) -> Array:
	if not DATA.has(id):
		return []
	var arr: Variant = (DATA[id] as Dictionary).get("perks", [])
	return arr if arr is Array else []


static func selftest() -> int:
	var fails := 0
	var ids := ["wangshe", "chenpopo", "shifu", "laozhe", "wufu", "leinning"]
	for id in ids:
		if not has_npc(id) or intro_of(id).length() < 10:
			fails += 1
			print("NPCINT FAIL 小传缺失/过短 ", id)
		var perks := perks_of(id)
		if perks.size() != 3:
			fails += 1
			print("NPCINT FAIL 信赖奖励条数不对 ", id, " = ", perks.size())
		else:
			var prev := -1
			for p in perks:
				var d := p as Dictionary
				var at := int(d.get("at", -1))
				if at <= prev or String(d.get("tier", "")).is_empty() or String(d.get("label", "")).is_empty():
					fails += 1
					print("NPCINT FAIL 奖励门槛/文案不对 ", id, " ", d)
				prev = at
				var reward := String(d.get("reward", ""))
				if reward != "" and not ItemDB.has_item(reward):
					fails += 1
					print("NPCINT FAIL 奖励物品不存在 ", id, " ", reward)
	return fails

extends RefCounted
## 等级突破规则（交接日志 §28 + 战斗数值与机制设计.md §10 + 敌人设计.md §4.3 + 物品总表.md §4.7）。
## 单一真值源：瓶颈等级、境界名、六维上限、各境突破材料需求、瓶颈判定、存档。
## 纯数据/规则，不碰 UI；main 持有实例，角色页/突破界面/等级系统都读这里。
##
## 2026-12-17 用户拍板落地核心闭环：
##   - 瓶颈 20/40/60/80/90；到瓶颈经验照攒但不升级，突破后继续；满级 100，曲线 L×60（在 level.gd）。
##   - 境界 淬体→通脉→凝罡→登堂→窥境→武神，六维上限 30→40→50→60→70→80。
##   - 突破无失败判定：材料确认一次性扣除、成功即解锁、不吞材料。
##   - 5 个专属 BOSS（黑风/山魈/傀师/霜猿/玄螭）后续补；本期主材料先靠掉落调试挂载，玩法闭环优先。

signal changed

## 境界顺序：索引 0=淬体(初始)，1..5 对应五次突破后的境界。
const REALMS := ["淬体", "通脉", "凝罡", "登堂", "窥境", "武神"]
## 各境界六维上限，与 REALMS 一一对应。
const REALM_ATTR_CAP := [30, 40, 50, 60, 70, 80]

## 突破表：key=瓶颈等级，value=突破到的境界索引 + 六维上限 + 四类材料需求。
## 主材料：BOSS 必掉专属件；精魄：3合1、按阶段换更高品阶；怪掉落材料：小怪概率掉、不合成；货币。
const BREAKTHROUGHS := {
	20: {
		"to_realm": 1, "attr_cap": 40,
		"boss": "heifeng_token", "boss_n": 1,
		"spirit": "spirit_dust", "spirit_n": 20,
		"mob": "wood_chip", "mob_n": 6,
		"coin": "copper_coin", "coin_n": 500,
	},
	40: {
		"to_realm": 2, "attr_cap": 50,
		"boss": "shanxiao_heart", "boss_n": 1,
		"spirit": "spirit_shard", "spirit_n": 15,
		"mob": "dried_sinew", "mob_n": 8,
		"coin": "silver", "coin_n": 2,
	},
	60: {
		"to_realm": 3, "attr_cap": 60,
		"boss": "kuishi_thread", "boss_n": 1,
		"spirit": "spirit_chunk", "spirit_n": 10,
		"mob": "quenched_sand", "mob_n": 10,
		"coin": "silver", "coin_n": 5,
	},
	80: {
		"to_realm": 4, "attr_cap": 70,
		"boss": "shuangyuan_tendon", "boss_n": 1,
		"spirit": "spirit_jade", "spirit_n": 5,
		"mob": "cold_steel_ingot", "mob_n": 12,
		"coin": "gold_ingot", "coin_n": 1,
	},
	90: {
		"to_realm": 5, "attr_cap": 80,
		"boss": "xuanchi_core", "boss_n": 1,
		"spirit": "spirit_jade", "spirit_n": 10,
		"mob": "starwood", "mob_n": 15,
		"coin": "gold_ingot", "coin_n": 2,
	},
}

## 货币 id 对照：文档写「铜钱→碎银→金元宝」，代码里的实际 id。
const COIN_IDS := {
	"copper_coin": "铜钱", "silver": "碎银", "gold_ingot": "金元宝",
}

## 已突破到的境界索引（0..5）。初始 0=淬体。
var realm_index := 0


## 当前境界名。
func realm_name() -> String:
	return REALMS[clampi(realm_index, 0, REALMS.size() - 1)]


## 当前境界对应的六维上限。
func attr_cap() -> int:
	return REALM_ATTR_CAP[clampi(realm_index, 0, REALM_ATTR_CAP.size() - 1)]


## 下一个瓶颈等级；没有（已满武神）返回 0。
func next_bottleneck() -> int:
	for lv in sorted_bottlenecks():
		if lv > _current_bottleneck_level():
			return lv
	return 0


## 已经历过的最后一个瓶颈等级（= 当前境界对应的瓶颈；淬体为 0）。
func _current_bottleneck_level() -> int:
	if realm_index <= 0:
		return 0
	# REALMS[1..5] 对应瓶颈 [20,40,60,80,90]
	var keys := sorted_bottlenecks()
	return keys[realm_index - 1]


func sorted_bottlenecks() -> Array:
	var keys := BREAKTHROUGHS.keys()
	keys.sort()
	return keys


## 某等级是否正好卡在"未突破的瓶颈"上（经验照攒但不再升级）。
## 判定：等级 == 当前境界之后的下一个瓶颈，且尚未突破到那一境。
func is_bottleneck_level(lv: int) -> bool:
	var nb := next_bottleneck()
	return nb > 0 and lv >= nb


## 该瓶颈突破所需材料明细（Dictionary: boss/spirit/mob/coin 各含 id/n）。
func requirement(lv: int) -> Dictionary:
	return BREAKTHROUGHS.get(lv, {})


## 能否突破：等级够到瓶颈、且背包四类材料都齐。
## count_of: Callable(id:String)->int。返回 {ok:bool, reason:String, lv:int}。
func can_breakthrough(level_value: int, count_of: Callable) -> Dictionary:
	var nb := next_bottleneck()
	if nb <= 0:
		return {"ok": false, "reason": "已臻武神，无需突破", "lv": 0}
	if level_value < nb:
		return {"ok": false, "reason": "需先达到 %d 级" % nb, "lv": nb}
	var req: Dictionary = requirement(nb)
	if req.is_empty():
		return {"ok": false, "reason": "突破配置缺失", "lv": nb}
	if not count_of.is_valid():
		return {"ok": false, "reason": "材料检查不可用", "lv": nb}
	var missing := missing_text(req, count_of)
	if not missing.is_empty():
		return {"ok": false, "reason": "材料不足：" + missing, "lv": nb}
	return {"ok": true, "reason": "", "lv": nb}


## 列出缺哪些材料（用于界面提示）。返回逗号串，空串=齐全。
func missing_text(req: Dictionary, count_of: Callable) -> String:
	var parts: Array = []
	for key in ["boss", "spirit", "mob", "coin"]:
		var id := String(req.get(key, ""))
		var need_n := int(req.get(key + "_n", 0))
		var have := int(count_of.call(id)) if count_of.is_valid() else 0
		if have < need_n:
			parts.append("%s %d/%d" % [ItemDB.display_name(id), have, need_n])
	return "、".join(PackedStringArray(parts))


## 执行突破：调用方负责先校验 can_breakthrough 并扣料；这里只推进境界并广播。
func do_breakthrough() -> bool:
	if next_bottleneck() <= 0:
		return false
	realm_index += 1
	changed.emit()
	return true


func to_dict() -> Dictionary:
	return {"realm_index": realm_index}


func from_dict(d: Dictionary) -> void:
	if d.is_empty() or not d.has("realm_index"):
		return
	realm_index = clampi(int(d.get("realm_index", 0)), 0, REALMS.size() - 1)
	changed.emit()

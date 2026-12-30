extends RefCounted
## 战力评估打分系统（2026-12-19，属性设计之后的第二步）。
##
## 口径：纯展示用的「面板 + 招式 + 天赋」综合评分，不参与战斗结算、不改敌人强弱。
## 以「六维=10 / L1 / 无装备无天赋」的基准角色为 100 分锚点，四项按权重合成：
##   攻势 30 · 守御 25 · 气血 25 · 机变 20
## 每项保留 factor（可 >1）方便对比，bar（0~1）供属性面板画分项条。
##
## 供第三步「战斗点击查看详情」与人物面板直接调用：var r := PowerRating.rate(unit)。

const ENEMY_DB := preload("res://scripts/enemy_db.gd")

## 基准角色（derived_stats.REFERENCE，六维=10 / L1 零成长）的四项原值。
const BASE := {
	"offense": 47.0,     # atk40 + crit14×0.5
	"defense": 46.7,     # def19×1.5 + reduce4×1.2 + parry10×0.4 + dodge16×0.4 + status_res10×0.3
	"vitality": 103.0,   # hp220×0.3 + mp70×0.4 + qi_speed180×0.05
	"tactic": 22.0,      # 冲拳 power30×0.6 + 1 个技能×4
}
const WEIGHTS := {"offense": 30.0, "defense": 25.0, "vitality": 25.0, "tactic": 20.0}
const PART_LABELS := {"offense": "攻势", "defense": "守御", "vitality": "气血", "tactic": "机变"}

## 综合分 → 古风评级（只作展示，不挂机制）。
const GRADES := [
	[80.0, "孱弱"], [130.0, "寻常"], [200.0, "精悍"],
	[280.0, "劲敌"], [380.0, "魁首"], [1e9, "宗师"],
]


static func grade_of(total: float) -> String:
	for g in GRADES:
		if total < float(g[0]):
			return String(g[1])
	return "宗师"


## 取招式最高威力：兼容字符串 id 数组（敌人 DEFS.skills）与字典数组（战斗技能栏）。
static func _best_skill_power(unit: Dictionary, profile: Dictionary) -> float:
	var best := 0.0
	for raw in unit.get("skills", []):
		var p := 0.0
		if raw is Dictionary:
			p = float((raw as Dictionary).get("power", 0.0))
		else:
			p = float(ENEMY_DB.skill(String(raw)).get("power", 0.0))
		best = maxf(best, p)
	var main_skill: Dictionary = profile.get("main_skill", unit.get("skill", {}))
	if not main_skill.is_empty():
		best = maxf(best, float(main_skill.get("power", 0.0)))
	return best if best > 0.0 else 25.0   # 没有招式也至少有普攻威力 25


static func rate(unit: Dictionary) -> Dictionary:
	var pf: Dictionary = unit.get("profile", {})
	var atk := float(unit.get("atk", 0.0))
	var df := float(unit.get("def", 0.0))
	var hp := float(unit.get("hp_max", unit.get("hp", 0.0)))
	var mp := float(unit.get("mp_max", unit.get("mp", 0.0)))
	var crit := float(unit.get("crit", 0.0))
	var reduce := float(unit.get("damage_reduce", 0.0))
	var parry := float(unit.get("parry", 0.0))
	var dodge := float(unit.get("dodge", 0.0))
	var status_res := float(unit.get("status_res", 0.0))
	var qi_speed := float(unit.get("qi_speed", 0.0))
	var mastery := float(unit.get("mastery", 0.0))

	var raw_offense := atk + crit * 0.5 + mastery * 0.02
	var raw_defense := df * 1.5 + reduce * 1.2 + parry * 0.4 + dodge * 0.4 + status_res * 0.3
	var raw_vitality := hp * 0.3 + mp * 0.4 + qi_speed * 0.05

	var aff: Dictionary = unit.get("affinity", {})
	var aff_sum := 0.0
	for k in aff:
		aff_sum += maxf(0.0, float(aff[k]))
	var skill_count := (unit.get("skills", []) as Array).size()
	if skill_count == 0 and not (unit.get("skill", {}) as Dictionary).is_empty():
		skill_count = 1
	var talent_count := (pf.get("talents", []) as Array).size()
	if talent_count == 0 and aff_sum > 0.0:
		talent_count = 1
	var martial_count := (pf.get("martials", []) as Array).size()
	var equip_count := (pf.get("equipment", {}) as Dictionary).size()
	var raw_tactic := _best_skill_power(unit, pf) * 0.6 \
		+ float(skill_count) * 4.0 + float(talent_count) * 5.0 \
		+ float(martial_count) * 4.0 + float(equip_count) * 3.0 + aff_sum * 30.0

	var raws := {
		"offense": raw_offense, "defense": raw_defense,
		"vitality": raw_vitality, "tactic": raw_tactic,
	}
	var parts := {}
	var total := 0.0
	for k in raws:
		var key := String(k)
		var factor := float(raws[key]) / float(BASE[key])
		var score := float(WEIGHTS[key]) * factor
		total += score
		parts[key] = {
			"label": String(PART_LABELS[key]),
			"raw": snappedf(float(raws[key]), 0.1),
			"factor": snappedf(factor, 0.01),
			## 分项条用饱和曲线 factor/(factor+1)：基准=0.5，超基准逐级拉长不早早顶满
			"bar": clampf(factor / maxf(1.0, factor + 1.0), 0.0, 1.0),
			"score": int(round(score)),
		}
	var total_i := int(round(total))
	return {
		"total": total_i,
		"grade": grade_of(float(total_i)),
		"parts": parts,
		"skill_power": _best_skill_power(unit, pf),
		"talent_count": talent_count,
		"martial_count": martial_count,
		"equip_count": equip_count,
		"affinity": aff_sum,
	}


static func summary(unit: Dictionary) -> String:
	var r := rate(unit)
	return "%s %s 战力 %d [%s]  攻%d/守%d/血%d/机%d" % [
		String(unit.get("name", unit.get("id", "?"))),
		String(unit.get("tier", "")), int(r["total"]), String(r["grade"]),
		int((r["parts"]["offense"] as Dictionary)["score"]),
		int((r["parts"]["defense"] as Dictionary)["score"]),
		int((r["parts"]["vitality"] as Dictionary)["score"]),
		int((r["parts"]["tactic"] as Dictionary)["score"]),
	]

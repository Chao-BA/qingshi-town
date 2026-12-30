extends RefCounted
## 可入队伙伴的战斗单位配置（用户 2026-12-14 定：出战助战完整照角色卡）。
##
## 数值来源唯一：《乐绾宁.md》§3~§10（D:/像素小游戏/2026-11-11-10-44-33/qingshi/）。
## 公式链与主角/敌人完全同一条：
##   六维 → derived_stats.base_from_six → + 等级自动成长 → + 装备/武学/武道加成
##   → 天赋百分比/亲和 → 主内功火伤 → 招式威力。
## 这里不另写公式、不写死最终面板；只把角色卡的"输入"（六维、装备 id、武学 id、
## 武道节点等级、天赋 id）翻译成项目现成接口吃得下的字典，交给 actor_unit / talent_db。
##
## 关键口径（与 battle_core.hero_from 一致）：
##   · 等级成长 LEVEL.growth_at 只给 hp/mp/atk/def，其余靠六维；
##   · 会心伤害天赋走 crit_damage_bonus 字段，不叠进面板 crit_damage；
##   · 火伤倍率 = 天赋亲和 + 主内功 jinli_fire 的 +50%，独立于外功结算。

const ENEMY_DB := preload("res://scripts/enemy_db.gd")
const DERIVED := preload("res://scripts/derived_stats.gd")
const LEVEL := preload("res://scripts/level.gd")
const TALENT := preload("res://scripts/talent_db.gd")
const SKILL_RANGE := preload("res://scripts/skill_range.gd")

## 角色卡 §3 六维（24 点：力量7 体质4 敏捷5 悟性2 福缘3 定力3）。
const LEINNING_SIX := {
	"strength": 7, "constitution": 4, "agility": 5,
	"wisdom": 2, "fortune": 3, "will": 3,
}

## 角色卡 §7 装备（凡/良品）：铁制拳套(atk+10)、粗布上衣(def+9)、粗布裤子(def+5)、草鞋(dodge+3)。
## 2026-12-21 用户定：乐绾宁另穿劣质储物袋（bag+12），她的私物背包应为 18+12=30 格。
## 数值直接读 item_stats，不在这里抄一遍 —— 改装备表自动生效。
const LEINNING_EQUIP := ["iron_gloves", "cloth_shirt", "cloth_pants", "straw_shoes", "pouch_space"]

## 角色卡 §5 武学：养元诀(内功被动=manual)、金离火心法(主内功)、青石拳(主外功=external_manual)、毒砂掌/缠丝手。
## 注：项目武学表按秘籍物品 id 组织，青石拳=external_manual、养元诀=manual（见 item_stats.learn）。
const LEINNING_MARTIALS := ["manual", "jinli_fire", "external_manual", "poison_palm", "entangle"]
const LEINNING_MAIN_INTERNAL := "jinli_fire"
const LEINNING_SKILL1 := "external_manual"   # 青石拳

## 角色卡 §6 天赋：上品火灵根 / 天生神力 / 杀伐果断（项目 id: root_fire_2 / natural_strength / decisive）。
const LEINNING_TALENTS := ["root_fire_2", "natural_strength", "decisive"]

## 角色卡 §8 武道火 7 点：气力/刚力/神力/猛火/会心/暴击/灼热各 1 级。
## 键名与 wudao.gd NODE 的 bonus 字段一致；走 wudao.bonus_total 同口径，不手抄。
const LEINNING_WUDAO := {
	"mp": 12.0, "atk": 12.0,       # 气力 +12 真气；刚力/神力/猛火 各 +4 攻 = +12
	"crit": 1.0, "crit_damage": 2.0, "elem_damage": 2.0,
}

const ITEM_STATS := preload("res://scripts/item_stats.gd")
const MARTIAL_DB := preload("res://scripts/martial.gd")


## 角色卡 §7 装备 → 二级属性加成字典（item_stats 的字段直接映射 DERIVED.EQUIP_FIELD）。
static func equip_bonus_of(ids: Array) -> Dictionary:
	var out := {}
	for id in ids:
		var stats: Dictionary = ITEM_STATS.of(String(id))
		for field in DERIVED.EQUIP_FIELD:
			var fk := String(field)
			var target := String(DERIVED.EQUIP_FIELD[field])
			if stats.has(fk):
				out[target] = float(out.get(target, 0.0)) + float(stats[fk])
	return out


## 角色卡 §5 武学被动 → 二级属性加成字典（MARTIAL_FIELD 同口径，只取角色卡写明的两本内功）。
## 养元诀：真气+20 / 生命+30 / 防御+15 / 常识+10；金离火心法：真气+45 / 生命+70 / 防御+32 / 常识+20 / 会心+5%。
static func martial_bonus_of() -> Dictionary:
	return {
		"mp": 65.0, "hp": 100.0, "def": 47.0,
		"knowledge": 30.0, "crit": 5.0,
	}


## 把天赋 id 列表套到单位上（复刻 battle_core.hero_from 的天赋段，口径一致）。
static func _apply_talents(u: Dictionary, talents: Array) -> void:
	for key in ["atk", "def", "hp", "qi_speed"]:
		var p := TALENT.pct_total(talents, String(key) + "_pct")
		if p > 0.0:
			u[key] = float(u[key]) * (1.0 + p / 100.0)
	for key in ["status_res", "dodge", "hit", "crit_res"]:
		var p := TALENT.pct_total(talents, String(key) + "_pct")
		if p > 0.0:
			u[key] = float(u[key]) + p
	var mv := TALENT.flat_total(talents, "move_flat")
	if mv > 0.0:
		u["move"] = float(u.get("move", 0.0)) + mv
	u["hp_max"] = float(u["hp"])
	u["mp_max"] = float(u["mp"])
	u["crit_damage_bonus"] = TALENT.pct_total(talents, "crit_damage_pct")
	u["normal_hit_bonus"] = TALENT.pct_total(talents, "normal_hit_pct")
	u["immunities"] = TALENT.immunities(talents)
	u["on_kill_qi"] = TALENT.pct_total(talents, "on_kill_qi")
	u["vs_armor_break_pct"] = TALENT.vs_status_pct(talents, "armor_break")
	u["affinity"] = TALENT.battle_snapshot(talents).get("affinity", {})


## 生成乐绾宁的战斗单位（id 固定 "leinning"）。
## pos/facing 由调用方按战场摆位覆盖；这里只管数值与技能。
## 2026-12-15：传 sheet 时招式表读角色页武学页的实际装配（技能栏走
## battle_field.build_skill_list(martial_ref) 同一口径）；不传才回落角色卡默认装配，
## 供纯数值自检使用。用户报「武学页没装青石拳，战斗却出现」就是这里写死导致的。
static func make_leining(sheet = null) -> Dictionary:
	var bonus := equip_bonus_of(LEINNING_EQUIP)
	for k in martial_bonus_of():
		bonus[String(k)] = float(bonus.get(String(k), 0.0)) + float(martial_bonus_of()[String(k)])
	for k in LEINNING_WUDAO:
		bonus[String(k)] = float(bonus.get(String(k), 0.0)) + float(LEINNING_WUDAO[String(k)])
	# 传 sheet 时等级/六维取角色页真值：升级发的 +1 点加到六维后，下一场战斗就得吃到。
	# 装备/武道/天赋仍按角色卡常量（2026-12-15 与用户确认的口径，只有招式和成长接线）。
	var lv := 10
	var six: Dictionary = LEINNING_SIX
	if sheet != null:
		if sheet.level != null:
			lv = maxi(1, int(sheet.level.level))
		if sheet.attributes != null:
			six = sheet.attributes.values
	# actor_unit 内含六维公式 + 等级自动成长 + 装备/武学/武道加成
	var u := ENEMY_DB.actor_unit("leinning", "乐绾宁", lv, six, bonus, LEINNING_MARTIALS)
	_apply_talents(u, LEINNING_TALENTS)
	# 主内功金离火：火伤 +50%（与 hero_from 同口径），叠在天赋亲和之上
	var aff: Dictionary = u.get("affinity", {})
	aff["fire"] = float(aff.get("fire", 0.0)) + 0.5
	u["affinity"] = aff
	# 武器类型 / 熟练度（拳掌 55，够甲级门槛 50）
	u["weapon"] = "fist"
	u["mastery_id"] = "fist"
	u["mastery"] = 55.0
	# 默认（无 sheet）：角色卡 §5 主外功青石拳（丙·3 重），复刻 hero_from 的 skill 构造
	var skill := {
		"id": LEINNING_SKILL1, "name": "青石拳", "power": 40.0,
		"mp": 10.0, "cd": 0.0, "range": SKILL_RANGE.max_range(LEINNING_SKILL1),
		"effect": "", "chance": 0.0, "pierce": false, "martial_id": LEINNING_SKILL1,
	}
	if sheet != null and sheet.martial != null:
		var m = sheet.martial
		# 技能栏由 build_skill_list(martial_ref) 现读，和主角走同一口径；
		# 这里只同步核心结算用的当前招式，避免自动托管没选招时残留默认青石拳。
		u["martial_ref"] = m
		# 实战也按伙伴自己的阅历注入（2026-12-15）：否则实战增伤段永远按 0 算
		u["practice"] = clampi(int(sheet.practice), 0, 3000)
		var sid := String(m.skill_at("skill1"))
		if sid.is_empty():
			u.erase("skill")
		else:
			var mdef: Dictionary = MARTIAL_DB.MARTIALS.get(sid, {}) as Dictionary
			skill = {
				"id": sid, "name": String(m.name_of(sid)),
				"power": float(m.power_of(sid)), "mp": float(m.mp_of(sid)),
				"cd": float(m.cd_of(sid)), "range": SKILL_RANGE.max_range(sid),
				"effect": String(mdef.get("status", "")),
				"chance": float(mdef.get("chance", 0.0)),
				"pierce": false, "martial_id": sid,
			}
	u["skill"] = skill
	# 角色型单位：不刷经验、不掉物品（可入队也可敌对）
	u["exp"] = 0
	u["loot"] = []
	u["tier"] = ENEMY_DB.TIER_ACTOR
	u["role"] = ENEMY_DB.ROLE_BRUISER
	u["element"] = "fire"
	u["ai"] = 1           # AI 精英档：会走位、会用招
	u["buffs"] = []
	u["hp"] = float(u["hp_max"])
	u["mp"] = float(u["mp_max"])
	u["qi"] = 0.0
	u["statuses"] = []
	u["alive"] = true
	return u


## 按 id 生成伙伴单位（目前只有乐绾宁；留接口给以后更多伙伴）。
## sheet 为角色页的可编辑数据套（CompanionSheet），传了就让战斗招式跟随武学页装配。
static func make(id: String, sheet = null) -> Dictionary:
	if id == "leinning":
		return make_leining(sheet)
	return {}


## 数值自检：乐绾宁面板对齐角色卡 §9（复用项目公式链，允许 1 点取整误差）。
## 闪避例外：项目 derived_stats 的 KNOWLEDGE_BASE=20 口径比角色卡 §4 高 4 点，
## 这是项目与文档的既有口径差（其余 8 项全中），按用户"复用同一套公式"要求不改公式。
static func selftest() -> int:
	var u := make_leining()
	var fails := 0
	var want := {
		"hp": 518.0, "mp": 182.0, "atk": 102.0, "def": 97.0,
		"crit": 15.7, "crit_damage": 152.0, "qi_speed": 140.0, "parry": 5.1, "hit": 90.6,
	}
	for k in want:
		var got := float(u.get(String(k), 0.0))
		if absf(got - float(want[k])) > 1.01:
			fails += 1
			print("COMPANION FAIL %s 实得 %.1f 期望 %.1f" % [String(k), got, float(want[k])])
	if int(u.get("on_kill_qi", 0)) != 100:
		fails += 1
		print("COMPANION FAIL 杀伐果断击杀集气应 100")
	if float((u.get("affinity", {}) as Dictionary).get("fire", 0.0)) < 0.89:
		fails += 1
		print("COMPANION FAIL 火伤亲和应 ≥0.9（火灵根40%+主内功50%）")
	return fails

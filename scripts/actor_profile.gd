extends RefCounted
## 分档人物属性模板（2026-12-19 定，属性设计第一步）。
##
## 目标：敌人 / NPC / 主角 / 伙伴走同一条人物属性口径——
##   等级 + 六维 + 二级属性 + 天赋 + 武学 + 装备
## 为了省力，不逐怪手填：data/actor_profiles.json 的 TIERS 按身份/强度分档给默认模板，
## ENEMIES / NPCS 只写各自覆写字段，未写字段继承所属档。
##
## 与旧 enemy_db 的分工：
##   · mob / elite / boss 全部走 build_unit() 完整合成（2026-12-19 用户要求「杂兵也走六维公式」），
##     等级成长 / 装备 / 武学被动 / 天赋全部接入战斗结算，面板与战斗同源；
##   · actor（主角、乐绾宁）仍走 battle_core.hero_from / companion_db.make，不重复实现；
##   · NPC 按身份档调 build_unit() 生成面板数据（不进战斗的地方只读）。
##
## 注意：敌人 AI 招式表仍由 enemies.json 的 skills 决定；profile.skill1 只用于人物面板的
## 「主外功」展示，武学通过内功被动、兵器熟练度、武学常识三条既有通道影响战斗。

const DERIVED := preload("res://scripts/derived_stats.gd")
const LEVEL := preload("res://scripts/level.gd")
const ITEM_STATS := preload("res://scripts/item_stats.gd")
const TALENT := preload("res://scripts/talent_db.gd")
const SKILL_RANGE := preload("res://scripts/skill_range.gd")

const PROFILES_PATH := "res://data/actor_profiles.json"

static var _table: Dictionary = _load_table()


static func _load_table() -> Dictionary:
	var fallback := {
		"TIERS": {"mob": {"label": "杂兵", "six_base": 8.0, "six_per_level": 1.0, "boss_mul": 1.0}},
		"ENEMIES": {}, "NPCS": {},
	}
	var f := FileAccess.open(PROFILES_PATH, FileAccess.READ)
	if f == null:
		push_warning("actor_profile: 打不开 %s" % PROFILES_PATH)
		return fallback
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY or (parsed as Dictionary).is_empty():
		push_warning("actor_profile: %s 解析失败" % PROFILES_PATH)
		return fallback
	var d: Dictionary = parsed
	for k in ["TIERS", "ENEMIES", "NPCS"]:
		if not d.has(k) or typeof(d[k]) != TYPE_DICTIONARY:
			d[k] = fallback[k]
	return d


static var TIERS: Dictionary = _table["TIERS"]
static var ENEMIES: Dictionary = _table["ENEMIES"]
static var NPCS: Dictionary = _table["NPCS"]


## 该 id 在模板表里的档位；没有返回空串。
static func tier_of(id: String) -> String:
	if ENEMIES.has(id):
		return String((ENEMIES[id] as Dictionary).get("tier", ""))
	if NPCS.has(id):
		return String((NPCS[id] as Dictionary).get("tier", ""))
	return ""


## 合并「分档默认 + 该 id 覆写」得到完整模板。
static func profile_for(id: String, tier: String = "", level: int = 1) -> Dictionary:
	var src: Dictionary = {}
	if ENEMIES.has(id):
		src = ENEMIES[id]
	elif NPCS.has(id):
		src = NPCS[id]
	var t := String(src.get("tier", tier))
	if t.is_empty() or not TIERS.has(t):
		t = "mob"
	var p: Dictionary = (TIERS[t] as Dictionary).duplicate(true)
	for k in src:
		if k == "tier":
			continue
		p[k] = src[k]
	p["tier"] = t
	p["label"] = String((TIERS[t] as Dictionary).get("label", t))
	p["level"] = maxi(1, int(level))
	return p


## 分档六维基准（整数轴）：档公式 + 个体 six_add 微调。
static func six_of(tier: String, level: int, six_add: Dictionary = {}) -> Dictionary:
	var t: Dictionary = TIERS.get(tier, TIERS.get("mob", {}))
	var v := float(t.get("six_base", 8.0)) \
		+ float(maxi(1, level) - 1) * float(t.get("six_per_level", 1.0))
	v = floorf(v * float(t.get("boss_mul", 1.0)))
	var out := {
		"strength": v, "agility": v, "constitution": v,
		"wisdom": v, "fortune": v, "will": v,
	}
	for k in six_add:
		if out.has(String(k)):
			out[String(k)] = maxi(1, int(v + float(six_add[k])))
	return out


## 建卡式六维：按等级查表（总点数固定、职能分配），替代 six_of 公式。
## 供个别怪（如青蛇）配置 six_table 使用；未配置的怪仍走 six_of 公式。
## six_table 形如 {"1": {"strength":2,...}, "5": {...}}；取 >= 等级的最大档，未到最低档取最低档。
static func six_from_table(six_table: Dictionary, level: int) -> Dictionary:
	if six_table.is_empty():
		return {}
	var keys: Array = []
	for k in six_table:
		keys.append(int(String(k)))
	keys.sort()
	var pick: int = keys[0]
	for k in keys:
		if int(k) <= maxi(1, level):
			pick = int(k)
	var raw: Dictionary = six_table.get(str(pick), six_table.get(pick, {}))
	var out := {"strength": 1, "agility": 1, "constitution": 1,
		"wisdom": 1, "fortune": 1, "will": 1}
	for k in raw:
		if out.has(String(k)):
			out[String(k)] = maxi(1, int(raw[k]))
	return out


## 装备加成：与 derived_stats.EQUIP_FIELD 同口径，读 item_stats 真值。
static func equip_bonus_of(equipment: Dictionary) -> Dictionary:
	var out := {}
	for item_id in equipment.values():
		var sid := String(item_id)
		if sid.is_empty():
			continue
		var stats: Dictionary = ITEM_STATS.of(sid)
		for field in DERIVED.EQUIP_FIELD:
			var fk := String(field)
			if stats.has(fk):
				var target := String(DERIVED.EQUIP_FIELD[field])
				out[target] = float(out.get(target, 0.0)) + float(stats[fk])
	return out


## 武学被动加成：与 derived_stats.MARTIAL_FIELD 同口径，读 item_stats 的 passive_*。
static func martial_bonus_of(martials: Array) -> Dictionary:
	var out := {}
	for mid in martials:
		var stats: Dictionary = ITEM_STATS.of(String(mid))
		for field in DERIVED.MARTIAL_FIELD:
			var fk := String(field)
			if stats.has(fk):
				var target := String(DERIVED.MARTIAL_FIELD[field])
				out[target] = float(out.get(target, 0.0)) + float(stats[fk])
	return out


## 天赋套用：与 companion_db._apply_talents / battle_core.hero_from 同一口径。
static func apply_talents(u: Dictionary, talents: Array) -> void:
	for key in ["atk", "def", "hp", "qi_speed"]:
		var p := TALENT.pct_total(talents, String(key) + "_pct")
		if p > 0.0:
			u[key] = float(u[key]) * (1.0 + p / 100.0)
	for key in ["status_res", "dodge", "hit", "crit_res"]:
		var p := TALENT.pct_total(talents, String(key) + "_pct")
		if p > 0.0:
			u[key] = float(u.get(key, 0.0)) + p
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
	for wt in ["sword", "fist", "blade", "short", "long", "soft"]:
		u["vs_weapon_" + wt + "_pct"] = TALENT.vs_weapon_pct(talents, wt)


## 主外功展示用技能（不覆盖敌人 AI 招式表）。
static func main_skill_of(skill1: String) -> Dictionary:
	if skill1.is_empty():
		return {}
	var powers := {
		"external_manual": 40.0, "yellow_scroll": 55.0,
		"poison_palm": 55.0, "entangle": 55.0, "armor_break_strike": 55.0,
	}
	var sdef: Dictionary = ITEM_STATS.of(skill1)
	return {
		"id": skill1,
		"name": String(sdef.get("learn", skill1)),
		"power": float(powers.get(skill1, 40.0)),
		"mp": float(sdef.get("skill_mp", 10)),
		"cd": float(sdef.get("skill_cd", 0)),
		"range": SKILL_RANGE.max_range(skill1),
		"martial_id": skill1,
	}


## 按人物模板合成一个完整单位（精英 / 头目 / NPC 用）。
## 公式：六维公式 + 等级自动成长 + 装备加成 + 武学被动 + 天赋百分比/亲和。
## 2026-12-20 起敌人不再乘职能倍率：玩家/敌人共用一套六维口径，强度靠分档模板 +
## 个体 six_add + 等级，六维高就真的强。mods 参数保留为兼容接口，当前数据均不填。
static func build_unit(id: String, display_name: String, tier: String,
		level: int, mods: Dictionary = {}) -> Dictionary:
	var lv := maxi(1, int(level))
	var p := profile_for(id, tier, lv)
	# 建卡式六维优先：个别怪配了 six_table 就按表查（总点数固定+职能分配），
	# 其余怪仍走 six_of 分档公式。2026-12-20 青蛇首个落地。
	var six: Dictionary = six_from_table(p.get("six_table", {}), lv)
	if six.is_empty():
		six = six_of(tier, lv, p.get("six_add", {}))
	var equip: Dictionary = p.get("equipment", {})
	var martials: Array = p.get("martials", [])
	var mlevels: Dictionary = p.get("martial_levels", {})
	var talents: Array = p.get("talents", [])
	var bonus := equip_bonus_of(equip)
	# 武学重数真生效（2026-12-23 石大夯首例）：被动按每重 +10% 缩放，
	# 外功每超出一重 +4 攻击；未配 martial_levels 的敌人一律按 1 重，与旧口径等价。
	var martial_atk_bonus := 0.0
	for mid in martials:
		var sid := String(mid)
		var stats: Dictionary = ITEM_STATS.of(sid)
		var mlv := maxi(1, int(mlevels.get(sid, 1)))
		var scale := 1.0 + 0.10 * float(mlv - 1)
		for field in DERIVED.MARTIAL_FIELD:
			if stats.has(field):
				var target := String(DERIVED.MARTIAL_FIELD[field])
				bonus[target] = float(bonus.get(target, 0.0)) + float(stats[field]) * scale
		if mlv > 1 and not String(stats.get("learn", "")).contains("内功"):
			martial_atk_bonus += 4.0 * float(mlv - 1)
	bonus["atk"] = float(bonus.get("atk", 0.0)) + martial_atk_bonus
	# 野兽 mastery=0（青蛇/野狼/野狗）：没有兵器熟练度，mastery_id 留空，界面整行隐藏。
	# 人形按所穿武器映射 8 类熟练度（山贼柴刀/黑大风山贼刀 = blade 等）。
	var mv := maxf(0.0, float(p.get("mastery", 20.0)))
	var mid := ""
	if mv > 0.0:
		var wid := String(equip.get("weapon", ""))
		mid = String(DERIVED.WEAPON_MASTERY.get(wid, "fist"))
	else:
		mv = 0.0
	var u := {
		"id": id, "name": display_name, "tier": tier,
		"role": "bruiser", "scaling": "fixed", "level": lv,
		"weapon": String(equip.get("weapon", "")),
		"ai": 1 if tier == "elite" else (2 if tier == "boss" else 0),
		"skills": [], "statuses": [], "alive": true, "buffs": [],
		"exp": 0, "practice": int(p.get("practice", 0)),
		"loot": [], "element": "", "elem_resist": {}, "immunities": [],
		"six": six,
		"martial_levels": mlevels.duplicate(),
		"mastery": mv,
		"mastery_id": mid,
		"profile": {
			"tier": tier, "label": String(p.get("label", tier)), "level": lv,
			"six": six, "talents": talents.duplicate(),
			"equipment": equip.duplicate(), "martials": martials.duplicate(),
			"martial_levels": mlevels.duplicate(),
			"main_internal": String(p.get("main_internal", "")),
			"skill1": String(p.get("skill1", "")),
			"mastery": mv,
			"mastery_id": mid,
			"practice": int(p.get("practice", 0)),
		},
	}
	for key in DERIVED.ORDER:
		var k := String(key)
		u[k] = DERIVED.base_from_six(six, k) \
			+ LEVEL.growth_at(lv, k) + float(bonus.get(k, 0.0))
	apply_talents(u, talents)
	## 主内功亲和（与 hero_from 同口径）
	var main_id := String(p.get("main_internal", ""))
	if main_id == "jinli_fire":
		u["affinity"]["fire"] = float(u["affinity"].get("fire", 0.0)) + 0.5
	elif main_id == "youxu_ice":
		u["affinity"]["ice"] = float(u["affinity"].get("ice", 0.0)) + 0.5
	## 预留的倍率接口：2026-12-20 起 DEFS 不再填 mods，敌人与玩家同口径。
	for mk in mods:
		var mkey := String(mk)
		if u.has(mkey):
			u[mkey] = float(u[mkey]) * float(mods[mk])
	if not String(p.get("skill1", "")).is_empty():
		u["profile"]["main_skill"] = main_skill_of(String(p["skill1"]))
	u["hp_max"] = float(u["hp"])
	u["mp_max"] = float(u["mp"])
	u["hp"] = float(u["hp_max"])
	u["mp"] = float(u["mp_max"])
	u["qi"] = 0.0
	u["pos"] = [0, 0]
	u["facing"] = "S"
	return u


## NPC 按身份预设生成完整人物面板数据；companion 型由外部 companion_db.make_leining 提供。
static func npc_unit(id: String, display_name: String = "") -> Dictionary:
	if not NPCS.has(id):
		return {}
	var cfg: Dictionary = NPCS[id]
	if String(cfg.get("source", "")) == "companion_db":
		return {"id": id, "source": "companion_db", "profile": profile_for(id, "", 1)}
	var lv := int(cfg.get("level", 1))
	var tier := tier_of(id)
	return build_unit(id, display_name if not display_name.is_empty() else id, tier, lv)

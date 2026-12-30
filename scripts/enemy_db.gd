extends RefCounted
## 敌人库（数值层 + 招式层）：《敌人AI设计.md》§1、§2。
##
## 本期口径（用户 2026-12-01 拍板「战斗先做纯逻辑层」）：
##   - 纯数据 + 纯函数：不碰节点、不接 UI、不接战斗循环。战斗接入时只读 make() / skill() / skills_of()。
##   - 数值（2026-12-19 起）：杂兵/精英/头目全部走六维 → 二级属性模板（actor_profile.build_unit），
##     面板与战斗结算同源；六维公式不另写一份，复用 derived_stats.base_from_six（公式唯一来源）。
##     mob_stats()/MOB_TEMPLATE 为旧简化三值口径，仅自检比对用，不再进 make()。
##   - 招式表借《招式数值表》已有的丙档数值（§3 拳法 / §6 状态技），敌人不新造招式体系。
##   - 「妖」（AI-3）按主文档 §7 只留名，这里不生成数据；AI 侧分支已备好。
##
## 已知缺口（不在本文件的职责内，但会影响平衡判断）：
##   主角等级系统已于 2026-12-01 补上（scripts/level.gd，每级 +30 血 / +6 真气 / +5 攻 / +3 防），
##   「同级」基准现在成立：L1 杂兵 150 / 主角 220 = 68%，落在文档 §11 的 60~70%。
##   头目按分档模板（boss_mul=1.5 + 装备/天赋）经公式放大后，同级气血实测 ~155%，
##   已落在 §11 的「≈150%」口径内（2026-12-23 实测，无需再补 hp 系数）。

const DERIVED := preload("res://scripts/derived_stats.gd")
const LEVEL := preload("res://scripts/level.gd")
const ITEM_DB := preload("res://scripts/item_db.gd")
const ACTOR_PROFILE := preload("res://scripts/actor_profile.gd")

const TIER_MOB := "mob"
const TIER_ELITE := "elite"
const TIER_BOSS := "boss"
const TIER_YAO := "yao"
const TIER_ACTOR := "actor"   # 角色型：可入队、也可敌对，走六维那套，不走杂兵模板

## 敌人实战值（《属性结算设计》§6）：杂兵 30 / 精英 200 / 头目 800；妖/高武后期另定。
## 只用于伤害公式的实战差；打赢获得的实战走 practice_gain_of()。
const PRACTICE_OF_TIER := {
	TIER_MOB: 30,
	TIER_ELITE: 200,
	TIER_BOSS: 800,
	TIER_YAO: 0,        # 文档明说后期另定，先给 0 不用编数
	TIER_ACTOR: 0,      # 角色型不作为刷实战对象
}

## 打赢获得的实战（《属性结算设计》§6）：杂兵 3 / 精英 8 / 头目 30；战败不给，上限 3000。
const PRACTICE_GAIN_OF_TIER := {
	TIER_MOB: 3,
	TIER_ELITE: 8,
	TIER_BOSS: 30,
	TIER_YAO: 0,
	TIER_ACTOR: 0,
}

## 战斗职能（role）：决定"它在这场战斗里负责什么"，遭遇编排靠它配平。
## 只有 tier 分不出"这一波缺不缺控制"，所以 tier（强度档）与 role（职能）分开存。
const ROLE_BRUISER := "bruiser"        # 前排压制：逼你处理，不然一直掉血
const ROLE_TANK := "tank"              # 肉盾：血厚防高，逼你换目标或找破防
const ROLE_SKIRMISHER := "skirmisher"  # 游斗：快、脆，抢侧背与后排
const ROLE_CONTROLLER := "controller"  # 控制：减速/破甲/眩晕，改你的节奏
const ROLE_RANGED := "ranged"          # 远程：不动手就一直输出（当前无对应招式，预留）
const ROLE_BOSS := "boss"              # 首领：阶段转换 + 控场

const ROLE_NAMES := {
	ROLE_BRUISER: "前排", ROLE_TANK: "肉盾", ROLE_SKIRMISHER: "游斗",
	ROLE_CONTROLLER: "控制", ROLE_RANGED: "远程", ROLE_BOSS: "首领",
}

## 等级来源（scaling）：同一只怪在不同场景里"怎么定级"。
##   fixed  = 写死（剧情岗、秘境内的怪；玩家练到 30 级回来它还是 3 级）
##   player = 跟随主角（现实场景的野怪；你强它就强，永远有威胁）
## 秘境不走这张表：秘境直接把"秘境等级"传给 make(id, 秘境等级)，见 make_in_dungeon()。
const SCALE_FIXED := "fixed"
const SCALE_PLAYER := "player"

## §1：精英/头目六维基准 = 10 + (L−1)×2，头目再乘 1.5。
const SIX_BASE := 10.0
const SIX_PER_LEVEL := 2.0
const BOSS_SIX_MUL := 1.5

## §1：杂兵「3 值之外的固定值」。只给杂兵用，精英以上全部由六维派生。
const MOB_TEMPLATE := {
	"mp": 40.0, "hit": 90.0, "crit": 5.0, "crit_damage": 150.0,
	"dodge": 5.0, "parry": 3.0, "combo": 0.0, "counter": 0.0,
	"damage_reduce": 0.0, "move": 3.0, "qi_speed": 150.0,
	"status_res": 0.0, "crit_res": 0.0,
	## 文档没给杂兵的这三项，按"杂兵不回血、不带属性"给 0；
	## knowledge 跟角色基准一致取 20，否则闪避公式会凭空少 4%。
	"recover": 0.0, "elem_damage": 0.0, "elem_res": 0.0, "knowledge": 20.0,
}

## 敌人招式表：《招式数值表》§3 拳法 + §6 状态技。
##   power 外功威力（2026-12-09 新口径，伤害公式的 W）；mp 真气；cd 冷却（以行动次数计）；range 射程（格）
##   mul   旧倍率，仅保留兼容 burst_of / 旧调用，不再进伤害公式。
## 威力取值（《属性关联表》§0）：冲拳/崩拳/裂地拳按强弱映射丙30/乙40/甲55（用户 12-09 拍板）；
## 毒砂掌/缠丝手/破甲击文档 §2.1 明确甲中=55（1 重）。均取 1 重，无成长。
##   effect 附加状态 id（status_effects.gd 的键）；chance 附加概率
##   pierce 破防 = 无视防御与招架（§7.2 第 3 步）
## 旧表原件保留作备份/回滚（2026-12-14 迁 JSON）；运行时数据表见文件末尾的加载器。
const LEGACY_SKILLS := {
	"punch": {
		"name": "冲拳", "power": 30.0, "mul": 1.4, "mp": 15, "cd": 0, "range": 1,
		"effect": "", "chance": 1.0, "pierce": false,
	},
	"crush": {
		"name": "崩拳", "power": 40.0, "mul": 2.0, "mp": 40, "cd": 1, "range": 1,
		"effect": "armor_break", "chance": 0.2, "pierce": false,
	},
	"rift": {
		"name": "裂地拳", "power": 55.0, "mul": 2.8, "mp": 80, "cd": 3, "range": 1,
		"effect": "internal", "chance": 1.0, "pierce": true,
	},
	"poison_palm": {
		"name": "毒砂掌", "power": 55.0, "mul": 0.8, "mp": 20, "cd": 0, "range": 1,
		"effect": "poison", "chance": 1.0, "pierce": false,
	},
	"entangle": {
		"name": "缠丝手", "power": 55.0, "mul": 1.2, "mp": 30, "cd": 1, "range": 2,
		"effect": "slow", "chance": 1.0, "pierce": false,
	},
	"armor_break_strike": {
		"name": "破甲击", "power": 55.0, "mul": 1.5, "mp": 35, "cd": 1, "range": 1,
		"effect": "armor_break", "chance": 1.0, "pierce": false,
	},
	## 2026-12-12 后山蛇：低武毒咬，威力按丙档下浮、中毒概率不满（杂兵别太狠）。
	"snake_bite": {
		"name": "毒咬", "power": 22.0, "mul": 1.1, "mp": 8, "cd": 1, "range": 1,
		"effect": "poison", "chance": 0.45, "pierce": false,
	},
}

## 示例敌人（名字按青石镇周边随手起的占位，随时可改；不新增任何势力设定）。
## skills 只列"技能槽里的"，普攻永远可用、不写进来（基本技由 basic 指定，默认直拳）。
## 例：青蛇 basic=snake_bite（毒咬）、野狼 basic=wolf_bite（扑咬），都不耗气、无冷却。
## loot 只登记真的存在的物品 id（自检会拿 item_db 逐条核对，写错会 FAIL）。
const LEGACY_DEFS := {
	"bandit": {
		"name": "山贼", "tier": TIER_MOB, "level": 1, "weapon": "blade",
		"role": ROLE_BRUISER, "scaling": SCALE_PLAYER,
		"skills": ["punch"],
		"loot": [
			{"id": "copper_coin", "min": 8, "max": 15, "chance": 1.0},
			{"id": "dry_ration", "min": 1, "max": 1, "chance": 0.2},
		],
		"desc": "青石镇外拦路的散兵，一把豁口柴刀，全靠人多。",
	},
	## 2026-12-12 后山首只真敌人：杂兵级毒蛇，S 形纯色外观（战场贴图），掉蛇肉/蛇牙。
	"snake": {
		"name": "青蛇", "tier": TIER_MOB, "level": 1, "weapon": "fist",
		"role": ROLE_SKIRMISHER, "scaling": SCALE_PLAYER,
		"move_add": 1,
		"skills": ["snake_bite"],
		"loot": [
			{"id": "snake_meat", "min": 1, "max": 1, "chance": 0.7},
			{"id": "snake_fang", "min": 1, "max": 1, "chance": 0.35},
			{"id": "copper_coin", "min": 3, "max": 8, "chance": 1.0},
		],
		"desc": "后山草丛里的青蛇，咬一口带毒；打怕了会往远处游。",
	},
	"stray_dog": {
		"name": "野狗", "tier": TIER_MOB, "level": 1, "weapon": "fist",
		"role": ROLE_SKIRMISHER, "scaling": SCALE_PLAYER,
		"move_add": 1,
		"skills": [],
		"loot": [
			{"id": "animal_hide", "min": 1, "max": 1, "chance": 0.6},
		],
		"desc": "饿急了的野狗，只会扑咬，落单反而好打。",
	},
	"caobang_thug": {
		"name": "漕帮打手", "tier": TIER_ELITE, "level": 2, "weapon": "blade",
		"role": ROLE_CONTROLLER, "scaling": SCALE_FIXED,
		"skills": ["punch", "entangle", "armor_break_strike"],
		"loot": [
			{"id": "copper_coin", "min": 20, "max": 35, "chance": 1.0},
			{"id": "rope", "min": 1, "max": 1, "chance": 0.3},
		],
		"desc": "漕帮码头上的老手，会用缠丝手绊人，再补一记破甲。",
	},
	"quarry_foreman": {
		"name": "采石场把头", "tier": TIER_ELITE, "level": 3, "weapon": "fist",
		"role": ROLE_TANK, "scaling": SCALE_FIXED,
		"skills": ["punch", "crush", "poison_palm"],
		"loot": [
			{"id": "stone_piece", "min": 2, "max": 3, "chance": 1.0},
			{"id": "copper_coin", "min": 30, "max": 50, "chance": 1.0},
		],
		"desc": "管着采石场的一双铁拳，崩拳带破甲，掌上还有毒。",
	},
	"caobang_helmsman": {
		"name": "漕帮舵主", "tier": TIER_BOSS, "level": 4, "weapon": "blade",
		"role": ROLE_BOSS, "scaling": SCALE_FIXED,
		"skills": ["crush", "rift", "entangle", "armor_break_strike"],
		"loot": [
			{"id": "copper_coin", "min": 80, "max": 120, "chance": 1.0},
			{"id": "silver", "min": 1, "max": 1, "chance": 0.5},
		],
		"desc": "漕帮一条船的主事人，血到一半换打法，破防绝式专治硬扛。",
	},
}

## 遭遇表：单只怪没有设计意义，组合才有。
## waves 是波次列表，每波是敌人 id 数组；同波一起出场，清完进下一波。
## scale=fixed 时必须给 level（这一场写死几级），scale=player 时按主角等级现算。
const LEGACY_ENCOUNTERS := {
	"road_ambush": {
		"name": "官道劫道",
		"desc": "两个山贼堵住路口；打急了会再喊来一条野狗。",
		"scale": SCALE_PLAYER,
		"waves": [
			["bandit", "bandit"],
			["bandit", "bandit", "stray_dog"],
		],
	},
	"quarry_shift": {
		"name": "采石场工地",
		"desc": "把头压阵，两条野狗在料堆间窜；先清狗再围把头。",
		"scale": SCALE_FIXED, "level": 3,
		"waves": [
			["stray_dog", "stray_dog"],
			["quarry_foreman", "stray_dog"],
		],
	},
	"dock_clear": {
		"name": "码头清场",
		"desc": "两个打手先上，舵主在船头看着；打过第一波他才下场。",
		"scale": SCALE_FIXED, "level": 4,
		"waves": [
			["caobang_thug", "caobang_thug"],
			["caobang_helmsman"],
		],
	},
	"bandit_camp": {
		"name": "山寨前哨",
		"desc": "三层人堆：先散兵、再打手带狗、最后把头堵门。",
		"scale": SCALE_FIXED, "level": 2,
		"waves": [
			["bandit", "bandit", "bandit"],
			["bandit", "caobang_thug", "stray_dog"],
			["quarry_foreman"],
		],
	},
}


## 运行时数据表：从 data/enemies.json 加载，类首次加载即就绪；失败回退四张旧表。
const ENEMIES_PATH := "res://data/enemies.json"
static var _enemy_tables: Dictionary = _load_enemy_tables()

static func _load_enemy_tables() -> Dictionary:
	var fallback := {
		"DEFS": LEGACY_DEFS.duplicate(true), "SKILLS": LEGACY_SKILLS.duplicate(true),
		"ENCOUNTERS": LEGACY_ENCOUNTERS.duplicate(true), "DUNGEONS": LEGACY_DUNGEONS.duplicate(true),
	}
	var f := FileAccess.open(ENEMIES_PATH, FileAccess.READ)
	if f == null:
		push_warning("enemy_db: 打不开 %s，回退四张旧表" % ENEMIES_PATH)
		return fallback
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY or (parsed as Dictionary).is_empty():
		push_warning("enemy_db: %s 解析失败/空表，回退四张旧表" % ENEMIES_PATH)
		return fallback
	var d: Dictionary = parsed
	for k in ["DEFS", "SKILLS", "ENCOUNTERS", "DUNGEONS"]:
		if not d.has(k) or typeof(d[k]) != TYPE_DICTIONARY or (d[k] as Dictionary).is_empty():
			push_warning("enemy_db: %s 缺 %s，该表回退旧表" % [ENEMIES_PATH, k])
			d[k] = fallback[k]
	return d

static var DEFS: Dictionary = _enemy_tables["DEFS"]
static var SKILLS: Dictionary = _enemy_tables["SKILLS"]
static var ENCOUNTERS: Dictionary = _enemy_tables["ENCOUNTERS"]
static var DUNGEONS: Dictionary = _enemy_tables["DUNGEONS"]
## 地区 → 特色掉落物（2026-12-23）：采石场=淬铁砂 / 后山山贼=粗木碎屑 / 漕帮码头=水浸麻絮。
static var REGIONS: Dictionary = _enemy_tables.get("REGIONS", {})


## 档位 → AI 档（§3）：杂兵 AI-0、精英 AI-1、头目 AI-2、妖 AI-3。
static func ai_of_tier(tier: String) -> int:
	match tier:
		TIER_ELITE: return 1
		TIER_BOSS: return 2
		TIER_YAO: return 3
	return 0


## §1 杂兵简化值：气血 / 攻击 / 防御。
static func mob_stats(level: int) -> Dictionary:
	var l := maxi(1, level)
	return {
		"hp": 150.0 + float(l - 1) * 20.0,
		"atk": 28.0 + float(l - 1) * 4.0,
		"def": 12.0 + float(l - 1) * 2.0,
	}


## §1 精英/头目六维：各维 = 10 + (L−1)×2，头目再 ×1.5。
static func six_of(tier: String, level: int) -> Dictionary:
	var v := SIX_BASE + float(maxi(1, level) - 1) * SIX_PER_LEVEL
	if tier == TIER_BOSS:
		v *= BOSS_SIX_MUL
	## 六维取整：文档里的六维是整数轴（加点单位 1 点），别留 16.5 这种值。
	v = floorf(v)
	return {
		"strength": v, "agility": v, "constitution": v,
		"wisdom": v, "fortune": v, "will": v,
	}


## 生成一个敌人的完整战斗数据。id 不认识返回空字典（调用方自己判空）。
## level_override ≥ 1 时覆盖 DEFS 里写死的等级（同一模板换难度用）。
static func make(id: String, level_override: int = -1) -> Dictionary:
	if not DEFS.has(id):
		return {}
	var d: Dictionary = DEFS[id]
	var tier := String(d.get("tier", TIER_MOB))
	var lv := int(d.get("level", 1))
	if level_override >= 1:
		lv = level_override

	var out := {
		"id": id,
		"name": String(d.get("name", id)),
		"tier": tier,
		"role": String(d.get("role", ROLE_BRUISER)),
		"scaling": String(d.get("scaling", SCALE_FIXED)),
		"level": lv,
		"weapon": String(d.get("weapon", "fist")),
		"ai": ai_of_tier(tier),
		"desc": String(d.get("desc", "")),
		## 普攻招式 id（默认直拳）：青蛇毒咬、野狼扑咬走这里，不占技能槽/不耗气。
		"basic_attack": String(d.get("basic", "punch")),
		"skills": (d.get("skills", []) as Array).duplicate(),
		"statuses": [],
		"alive": true,
		"exp": exp_of(tier, lv),
		"practice": practice_of(tier),
		"loot": (d.get("loot", []) as Array).duplicate(true),
		## 属性/抗性：文档没给具体怪的属性归属，默认空 = 无克制、无抗性。
		## 以后某只怪要吃属性弱点，在它的 DEFS 里加 element / elem_resist 即可。
		"element": String(d.get("element", "")),
		"elem_resist": (d.get("elem_resist", {}) as Dictionary).duplicate(true),
		"immunities": (d.get("immunities", []) as Array).duplicate(),
	}

	## 分档人物属性模板（2026-12-19 定，当晚扩到全档）：
	##   所有敌人（杂兵/精英/头目）统一走 actor_profile.build_unit——
	##   六维 → 二级属性 → 等级成长 + 装备/武学被动/天赋，面板与战斗结算同源。
	##   2026-12-19 用户要求「杂兵也走六维公式」，故撤掉杂兵的 mob_stats 简化三值分支；
	##   mob_stats()/MOB_TEMPLATE 保留为历史口径常量（仅自检比对用），不再进 make()。
	var mods: Dictionary = d.get("mods", {})
	var u := ACTOR_PROFILE.build_unit(id, String(d.get("name", id)), tier, lv, mods)
	for k in u:
		if k in ["id", "name", "tier", "skills", "exp", "practice", "loot",
				"element", "elem_resist", "immunities", "desc", "ai", "role", "scaling"]:
			continue
		out[k] = u[k]
	out["six"] = u["six"]
	out["profile"] = u["profile"]
	if d.has("move_add"):
		out["move"] = float(out.get("move", 3.0)) + float(d["move_add"])
	return out


## 一次生成一组（同模板不同等级也走这里）：["bandit", "bandit", "caobang_thug"]
static func party(ids: Array) -> Array:
	var out: Array = []
	for raw in ids:
		var e := make(String(raw))
		if not e.is_empty():
			out.append(e)
	return out


# ---------------- 等级来源：固定 / 跟随主角 / 秘境 ----------------

## 击杀经验。文档没给经验表，这是本项目暂定：杂兵 L1 给 20，
## 与升级曲线 100+50×(L−1) 配平 —— 清 5 只杂兵升第一级。
## 精英 ×3、头目 ×10、妖 ×6（妖还没数据，先把系数留下）。
static func exp_of(tier: String, level: int) -> int:
	var base := 20 + 10 * (maxi(1, level) - 1)
	match tier:
		TIER_ELITE:
			return base * 3
		TIER_BOSS:
			return base * 10
		TIER_YAO:
			return base * 6
	return base


## 该档敌人自身的实战值（伤害公式里作为对手实战）。
static func practice_of(tier: String) -> int:
	return int(PRACTICE_OF_TIER.get(tier, 0))


## 打赢该档敌人获得的实战；战败由调用方不调用，上限 3000 由主角侧钳制。
static func practice_gain_of(tier: String) -> int:
	return int(PRACTICE_GAIN_OF_TIER.get(tier, 0))


## 现实野怪的跟随粒度：每 5 级跳一档（用户 2026-12-01 拍板，替代原来的逐级跟随）。
const FOLLOW_STEP := 5


## 把玩家等级折成"档尾"（1~5→5，6~10→10，11~15→15…）。
## 2026-12-20 用户改：原档首（1~5→1）让怪永远比玩家低一档，观感上"青蛇该是5级"对不上；
## 改档尾后怪与玩家同档的最高一级（如青蛇 L5），野怪更有分量。
## 注意：档尾会让低级玩家面对高一档的怪（1 级玩家遇 L5 怪），难度前移 —— 这是用户明确选择。
## 用取模写，回避 GDScript 的整数除法告警。
static func follow_level(player_level: int) -> int:
	var lv := maxi(1, player_level)
	return lv + (FOLLOW_STEP - 1) - (lv - 1) % FOLLOW_STEP


## 按"这只怪在当前场景怎么定级"生成。
##   scaling=player → 按主角等级**分档**跟随（现实场景：路上的野怪随玩家变强，但只按 5 级一档跳）
##   scaling=fixed  → 用 DEFS 里写死的等级（剧情岗、固定关卡）
## 秘境的怪不要走这里，走 make_in_dungeon(id, 秘境等级)。
##
## 副作用提醒（不是 bug）：分档后同为 L1 的怪在玩家 L5 时仍是 L1，
## 经验按怪自己等级算，所以那时打它只给 20 点 —— 想升级得往更高档的区域或秘境走。
static func make_for(id: String, player_level: int) -> Dictionary:
	if not DEFS.has(id):
		return {}
	var d: Dictionary = DEFS[id]
	if String(d.get("scaling", SCALE_FIXED)) == SCALE_PLAYER:
		return make(id, follow_level(player_level))
	return make(id)


## 秘境：等级由秘境定，怪自己写死多少都不算数。
## 同一只山贼在 L3 秘境里就是 3 级，玩家 20 级进来它还是 3 级 —— 秘境是"回头刷"的地方。
static func make_in_dungeon(id: String, dungeon_level: int) -> Dictionary:
	return make(id, maxi(1, dungeon_level))


## 一场遭遇：返回 {"id","name","desc","scale","level","waves":[[敌人...],...]}。
## 波次里每个敌人都已按这场遭遇的定级方式生成完毕，战斗层直接用。
## scale=player 的遭遇同样走 follow_level()，与 make_for() 是同一个档位定义。
static func encounter(enc_id: String, player_level: int) -> Dictionary:
	if not ENCOUNTERS.has(enc_id):
		return {}
	var e: Dictionary = ENCOUNTERS[enc_id]
	var lv := follow_level(player_level)
	if String(e.get("scale", SCALE_FIXED)) == SCALE_FIXED:
		lv = maxi(1, int(e.get("level", 1)))
	var waves: Array = []
	for w in e.get("waves", []):
		var units: Array = []
		for raw in w:
			var u := make(String(raw), lv)
			if not u.is_empty():
				units.append(u)
		waves.append(units)
	return {
		"id": enc_id,
		"name": String(e.get("name", enc_id)),
		"desc": String(e.get("desc", "")),
		"scale": String(e.get("scale", SCALE_FIXED)),
		"level": lv,
		"waves": waves,
	}


## 秘境：一张表定"这个秘境几级、里面串哪几场遭遇"。
## 秘境内的怪**一律按秘境等级生成**，与玩家等级无关 —— 这是"回头刷"的设计前提：
## 玩家 20 级回 L3 秘境，怪还是 L3，打起来轻松但仍有收益（经验按 L3 算，掉落照掉）。
## 反过来，低级玩家进高级秘境就是送死，这是秘境天然的难度门。
const LEGACY_DUNGEONS := {
	"bandit_trail": {
		"name": "山寨后山", "level": 2,
		"encounters": ["bandit_camp"],
		"desc": "山贼运货的小道，三层人堆，越往里越挤。",
	},
	"old_quarry": {
		"name": "废弃矿洞", "level": 3,
		"encounters": ["quarry_shift"],
		"desc": "塌了半边的采石场，把头带着狗还在守。",
	},
	"dock_warehouse": {
		"name": "码头货栈", "level": 4,
		"encounters": ["dock_clear"],
		"desc": "漕帮堆货的仓房，打手看门，舵主在里间。",
	},
}

## 生成一个秘境的完整波次链：把表里每场遭遇的波次按顺序串起来。
## 返回 {"id","name","level","desc","waves":[[敌人...],...]}；不认识的 id 返回空字典。
static func dungeon(dun_id: String) -> Dictionary:
	if not DUNGEONS.has(dun_id):
		return {}
	var d: Dictionary = DUNGEONS[dun_id]
	var lv := maxi(1, int(d.get("level", 1)))
	var waves: Array = []
	for eid in d.get("encounters", []):
		var enc_id := String(eid)
		if not ENCOUNTERS.has(enc_id):
			continue
		for w in (ENCOUNTERS[enc_id] as Dictionary).get("waves", []):
			var units: Array = []
			for raw in w:
				var u := make(String(raw), lv)   # 强制秘境等级，不信遭遇表自己的 level
				if not u.is_empty():
					units.append(u)
			if not units.is_empty():
				waves.append(units)
	return {
		"id": dun_id,
		"name": String(d.get("name", dun_id)),
		"level": lv,
		"desc": String(d.get("desc", "")),
		"waves": waves,
	}


## 战斗结算用：这场胜利给多少经验。掉落表原样带出，掷骰交给调用方（可重放）。
static func reward_of(enemy: Dictionary) -> Dictionary:
	return {
		"exp": int(enemy.get("exp", 0)),
		"loot": (enemy.get("loot", []) as Array).duplicate(true),
	}


## 掷一次掉落。rng 由调用方给（自检传固定种子，战斗传全局 RNG），数据层不持随机源。
static func roll_loot(enemy: Dictionary, rng) -> Array:
	var out: Array = []
	for raw in enemy.get("loot", []):
		if not (raw is Dictionary):
			continue
		var e: Dictionary = raw
		if rng != null and rng.randf() > float(e.get("chance", 1.0)):
			continue
		var lo := maxi(1, int(e.get("min", 1)))
		var hi := maxi(lo, int(e.get("max", lo)))
		var n := lo
		if hi > lo and rng != null:
			n = int(rng.randi_range(lo, hi))
		out.append({"id": String(e.get("id", "")), "count": n})
	return out


# ---------------- 角色型单位（可入队、也可敌对） ----------------

## 把"一个角色"转成战斗单位。**和主角走同一条公式链**：
##   六维公式 → + 等级自动成长 → + 装备加成 → × 剧情倍率。
##
## 为什么不用 make() 的杂兵/精英模板：
##   1) 数值连续性 —— 她今天替你打架、明天跟你翻脸，气血不能一夜之间从 240 变 150；
##   2) 成长同步 —— 她也会升级/换装备，模板写死的 3 值跟不上；
##   3) 可预测 —— 玩家看过她的面板，就会拿那个面板预测战斗，换公式等于骗人。
##
## power（剧情倍率，默认 1.0）：只乘 hp/atk/def 三项核心，不动命中/闪避/速度/会心。
## 切磋用 0.9、死斗用 1.1 这种是"同一套数值的难度调节"，不是换机制。
## 想让她当"妖/异类"、走独立成长，那要在设定上明确，再另开一条表，不要偷偷混用。
static func actor_unit(id: String, display_name: String, lv: int, six: Dictionary,
		equip_bonus: Dictionary = {}, skills: Array = [], power: float = 1.0) -> Dictionary:
	var at := maxi(1, lv)
	var out := {
		"id": id,
		"name": display_name,
		"tier": TIER_ACTOR,
		"role": ROLE_BRUISER,
		"scaling": SCALE_PLAYER,
		"level": at,
		"weapon": "fist",
		"ai": 1,
		"desc": "",
		"skills": skills.duplicate(),
		"statuses": [],
		"alive": true,
		"power": power,
		"six": six.duplicate(),
		"exp": 0,          # 角色型单位一般不作为刷经验对象，需要时由剧情单独给
		"practice": 0,     # 主角由 hero_from 覆盖；其他角色型单位默认不吃实战机制
		"loot": [],
		"element": "",     # 属性归属由 hero_from / 剧情覆盖；默认无克制
		"elem_resist": {},
		"immunities": [],
	}
	for key in DERIVED.ORDER:
		var k := String(key)
		var v: float = DERIVED.base_from_six(six, k) + LEVEL.growth_at(at, k) \
			+ float(equip_bonus.get(k, 0.0))
		out[k] = v
	for k in ["hp", "atk", "def"]:
		out[k] = float(out[k]) * power
	out["hp_max"] = float(out["hp"])
	out["mp_max"] = float(out["mp"])
	return out


## 招式定义（副本，调用方改了不影响库）。不认识返回空字典。
static func skill(skill_id: String) -> Dictionary:
	if not SKILLS.has(skill_id):
		return {}
	var out: Dictionary = (SKILLS[skill_id] as Dictionary).duplicate(true)
	out["id"] = skill_id
	return out


## 该敌人的普攻招式（不耗气、无冷却；默认直拳）。
## 青蛇=毒咬、野狼=扑咬；普攻永远可用，不受真气/冷却/恐惧影响。
static func basic_attack_of(enemy: Dictionary) -> Dictionary:
	var bid := String(enemy.get("basic_attack", "punch"))
	var out: Dictionary = skill(bid)
	if out.is_empty():
		out = skill("punch")
	if out.is_empty():
		return {}
	out["mp"] = 0
	out["cd"] = 0
	return out


## 该敌人的技能槽（含普攻之外的招式定义）。
static func skills_of(enemy: Dictionary) -> Array:
	var out: Array = []
	for sid in enemy.get("skills", []):
		var s := skill(String(sid))
		if not s.is_empty():
			out.append(s)
	return out


## 威胁度：文档 AI-1 说的「高威胁主力（高攻击/高集气）」量化成一项。
## 权重刻意让攻击主导（2.0）、集气只做次要项，避免一个快但软的单位被当成主力。
static func threat_of(unit: Dictionary) -> float:
	return float(unit.get("atk", 0)) * 2.0 + float(unit.get("qi_speed", 0)) * 0.05


## 该敌人在等级 L 下的期望输出（攻击 × 最高倍率），平衡核对用——沿用旧 mul 评估，
## 与伤害公式的 power 是两码事（这里只比相对威胁，不产生实际伤害）。
static func burst_of(enemy: Dictionary) -> float:
	var best := 1.0
	for s in skills_of(enemy):
		best = maxf(best, float(s.get("mul", 1.0)))
	return float(enemy.get("atk", 0)) * best


## 是否存在该敌人 id（真敌人入口用，2026-12-12）。
static func has_enemy(id: String) -> bool:
	return DEFS.has(id)

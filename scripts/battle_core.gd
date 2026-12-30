extends RefCounted
## 战斗本体（训练人偶验证版）：战棋战场 + 集气行动 + 伤害结算 + 胜负。
##
## 2026-12-03 用户拍板：先做独立战斗场景，用训练人偶把战斗系统验证通，
## 再接 enemy_db.gd 的真敌人；人偶不发经验、不掉物品，不写存档。
##
## 口径来源（2026-12-09 复核，冲突一律以新表为准）：
##   《属性关联表.md》§0 伤害公式（B 公式 / 会心 / 招架 / 命中）——最高优先级
##   《交接日志.md》§2/§3/§13 —— 定稿口径
##   《战斗数值与机制设计.md》§3/§4/§5/§9 —— 仅未被覆盖的章节仍有效
##   旧的 §7.1/§7.2（攻击×倍率−防御 / 破防无视招架 / 侧背击 / 招式分级）整体作废。
##   原件在 D:/像素小游戏/2026-11-11-10-44-33/qingshi/，不在本仓 docs/。
##   《敌人AI设计.md》§1/§2/§3、《招式数值表》§1/§8、《体力系统》§3
##   MOVE_THEN_ATTACK = true（用户 2026-12-01 拍板，enemy_ai.gd:54 同口径）
##
## 三条硬规矩：
##   1. 六维/二级属性唯一来源是 derived_stats.gd，主角过 enemy_db.actor_unit() 进来，
##      这里不另写公式；敌人三层（enemy_db / status_effects / enemy_ai）只读不改。
##   2. 本脚本是纯逻辑，不碰节点、不碰 UI、不碰背包/存档；战斗状态是一次模拟快照。
##   3. 人偶的 exp/loot 一律置 0，战斗结算不调 level.add_exp()，不Roll loot。
##
## 文档未定、本项目暂定的点（写在这里方便以后改）：
##   - 战场 8×6、训练人偶 40 血/1 攻/4 防/0 移动/60 集气，不还手；
##   - 命中/会心/招架用 rng.randf()×100 与百分点比较；伤害取 roundf 且至少 1；
##   - 熟练度按当前武器 id 映射到 8 类（新武器要来 WEAPON_MASTERY 补一行）；
##   - 武学伤害取技能槽 skill1 的 martial.power_of()（外功威力），没装技能就用 enemy_db 的冲拳；
##   - 体力分档的 <10%「精疲力尽」只按 0.7 倍计入战斗，是否禁止开打文档未定，暂不禁。

const ENEMY_DB := preload("res://scripts/enemy_db.gd")
const STATUS := preload("res://scripts/status_effects.gd")
const AI := preload("res://scripts/enemy_ai.gd")
const DERIVED := preload("res://scripts/derived_stats.gd")
const LEVEL := preload("res://scripts/level.gd")
const MASTERY := preload("res://scripts/weapon_mastery.gd")
const TALENT := preload("res://scripts/talent_db.gd")
const ITEM_STATS := preload("res://scripts/item_stats.gd")
## 攻击范围（武器类型 × 品阶）唯一来源；战场瞄准格也是它（battle_field 同一个常量）。
const SKILL_RANGE := preload("res://scripts/skill_range.gd")

const GRID_W := 8
const GRID_H := 6
const GAUGE_MAX := 1000.0

const DUMMY_HP := 40.0
const DUMMY_ATK := 1.0
const DUMMY_DEF := 4.0
const DUMMY_SPEED := 60.0

## 现有武器 id → 兵器熟练度 8 类。没登记的武器按拳掌算。
## 唯一来源搬到 derived_stats.WEAPON_MASTERY（主角与敌人共用，避免两处漂移）。
const WEAPON_MASTERY := DERIVED.WEAPON_MASTERY


# ---------------- 消耗品临时 buff（属性结算设计 §5.1，2026-12-13） ----------------
## buff 结构：{id, name, stat, value, is_percent, duration, unit}。
## unit=round：战斗内按「行动次数」倒计时（本轮只做这个）；unit=hour 探索时辰未接。
## 规则：无抗性削减、同名刷新时长（不叠数值）、异名共存；结算在第⑥层（装备/内功之后）。
## 只作用外功段的攻击/防御 buff 走 stat_mult；资源类 buff 在建单位时进面板。

## 给单位挂一个 buff（同名按 id 刷新时长，不叠数值）。
static func add_buff(unit: Dictionary, buff: Dictionary) -> void:
	if not unit.has("buffs"):
		unit["buffs"] = []
	var arr: Array = unit["buffs"]
	var bid := String(buff.get("id", ""))
	for raw in arr:
		var b: Dictionary = raw
		if String(b.get("id", "")) == bid and not bid.is_empty():
			b["duration"] = int(buff.get("duration", 0))
			return
	arr.append({
		"id": bid, "name": String(buff.get("name", bid)),
		"stat": String(buff.get("stat", "")),
		"value": float(buff.get("value", 0.0)),
		"is_percent": bool(buff.get("is_percent", false)),
		"duration": int(buff.get("duration", 0)),
		"unit": String(buff.get("unit", "round")),
	})


## buff 对某 stat 的乘区/加值。is_percent=true → 返回 (1+Σvalue%)；false → 返回 Σvalue 平值。
## 本轮只有 round buff；unit=hour 的跳过（探索层未接）。
static func buff_stat(unit: Dictionary, stat: String, percent: bool) -> float:
	var sum := 0.0
	for raw in (unit.get("buffs", []) as Array):
		var b: Dictionary = raw
		if String(b.get("unit", "round")) != "round" or String(b.get("stat", "")) != stat:
			continue
		if bool(b.get("is_percent", false)) != percent:
			continue
		sum += float(b.get("value", 0.0))
	return (1.0 + sum / 100.0) if percent else sum


## 行动结束后给该单位的 round buff 倒计时 -1，归零移除。
static func tick_buffs(state: Dictionary, uid: String) -> void:
	var u := unit_of(state, uid)
	if u.is_empty():
		return
	var arr: Array = u.get("buffs", [])
	if arr.is_empty():
		return
	var expired: Array = []
	for i in range(arr.size() - 1, -1, -1):
		var b: Dictionary = arr[i]
		if String(b.get("unit", "round")) != "round":
			continue
		b["duration"] = int(b.get("duration", 0)) - 1
		if int(b.get("duration", 0)) <= 0:
			expired.append(String(b.get("name", b.get("id", ""))))
			arr.remove_at(i)
	for nm in expired:
		_log(state, "%s 的「%s」效果结束" % [String(u.get("name", uid)), String(nm)])


# ---------------- 侧背击（属性关联表 §6，2026-12-13） ----------------
## 攻击者相对目标的方位 → 正/侧/背。dir 用目标指向攻击者的方向（四邻，斜对角归侧击）。
static func flank_of(attacker: Dictionary, target: Dictionary) -> String:
	var ap := AI.pos_of(attacker)
	var tp := AI.pos_of(target)
	var dx := ap.x - tp.x
	var dy := ap.y - tp.y
	# 斜对角（横竖都非 0）归侧击
	if dx != 0 and dy != 0:
		return "side"
	var dir := ""
	if absi(dx) >= absi(dy):
		dir = "E" if dx > 0 else "W"
	else:
		dir = "S" if dy > 0 else "N"
	var facing := String(target.get("facing", ""))
	if dir == facing:
		return "front"
	var opp := {"N": "S", "S": "N", "E": "W", "W": "E"}
	if String(opp.get(facing, "")) == dir:
		return "back"
	return "side"


static func flank_mult(flank: String) -> float:
	match flank:
		"back": return 1.30
		"side": return 1.15
		_: return 1.0


## 看向目标：出手后攻击者转身朝向目标（文档 §6「出手后转身朝目标」）。
static func face_toward(attacker: Dictionary, target: Dictionary) -> void:
	var ap := AI.pos_of(attacker)
	var tp := AI.pos_of(target)
	attacker["facing"] = _face_from_delta(tp.x - ap.x, tp.y - ap.y)


# ---------------- 体力分档（体力系统 §3） ----------------

static func stamina_mult(ratio: float) -> float:
	if ratio >= 0.70:
		return 1.05
	if ratio >= 0.30:
		return 1.0
	if ratio >= 0.10:
		return 0.90
	return 0.70


# ---------------- 建单位 ----------------

## 训练人偶：借 stray_dog 的完整数值垫底，再覆盖成"站着挨打"的靶子。
## exp/loot 明写 0，避免以后有人手滑接了奖励链刷出东西。
static func make_dummy() -> Dictionary:
	var d: Dictionary = ENEMY_DB.make("stray_dog", 1)
	d["id"] = "dummy"
	d["name"] = "训练人偶"
	d["tier"] = "dummy"
	d["role"] = ""
	d["ai"] = -1
	d["passive"] = true
	d["skills"] = []
	d["statuses"] = []
	d["alive"] = true
	d["hp"] = DUMMY_HP
	d["hp_max"] = DUMMY_HP
	d["mp"] = 0.0
	d["mp_max"] = 0.0
	d["atk"] = DUMMY_ATK
	d["def"] = DUMMY_DEF
	d["hit"] = 0.0
	d["dodge"] = 0.0
	d["parry"] = 0.0
	d["crit"] = 0.0
	d["crit_res"] = 0.0
	d["damage_reduce"] = 0.0
	d["move"] = 0.0
	d["qi_speed"] = DUMMY_SPEED
	d["knowledge"] = 0.0
	d["mastery"] = 0.0
	d["stamina_mult"] = 1.0
	d["exp"] = 0
	d["practice"] = 0          # 训练人偶不吃实战机制（档位值由 battle_tiers 提供）
	d["element"] = ""          # 人偶无属性、无抗性、无免疫：属性伤害只靠 NONE 克制 ×1.0
	d["elem_resist"] = {}
	d["immunities"] = []
	d["loot"] = []
	d["pos"] = [5, 3]
	d["facing"] = "W"
	d["qi"] = 0.0
	d["skill"] = ENEMY_DB.skill("punch")
	return d


static func mastery_id_of(equip) -> String:
	if equip == null:
		return "fist"
	var weapon_id := String(equip.item_at("weapon"))
	if weapon_id.is_empty():
		return "fist"
	return String(WEAPON_MASTERY.get(weapon_id, "fist"))


## 主角六维/装备/武学/武道/等级/熟练度/体力 → 战斗单位。
## 真值仍由 main 持有，这里只生成一场战斗用的快照；不写回 level / inventory。
static func hero_from(attrs, lv, equip, martial, wudao, mastery, stamina_ratio: float,
		practice: int = 0, talents: Array = []) -> Dictionary:
	var d := DERIVED.new()
	d.setup(attrs)
	d.setup_equipment(equip)
	d.setup_martial(martial)
	d.setup_wudao(wudao)
	d.setup_level(lv)
	var bonus := {}
	for k in DERIVED.ORDER:
		bonus[String(k)] = d.equip_bonus(String(k)) + d.martial_bonus(String(k)) + d.wudao_bonus(String(k))
	var u: Dictionary = ENEMY_DB.actor_unit("hero", "少侠", lv.level, d.six_values(), bonus)
	## 天赋数值被动（《天赋与属性》§2.3）：资源百分比 ×(1+X%)，面板百分比按百分点加，
	## 平值直接加。会心伤害走 crit_damage_bonus（战斗倍率 = 1.50 + bonus/100），
	## 不叠到面板的 crit_damage=150 上，否则会心系数会翻倍。
	## 主角当前按文档例子只带火灵根（纯亲和，不改面板），其余天赋由自检/未来机缘注入。
	if not talents.is_empty():
		for key in ["atk", "def", "hp", "qi_speed"]:
			var p := TALENT.pct_total(talents, String(key) + "_pct")
			if p > 0.0:
				u[key] = float(u[key]) * (1.0 + p / 100.0)
		for key in ["status_res", "dodge"]:
			var p := TALENT.pct_total(talents, String(key) + "_pct")
			if p > 0.0:
				u[key] = float(u[key]) + p
		var mv := TALENT.flat_total(talents, "move_flat")
		if mv > 0.0:
			u["move"] = float(u.get("move", 0.0)) + mv
		u["hp_max"] = float(u["hp"])
		u["mp_max"] = float(u["mp"])
	u["crit_damage_bonus"] = TALENT.pct_total(talents, "crit_damage_pct")
	## 面板百分比天赋（百分点加法）：命中/会心抗（状态抗/闪避已在上面循环处理）。
	for key in ["hit", "crit_res"]:
		var pk := TALENT.pct_total(talents, String(key) + "_pct")
		if pk > 0.0:
			u[key] = float(u.get(key, 0.0)) + pk
	u["normal_hit_bonus"] = TALENT.pct_total(talents, "normal_hit_pct")
	u["immunities"] = TALENT.immunities(talents)
	u["on_kill_qi"] = TALENT.pct_total(talents, "on_kill_qi")
	u["vs_armor_break_pct"] = TALENT.vs_status_pct(talents, "armor_break")
	## 条件增伤（§0）：用剑/用拳掌/克邪/克妖，resolve_damage 按目标与武器判定后乘外功段。
	var wtype_t := mastery_id_of(equip)
	if wtype_t.is_empty():
		wtype_t = "fist"
	for wt in ["sword", "fist", "blade", "short", "long", "soft"]:
		u["vs_weapon_" + wt + "_pct"] = TALENT.vs_weapon_pct(talents, wt)
	u["vs_ghost_pct"] = 0.0   # 克邪/克妖天赋未入池（内功效果池有，天赋表暂无），留接口
	u["vs_demon_pct"] = 0.0
	u["affinity"] = TALENT.battle_snapshot(talents).get("affinity", {})
	## 主内功效果（good9 批 2026-12-11）：运金离火/幽墟冰心法者，火/冰伤 +50%
	## （《招式数值表》§2.2 主内功效果「属性·火/冰 ×30%」按《天赋与属性》异火口径取 +50%）。
	## 只有装在 main_internal 槽、且已习得才生效；和天赋亲和相加。
	if martial != null:
		var main_id := String(martial.skill_at("main_internal"))
		if main_id == "jinli_fire":
			u["affinity"]["fire"] = float(u["affinity"].get("fire", 0.0)) + 0.5
		elif main_id == "youxu_ice":
			u["affinity"]["ice"] = float(u["affinity"].get("ice", 0.0)) + 0.5
	## 秘宝特殊效果（《物品总表》§1.6）：穿菱花铜镜者每回合开始 30% 清中毒。
	## 只认穿在 relic 槽的那件，背包里有不算（equip.item_at("relic")）。
	var relic_id := String(equip.item_at("relic")) if equip != null else ""
	u["relic_id"] = relic_id
	u["cleansing_poison_chance"] = 30.0 if relic_id == "bronze_mirror" else 0.0
	## 武器类型固有属性里的「减速触发率」（《属性关联表》§9.2.1：软兵 10% 起；
	## 《物品总表》长鞭「命中时 10% 附加减速」）。只认穿在 weapon 槽的那把，
	## 其它武器没这个字段 = 0，不触发。判定在 _strike 里，和武学状态共用抗性算法。
	var wid := String(equip.item_at("weapon")) if equip != null else ""
	u["weapon_id"] = wid
	u["weapon_slow_pct"] = float(ITEM_STATS.of(wid).get("slow", 0.0)) if not wid.is_empty() else 0.0
	var m := stamina_mult(stamina_ratio)
	for key in ["atk", "def", "qi_speed"]:
		u[key] = float(u[key]) * m
	u["stamina_mult"] = m
	u["stamina_ratio"] = stamina_ratio
	## 实战（战斗阅历）：main 持有真值、存档；上限 3000，只影响对敌伤害。
	u["practice"] = clampi(practice, 0, 3000)
	u["hp"] = float(u["hp_max"])
	u["mp"] = float(u["mp_max"])
	u["pos"] = [2, 3]
	u["facing"] = "E"
	u["qi"] = 0.0
	u["statuses"] = []
	u["alive"] = true
	if mastery != null:
		u["mastery"] = float(mastery.value(mastery_id_of(equip)))
		## 兵器类别（"sword"/"blade"/…；空手 = fist）：战斗命中按它涨熟练度。
		u["mastery_id"] = mastery_id_of(equip)
		## 剑心通明：剑法熟练度 +10（天赋加成，不改存档里的 mastery 本体）。
		u["mastery"] += TALENT.mastery_bonus(talents, String(u["mastery_id"]))
	else:
		u["mastery"] = 0.0
		u["mastery_id"] = ""
	## 战斗内 round buff 容器（望禾酒等消耗品临时增益；跨战斗不落盘）。
	u["buffs"] = []

	## 外功威力：取技能槽 skill1（品阶威力表 + 重数成长，见 martial.power_of）。
	## 没学/没装技能时退回 enemy_db 的冲拳，保证主角始终有普攻可用。
	var skill: Dictionary = ENEMY_DB.skill("punch")
	if martial != null:
		var sid := String(martial.skill_at("skill1"))
		if not sid.is_empty() and martial.power_of(sid) > 0.0:
			skill = {
				"id": sid, "name": martial.name_of(sid), "power": martial.power_of(sid),
				"mp": martial.mp_of(sid), "cd": martial.cd_of(sid),
				# 攻击范围按《招式数值表》§2.2：武器类型 × 品阶（skill_range 是唯一来源）。
				# 2026-12-09 修：这里原先写死 1，导致主角这边只按"相邻"判定，
				# 战场瞄准格（battle_field 走 RANGE.cells_for）却是真实范围，两边口径不一致。
				"range": SKILL_RANGE.max_range(sid),
				"effect": "", "chance": 0.0, "pierce": false,
				"martial_id": sid,   # 命中给修为用（§0 修为获取：施展该武学命中一次 +5）
			}
	u["skill"] = skill
	return u


# ---------------- 战场状态 ----------------

static func new_battle(hero: Dictionary, dummy: Dictionary, seed: int = 0,
		allies: Array = []) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	if seed > 0:
		rng.seed = seed
	else:
		rng.randomize()
	# 多英雄助战（2026-12-14）：allies 是额外我方单位（入队伙伴），排在主角之后。
	# 默认空 → 现有 1v1 调用与全部自检完全不变。
	var hero_list: Array = [hero]
	for raw in allies:
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			hero_list.append(raw)
	var state := {
		"grid": {"w": GRID_W, "h": GRID_H, "blocked": []},
		"heroes": hero_list,
		"enemies": [dummy],
		"gauge": {},
		"rng": rng,
		"seed": seed,
		"turn": 0,
		"active": "",
		"moved": false,
		"steps_used": 0,
		"move_cells": {},      # 回合初固定的可达格集（key -> 距起点步数）
		"move_origin": [0, 0],
		"phase": "ongoing",
		"log": [],
		# 表现层事件队列（2026-12-12）：逻辑层只写数据，不碰节点/UI。
		# 目前只有行动前状态结算的掉血，战斗场景每帧消费一次写成头顶飘字。
		"events": [],
		"hero_id": String(hero.get("id", "hero")),
		"dummy_id": String(dummy.get("id", "dummy")),
	}
	# 集气条给所有单位初始化（多英雄时队友也要有），不再只给两个 id。
	for raw in hero_list:
		state["gauge"][String((raw as Dictionary).get("id", ""))] = 0.0
	state["gauge"][state["dummy_id"]] = 0.0
	## 战斗成长（《属性关联表》§0）：真敌人战斗才产修为/熟练度。
	## 训练人偶标记 training = true → _note_growth / settle_growth 全空，
	## 用户 2026-12-09 定：演武场练手可以，但刷不出成长。
	## 2026-12-10 修 P0：原来只认 tier == "dummy"，而演武场三档 tier 是 beast/bandit/boss，
	## 于是打赢演武场会真发修为/熟练度。改为「单位自己声明 training」优先，
	## 兼容老口径 make_dummy()（tier="dummy" 但没这个字段）。
	state["training"] = bool(dummy.get("training", false)) or String(dummy.get("tier", "")) == "dummy"
	state["growth"] = {"exp": {}, "mastery": {}}
	_log(state, "训练人偶：不还手、不发经验、不掉物品。")
	_advance_gauge(state)
	return state


static func _all_units(state: Dictionary) -> Array:
	var out: Array = []
	for u in state.get("heroes", []):
		out.append(u)
	for u in state.get("enemies", []):
		out.append(u)
	return out


static func unit_of(state: Dictionary, uid: String) -> Dictionary:
	for raw in _all_units(state):
		var u: Dictionary = raw
		if String(u.get("id", "")) == uid:
			return u
	return {}


static func active_id(state: Dictionary) -> String:
	return String(state.get("active", ""))


## 单位属于哪一方："hero"（我方，含主角与入队伙伴）/ "enemy"。
## 多英雄助战（2026-12-14）：旧代码用 (id==hero_id) 二值判敌我，队友一上场就会被当敌人。
## 改为按 heroes/enemies 数组归属判定，主角仍是 hero_id 但队友也算我方。
static func side_of(state: Dictionary, uid: String) -> String:
	for raw in state.get("heroes", []):
		if String((raw as Dictionary).get("id", "")) == uid:
			return "hero"
	for raw in state.get("enemies", []):
		if String((raw as Dictionary).get("id", "")) == uid:
			return "enemy"
	# 兼容老档/单测里没进数组的 id：退化到 hero_id 判定
	return "hero" if uid == String(state.get("hero_id", "hero")) else "enemy"


static func is_ally(state: Dictionary, a: String, b: String) -> bool:
	return side_of(state, a) == side_of(state, b)


static func outcome(state: Dictionary) -> String:
	return String(state.get("phase", "ongoing"))


static func _log(state: Dictionary, msg: String) -> void:
	var lines: Array = state.get("log", [])
	lines.append(msg)
	while lines.size() > 30:
		lines.remove_at(0)
	state["log"] = lines


## 表现层事件（纯数据）：战斗场景按队列消费成飘字，自检可直接读，不依赖节点。
static func _push_event(state: Dictionary, ev: Dictionary) -> void:
	if not state.has("events"):
		state["events"] = []
	(state["events"] as Array).append(ev)


static func log_lines(state: Dictionary, n: int = 6) -> Array:
	var lines: Array = state.get("log", [])
	var out: Array = []
	for i in range(maxi(0, lines.size() - n), lines.size()):
		out.append(String(lines[i]))
	return out


static func _check_outcome(state: Dictionary) -> void:
	if String(state.get("phase", "ongoing")) != "ongoing":
		return
	if AI.alive_units(state.get("enemies", [])).is_empty():
		state["phase"] = "victory"
		state["active"] = ""
		_log(state, "胜负已分：击倒训练人偶（无经验、无掉落）。")
	elif AI.alive_units(state.get("heroes", [])).is_empty():
		state["phase"] = "defeat"
		state["active"] = ""
		_log(state, "胜负已分：我方全员力竭，回镇上歇一晚再来。")


## 集气条：每个时间步全体存活单位 +集气速度（吃状态与体力倍率），
## 满 1000 得行动权；多人同时满按溢出量降序，同溢出按 id 稳定排序。
static func _advance_gauge(state: Dictionary) -> void:
	var guard := 0
	while guard < 64 and String(state.get("phase", "ongoing")) == "ongoing":
		guard += 1
		var best := ""
		var best_over := -1.0
		for raw in _all_units(state):
			var u: Dictionary = raw
			if not bool(u.get("alive", true)):
				continue
			var uid := String(u.get("id", ""))
			var speed := float(u.get("qi_speed", 0.0)) * STATUS.stat_mult(u.get("statuses", []), "qi")
			var gauge: Dictionary = state["gauge"]
			gauge[uid] = float(gauge.get(uid, 0.0)) + speed
			var over := float(gauge[uid]) - GAUGE_MAX
			if over < 0.0:
				continue
			if best.is_empty() or over > best_over \
					or (is_equal_approx(over, best_over) and uid < best):
				best = uid
				best_over = over
		if best.is_empty():
			continue   # 还没人满条，继续推时间步
		state["active"] = best
		state["moved"] = false
		state["steps_used"] = 0
		# 暗器/符箓的额外攻击次数按行动重置（§2.1：1+floor(敏捷/20)）。
		reset_throws(state, best)
		state["gauge"][best] = 0.0
		state["turn"] = int(state.get("turn", 0)) + 1
		# 回合初算一次固定可达域；这一手走到哪都只能在这批格里来回调整。
		refresh_move_cells(state, best)
		var actor := unit_of(state, best)
		## 眩晕要在 tick 之前取：dur=1 的硬控本行动就跳过，tick 之后已经被移除了
		var skip_action := STATUS.skips_action(actor.get("statuses", []))
		var tk: Dictionary = STATUS.tick(actor.get("statuses", []), actor)
		if float(tk.get("damage", 0.0)) > 0.0:
			var tick_dmg := float(tk["damage"])
			actor["hp"] = maxf(0.0, float(actor.get("hp", 0.0)) - tick_dmg)
			var ticked: Array = tk.get("ticked", [])
			_push_event(state, {"type": "status_damage", "uid": best,
				"damage": tick_dmg,
				"status": String(ticked[0]) if not ticked.is_empty() else ""})
			_log(state, "%s 行动前状态结算 −%d（%s）" % [
				String(actor.get("name", best)), int(roundf(tick_dmg)),
				STATUS.summary(actor.get("statuses", [])),
			])
		## 寒冷：掉真气上限 ×5%（§9）。真气见底不会致死，所以放在气血判定之前单独扣。
		if float(tk.get("mp_loss", 0.0)) > 0.0:
			actor["mp"] = maxf(0.0, float(actor.get("mp", 0.0)) - float(tk.get("mp_loss", 0.0)))
			_log(state, "%s 行动前受寒 −真气%d" % [
				String(actor.get("name", best)), int(roundf(float(tk["mp_loss"]))),
			])
		if float(actor.get("hp", 0.0)) <= 0.0:
			actor["alive"] = false
			_log(state, "%s 被状态效果击倒" % String(actor.get("name", best)))
			_check_outcome(state)
			continue
		## 秘宝·菱花铜镜：每回合开始 30% 清除自身「中毒」（《物品总表》§1.6）。
		## 放在 tick 之后，让本回合该掉的毒血先结算；免疫/其它状态不受影响。
		var cleanse := float(actor.get("cleansing_poison_chance", 0.0))
		if cleanse > 0.0 and STATUS.has(actor.get("statuses", []), "poison"):
			var rng_c: RandomNumberGenerator = state.get("rng")
			if rng_c == null or rng_c.randf() * 100.0 < cleanse:
				if STATUS.remove_status(actor.get("statuses", []), "poison"):
					_log(state, "%s 铜镜照影，清除「中毒」" % String(actor.get("name", best)))
		if skip_action:
			_log(state, "%s 眩晕，跳过本次行动" % String(actor.get("name", best)))
			continue
		return


## 行动结束：清行动权，再推到下一个能行动的单位。
static func end_action(state: Dictionary, uid: String) -> void:
	if String(state.get("active", "")) != uid:
		return
	state["active"] = ""
	state["moved"] = false
	state["steps_used"] = 0
	## 战斗 buff（unit=round）按持有者自己的行动次数倒计时（§5.1）。
	tick_buffs(state, uid)
	_advance_gauge(state)


## 人偶不接 enemy_ai.decide()：四档 AI 都会还手，和人偶口径冲突。
## 它照样走集气/行动前状态结算，只是行动时直接跳过。
static func passive_turn(state: Dictionary, uid: String) -> Dictionary:
	if String(state.get("active", "")) != uid:
		return {"ok": false, "msg": "现在不是它的行动"}
	_log(state, "%s 不会还手，跳过行动" % String(unit_of(state, uid).get("name", uid)))
	end_action(state, uid)
	return {"ok": true}


# ---------------- 格子与移动 ----------------

static func _key(x: int, y: int) -> String:
	return "%d,%d" % [x, y]


static func _grid_with_units(state: Dictionary, self_id: String) -> Dictionary:
	var grid: Dictionary = (state.get("grid", {}) as Dictionary).duplicate(true)
	var blocked: Array = []
	for k in grid.get("blocked", []):
		blocked.append(String(k))
	for raw in _all_units(state):
		var u: Dictionary = raw
		if not bool(u.get("alive", true)) or String(u.get("id", "")) == self_id:
			continue
		var p := AI.pos_of(u)
		blocked.append(_key(p.x, p.y))
	grid["blocked"] = blocked
	return grid


## 回合初固定可达域（计划书口径，2026-12-06 用户确认覆盖步数账本）：
## 以本回合起点为圆心、按移动力 BFS 一次，结果存 state["move_cells"]。
## 这一手内走到哪都只能在这批格里来回调整，不再按剩余步数缩小。
static func refresh_move_cells(state: Dictionary, uid: String) -> void:
	var u := unit_of(state, uid)
	if u.is_empty():
		state["move_cells"] = {}
		return
	var p := AI.pos_of(u)
	state["move_origin"] = [p.x, p.y]
	## 禁止移动（root）：状态 stat_mult("move")=0 → 移动格集只剩起点。
	var mv := int(float(u.get("move", 0)) * STATUS.stat_mult(u.get("statuses", []), "move"))
	state["move_cells"] = AI.reachable(p, mv, _grid_with_units(state, uid))


## 距回合起点的步数（仅用于 HUD/自检显示，不再是「还能走几步」的闸门）。
## 玩家从远处走回起点时这个数会变小，符合「固定格集内可反复调整」。
static func move_left(state: Dictionary, uid: String) -> int:
	var u := unit_of(state, uid)
	if u.is_empty():
		return 0
	var total := int(float(u.get("move", 0.0)) * STATUS.stat_mult(u.get("statuses", []), "move"))
	var p := AI.pos_of(u)
	var k := "%d,%d" % [p.x, p.y]
	var cells: Dictionary = state.get("move_cells", {})
	var used := int(cells.get(k, state.get("steps_used", 0)))
	return maxi(0, total - used)


## 当前行动者这一手能走的全部格（含起点 0 步）。金格渲染会跳过 0 步那格。
static func reachable(state: Dictionary, uid: String) -> Dictionary:
	if String(state.get("active", "")) != uid:
		return {}
	if String(state.get("phase", "ongoing")) != "ongoing":
		return {}
	var cells: Dictionary = state.get("move_cells", {})
	return cells.duplicate()


static func _face_from_delta(dx: int, dy: int) -> String:
	if absi(dx) >= absi(dy):
		return "E" if dx > 0 else "W"
	return "S" if dy > 0 else "N"


## 固定格集内可反复调整：只要目标格在回合初算出的 move_cells 里就能走，
## 包括走回起点。steps_used 改记「当前格距起点的步数」，只作显示用。
static func move_to(state: Dictionary, uid: String, x: int, y: int) -> Dictionary:
	if String(state.get("active", "")) != uid:
		return {"ok": false, "msg": "还没轮到它行动"}
	var u := unit_of(state, uid)
	var reach: Dictionary = state.get("move_cells", {})
	var k := _key(x, y)
	# 回合起点（cost=0）也在固定格集里。用户 2026-12-06 要求「她原本所站的那一格
	# 也在移动范围内」，所以只要格集里有这一格就能走回去，不再用 cost>0 排除它。
	if not reach.has(k):
		return {"ok": false, "msg": "不在这一手的移动范围内"}
	# 起点格可以走回去（显示用），对手占着的格任何时候都不能进。
	for raw in _all_units(state):
		var o: Dictionary = raw
		if String(o.get("id", "")) == uid or not bool(o.get("alive", true)):
			continue
		var op := AI.pos_of(o)
		if op.x == x and op.y == y:
			return {"ok": false, "msg": "那一格被占着"}
	var old := AI.pos_of(u)
	u["pos"] = [x, y]
	u["facing"] = _face_from_delta(x - old.x, y - old.y)
	state["steps_used"] = int(reach[k])
	state["moved"] = x != int((state.get("move_origin", [-1, -1]) as Array)[0]) \
		or y != int((state.get("move_origin", [-1, -1]) as Array)[1])
	_log(state, "%s 移动到 (%d,%d)，仍在这一手的移动范围内" % [
		String(u.get("name", uid)), x, y])
	return {"ok": true, "msg": ""}


# ---------------- 攻击与伤害（主文档 §7.1/§7.2/§8） ----------------

static func can_attack(state: Dictionary, actor_id: String, target_id: String) -> bool:
	if String(state.get("phase", "ongoing")) != "ongoing":
		return false
	if String(state.get("active", "")) != actor_id:
		return false
	var a := unit_of(state, actor_id)
	var t := unit_of(state, target_id)
	if a.is_empty() or t.is_empty() or not bool(t.get("alive", true)):
		return false
	if is_ally(state, actor_id, target_id):
		return false   # 不能打自己人
	var skill: Dictionary = a.get("skill", ENEMY_DB.skill("punch"))
	var dist := AI.manhattan(AI.pos_of(a), AI.pos_of(t))
	return dist <= maxi(1, int(skill.get("range", 1)))


## 结算顺序（属性关联表 §0，2026-12-09 定稿）：
##   B 公式 → 兵器/常识/武功系数/体力/心情 → 会心 → 实战增伤 → 免伤 → 招架 → 属性额外
## 旧 §7.1/§7.2 的「攻击×倍率−防御 / 保底15% / 破防无视招架 / 侧背击 / 招式分级」已整体作废。
## 实战增伤已接真值（2026-12-09）：(我方 practice − 敌方 practice)×0.01%，封顶 ±30%，
## 只进外功段；主角 practice 由 main 存档注入，敌人按档位填（杂兵30/精英200/头目800）。
## 灵根/属性亲和已接（见下方 affinity 段与 hero_from 的主内功加成）；角色页按属性分池展示。
## 武学固定威力 W 已接 martial.power_of（见 §0 品阶威力表）。
## 群攻溅射（《属性关联表》§5 / 《交接日志》§13，2026-12-09 定）：逐目标独立结算，
## 命中/会心/招架/属性额外各自判定；主目标满伤，溅射目标最终伤害 ×0.5
## （外功段 + 属性额外一起减半）。主目标由 attack_area 按离出手者最近认定。
##
## opts（给自检用，正常战斗全走 roll）：
##   hit: "roll"/"hit"/"miss"; crit: "roll"/"crit"/"none";
##   parry: "roll"/"parry"/"none"; effect: "roll"/"apply"/"none"
##   splash: true = 溅射目标（最终伤害 ×0.5；主目标不要传）
##   （angle 参数保留兼容旧调用，但侧背击本轮不做，不再影响伤害）
static func resolve_damage(state: Dictionary, a: Dictionary, t: Dictionary,
		skill: Dictionary, opts: Dictionary) -> Dictionary:
	var rng: RandomNumberGenerator = state["rng"]
	## W = 外功威力（《属性关联表》§0）：武学固定威力 = 品阶基础 + 重数成长，
	## 普攻 = 25。build_skill_list / actor_unit 已把 power 写进 skill；旧 mul 仅兜底。
	var w := float(skill.get("power", skill.get("mul", 25.0)))
	## 消耗品 buff（§5.1，第⑥层）：攻击/防御 +X% 是资源百分比，先乘面板再进 B 公式；
	## 平值 buff 在建单位时已进面板，这里不重复。
	var atk := float(a.get("atk", 0.0)) * STATUS.stat_mult(a.get("statuses", []), "atk") \
		* buff_stat(a, "atk", true)
	var def := float(t.get("def", 0.0)) * STATUS.stat_mult(t.get("statuses", []), "def") \
		* buff_stat(t, "def", true)
	## B 公式（属性关联表 §0）：A>D 破防走 0.4×(A−D)，否则 W×A/(A+D)。
	## 注意：防御已在分母 A+D 里做乘法减伤，不再有独立「减防」步骤；也没有保底 15%。
	var base := 0.0
	if atk > def:
		base = (w + 0.4 * (atk - def)) * atk / maxf(1.0, atk + def)
	else:
		base = w * atk / maxf(1.0, atk + def)

	## 命中：clamp(命中率 − 闪避率, 10%, 100%)；未命中 → 0 伤害。
	## 稳手天赋「普攻命中 +2%」：只在普攻（skill 无 martial_id）时加，武学不吃。
	var normal_hit := float(a.get("normal_hit_bonus", 0.0)) if String(skill.get("martial_id", "")).is_empty() else 0.0
	var hit_chance := clampf(float(a.get("hit", 90.0)) + normal_hit - float(t.get("dodge", 0.0)), 10.0, 100.0)
	var mode_hit := String(opts.get("hit", "roll"))
	var hit := mode_hit == "hit" or (mode_hit == "roll" and rng.randf() * 100.0 < hit_chance)

	## 会心：概率 = clamp(会心率 − 会心抗性, 0%, 100%)；系数 = 1.50 + Σ会心伤害加成%（百分点）。
	## 会心抗性只减会心率，不减会心伤害。
	var crit_chance := clampf(float(a.get("crit", 0.0)) - float(t.get("crit_res", 0.0)), 0.0, 100.0)
	var mode_crit := String(opts.get("crit", "roll"))
	var crit := mode_crit == "crit" or (mode_crit == "roll" and rng.randf() * 100.0 < crit_chance)
	var crit_mult := 1.0
	if crit:
		crit_mult = 1.50 + float(a.get("crit_damage_bonus", 0.0)) / 100.0

	## 招架：任意攻击命中后按目标招架率判定，成功 → 外功段 ×0.5。
	## 普攻/武学统一，不按招式品质分；破防(pierce)不再无视招架。
	var mode_parry := String(opts.get("parry", "roll"))
	var parry := mode_parry == "parry" or (mode_parry == "roll" \
		and rng.randf() * 100.0 < float(t.get("parry", 0.0)))
	var parry_mult := 0.5 if parry else 1.0

	## 加成项：兵器 0.25%/点、武学常识 0.3%/点（均不封顶）；
	## 武功系数 = 1+六维差×2%（封顶±30%，由数据层算好传 create_mult）。
	## 六维差与体力/心情的逐单位数据接口本轮未接，暂取中性（1.0）。
	var mastery := 1.0 + float(a.get("mastery", 0.0)) * 0.0025
	var knowledge := 1.0 + float(a.get("knowledge", 0.0)) * 0.003
	var create_mult := float(a.get("create_mult", 1.0))
	var stamina := float(a.get("stamina_mult", 1.0))
	var mood := float(a.get("mood_mult", 1.0))
	## 实战增伤：(我方实战−敌方实战)×0.01%，封顶 ±30%（《属性结算设计》§6）。
	## 只进外功段；我方实战低就是减伤。灵根/属性亲和走独立段（见下方），不进此乘区。
	var practice_mult := 1.0 + clampf(
		(float(a.get("practice", 0.0)) - float(t.get("practice", 0.0))) * 0.0001, -0.30, 0.30)
	## 侧背击（§6）：按目标面向与攻击者方位判，斜对角归侧击；只作用外功段。
	var flank := flank_of(a, t)
	var flank_m := flank_mult(flank)
	## 条件增伤（§0）：破军(破甲)已在下方单独乘；这里接「用剑/拳掌」与「克邪/克妖」。
	## 多个条件增伤各乘各的（可叠），只作用外功段。
	var cond := 1.0
	var wtype := String(a.get("mastery_id", ""))
	if wtype.is_empty():
		wtype = "fist"
	cond *= 1.0 + float(a.get("vs_weapon_" + wtype + "_pct", 0.0)) / 100.0
	var tcat := String(t.get("category", ""))
	if tcat == "ghost" or tcat == "yin":
		cond *= 1.0 + float(a.get("vs_ghost_pct", 0.0)) / 100.0
	if tcat == "demon" or tcat == "妖":
		cond *= 1.0 + float(a.get("vs_demon_pct", 0.0)) / 100.0
	var reduce := clampf(float(t.get("damage_reduce", 0.0)), 0.0, 90.0) / 100.0

	## 外功段：B × 各加成 → 会心 → 实战增伤 → 条件增伤 → 侧背击 → 免伤 → 招架。
	var outer := 0.0
	if hit:
		outer = base * mastery * knowledge * create_mult * stamina * mood \
			* crit_mult * practice_mult * cond * flank_m * (1.0 - reduce) * parry_mult
	## 属性额外伤害（2026-12-09 接）：Σ( W × 亲和加成 × 克制 × (1−敌该属性抗性) )。
	## 亲和 = Σ 加成%（无亲和 = 0 → 不触发），与《属性关联表》§0 例子同口径：
	## 火灵根 40% + 青石拳 W30 打金系（火克金 ×1.2、无火抗）→ 30×0.4×1.2 = 14.4。
	## 独立段：不吃会心/实战/免伤/招架，只吃克制与抗性；目标 element 缺省按无克制。
	## 抗性字段 elem_resist 是 {属性id: 百分点}，-100 = 弱点（×2），缺省 0。
	var elem_bonus := 0.0
	## 分属性明细（2026-12-12）：总伤害按属性段合并算，表现层要按属性色分别飘字，
	## 这里保留每段的 {elem, damage}；和 elem_bonus 一样不进会心/实战/免伤/招架乘区。
	var elem_parts: Array = []
	var affinity: Dictionary = a.get("affinity", {})
	var resist: Dictionary = t.get("elem_resist", {})
	for elem in affinity:
		var mult := float(affinity[elem])
		if mult <= 0.0:
			continue
		var cm := TALENT.counter_mult(String(elem), String(t.get("element", "")))
		var res_pct := clampf(float(resist.get(String(elem), 0.0)), -100.0, 100.0)
		var part := w * mult * cm * (1.0 - res_pct / 100.0)
		elem_bonus += part
		elem_parts.append({"elem": String(elem), "damage": part})

	## 破军：对带「破甲」状态的目标伤害 +15%（同名机制取最高，已由 talent_db 汇总）。
	## 按文档写「伤害 +15%」，这里与外功段乘算；属性额外段不吃，保持其独立性。
	var vs_armor := 1.0
	if STATUS.has(t.get("statuses", []), "armor_break"):
		vs_armor = 1.0 + float(a.get("vs_armor_break_pct", 0.0)) / 100.0
	if hit and vs_armor != 1.0:
		outer *= vs_armor
	## 状态易伤（灼烧：受到伤害 +15%，《战斗数值与机制设计》§9）：跟免伤一样只作用外功段，
	## 属性额外段保持独立（不吃任何乘区）。
	var taken := STATUS.stat_mult(t.get("statuses", []), "taken")
	if hit and taken != 1.0:
		outer *= taken
	## 群攻溅射：溅射目标在该目标自己的最终伤害上 ×0.5（外功段+属性额外一起减半）。
	## 逐目标独立判定已在上面完成，这里只缩放最后那一步，不改命中/会心/招架结果。
	var splash_mult := 0.5 if bool(opts.get("splash", false)) else 1.0
	if splash_mult != 1.0:
		for raw in elem_parts:
			var ep: Dictionary = raw
			ep["damage"] = float(ep["damage"]) * splash_mult
	var dmg := 0.0
	if hit:
		dmg = maxf(1.0, roundf((outer + elem_bonus) * splash_mult))
	return {
		"hit": hit, "crit": crit, "parry": parry,
		"base": base, "outer": outer, "elem": elem_bonus,
		"elem_parts": elem_parts,
		"damage": dmg, "crit_mult": crit_mult, "splash_mult": splash_mult,
		"practice_mult": practice_mult,
		"flank": flank, "flank_mult": flank_m, "cond_mult": cond,
	}


## 单体命中：只做一次伤害/状态结算，不改行动权（由 attack / attack_area 统一收尾）。
static func _strike(state: Dictionary, a: Dictionary, t: Dictionary,
		skill: Dictionary, opts: Dictionary) -> Dictionary:
	var r: Dictionary = resolve_damage(state, a, t, skill, opts)
	if not bool(r.get("hit", false)):
		_log(state, "%s 使用%s，未命中" % [
			String(a.get("name", a.get("id", ""))), String(skill.get("name", "攻击")),
		])
		return {"hit": false, "damage": 0.0, "detail": r}

	var dmg := float(r.get("damage", 0.0))
	t["hp"] = maxf(0.0, float(t.get("hp", 0.0)) - dmg)
	var flags := ""
	if bool(r.get("crit", false)):
		flags += " ·会心"
	if bool(r.get("parry", false)):
		flags += " ·被招架"
	if bool(opts.get("splash", false)):
		flags += " ·溅射"
	var fl := String(r.get("flank", "front"))
	if fl == "back":
		flags += " ·背击"
	elif fl == "side":
		flags += " ·侧击"
	_log(state, "%s 以%s命中%s −%d%s" % [
		String(a.get("name", a.get("id", ""))), String(skill.get("name", "攻击")),
		String(t.get("name", t.get("id", ""))), int(roundf(dmg)), flags,
	])
	if float(t.get("hp", 0.0)) <= 0.0:
		t["alive"] = false
		_log(state, "%s 倒下" % String(t.get("name", t.get("id", ""))))

	## 战斗成长（《属性关联表》§0）：命中即记——武学 +5 修为、兵器 +0.2 熟练度。
	## 群攻每个被命中的目标都算一次「命中一次」；训练人偶不记（state.training）。
	_note_growth(state, a, skill)

	## 状态在 §7.2 第 8 步（免伤之后）掷概率；概率由 STATUS 的口径先削抗性。
	var effect := String(skill.get("effect", ""))
	if not effect.is_empty() and bool(t.get("alive", true)) and String(opts.get("effect", "roll")) != "none":
		var chance := STATUS.chance_after_resist(float(skill.get("chance", 1.0)), float(t.get("status_res", 0.0)))
		if String(opts.get("effect", "roll")) == "apply" \
				or (String(opts["effect"]) == "roll" and state["rng"].randf() <= chance):
			var six: Dictionary = t.get("six", {})
			var applied: Dictionary = STATUS.apply(t.get("statuses", []), effect, {
				"status_res": float(t.get("status_res", 0.0)),
				"will": float(six.get("will", 10.0)),
				"src_atk": float(a.get("atk", 0.0)),
				"immune": t.get("immunities", []),
			})
			if bool(applied.get("ok", false)):
				_log(state, "%s 附带%s（%d 次行动）" % [
					String(t.get("name", t.get("id", ""))), effect, int(applied.get("duration", 0)),
				])
	## 软兵（长鞭）固有属性「命中时 X% 附加减速」：与武学外功效果共用同一套状态判定
	## （先按目标状态抗性削减几率，见 §7）。
	var wslow := float(a.get("weapon_slow_pct", 0.0))
	if wslow > 0.0 and bool(t.get("alive", true)) \
			and String(opts.get("effect", "roll")) != "none":
		var wc := STATUS.chance_after_resist(wslow, float(t.get("status_res", 0.0)))
		if String(opts.get("effect", "roll")) == "apply" or state["rng"].randf() <= wc:
			var six_w: Dictionary = t.get("six", {})
			var w_applied: Dictionary = STATUS.apply(t.get("statuses", []), "slow", {
				"status_res": float(t.get("status_res", 0.0)),
				"will": float(six_w.get("will", 10.0)),
				"src_atk": float(a.get("atk", 0.0)),
				"immune": t.get("immunities", []),
			})
			if bool(w_applied.get("ok", false)):
				_log(state, "%s 的兵刃附带减速（%d 次行动）" % [
					String(t.get("name", t.get("id", ""))), int(w_applied.get("duration", 0)),
				])
	## 杀伐果断：击杀敌人后集气 +100（state.gauge，封顶由 advance_gauge 统一管）。
	var on_kill := float(a.get("on_kill_qi", 0.0))
	if on_kill > 0.0 and not bool(t.get("alive", true)):
		var aid := String(a.get("id", ""))
		if state.has("gauge"):
			(state["gauge"] as Dictionary)[aid] = float(
				(state["gauge"] as Dictionary).get(aid, 0.0)) + on_kill
		_log(state, "%s 击杀回气 +%d" % [String(a.get("name", aid)), int(on_kill)])
	## 出手后转身朝向目标（§6）：伤害/状态都结算完再转，避免影响本次侧背击判定。
	face_toward(a, t)
	return {"hit": true, "damage": dmg, "detail": r,
		"splash": bool(opts.get("splash", false))}


## 战斗成长记账（《属性关联表》§0「修为获取」「兵器熟练度成长」）：
##   - 施展该武学命中一次 → 该武学 +5 修为（普攻没有 martial_id，不记）
##   - 用该类型兵器命中一次（含普攻；空手计拳掌）→ 该类别 +0.2 熟练度
## 训练人偶（state.training）一律不记，演武场刷不出成长。
static func _note_growth(state: Dictionary, a: Dictionary, skill: Dictionary) -> void:
	if bool(state.get("training", true)):
		return
	if not state.has("growth"):
		state["growth"] = {"exp": {}, "mastery": {}}
	var g: Dictionary = state["growth"]
	var mid := String(skill.get("martial_id", ""))
	if not mid.is_empty():
		var e: Dictionary = g["exp"]
		e[mid] = int(e.get(mid, 0)) + 5
	var wid := String(a.get("mastery_id", ""))
	if not wid.is_empty():
		var m: Dictionary = g["mastery"]
		m[wid] = float(m.get(wid, 0.0)) + 0.2


## 战斗结束结算成长：返回 {"exp": {武学 id: 修为}, "mastery": {兵器类: 增量}}。
## 每场战斗里用过的兵器类别再各 +1（§0「一场战斗结束，本场用过该类型兵器 +1」）。
## 训练人偶返回空表。
static func settle_growth(state: Dictionary) -> Dictionary:
	if bool(state.get("training", true)) or not state.has("growth"):
		return {"exp": {}, "mastery": {}}
	var g: Dictionary = state["growth"]
	var exp_map: Dictionary = (g.get("exp", {}) as Dictionary).duplicate()
	var mst: Dictionary = {}
	for k in (g.get("mastery", {}) as Dictionary):
		mst[String(k)] = float((g["mastery"] as Dictionary)[k]) + 1.0
	return {"exp": exp_map, "mastery": mst}


static func attack(state: Dictionary, actor_id: String, target_id: String,
		opts: Dictionary = {}) -> Dictionary:
	if not can_attack(state, actor_id, target_id):
		return {"ok": false, "msg": "够不着 / 还没轮到 / 已分胜负"}
	var a := unit_of(state, actor_id)
	var t := unit_of(state, target_id)
	var skill: Dictionary = a.get("skill", ENEMY_DB.skill("punch"))
	var cost := int(skill.get("mp", 0))
	if float(a.get("mp", 0.0)) < float(cost):
		return {"ok": false, "msg": "真气不足，改用调息"}
	a["mp"] = float(a.get("mp", 0.0)) - float(cost)
	var r := _strike(state, a, t, skill, opts)
	_check_outcome(state)
	end_action(state, actor_id)
	return {
		"ok": true, "hit": bool(r.get("hit", false)), "damage": float(r.get("damage", 0.0)),
		"msg": "" if bool(r.get("hit", false)) else "未命中", "detail": r.get("detail", {}),
	}


## 方向群攻：真气只扣一次、行动只结束一次，命中逐个目标结算。
## 目标格由 skill_range 算出，调用方保证是自己人以外的单位。
## 2026-12-09《属性关联表》§5：主目标满伤、溅射目标 ×0.5。用户拍板"离自己最近的满伤"——
## 主目标 = 离出手者曼哈顿距离最近的存活目标（距离并列时取 target_ids 里靠前的那个），
## 其余目标传 splash=true。逐目标仍各自判定命中/会心/招架/属性额外。
static func attack_area(state: Dictionary, actor_id: String, target_ids: Array,
		opts: Dictionary = {}) -> Dictionary:
	if String(state.get("phase", "ongoing")) != "ongoing":
		return {"ok": false, "msg": "战斗已结束"}
	if String(state.get("active", "")) != actor_id:
		return {"ok": false, "msg": "还没轮到它行动"}
	if target_ids.is_empty():
		return {"ok": false, "msg": "那个方向没有目标"}
	var a := unit_of(state, actor_id)
	if a.is_empty():
		return {"ok": false, "msg": "出手的人不存在"}
	var skill: Dictionary = a.get("skill", ENEMY_DB.skill("punch"))
	var cost := int(skill.get("mp", 0))
	if float(a.get("mp", 0.0)) < float(cost):
		return {"ok": false, "msg": "真气不足，改用调息"}
	a["mp"] = float(a.get("mp", 0.0)) - float(cost)

	## 先筛出会真挨打的目标，再用曼哈顿距离挑主目标（离出手者最近者满伤）。
	## 距离并列取靠前的一个；只有一个目标时不溅射。
	var valid: Array = []
	for raw in target_ids:
		var tid := String(raw)
		var t := unit_of(state, tid)
		if t.is_empty() or not bool(t.get("alive", true)):
			continue
		if is_ally(state, actor_id, tid):
			continue
		valid.append(tid)
	var a_pos := AI.pos_of(a)
	var main_tid := ""
	var best_dist := 1 << 30
	for raw in valid:
		var tid := String(raw)
		var d := AI.manhattan(a_pos, AI.pos_of(unit_of(state, tid)))
		if d < best_dist:
			best_dist = d
			main_tid = tid

	var results: Array = []
	var total := 0.0
	for raw in valid:
		var tid := String(raw)
		var t := unit_of(state, tid)
		var splash := valid.size() > 1 and tid != main_tid
		var one_opts := opts.duplicate()
		one_opts["splash"] = splash
		var one := _strike(state, a, t, skill, one_opts)
		total += float(one.get("damage", 0.0))
		results.append({"target": tid, "hit": bool(one.get("hit", false)),
			"damage": float(one.get("damage", 0.0)), "splash": splash,
			"detail": one.get("detail", {})})
	_check_outcome(state)
	end_action(state, actor_id)
	return {"ok": true, "damage": total, "results": results,
		"main_target": main_tid, "msg": ""}


## 调息（§5）：花一次行动，回 20% 真气上限 + 5% 气血上限。
static func rest(state: Dictionary, uid: String) -> Dictionary:
	if String(state.get("active", "")) != uid:
		return {"ok": false, "msg": "还没轮到它行动"}
	var u := unit_of(state, uid)
	var mp_gain := float(u.get("mp_max", 0.0)) * 0.20
	var hp_gain := float(u.get("hp_max", 0.0)) * 0.05
	u["mp"] = minf(float(u.get("mp_max", 0.0)), float(u.get("mp", 0.0)) + mp_gain)
	u["hp"] = minf(float(u.get("hp_max", 0.0)), float(u.get("hp", 0.0)) + hp_gain)
	_log(state, "%s 调息：真气 +%d，气血 +%d" % [
		String(u.get("name", uid)), int(roundf(mp_gain)), int(roundf(hp_gain)),
	])
	end_action(state, uid)
	return {"ok": true, "mp_gain": mp_gain, "hp_gain": hp_gain}


## 结算口径：人偶固定空奖励。真敌人接进来时由调用方自己走 reward_of/roll_loot，
## 训练人偶这条路径永远不碰 level.add_exp()。
static func reward_of(_state: Dictionary) -> Dictionary:
	return {"exp": 0, "loot": []}


# ---------------- 暗器 / 符箓（招式数值表 §2.1）----------------
## 每回合可额外发动次数 = 1 + floor(敏捷 / 20)。次数存在单位上，回合切换时重置；
## 「额外攻击」不占主行动 —— 不调 end_action，也不动集气条。
const THROWS_PER_ROUND_BASE := 1
const THROWS_AGI_STEP := 20.0


static func throw_limit(unit: Dictionary) -> int:
	var agi := float(unit.get("agi", unit.get("agility", 0.0)))
	return THROWS_PER_ROUND_BASE + int(floor(agi / THROWS_AGI_STEP))


static func throws_left(state: Dictionary, uid: String) -> int:
	var u := unit_of(state, uid)
	if u.is_empty() or String(state.get("phase", "")) != "ongoing":
		return 0
	if not state.has("throws_used"):
		state["throws_used"] = {}
	var used: Dictionary = state["throws_used"]
	return maxi(0, throw_limit(u) - int(used.get(uid, 0)))


## 重置某单位的额外攻击次数（回合开始时调；不重置行动/集气）。
static func reset_throws(state: Dictionary, uid: String) -> void:
	if not state.has("throws_used"):
		state["throws_used"] = {}
	(state["throws_used"] as Dictionary)[uid] = 0


## 掷暗器 / 贴符箓。def 来自 ItemStats.of(item_id)：thrown=true + thrown_effect +
## thrown_fixed。伤害按 §2.1「攻击×0.5 + 品阶固定值」，不走 resolve_damage 的
## 命中/招架/侧背击那一套（暗器是补充手段，别把主战斗公式重复算一遍）。
## 附加状态复用 STATUS.apply（定力免疫、状态抗性削减都在那里）。
static func throw_item(state: Dictionary, uid: String, target_id: String,
		item_id: String, def: Dictionary) -> Dictionary:
	if String(state.get("phase", "")) != "ongoing":
		return {"ok": false, "msg": "战斗已结束"}
	if String(state.get("active", "")) != uid:
		return {"ok": false, "msg": "还没轮到它行动"}
	if throws_left(state, uid) <= 0:
		return {"ok": false, "msg": "这一回合的暗器次数用完了"}
	var a := unit_of(state, uid)
	var t := unit_of(state, target_id)
	if a.is_empty() or t.is_empty() or not bool(t.get("alive", true)):
		return {"ok": false, "msg": "目标不存在"}
	if is_ally(state, uid, target_id):
		return {"ok": false, "msg": "不能朝自己人扔"}

	var atk := float(a.get("atk", 0.0)) * STATUS.stat_mult(a.get("statuses", []), "atk")
	var def_v := float(t.get("def", 0.0)) * STATUS.stat_mult(t.get("statuses", []), "def")
	var kind := String(def.get("thrown_kind", "physical"))
	var w := float(def.get("thrown_power", def.get("thrown_fixed", 0)))
	var dmg := 0.0
	var rng: RandomNumberGenerator = state.get("rng")
	if kind == "control":
		# 控制符：无伤害，状态必中（免疫/八风不动仍由 STATUS.apply 判）
		dmg = 0.0
	elif kind == "elem":
		# 属性符（火/雷）：威力 × 克制 ×(1−抗性)，不吃防御/会心/招架（《交接日志》§11）
		var elem := String(def.get("thrown_elem", ""))
		var cm := TALENT.counter_mult(elem, String(t.get("element", "")))
		var res: Dictionary = t.get("elem_resist", {})
		var res_pct := clampf(float(res.get(elem, 0.0)), -100.0, 100.0)
		dmg = roundf(w * cm * (1.0 - res_pct / 100.0))
	else:
		# 物理暗器：B(威力, A, D) 与武学同一条公式，吃防御
		if atk > def_v:
			dmg = roundf((w + 0.4 * (atk - def_v)) * atk / maxf(1.0, atk + def_v))
		else:
			dmg = roundf(w * atk / maxf(1.0, atk + def_v))
		dmg = maxf(1.0, dmg)
	t["hp"] = maxf(0.0, float(t.get("hp", 0.0)) - dmg)
	if not state.has("throws_used"):
		state["throws_used"] = {}
	var used: Dictionary = state["throws_used"]
	used[uid] = int(used.get(uid, 0)) + 1

	var label := String(def.get("name", item_id))
	if kind == "control":
		_log(state, "%s 掷出%s，%s 被定住" % [
			String(a.get("name", uid)), label, String(t.get("name", target_id)),
		])
	else:
		_log(state, "%s 掷出%s，命中%s −%d" % [
			String(a.get("name", uid)), label, String(t.get("name", target_id)), int(dmg),
		])
	var effect := String(def.get("thrown_effect", ""))
	var chance := float(def.get("thrown_chance", 1.0))
	if not effect.is_empty() and float(t.get("hp", 0.0)) > 0.0:
		var hit_effect := chance >= 1.0 or (rng != null and rng.randf() < chance)
		if hit_effect:
			var six: Dictionary = t.get("six", {})
			var applied: Dictionary = STATUS.apply(t.get("statuses", []), effect, {
				"status_res": float(t.get("status_res", 0.0)),
				"will": float(six.get("will", 10.0)),
				"src_atk": float(a.get("atk", 0.0)),
				"immune": t.get("immunities", []),
			})
			if bool(applied.get("ok", false)):
				_log(state, "%s 附带%s（%d 次行动）" % [
					String(t.get("name", target_id)), effect, int(applied.get("duration", 0)),
				])
		else:
			_log(state, "附加%s 未触发" % effect)
	if float(t.get("hp", 0.0)) <= 0.0:
		t["alive"] = false
		_log(state, "%s 倒下" % String(t.get("name", target_id)))
	_check_outcome(state)
	return {"ok": true, "damage": dmg, "effect": effect, "item": item_id,
		"throws_left": throws_left(state, uid)}


static func unit_line(state: Dictionary, uid: String) -> String:
	var u := unit_of(state, uid)
	if u.is_empty():
		return ""
	var st := STATUS.summary(u.get("statuses", []))
	var tail := ""
	if not st.is_empty():
		tail = " · " + st
	## 面板只有 254px 宽，压缩成一行短标签；详细数值还是同一份 state。
	return "%s L%d 血%d/%d 气%d/%d 集%d%%%s" % [
		String(u.get("name", uid)), int(u.get("level", 1)),
		int(roundf(float(u.get("hp", 0.0)))), int(roundf(float(u.get("hp_max", 0.0)))),
		int(roundf(float(u.get("mp", 0.0)))), int(roundf(float(u.get("mp_max", 0.0)))),
		int(roundf(100.0 * float(state["gauge"].get(uid, 0.0)) / GAUGE_MAX)), tail,
	]

extends RefCounted
## 敌人 AI：《敌人AI设计.md》§3 四档行为 + §4 头目转阶段。
##
## 本期口径（用户 2026-12-01 拍板「战斗先做纯逻辑层」）：
##   - **纯函数**：输入战场快照（Dictionary），输出一个决策（Dictionary），不碰节点、不持状态。
##     好处是能像其他 17 套自检一样 headless 跑断言，不用先造出战棋界面才能验 AI 对不对。
##   - 结构照文档 §5：选目标(规则) → 选招式(规则) → 选走位(规则)，逐条 if/else，不搞行为树。
##   - 网格按**四向移动 + 曼哈顿距离**（与小镇地图的四向走法一致，main.gd 的移动键就是四向）。
##
## 进 ctx 的形状（调用方负责填）：
##   {
##     "actor":   单位字典（见下）
##     "allies":  [单位…]（同阵营，不含 actor 自己）
##     "enemies": [单位…]（敌对阵营）
##     "grid":    {"w": 宽格数, "h": 高格数, "blocked": ["x,y", …]}   # 可省，省了当无限空地
##     "cooldowns": {"冲拳": 0}       # 可选：以「该单位的行动次数」计，0 = 可用
##     "focus":   ""                  # 可选：头目广播的集火目标 id，杂兵有它就优先打
##     "phase":   1                   # 可选：头目当前阶段，不给就按血量现算
##     "charm_target": ""             # 可选：被魅惑时由调用方掷的随机目标，不给就取 id 最小的
##   }
##   单位字典：{"id","pos":[x,y],"hp","hp_max","mp","move","atk","def","qi_speed",
##              "facing":"N/S/E/W","skills":["punch"],"statuses":[],"alive":true,"ai":0}
##
## 出 ctx 的形状：
##   {"actor","ai","target","action","skill","move_to":[x,y],"reason"}
##   action ∈ attack / skill / move / retreat / rest / rally / idle

const STATUS := preload("res://scripts/status_effects.gd")
const ENEMY_DB := preload("res://scripts/enemy_db.gd")

## 文档 §4 转阶段血线（占上限比例）。
const PHASE_2_AT := 0.5
const PHASE_3_AT := 0.25

## 精英「低血尝试回撤」的阈值：文档只写了行为、没给数，这里取 25%（与头目三阶段同一条线）。
## 要调只改这一处。
const ELITE_RETREAT_AT := 0.25

## 头目「血 < 20% 调息 / 召唤杂兵」的血线（文档给了这个数）。
const BOSS_SURVIVE_AT := 0.2

## 转阶段立刻结算的效果（文档 §4 原文：立刻获得一次行动、清空负面、回复 30% 真气）。
const PHASE_CHANGE := {
	"gets_action": true,
	"clear_debuff": true,
	"mp_restore": 0.3,
}

## 「一次行动能不能移动后接攻击」——这是个待用户拍板的口径，先做成开关。
## 主文档 §4 把行动列成「移动 / 普攻 / 招式 / 调息 / 道具」，字面像互斥；
## 但 §8 的侧/背击要靠走位**主动制造**，若移动不能接攻击，走位博弈基本不成立。
## 【已定 2026-12-01】用户拍板：移动完再打（战棋常规）——本常量固定为 true。
## 保留成常量只为将来万一要试严格互斥；改 false 时 _engage 会退化成"只走不打"。
const MOVE_THEN_ATTACK := true

const DIRS := [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]

const DIR_VEC := {
	"N": Vector2i(0, -1), "S": Vector2i(0, 1), "W": Vector2i(-1, 0), "E": Vector2i(1, 0),
}


# ---------------- 对外主入口 ----------------

## 给一个单位算出这次行动要干什么。actor 不存在或已死返回 idle。
static func decide(ctx: Dictionary) -> Dictionary:
	var actor: Dictionary = ctx.get("actor", {})
	if actor.is_empty() or not bool(actor.get("alive", true)):
		return _out(actor, "idle", "", "", "没有可行动的单位")

	var ai := int(actor.get("ai", 0))
	var enemies := alive_units(ctx.get("enemies", []))
	if enemies.is_empty():
		return _out(actor, "idle", "", "", "场上没有敌人")

	## 眩晕：跳过这次行动（但状态时长仍由 tick 扣，这里不动状态）。
	if STATUS.skips_action(actor.get("statuses", [])):
		return _out(actor, "idle", "", "", "眩晕，跳过行动")

	match ai:
		1: return _decide_elite(ctx, actor, enemies)
		2: return _decide_boss(ctx, actor, enemies)
		3: return _decide_yao(ctx, actor, enemies)
	return _decide_mob(ctx, actor, enemies)


# ---------------- AI-0 杂兵 ----------------

## 打最近的；能打到就普攻/放低武，打不到就往目标走。不逃跑、不躲、不挑目标。
## 唯一的例外是头目广播的集火目标（§3 AI-2「指挥小怪集火同一目标」），有就优先它。
static func _decide_mob(ctx: Dictionary, actor: Dictionary, enemies: Array) -> Dictionary:
	var target := Dictionary()
	var focus_id := String(ctx.get("focus", ""))
	if not focus_id.is_empty():
		target = _find_by_id(enemies, focus_id)
	if target.is_empty():
		target = nearest(enemies, pos_of(actor), String(actor.get("id", "")))
	var tag := "杂兵：打最近的"
	if not focus_id.is_empty() and not target.is_empty():
		tag = "杂兵：跟头目集火"
	return _engage(ctx, actor, target, {
		"prefer_status": false,
		"prefer_pierce": false,
		"prefer_back": false,
		"reason_tag": tag,
	})


# ---------------- AI-1 精英 ----------------

## 目标优先残血；有状态技且敌方存在高威胁主力 → 状态技招呼主力；
## 会走位抢侧/背；低血回撤。
static func _decide_elite(ctx: Dictionary, actor: Dictionary, enemies: Array) -> Dictionary:
	var ratio := hp_ratio(actor)
	if ratio < ELITE_RETREAT_AT:
		return _retreat(ctx, actor, enemies, "精英：血 %.0f%%，回撤" % (ratio * 100.0))

	var target := lowest_hp(enemies, String(actor.get("id", "")))
	var skills := _skills_of(actor)
	var has_status_skill := _has_status_skill(skills)
	if has_status_skill:
		var threat := main_threat(enemies)
		if not threat.is_empty():
			target = threat

	var prefer_status := has_status_skill
	var opts := {
		"prefer_status": prefer_status,
		"prefer_pierce": false,
		"prefer_back": true,
		"reason_tag": "精英：残血/主力 + 抢背击",
	}
	return _engage(ctx, actor, target, opts)


# ---------------- AI-2 头目 ----------------

## 集火（优先 ctx.focus，没给就自己挑）+ 保命（血 <20% 调息）+ 破防连招 + 转阶段。
static func _decide_boss(ctx: Dictionary, actor: Dictionary, enemies: Array) -> Dictionary:
	var ratio := hp_ratio(actor)
	if ratio < BOSS_SURVIVE_AT:
		return _out(actor, "rest", "", "", "头目：血 %.0f%%，调息保命" % (ratio * 100.0))

	var target := Dictionary()
	var focus_id := String(ctx.get("focus", ""))
	if not focus_id.is_empty():
		target = _find_by_id(enemies, focus_id)
	if target.is_empty():
		target = lowest_hp(enemies, String(actor.get("id", "")))

	return _engage(ctx, actor, target, {
		"prefer_status": true,
		"prefer_pierce": true,
		"prefer_back": true,
		"reason_tag": "头目：集火 + 破防连招",
	})


# ---------------- AI-3 妖 ----------------

## 预判集气快的单位打断节奏：优先正在调息/集气最高的目标，妖术控场。
static func _decide_yao(ctx: Dictionary, actor: Dictionary, enemies: Array) -> Dictionary:
	var target := interrupt_target(enemies)
	return _engage(ctx, actor, target, {
		"prefer_status": true,
		"prefer_pierce": false,
		"prefer_back": true,
		"reason_tag": "妖：打断节奏 + 妖术控场",
	})


# ---------------- 通用动作合成 ----------------

## 对指定目标做一次完整决策：选招式 → 找能打到它的最佳站位 → 打不到就走近。
## 四档 AI 的差别全在传进来的 opts 上，动作合成只写这一份。
static func _engage(ctx: Dictionary, actor: Dictionary, target: Dictionary, opts: Dictionary) -> Dictionary:
	if target.is_empty():
		return _out(actor, "idle", "", "", "没有可选目标")

	var tid := String(target.get("id", ""))
	var cds: Dictionary = ctx.get("cooldowns", {})
	var skills := _skills_of(actor)

	## 恐惧：只能用普攻/移动/调息（主文档 §9）。技能列表直接清空，后面自然退化成普攻。
	if STATUS.blocks_skill(actor.get("statuses", []), "skill"):
		skills = []

	## 魅惑：攻击目标是随机的（含己方），由调用方掷；没给就取 id 最小的活单位。
	if STATUS.forces_random_target(actor.get("statuses", [])):
		var pool: Array = alive_units(ctx.get("allies", [])) + alive_units(ctx.get("enemies", []))
		var forced := String(ctx.get("charm_target", ""))
		var pick: Dictionary
		if forced.is_empty():
			pick = _first_by_id(pool)
		else:
			pick = _find_by_id(pool, forced)
		if not pick.is_empty():
			target = pick
			tid = String(target.get("id", ""))

	var chosen := _pick_skill(actor, skills, cds, opts)
	var rng := 1
	var sname := ""
	var action := "attack"
	if not chosen.is_empty():
		rng = int(chosen.get("range", 1))
		sname = String(chosen.get("id", ""))
		action = "skill"

	var spot := best_spot(ctx, actor, target, rng, bool(opts.get("prefer_back", false)))
	if not spot.is_empty():
		var steps := int(spot.get("steps", 0))
		## 严格互斥口径下，这一回合就只能走过去，不能顺手打。
		if steps > 0 and not MOVE_THEN_ATTACK:
			return _out(actor, "move", tid, "", String(opts.get("reason_tag", "")) + "，走过去，待下回合出手",
				[spot["pos"].x, spot["pos"].y])
		var move_to: Array = []
		if steps > 0:
			move_to = [spot["pos"].x, spot["pos"].y]
		var reason := "%s，打 %s（%s，%s）" % [
			String(opts.get("reason_tag", "")), tid,
			"技能" if action == "skill" else "普攻",
			String(spot.get("angle", "front")),
		]
		return _out(actor, action, tid, sname, reason, move_to)

	## 打不到：朝目标移动（AI-0 也走这条，只是它没有回撤/拉距离的分支）。
	var dest := approach(ctx, actor, pos_of(target))
	return _out(actor, "move", tid, "", String(opts.get("reason_tag", "")) + "，打不到，走近", dest)


## 回撤：走到离最近敌人最远的可达格（走不了就原地）。
static func _retreat(ctx: Dictionary, actor: Dictionary, enemies: Array, reason: String) -> Dictionary:
	var near := nearest(enemies, pos_of(actor), String(actor.get("id", "")))
	var grid: Dictionary = ctx.get("grid", {})
	var reach := reachable(pos_of(actor), int(actor.get("move", 3)), _grid_with_units(grid, ctx, String(actor.get("id", ""))))
	var best := pos_of(actor)
	var best_d := -1
	for key in reach:
		var p := _key_to_vec(String(key))
		var d := manhattan(p, pos_of(near))
		if d > best_d or (d == best_d and (p.y < best.y or (p.y == best.y and p.x < best.x))):
			best_d = d
			best = p
	return _out(actor, "retreat", String(near.get("id", "")), "", reason, [best.x, best.y])


# ---------------- 选招式 ----------------

## 候选招式里选一个最合适的：
##   1) 真气够、冷却好了（冷却以行动次数计）
##   2) 有状态技需求时优先「目标还没中的那个状态」
##   3) 有破防需求时优先 pierce
##   4) 其余取倍率最高的
static func _pick_skill(actor: Dictionary, skills: Array, cds: Dictionary, opts: Dictionary) -> Dictionary:
	var usable: Array = []
	for s in skills:
		if not _skill_usable(actor, s as Dictionary, cds):
			continue
		usable.append(s)
	if usable.is_empty():
		return {}

	if bool(opts.get("prefer_pierce", false)):
		for s in usable:
			if bool((s as Dictionary).get("pierce", false)):
				return s

	if bool(opts.get("prefer_status", false)):
		for s in usable:
			if String((s as Dictionary).get("effect", "")) != "":
				return s

	## 2026-12-09 改威力口径：按 power 挑伤害最高的招（回退旧 mul）。
	var best: Dictionary = {}
	for s in usable:
		var sd: Dictionary = s
		var p: float = float(sd.get("power", sd.get("mul", 1.0)))
		var best_p: float = float(best.get("power", best.get("mul", 1.0))) if not best.is_empty() else -1.0
		if best.is_empty() or p > best_p:
			best = sd
	return best


static func _skill_usable(actor: Dictionary, s: Dictionary, cds: Dictionary) -> bool:
	if float(actor.get("mp", 0)) < float(s.get("mp", 0)):
		return false
	var cd := int(cds.get(String(s.get("id", "")), 0))
	return cd <= 0


static func _skills_of(actor: Dictionary) -> Array:
	var out: Array = []
	for sid in actor.get("skills", []):
		var s: Dictionary = ENEMY_DB.skill(String(sid))
		if not s.is_empty():
			if s.has("id"):
				out.append(s)
	return out


static func _has_status_skill(skills: Array) -> bool:
	for s in skills:
		if String((s as Dictionary).get("effect", "")) != "":
			return true
	return false


# ---------------- 站位：走到能打到的格，优先侧/背 ----------------

## 找「一步之内能到、且能打到目标」的最佳格。
## 打分：背击 3 > 侧击 2 > 正面 1；远程在射程边缘再 +0.5（文档 AI-1「拉开距离保持射程」）；
## 同分取距离近的，再按 (y,x) 排序 —— 全确定性，自检才能断言。
static func best_spot(ctx: Dictionary, actor: Dictionary, target: Dictionary, rng: int, prefer_back: bool) -> Dictionary:
	var aid := String(actor.get("id", ""))
	var grid: Dictionary = ctx.get("grid", {})
	var reach := reachable(pos_of(actor), int(actor.get("move", 3)), _grid_with_units(grid, ctx, aid))
	reach[_vec_to_key(pos_of(actor))] = 0

	var tpos := pos_of(target)
	var best: Dictionary = {}
	var best_score := -1.0e9
	for key in reach:
		var p := _key_to_vec(String(key))
		var dist := manhattan(p, tpos)
		if dist <= 0 or dist > rng:
			continue
		var angle := attack_angle(p, target)
		var score := 1.0
		if angle == "back":
			score = 3.0
		elif angle == "side":
			score = 2.0
		if not prefer_back:
			## 杂兵/妖不刻意绕背：侧背仍算加分，但不为它多走两步（少走 1 步 = 0.5 分）。
			score -= float(int(reach[key])) * 0.5
		if rng >= 2 and dist == rng:
			score += 0.5
		score -= float(dist) * 0.05
		if score > best_score:
			best_score = score
			best = {"pos": p, "steps": int(reach[key]), "score": score, "angle": angle}
	return best


## 朝目标走近：在可达格里挑离目标最近的（同距按 (y,x)，保证确定性）。
static func approach(ctx: Dictionary, actor: Dictionary, target_pos: Vector2i) -> Array:
	var aid := String(actor.get("id", ""))
	var grid: Dictionary = ctx.get("grid", {})
	var reach := reachable(pos_of(actor), int(actor.get("move", 3)), _grid_with_units(grid, ctx, aid))
	var best := pos_of(actor)
	var best_d := manhattan(best, target_pos)
	for key in reach:
		var p := _key_to_vec(String(key))
		if p == pos_of(actor):
			continue
		var d := manhattan(p, target_pos)
		if d < best_d or (d == best_d and (p.y < best.y or (p.y == best.y and p.x < best.x))):
			best_d = d
			best = p
	return [best.x, best.y]


# ---------------- 目标规则 ----------------

## 离自己最近的活敌；距离相同取血少的，再同比按 id 字典序（确定性）。
static func nearest(enemies: Array, from: Vector2i, self_id: String) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 999999
	for u in enemies:
		var uu: Dictionary = u
		if String(uu.get("id", "")) == self_id:
			continue
		var d := manhattan(pos_of(uu), from)
		if best.is_empty() or d < best_d \
				or (d == best_d and float(uu.get("hp", 0)) < float(best.get("hp", 0))) \
				or (d == best_d and is_equal_approx(float(uu.get("hp", 0)), float(best.get("hp", 0))) \
					and String(uu.get("id", "")) < String(best.get("id", ""))):
			best = uu
			best_d = d
	return best


## 血量最低的活敌（同血按 id 字典序）。
static func lowest_hp(enemies: Array, self_id: String = "") -> Dictionary:
	var best: Dictionary = {}
	for u in enemies:
		var uu: Dictionary = u
		if String(uu.get("id", "")) == self_id:
			continue
		if best.is_empty() or float(uu.get("hp", 0)) < float(best.get("hp", 0)) \
				or (is_equal_approx(float(uu.get("hp", 0)), float(best.get("hp", 0))) \
					and String(uu.get("id", "")) < String(best.get("id", ""))):
			best = uu
	return best


## 高威胁主力：攻击/集气综合最高（权重见 enemy_db.threat_of）。
static func main_threat(enemies: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_t := -1.0
	for u in enemies:
		var t: float = ENEMY_DB.threat_of(u as Dictionary)
		if best.is_empty() or t > best_t:
			best = u
			best_t = t
	return best


## AI-2 集火目标：血最少的（最快减员）。头目用这个广播给全队，杂兵读 ctx.focus 跟着打。
static func focus_target(enemies: Array) -> Dictionary:
	return lowest_hp(enemies)


## AI-3 打断目标：正在调息的 > 集气最高的（文档「预判集气快的单位，打断节奏」）。
static func interrupt_target(enemies: Array) -> Dictionary:
	for u in enemies:
		if bool((u as Dictionary).get("resting", false)):
			return u
	var best: Dictionary = {}
	for u in enemies:
		var uu: Dictionary = u
		if best.is_empty() or float(uu.get("qi", 0)) > float(best.get("qi", 0)):
			best = uu
	return best


# ---------------- 头目转阶段 ----------------

## 阶段：100%~50% 一阶段、50%~25% 二阶段、<25% 三阶段（文档 §4）。
static func phase_of(hp: float, hp_max: float) -> int:
	if hp_max <= 0.0:
		return 1
	var r := hp / hp_max
	if r >= PHASE_2_AT:
		return 1
	if r >= PHASE_3_AT:
		return 2
	return 3


## 转阶段结算：调用方拿这个去执行（立刻多一次行动、清负面、回 30% 真气）。
static func phase_change_effect() -> Dictionary:
	return PHASE_CHANGE.duplicate()


# ---------------- 侧背击 ----------------

## 攻击者站的格相对目标是什么角度：back / side / front。
## 目标 facing 指它面朝的方向；背格 = 目标位置减朝向，侧格 = 朝向的两条垂线方向。
static func attack_angle(attacker_pos: Vector2i, target: Dictionary) -> String:
	var facing := String(target.get("facing", "S"))
	var fv: Vector2i = DIR_VEC.get(facing, Vector2i(0, 1))
	var tpos := pos_of(target)
	if attacker_pos == tpos - fv:
		return "back"
	var perp := Vector2i(-fv.y, fv.x)
	if attacker_pos == tpos + perp or attacker_pos == tpos - perp:
		return "side"
	return "front"


## 侧/背击伤害系数（文档 §8：侧击 +15%、背击 +30%）。
static func angle_mult(angle: String) -> float:
	match angle:
		"back": return 1.3
		"side": return 1.15
	return 1.0


# ---------------- 网格工具 ----------------

## 四向 BFS 可达格：返回 {"x,y": 步数}（不含起点以外不可站的格）。
static func reachable(from: Vector2i, move: int, grid: Dictionary) -> Dictionary:
	var out := {}
	var blocked := _blocked_set(grid)
	var frontier: Array = [from]
	out[_vec_to_key(from)] = 0
	var step := 0
	while step < maxi(0, move):
		var next: Array = []
		for p in frontier:
			for d in DIRS:
				var q: Vector2i = p + d
				if not _in_grid(q, grid):
					continue
				var k := _vec_to_key(q)
				if blocked.has(k) or out.has(k):
					continue
				out[k] = step + 1
				next.append(q)
		frontier = next
		step += 1
		if frontier.is_empty():
			break
	return out


static func manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


static func pos_of(u: Dictionary) -> Vector2i:
	var p: Variant = u.get("pos", Vector2i.ZERO)
	if p is Vector2i:
		return p
	if p is Array and (p as Array).size() >= 2:
		return Vector2i(int(p[0]), int(p[1]))
	return Vector2i.ZERO


static func hp_ratio(u: Dictionary) -> float:
	var mx := float(u.get("hp_max", 0.0))
	if mx <= 0.0:
		return 1.0
	return clampf(float(u.get("hp", 0.0)) / mx, 0.0, 1.0)


static func alive_units(list: Variant) -> Array:
	var out: Array = []
	if not (list is Array):
		return out
	for u in list:
		if u is Dictionary and bool((u as Dictionary).get("alive", true)):
			out.append(u)
	return out


static func _find_by_id(list: Array, id: String) -> Dictionary:
	for u in list:
		if String((u as Dictionary).get("id", "")) == id:
			return u
	return {}


static func _first_by_id(list: Array) -> Dictionary:
	var best: Dictionary = {}
	for u in list:
		var uu: Dictionary = u
		if best.is_empty() or String(uu.get("id", "")) < String(best.get("id", "")):
			best = uu
	return best


## 把场上所有单位的格子当障碍（actor 自己不算），避免走到别人身上。
static func _grid_with_units(grid: Dictionary, ctx: Dictionary, self_id: String) -> Dictionary:
	var out: Dictionary = grid.duplicate(true)
	var blocked: Array = []
	for k in out.get("blocked", []):
		blocked.append(String(k))
	for list in [ctx.get("allies", []), ctx.get("enemies", [])]:
		for u in alive_units(list):
			var uu: Dictionary = u
			if String(uu.get("id", "")) == self_id:
				continue
			blocked.append(_vec_to_key(pos_of(uu)))
	out["blocked"] = blocked
	return out


static func _blocked_set(grid: Dictionary) -> Dictionary:
	var out := {}
	for k in grid.get("blocked", []):
		out[String(k)] = true
	return out


static func _in_grid(p: Vector2i, grid: Dictionary) -> bool:
	if not grid.has("w") or not grid.has("h"):
		return true
	return p.x >= 0 and p.y >= 0 and p.x < int(grid["w"]) and p.y < int(grid["h"])


static func _vec_to_key(p: Vector2i) -> String:
	return "%d,%d" % [p.x, p.y]


static func _key_to_vec(k: String) -> Vector2i:
	var parts := k.split(",")
	if parts.size() < 2:
		return Vector2i.ZERO
	return Vector2i(int(parts[0]), int(parts[1]))


static func _out(actor: Dictionary, action: String, target: String, skill_id: String,
		reason: String, move_to: Array = []) -> Dictionary:
	return {
		"actor": String(actor.get("id", "")),
		"ai": int(actor.get("ai", 0)),
		"target": target,
		"action": action,
		"skill": skill_id,
		"move_to": move_to,
		"reason": reason,
	}

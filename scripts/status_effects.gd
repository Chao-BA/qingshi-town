extends RefCounted
## 状态效果：《战斗数值与机制设计.md》§9 基础 8 种 + §2.1 定力阈值「八风不动」。
##
## 本期口径（用户 2026-12-01 拍板「战斗先做纯逻辑层」）：
##   - 只做规则与结算，不接 UI、不接战斗循环。战斗接入时只调 apply / tick / stat_mult 这几个。
##   - 持续时长一律以「受影响单位的行动次数」计（文档 §9 开头的规定），不是回合数。
##   - 状态存成 unit["statuses"] = [{"id": "poison", "dur": 3, "src_atk": 40.0}]，
##     带上 src_atk 是因为流血的伤害要按「施加者的攻击 ×0.2」算，不能事后追认。
##   - 同名状态**不叠加，取较长的那个时长**（文档没写，按常见做法定；若要叠加改 apply 一处即可）。
##
## 待补（属于战斗批次，不在本期）：
##   - 「心若止水」状态时长 −30% 等其他阈值被动，项目里一个都还没实现；
##     这里只做了跟状态直接相关的「八风不动」（定力 ≥25 免疫眩晕/魅惑）。

## 硬控（受「八风不动」免疫）。
const HARD_CC := ["stun", "charm"]

## 各状态的定力门槛：达到即免疫（文档 §2.1 定力 25 点 = 八风不动）。
const WILL_IMMUNE_AT := 25.0

## §9 原文逐条落地。kind 只用于分类与界面分组，判定逻辑都读具体字段。
const DEFS := {
	"poison": {
		"name": "中毒", "dur": 3, "kind": "dot",
		"dot": "hp_pct", "value": 0.05,
		"desc": "每次行动损失气血上限的 5%",
	},
	"bleed": {
		"name": "流血", "dur": 3, "kind": "dot",
		"dot": "atk_pct", "value": 0.2,
		"desc": "每次行动损失固定值（= 施加者攻击 ×0.2）",
	},
	"internal": {
		"name": "内伤", "dur": 3, "kind": "stat",
		"atk_mult": 0.8, "def_mult": 0.8,
		"desc": "攻击、防御 −20%",
	},
	"slow": {
		"name": "减速", "dur": 3, "kind": "stat",
		"qi_mult": 0.7,
		"desc": "集气速度 −30%",
	},
	"stun": {
		"name": "眩晕", "dur": 1, "kind": "hard_cc",
		"skip_action": true,
		"desc": "跳过下次行动（硬控，八风不动免疫）",
	},
	"charm": {
		"name": "魅惑", "dur": 2, "kind": "hard_cc",
		"random_target": true,
		"desc": "攻击改为随机目标（含己方）（硬控，八风不动免疫）",
	},
	"fear": {
		"name": "恐惧", "dur": 3, "kind": "stat",
		"ban_skill": true,
		"desc": "无法使用二式/三式/绝式（只能普攻/移动/调息）",
	},
	"armor_break": {
		"name": "破甲", "dur": 2, "kind": "stat",
		"def_mult": 0.5,
		"desc": "防御 −50%",
	},
}

## 稳定顺序：界面、自检都按这个遍历。
const ORDER := ["poison", "bleed", "internal", "slow", "stun", "charm", "fear", "armor_break"]


static func def_of(status_id: String) -> Dictionary:
	return DEFS.get(status_id, {})


static func is_hard_cc(status_id: String) -> bool:
	return HARD_CC.has(status_id)


## 该单位当前是否带某状态。
static func has(statuses: Array, status_id: String) -> bool:
	for s in statuses:
		if String((s as Dictionary).get("id", "")) == status_id:
			return true
	return false


## 找某个状态的条目（没有返回空字典）。
static func find(statuses: Array, status_id: String) -> Dictionary:
	for s in statuses:
		if String((s as Dictionary).get("id", "")) == status_id:
			return s
	return {}


## 文档只说「状态成功率/持续受状态抗性削减」，没给公式，这里取线性：
## 实际持续时间 = 基础持续 × (1 − 状态抗性)，向下取整，最低 1 次行动。
## 等战斗实测觉得太肉/太软，只改这一个函数。
static func duration_after_resist(base_dur: int, status_res: float) -> int:
	var d := float(base_dur) * (1.0 - clampf(status_res, 0.0, 90.0) / 100.0)
	return maxi(1, int(floorf(d)))


## 附加状态概率同理取线性削减（受目标状态抗性影响）。
static func chance_after_resist(chance: float, status_res: float) -> float:
	return clampf(chance * (1.0 - clampf(status_res, 0.0, 90.0) / 100.0), 0.0, 1.0)


## 施加状态。opts 可给：status_res（百分点）、will（定力，判断八风不动）、src_atk（施加者攻击）。
## 返回 {"ok", "id", "duration", "immune", "refreshed", "reason"}。
## 注意：概率不在这里掷 —— 调用方先 roll chance_after_resist，成功了再调这里。
static func apply(statuses: Array, status_id: String, opts: Dictionary = {}) -> Dictionary:
	var d := def_of(status_id)
	if d.is_empty():
		return {"ok": false, "id": status_id, "reason": "没有这个状态"}

	var will := float(opts.get("will", 10.0))
	if is_hard_cc(status_id) and will >= WILL_IMMUNE_AT:
		return {
			"ok": false, "id": status_id, "immune": true,
			"reason": "八风不动（定力 %d）免疫硬控" % int(will),
		}

	var res := float(opts.get("status_res", 0.0))
	var dur := duration_after_resist(int(d.get("dur", 1)), res)

	var exist := find(statuses, status_id)
	if not exist.is_empty():
		## 不叠加，只把时长顶到较长的那次（重新施加也算是"刷新"）。
		var refreshed := false
		if dur > int(exist.get("dur", 0)):
			exist["dur"] = dur
			exist["src_atk"] = float(opts.get("src_atk", exist.get("src_atk", 0.0)))
			refreshed = true
		return {"ok": true, "id": status_id, "duration": int(exist.get("dur", dur)),
			"refreshed": refreshed, "reason": "已存在，取较长时长"}

	statuses.append({
		"id": status_id,
		"dur": dur,
		"src_atk": float(opts.get("src_atk", 0.0)),
	})
	return {"ok": true, "id": status_id, "duration": dur, "refreshed": false, "reason": ""}


## 单位开始一次行动时结算：先掉血（dot），再把所有时长 −1、清掉到期的。
## 返回 {"damage", "ticked": [id], "expired": [id], "names": "中毒3·内伤2"}。
## 调用顺序很重要：dot 用「结算前」的时长算，所以先算伤害再减 1，别调反。
static func tick(statuses: Array, unit: Dictionary) -> Dictionary:
	var dmg := 0.0
	var ticked: Array = []
	for s in statuses:
		var st: Dictionary = s
		var d := def_of(String(st.get("id", "")))
		if d.get("dot", "") == "":
			continue
		if String(d["dot"]) == "hp_pct":
			dmg += float(unit.get("hp_max", 0.0)) * float(d.get("value", 0.0))
		else:
			dmg += float(st.get("src_atk", 0.0)) * float(d.get("value", 0.0))
		ticked.append(String(st.get("id", "")))

	var expired: Array = []
	for i in range(statuses.size() - 1, -1, -1):
		var st: Dictionary = statuses[i]
		st["dur"] = int(st.get("dur", 1)) - 1
		if int(st["dur"]) <= 0:
			expired.append(String(st.get("id", "")))
			statuses.remove_at(i)

	return {
		"damage": dmg,
		"ticked": ticked,
		"expired": expired,
		"names": summary(statuses),
	}


## 攻击 / 防御 / 集气速度的倍率（多个状态累乘）。key 取 "atk" / "def" / "qi"。
static func stat_mult(statuses: Array, key: String) -> float:
	var m := 1.0
	for s in statuses:
		var d := def_of(String((s as Dictionary).get("id", "")))
		match key:
			"atk": m *= float(d.get("atk_mult", 1.0))
			"def": m *= float(d.get("def_mult", 1.0))
			"qi":  m *= float(d.get("qi_mult", 1.0))
	return m


## 恐惧：只能用普攻/移动/调息。tier 传 "basic" 表示普攻（永远允许）。
static func blocks_skill(statuses: Array, tier: String) -> bool:
	if tier == "basic":
		return false
	return has(statuses, "fear")


## 眩晕：跳过这次行动。
static func skips_action(statuses: Array) -> bool:
	return has(statuses, "stun")


## 魅惑：攻击目标改为随机（含己方）。
static func forces_random_target(statuses: Array) -> bool:
	return has(statuses, "charm")


## 界面/日志用的一行摘要："中毒3·破甲2"，没有状态返回空串。
static func summary(statuses: Array) -> String:
	var parts: Array = []
	for s in statuses:
		var st: Dictionary = s
		var d := def_of(String(st.get("id", "")))
		parts.append("%s%d" % [String(d.get("name", st.get("id", "?"))), int(st.get("dur", 0))])
	return "·".join(parts)

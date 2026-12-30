extends RefCounted
class_name AlchemyDB
## 炼丹 / 炼药小游戏规则（《炼丹小游戏.md》v1 2026-12-11 + 2026-12-16 定稿：四气已砍，只留五味；
## 2026-12-24 用户定：炼药与炼丹共用一个小游戏与同一批工具，石臼/玄炁鼎既能炼丹也能炼药）。
##
## 纯函数、不碰背包/存档：main 负责扣料/扣体力/掷骰/存档，alchemy_ui 只负责摆与显示，
## 自检直接把网格喂给 evaluate() 就能验规则。
##
## 一炉两用（按产出自动判定，无需切模式）：
##   · 丹 → 炼丹技能 / 体力 30；药 → 医毒技能 / 体力 10；
##     品阶上限、自由炼制成功率各自按对应技能等级 × 工具上限计算。
##   · 药线用现有成品：金疮药（按方）、清毒丹（苦味自由调配）、毒丹（毒味自由调配）；
##     药酒 medicinal_wine 预留给药方扩展，不新增物品与图标。
##
## 双轨：
##   · 按方炼制：已知丹方 / 药方 / 自由炼制成功后记下的组合 → 恰好匹配 → 100% 成功。
##   · 自由炼制：放 2~4 种药材 → 主药材（数量最多，其次品阶最高）的五味定效果族；
##     产物品阶 = min(药材最高品阶, 对应技能品阶上限, 工具品阶上限)，落到通用丹 4 档之一；
##     成功率 = clamp(50 + 对应技能等级×2, 5, 95)；失败 → 废丹 waste_pill（材料不返，0 经验）。

const STAMINA_COST := 30
## 一炉两用：按产出分属的技能与体力（与 LifeSkills.DEFS 同步：炼丹 30 / 医毒 10）。
const SKILL_STAMINA := {"alchemy": 30, "medicine": 10}
const SKILL_NAME := {"alchemy": "炼丹", "medicine": "医毒"}
const MEDICINE_IDS := [
	"healing_salve",      # 金疮药（按「金疮药方」）
	"medicinal_wine",     # 药酒（现有物品，预留给药方扩展）
	"pill_cure_0",        # 清毒丹（苦 · 解毒药）
	"pill_poison_0", "pill_poison_1", "pill_poison_2", "pill_poison_3",  # 毒丹（毒 · 制毒）
]
const BASE_RATE := 50
const LV_RATE_BONUS := 2
const RATE_MIN := 5
const RATE_MAX := 95
const FREE_MIN_KINDS := 2
const FREE_MAX_KINDS := 4
const MAX_SLOTS := 9
const WASTE_PILL := "waste_pill"

## 工具（§1）：cap = 可炼品阶上限（QualityDB.TIERS 下标：良 1 / 珍 3）。
const TOOLS := {
	"stone_mortar": {"name": "石臼与杵", "cap": 1, "style": "mortar"},
	"xuanqi_ding": {"name": "玄炁鼎", "cap": 3, "style": "ding"},
}

## 五味 → 通用丹药族（§6.3 / 生活技能 §7.2）。
const FLAVORS := ["酸", "苦", "甘", "辛", "咸", "毒"]
const FLAVOR_FAMILY := {
	"甘": "pill_heal", "苦": "pill_cure", "酸": "pill_guard",
	"辛": "pill_atk", "咸": "pill_break", "毒": "pill_poison",
}
const FLAVOR_LABEL := {
	"甘": "回元丹（回气血 + 回真气）", "苦": "清毒丹（解中毒 / 灼烧）",
	"酸": "固元丹（解流血 + 加防）", "辛": "战意丹（加攻）",
	"咸": "破甲丹（无视防御）", "毒": "毒丹（附加中毒）",
}

## 现有 8 味药材的五味（生活技能 §7.4，2026-12-16 补）。
const HERB_FLAVOR := {
	"herb": "酸",             # 止血草
	"dandelion": "苦",        # 蒲公英
	"qingsui_grass": "甘",    # 青穗草
	"fangfeng_grass": "辛",   # 防风草
	"poison_mushroom": "毒",  # 毒蘑菇
	"lingzhi": "甘",          # 灵芝
	"ginseng": "甘",          # 老山参
	"dried_flower": "甘",     # 干花枝
	"hebang_zhuxie": "咸",    # 2026-12-23 河蚌珠屑（漕帮舵主掉落，凡品药材）
}

## 起始丹方（§6.1）：key = 产出物 id，同时也是丹方道具映射的 recipe id。
const FORMULAS := {
	"healing_salve": {
		"out": "healing_salve", "tier": 1,
		"need": [{"id": "herb", "n": 2}, {"id": "dandelion", "n": 1}],
	},
	"qi_pill": {
		"out": "qi_pill", "tier": 0,
		"need": [{"id": "qingsui_grass", "n": 2}, {"id": "dandelion", "n": 1}],
	},
}

## 等级 → 品阶档位下标（与 scripts/life_skills.gd::TIER_AT_LEVEL 同步；自检会核对两边一致）。
const TIER_AT_LEVEL := [0, 0, 1, 1, 1, 2, 2, 3, 4, 5, 6]
const TIER_MULT := [1.0, 1.5, 2.0, 3.0, 4.0, 5.0, 6.0]
const EXP_BASE := 10


static func is_tool_id(id: String) -> bool:
	return TOOLS.has(id)


static func tool_cap(tool_id: String) -> int:
	if not TOOLS.has(tool_id):
		return -1
	return int((TOOLS[tool_id] as Dictionary).get("cap", 0))


static func tool_name(tool_id: String) -> String:
	if not TOOLS.has(tool_id):
		return "无工具"
	return String((TOOLS[tool_id] as Dictionary).get("name", tool_id))


## 产出归「药」还是「丹」：按成品语义分，不新增物品。
static func kind_of(out_id: String) -> String:
	return "medicine" if MEDICINE_IDS.has(out_id) else "pill"


static func skill_of(out_id: String) -> String:
	return "medicine" if kind_of(out_id) == "medicine" else "alchemy"


static func skill_name_of(out_id: String) -> String:
	return String(SKILL_NAME.get(skill_of(out_id), "炼丹"))


static func action_label_of(out_id: String) -> String:
	return "炼药" if kind_of(out_id) == "medicine" else "炼丹"


static func formula_kind_label(out_id: String) -> String:
	return "药方" if kind_of(out_id) == "medicine" else "丹方"


static func stamina_of(out_id: String) -> int:
	return int(SKILL_STAMINA.get(skill_of(out_id), STAMINA_COST))


## 同一产出在「单等级旧调用」与「双等级新调用」之间取对应技能等级。
## med_lv < 0 时与炼丹等级相同，保证历史调用/自检口径不变。
static func level_for(out_id: String, alchemy_lv: int, med_lv: int = -1) -> int:
	if kind_of(out_id) == "medicine":
		return alchemy_lv if med_lv < 0 else med_lv
	return alchemy_lv


static func is_herb(id: String) -> bool:
	return HERB_FLAVOR.has(id)


static func flavor_of(id: String) -> String:
	return String(HERB_FLAVOR.get(id, ""))


static func skill_tier_cap(lv: int) -> int:
	return int(TIER_AT_LEVEL[clampi(lv, 0, 10)])


static func tier_name(tier: int) -> String:
	if tier < 0 or tier >= QualityDB.TIERS.size():
		return "凡品"
	return String((QualityDB.TIERS[tier] as Dictionary).get("name", "凡品"))


static func exp_for_tier(tier: int) -> int:
	return int(floor(EXP_BASE * float(TIER_MULT[clampi(tier, 0, 6)])))


static func exp_for(out_id: String) -> int:
	return exp_for_tier(QualityDB.tier_index(out_id))


static func is_formula_recipe(rid: String) -> bool:
	return FORMULAS.has(rid)


static func formula_of(rid: String) -> Dictionary:
	return FORMULAS.get(rid, {}) as Dictionary


static func formula_need(rid: String) -> Array:
	return (formula_of(rid).get("need", []) as Array)


## 丹方需求的人话：「止血草 ×2 + 蒲公英 ×1」。
static func formula_need_text(rid: String, name_of: Callable = Callable()) -> String:
	var parts: Array = []
	for nd in formula_need(rid):
		var d := nd as Dictionary
		var id := String(d.get("id", ""))
		var nm := String(name_of.call(id)) if name_of.is_valid() else id
		parts.append("%s ×%d" % [nm, int(d.get("n", 0))])
	return " + ".join(PackedStringArray(parts))


## 自由炼制成功率（§4）：clamp(50 + 炼丹等级×2, 5, 95)。
static func free_rate(lv: int) -> int:
	return clampi(BASE_RATE + clampi(lv, 0, 10) * LV_RATE_BONUS, RATE_MIN, RATE_MAX)


## 通用丹药 id：pill_<族>_<档>；清毒丹只有 1 档（_0）。
static func pill_id(flavor: String, grade: int) -> String:
	var fam := String(FLAVOR_FAMILY.get(flavor, ""))
	if fam == "":
		return ""
	if fam == "pill_cure":
		return "pill_cure_0"
	return "%s_%d" % [fam, clampi(grade, 0, 3)]


static func _id_list(grid: Array) -> Array:
	var out: Array = []
	for e in grid:
		var s := String(e)
		if s != "":
			out.append(s)
	return out


static func _counts_of(ids: Array) -> Dictionary:
	var c := {}
	for id0 in ids:
		var id := String(id0)
		c[id] = int(c.get(id, 0)) + 1
	return c


## 恰好匹配某条「id+数量」需求（位置任意）。
static func _fits_need(need: Array, counts: Dictionary, total: int) -> bool:
	var want_total := 0
	for nd in need:
		want_total += int((nd as Dictionary).get("n", 0))
	if total != want_total:
		return false
	for nd in need:
		var d := nd as Dictionary
		if int(counts.get(String(d.get("id", "")), 0)) != int(d.get("n", 0)):
			return false
	return true


## 命中的已知丹方 id（只认 known 里已学会的）；没命中返回 ""。
static func match_formula(grid: Array, known: Array) -> String:
	var ids := _id_list(grid)
	if ids.is_empty():
		return ""
	var counts := _counts_of(ids)
	for rid0 in known:
		var rid := String(rid0)
		if not FORMULAS.has(rid):
			continue
		if _fits_need(formula_need(rid), counts, ids.size()):
			return rid
	return ""


## 命中的「自由炼制已记录丹方」：recorded 每项 {"need": [id...], "out": "pill_xxx"}。
## 返回记录项（Dictionary）；没命中返回 {}。
static func match_recorded(grid: Array, recorded: Array) -> Dictionary:
	var ids := _id_list(grid)
	if ids.is_empty():
		return {}
	ids.sort()
	for rec0 in recorded:
		if not (rec0 is Dictionary):
			continue
		var rec: Dictionary = rec0
		var need: Array = (rec.get("need", []) as Array).duplicate()
		need.sort()
		if need == ids:
			return rec
	return {}


## 把一组「id+数量」需求摆成 9 格（凑不齐返回空表）。
static func layout_for_need(need: Array, count_of: Callable) -> Array:
	var total := 0
	var used := {}
	for nd in need:
		var d := nd as Dictionary
		var id := String(d.get("id", ""))
		var want := int(d.get("n", 0))
		total += want
		used[id] = int(used.get(id, 0)) + want
	if total > MAX_SLOTS or total <= 0:
		return []
	for id in used.keys():
		var have := int(count_of.call(String(id))) if count_of.is_valid() else 0
		if have < int(used[id]):
			return []
	var grid: Array = []
	for nd in need:
		var d := nd as Dictionary
		var id := String(d.get("id", ""))
		for k in int(d.get("n", 0)):
			grid.append(id)
	while grid.size() < MAX_SLOTS:
		grid.append("")
	return grid


## 自由炼制：主药材 = 数量最多，其次品阶最高；都相同则「毒」优先（含毒药材 → 毒丹），
## 再按五味表顺序 / id 稳定排序。
static func _flavor_prio(flavor: String) -> int:
	if flavor == "毒":
		return -1
	return FLAVORS.find(flavor)


static func main_herb(counts: Dictionary) -> String:
	var best := ""
	var best_c := -1
	var best_t := -1
	var best_p := 99
	var keys: Array = counts.keys()
	keys.sort()
	for id0 in keys:
		var id := String(id0)
		var c := int(counts[id])
		var t := QualityDB.tier_index(id)
		var p := _flavor_prio(flavor_of(id))
		if c > best_c or (c == best_c and t > best_t) or (c == best_c and t == best_t and p < best_p):
			best = id
			best_c = c
			best_t = t
			best_p = p
	return best


## 自由炼制预测：返回 {"ok": bool, "family": String, "flavor": String, "main": String,
##   "out": String, "grade": int, "tier": int, "cap": int, "skill": String, "reason": String}
## med_lv < 0 时与炼丹等级同用（兼容旧调用）。
static func free_result(grid: Array, tool_id: String, lv: int, med_lv: int = -1) -> Dictionary:
	var ids := _id_list(grid)
	var counts := _counts_of(ids)
	var out := {"ok": false, "reason": "", "family": "", "flavor": "", "main": "",
		"out": "", "grade": -1, "tier": 0, "cap": -1, "skill": "alchemy"}
	if counts.size() < FREE_MIN_KINDS:
		out["reason"] = "自由炼制要放 2~4 种药材（现在 %d 种）。" % counts.size()
		return out
	if counts.size() > FREE_MAX_KINDS:
		out["reason"] = "自由炼制最多放 4 种药材（现在 %d 种）。" % counts.size()
		return out
	var tool_c := tool_cap(tool_id)
	if tool_c < 0:
		out["reason"] = "没有炼丹工具，炼不了。"
		return out
	var main := main_herb(counts)
	var flavor := flavor_of(main)
	if flavor == "":
		out["reason"] = "「%s」不是药材，炼不了。" % ItemDB.display_name(main)
		return out
	var fam := String(FLAVOR_FAMILY.get(flavor, ""))
	var best_mat := 0
	for id0 in counts.keys():
		best_mat = maxi(best_mat, QualityDB.tier_index(String(id0)))
	# 五味定族 → 族定丹/药 → 该产出归哪个技能，就用哪个技能等级算品阶上限
	var use_lv := level_for(pill_id(flavor, 0), lv, med_lv)
	var cap := mini(best_mat, mini(skill_tier_cap(use_lv), tool_c))
	var grade := clampi(cap - 1, 0, 3)
	var pid := pill_id(flavor, grade)
	out["ok"] = true
	out["family"] = fam
	out["flavor"] = flavor
	out["main"] = main
	out["out"] = pid
	out["grade"] = grade
	out["cap"] = cap
	out["tier"] = QualityDB.tier_index(pid)
	out["skill"] = skill_of(pid)
	return out


## 精魄 3 合 1（敌人设计 §4.4）：3 个同种精魄 → 1 个高一档精魄，按方 100% 成功。
## 入口 = 炼丹小游戏；不是药材、不走五味/品阶/技能上限判定，单独一条规则。
const SPIRIT_FUSION := {
	"spirit_dust": "spirit_shard",
	"spirit_shard": "spirit_chunk",
	"spirit_chunk": "spirit_jade",
}
const SPIRIT_FUSION_N := 3


## 统一预测（UI 实时显示 + main 结算共用同一入口）。
## 返回 {"mode": "formula"/"free"/"fusion"/"", "out": String, "rate": int, "tier": int,
##       "ok": bool, "gate": String, "msg": String, "kind": "pill"/"medicine",
##       "skill": "alchemy"/"medicine", "stamina": int}
## med_lv < 0 时与炼丹等级同用（兼容旧调用）。
static func evaluate(grid: Array, known: Array, recorded: Array, tool_id: String, lv: int, med_lv: int = -1) -> Dictionary:
	var res := {"mode": "", "out": "", "rate": 0, "tier": 0, "ok": false, "gate": "", "msg": "",
		"kind": "pill", "skill": "alchemy", "stamina": STAMINA_COST}
	var ids := _id_list(grid)
	if ids.is_empty():
		res["msg"] = "空着"
		return res
	# ⓪ 精魄 3 合 1：恰好 3 个同种精魄（工具随便哪个都行），必成、无等级/品阶门槛。
	if ids.size() == SPIRIT_FUSION_N:
		var sid := String(ids[0])
		var same := true
		for x in ids:
			if String(x) != sid:
				same = false
				break
		if same and SPIRIT_FUSION.has(sid):
			var out_id := String(SPIRIT_FUSION[sid])
			res["mode"] = "fusion"
			res["out"] = out_id
			res["rate"] = 100
			res["tier"] = QualityDB.tier_index(out_id)
			res["ok"] = true
			res["kind"] = kind_of(out_id)
			res["skill"] = skill_of(out_id)
			res["stamina"] = stamina_of(out_id)
			res["msg"] = "精魄合成 · %s ×3 → %s · 必成" % [
				ItemDB.display_name(sid), ItemDB.display_name(out_id)]
			return res
	for id0 in ids:
		if not is_herb(String(id0)):
			res["gate"] = "「%s」不是药材，丹炉只能放药材。" % ItemDB.display_name(String(id0))
			res["msg"] = String(res["gate"])
			return res
	if not is_tool_id(tool_id):
		res["gate"] = "没有炼丹 / 炼药工具，炼不了。"
		res["msg"] = String(res["gate"])
		return res
	var tool_c := tool_cap(tool_id)
	# ① 按方（已学会的丹方 / 药方）
	var rid := match_formula(grid, known)
	if rid != "":
		var f := formula_of(rid)
		var out_id := String(f.get("out", rid))
		var tier := int(f.get("tier", QualityDB.tier_index(out_id)))
		var use_lv := level_for(out_id, lv, med_lv)
		var cap := mini(skill_tier_cap(use_lv), tool_c)
		res["mode"] = "formula"
		res["out"] = out_id
		res["rate"] = 100
		res["tier"] = tier
		res["kind"] = kind_of(out_id)
		res["skill"] = skill_of(out_id)
		res["stamina"] = stamina_of(out_id)
		if tier > cap:
			res["gate"] = "「%s」是%s，眼下%s / %s / %s Lv%d 最多只能%s到%s。" % [
				ItemDB.display_name(out_id), tier_name(tier), tool_name(tool_id),
				"技能上限", skill_name_of(out_id), use_lv, action_label_of(out_id), tier_name(cap)]
			res["msg"] = String(res["gate"])
			return res
		res["ok"] = true
		res["msg"] = "按%s · %s · 必成" % [formula_kind_label(out_id), ItemDB.display_name(out_id)]
		return res
	# ② 自由炼制成功后记下的丹方 / 药方（同组合 → 必成）
	# 门槛看「眼下这组配法按自由规则还能不能炼出同一件」：例如用玄炁鼎 + Lv7 记下的
	# 上品回元丹，换回石臼或等级不够时只能出下品，这时就不能按记录方必成。
	var rec := match_recorded(grid, recorded)
	if not rec.is_empty():
		var out2 := String(rec.get("out", ""))
		if out2 != "" and ItemDB.has_item(out2):
			var use_lv2 := level_for(out2, lv, med_lv)
			var fr_rec := free_result(grid, tool_id, use_lv2)
			res["mode"] = "formula"
			res["out"] = out2
			res["rate"] = 100
			res["tier"] = QualityDB.tier_index(out2)
			res["kind"] = kind_of(out2)
			res["skill"] = skill_of(out2)
			res["stamina"] = stamina_of(out2)
			if bool(fr_rec.get("ok", false)) and String(fr_rec.get("out", "")) == out2:
				res["ok"] = true
				res["msg"] = "按方（已记录）· %s · 必成" % ItemDB.display_name(out2)
				return res
			if bool(fr_rec.get("ok", false)):
				res["gate"] = "这组配法眼下只能%s出「%s」，%s不出「%s」。" % [
					action_label_of(String(fr_rec["out"])), ItemDB.display_name(String(fr_rec["out"])),
					action_label_of(out2), ItemDB.display_name(out2)]
			else:
				res["gate"] = String(fr_rec.get("reason", "眼下炼不了这组配法。"))
			res["msg"] = String(res["gate"])
			return res
	# ③ 自由炼制
	var fr := free_result(grid, tool_id, lv, med_lv)
	if not bool(fr.get("ok", false)):
		res["gate"] = String(fr.get("reason", "炼不了。"))
		res["msg"] = String(res["gate"])
		return res
	var out3 := String(fr["out"])
	var use_lv3 := level_for(out3, lv, med_lv)
	res["mode"] = "free"
	res["out"] = out3
	res["tier"] = int(fr["tier"])
	res["rate"] = free_rate(use_lv3)
	res["ok"] = true
	res["kind"] = kind_of(out3)
	res["skill"] = skill_of(out3)
	res["stamina"] = stamina_of(out3)
	res["msg"] = "自由%s · 主药材 %s（%s）→ %s · %s Lv%d · 成功率 %d%%" % [
		action_label_of(out3), ItemDB.display_name(String(fr["main"])), String(fr["flavor"]),
		ItemDB.display_name(out3), skill_name_of(out3), use_lv3, int(res["rate"])]
	return res


## 已记录的丹方 / 药方在当前的「工具 + 对应技能等级」下还能不能按方必成（UI 置灰用）。
static func recorded_ok(rec: Dictionary, tool_id: String, lv: int, med_lv: int = -1) -> bool:
	var need: Array = rec.get("need", []) as Array
	var grid: Array = need.duplicate()
	while grid.size() < MAX_SLOTS:
		grid.append("")
	var use_lv := level_for(String(rec.get("out", "")), lv, med_lv)
	var fr := free_result(grid, tool_id, use_lv)
	return bool(fr.get("ok", false)) and String(fr.get("out", "")) == String(rec.get("out", ""))


## 把自由炼制的一次成功整理成「可复用丹方」记录（need 升序，便于精确比对）。
static func make_record(grid: Array, out_id: String) -> Dictionary:
	var ids := _id_list(grid)
	ids.sort()
	return {"need": ids, "out": out_id}


## 给 UI 列「已知丹方」用：返回 [{id, out, tier, need: [{id,n}], text, recorded: bool}]
static func list_formulas(known: Array, recorded: Array, name_of: Callable = Callable()) -> Array:
	var rows: Array = []
	for rid0 in FORMULAS.keys():
		var rid := String(rid0)
		if not known.has(rid):
			continue
		var f := formula_of(rid)
		rows.append({
			"id": rid, "out": String(f.get("out", rid)), "tier": int(f.get("tier", 0)),
			"need": formula_need(rid), "text": formula_need_text(rid, name_of),
			"recorded": false,
		})
	for rec0 in recorded:
		if not (rec0 is Dictionary):
			continue
		var rec: Dictionary = rec0
		var out_id := String(rec.get("out", ""))
		if out_id == "":
			continue
		var need2: Array = []
		var counts := _counts_of(rec.get("need", []) as Array)
		var keys: Array = counts.keys()
		keys.sort_custom(func(a, b):
			var ta := QualityDB.tier_index(String(a))
			var tb := QualityDB.tier_index(String(b))
			return ta > tb if ta != tb else String(a) < String(b))
		for id0 in keys:
			need2.append({"id": String(id0), "n": int(counts[id0])})
		rows.append({
			"id": "", "out": out_id, "tier": QualityDB.tier_index(out_id),
			"need": need2, "text": formula_need_text_from_need(need2, name_of),
			"recorded": true, "_rec": rec,
		})
	return rows



static func formula_need_text_from_need(need: Array, name_of: Callable = Callable()) -> String:
	var parts: Array = []
	for nd in need:
		var d := nd as Dictionary
		var id := String(d.get("id", ""))
		var nm := String(name_of.call(id)) if name_of.is_valid() else id
		parts.append("%s ×%d" % [nm, int(d.get("n", 0))])
	return " + ".join(PackedStringArray(parts))

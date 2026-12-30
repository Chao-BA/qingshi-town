extends RefCounted
class_name CraftDB

## 锻造 / 制衣的配方表与判定（《锻造小游戏.md》2026-12-10 定稿）。
##
## 为什么单独一个文件：配方判定（3×3 shapeless 匹配）、成功率、保底全是纯函数，
## 不碰背包也不碰存档，自检能直接喂网格给 match()/rate() 验证；
## main 只负责「扣材料、掷骰、写存档」，craft_ui 只负责画和点击。
##
## 两个技能共用这一张表：配方的 skill 字段决定用锻造还是制衣等级。
## 品阶（tier）决定「最终可造品阶 = min(等级上限, 配方品阶)」（本表只有凡品，tier 0）。

## 材料族：配方按「族」匹配，不认具体 id（用户 2026-12-10 定「按材料族匹配」）。
## 和 ItemMeta 的子分类基本重合，唯一刻意拆开的是**绳子**：
##   它归「材料·木材」（图鉴/词条口径），但配方里必须能和木材分开，
##   否则「木材×3」和「木材×2+绳子×1」会互相串味。
## 所以这里是一张**配方专用**的白名单，不走 ItemMeta.sub_of 兜底。
const LEGACY_FAMILY_IDS := {
	"wood": ["wood", "firewood", "dead_branch", "twig_branch", "pine_wood", "bamboo_tube", "withered_vine"],
	"ore": ["stone_piece", "raw_stone", "iron_ore", "copper_ore", "whetstone", "brick", "spirit_stone"],
	"herb": ["herb", "dandelion", "qingsui_grass", "fangfeng_grass", "dried_flower", "lingzhi", "ginseng", "poison_mushroom"],
	"hide": ["animal_hide", "gray_wolf_pelt", "wolf_fang", "wolf_bone"],
	"cord": ["rope"],
	"food": ["wild_veg", "mushroom", "chestnut", "purple_yam", "carrot", "potato"],
	# 2026-12-25 捕鱼线：四种河鱼归「水产」族，可参与自由烹饪搭配
	"fish": ["crucian_carp", "grass_carp", "yellow_catfish", "silver_bream"],
}

const LEGACY_FAMILY_LABEL := {
	"wood": "木材", "ore": "矿石", "herb": "药材", "hide": "皮毛", "cord": "绳索",
	"food": "食材", "fish": "水产",
}

## 配方：key = 产出物 id（配方 id 和成品 id 统一，学没学会就看 known_recipes 里有没有这个 id）。
##   skill  锻造 / 制衣
##   tier   配方品阶（0 凡 … 6 神）
##   req_lv 配方要求的最低技能等级
##   need   [{"fam": 族, "n": 数量}] 或 [{"id": 物品id, "n": 数量}]
## 总格数 = Σn，必须 ≤ 9（3×3 每格 1 个材料）。
const LEGACY_RECIPE_LIST := {
	"wooden_sword": {
		"skill": "forge", "tier": 0, "req_lv": 0,
		"need": [{"fam": "wood", "n": 3}],
	},
	"wooden_gloves": {
		"skill": "tailor", "tier": 0, "req_lv": 0,
		"need": [{"fam": "wood", "n": 2}, {"id": "rope", "n": 1}],
	},
	# 烹饪四道菜（2026-12-15，与 data/craft.json 同表）：精确 id 需求，**位置任意、恰好匹配**。
	"veg_soup": {"skill": "cook", "tier": 0, "req_lv": 0,
		"need": [{"id": "wild_veg", "n": 2}, {"id": "mushroom", "n": 1}]},
	"yam_cake": {"skill": "cook", "tier": 0, "req_lv": 0,
		"need": [{"id": "purple_yam", "n": 2}, {"id": "chestnut", "n": 1}]},
	"wolf_stew": {"skill": "cook", "tier": 0, "req_lv": 0,
		"need": [{"id": "wolf_meat", "n": 1}, {"id": "potato", "n": 1}, {"id": "bird_egg", "n": 1}]},
	"honey_snake": {"skill": "cook", "tier": 1, "req_lv": 2,
		"need": [{"id": "snake_meat", "n": 1}, {"id": "honeycomb", "n": 1}, {"id": "carrot", "n": 1}]},
	# 2026-12-25 捕鱼线：两道鱼菜（钓到对应鱼时自动解锁菜谱）
	"fish_soup": {"skill": "cook", "tier": 0, "req_lv": 0,
		"need": [{"id": "crucian_carp", "n": 1}, {"id": "wild_veg", "n": 1}]},
	"braised_fish": {"skill": "cook", "tier": 1, "req_lv": 2,
		"need": [{"id": "grass_carp", "n": 1}, {"id": "carrot", "n": 1}]},
}

## 「同一件装备连续失败 2 次，第 3 次必成」（§4 保底）。
const GUARANTEE_STREAK := 2

const MAX_SLOTS := 9

## 配方相关数据：从 data/craft.json 加载，失败回退 LEGACY_*。
## 外部以 CraftDB.RECIPE_LIST / CraftDB.FAMILY_IDS 直接访问，故这几个 static var 名字必须保持。
const JSON_TABLE_LOADER := preload("res://tools/json_table_loader.gd")
const CRAFT_PATH := "res://data/craft.json"
static var _craft_data: Dictionary = JSON_TABLE_LOADER.load_table(CRAFT_PATH, {
	"FAMILY_IDS": LEGACY_FAMILY_IDS, "FAMILY_LABEL": LEGACY_FAMILY_LABEL, "RECIPE_LIST": LEGACY_RECIPE_LIST,
})
static var FAMILY_IDS: Dictionary = _craft_data.get("FAMILY_IDS", LEGACY_FAMILY_IDS)
static var FAMILY_LABEL: Dictionary = _craft_data.get("FAMILY_LABEL", LEGACY_FAMILY_LABEL)
static var RECIPE_LIST: Dictionary = _craft_data.get("RECIPE_LIST", LEGACY_RECIPE_LIST)


## 配方表（唯一入口）
static func all() -> Dictionary:
	return RECIPE_LIST


static func exists(rid: String) -> bool:
	return RECIPE_LIST.has(rid)


## 某件物品属于哪个材料族；不在白名单里就是空串（不是配方材料的，永远放不进格子之外的意义）。
static func family_of(id: String) -> String:
	for fam in FAMILY_IDS.keys():
		if (FAMILY_IDS[fam] as Array).has(id):
			return String(fam)
	return ""


static func family_label(fam: String) -> String:
	return String(FAMILY_LABEL.get(fam, fam))


## 某族的所有物品 id（按白名单顺序）
static func ids_in(fam: String) -> Array:
	return (FAMILY_IDS.get(fam, []) as Array).duplicate()


static func need_of(rid: String) -> Array:
	return (RECIPE_LIST.get(rid, {}).get("need", []) as Array)


## 配方总格数
static func slot_count(rid: String) -> int:
	var n := 0
	for nd in need_of(rid):
		n += int((nd as Dictionary).get("n", 0))
	return n


## 配方需求的人话：「木材 ×3」「木材 ×2 + 绳子 ×1」
static func need_text(rid: String, name_of: Callable = Callable()) -> String:
	var parts: Array = []
	for nd in need_of(rid):
		var d := nd as Dictionary
		var n := int(d.get("n", 0))
		var label := ""
		if d.has("fam"):
			label = family_label(String(d["fam"]))
		else:
			var id := String(d.get("id", ""))
			label = String(name_of.call(id)) if name_of.is_valid() else id
		parts.append("%s ×%d" % [label, n])
	return " + ".join(PackedStringArray(parts))


## 3×3 网格（9 个 id，空 = ""）→ 命中的配方 id；不匹配返回 ""。
## 规则（§3.2）：位置任意，必须**恰好**满足材料种类与数量，多放/少放/错料都不算。
static func match(grid: Array) -> String:
	var ids: Array = []
	for e in grid:
		var s := String(e)
		if s != "":
			ids.append(s)
	if ids.is_empty() or ids.size() > MAX_SLOTS:
		return ""
	for rid in RECIPE_LIST.keys():
		if _fits(String(rid), ids):
			return String(rid)
	return ""


static func _fits(rid: String, ids: Array) -> bool:
	var need := need_of(rid)
	var total := 0
	for nd in need:
		total += int((nd as Dictionary).get("n", 0))
	if ids.size() != total:
		return false
	var pool: Array = ids.duplicate()
	# 先抽「指定 id」的需求（绳子），剩下的全部归材料族需求
	for nd in need:
		var d := nd as Dictionary
		var want := String(d.get("id", ""))
		if want == "":
			continue
		var got := 0
		for i in range(pool.size() - 1, -1, -1):
			if String(pool[i]) == want:
				pool.remove_at(i)
				got += 1
		if got != int(d.get("n", 0)):
			return false
	# 再核材料族：剩余数量必须正好等于该族需求，且每一件都属于这一族
	for nd in need:
		var d := nd as Dictionary
		var fam := String(d.get("fam", ""))
		if fam == "":
			continue
		if pool.size() != int(d.get("n", 0)):
			return false
		for it in pool:
			if family_of(String(it)) != fam:
				return false
		pool.clear()
	return pool.is_empty()


## 该件物品的品阶（凡 0 … 神 6）。材料全部是凡品，取不到就按 0。
static func tier_of(id: String) -> int:
	return QualityDB.tier_index(id)


## 基础成功率（§3.3）：刚好达标 80 / 高 1 级 90 / 高 2 级 95；不够 → -1（不可造）
static func base_rate(rid: String, lv: int) -> int:
	if not exists(rid):
		return -1
	var req := int(RECIPE_LIST[rid].get("req_lv", 0))
	if lv < req:
		return -1
	var over := lv - req
	if over >= 2:
		return 95
	if over == 1:
		return 90
	return 80


## 材料品质加成：每有一件材料比配方品阶高一阶，+5%（可叠，最终与基础成功率一起封顶 95）
static func material_bonus(rid: String, grid: Array) -> int:
	if not exists(rid):
		return 0
	var rt := int(RECIPE_LIST[rid].get("tier", 0))
	var bonus := 0
	for e in grid:
		var id := String(e)
		if id != "" and tier_of(id) > rt:
			bonus += 5
	return bonus


## 最终成功率（%）。保底：连败 >= GUARANTEE_STREAK 的那一次直接 100。
## 返回 -1 表示「等级不够，不能造」。
static func rate(rid: String, lv: int, grid: Array, fail_streak: int) -> int:
	var base := base_rate(rid, lv)
	if base < 0:
		return -1
	# 烹饪（2026-12-15《烹饪小游戏.md》§1）：按方必成，不掷成功率、无失败保底概念。
	if String(RECIPE_LIST[rid].get("skill", "")) == "cook":
		return 100
	if fail_streak >= GUARANTEE_STREAK:
		return 100
	return clampi(base + material_bonus(rid, grid), 10, 95)


## 按背包状态把配方摆进网格：只返回「能凑齐」的 id 列表，UI 用来填充或置灰。
## count_of 传 main._count_any（认材料族），这样「木材×3」能算所有木材的总数。
static func placeable(rid: String, count_of: Callable) -> bool:
	var used := {}
	for nd in need_of(rid):
		var d := nd as Dictionary
		var want := int(d.get("n", 0))
		if d.has("fam"):
			var fam := String(d["fam"])
			var have := 0
			for id in ids_in(fam):
				have += maxi(0, int(count_of.call(String(id))) - int(used.get(String(id), 0)))
			if have < want:
				return false
		else:
			var id := String(d.get("id", ""))
			if int(count_of.call(id)) - int(used.get(id, 0)) < want:
				return false
			used[id] = int(used.get(id, 0)) + want
	return true


## 「一键摆放」：按需求挑背包里真实存在的材料，填成 9 格数组。
## 优先用需求里写明的 id，其次按族白名单顺序取（先取数量多的，减少背包碎片）。
static func layout_for(rid: String, count_of: Callable) -> Array:
	var grid: Array = []
	for i in MAX_SLOTS:
		grid.append("")
	var used := {}
	var slot := 0
	for nd in need_of(rid):
		var d := nd as Dictionary
		var want := int(d.get("n", 0))
		var picks: Array = []
		if d.has("fam"):
			for id in ids_in(String(d["fam"])):
				var have := int(count_of.call(String(id))) - int(used.get(String(id), 0))
				while have > 0 and picks.size() < want:
					picks.append(String(id))
					have -= 1
		else:
			var id := String(d.get("id", ""))
			var have := int(count_of.call(id)) - int(used.get(id, 0))
			while have > 0 and picks.size() < want:
				picks.append(id)
				have -= 1
		if picks.size() < want:
			return []     # 凑不齐，交回空表让 UI 提示
		for p in picks:
			used[String(p)] = int(used.get(String(p), 0)) + 1
			grid[slot] = String(p)
			slot += 1
	return grid


## 失败返还：返回该返还的材料件数（§4 返还 50%，向下取整）
static func refund_count(total: int) -> int:
	return int(floor(float(total) * 0.5))


# ---------------- 自由搭配（2026-12-24 用户定，参考 AlchemyDB 自由炼制） ----------------
## 2~4 种材料可自由搭配，按「与现有配方的贴合分」落到最接近的成品（不新增物品）：
##   指定 id 命中 +3/件、材料族命中 +2/件，按需求数量封顶；总分 >= 3 才搭得出来。
##   成功率 = clamp(50 + 对应技能等级×2, 5, 95)；成功后记下这组配法（下次同组必成），
##   并把成品加入 known_recipes（撞出未学配方）；失败得一件残次品 defect、0 经验。
##   精确配方仍优先走 match()/rate()，保留原 80/90/95（烹饪按方必成）与连败保底。
const FREE_MIN_KINDS := 2
const FREE_MAX_KINDS := 4
const FREE_BASE_RATE := 50
const FREE_LV_BONUS := 2
const FREE_RATE_MIN := 5
const FREE_RATE_MAX := 95
const FREE_MIN_SCORE := 3


static func free_rate(lv: int) -> int:
	return clampi(FREE_BASE_RATE + clampi(lv, 0, 10) * FREE_LV_BONUS, FREE_RATE_MIN, FREE_RATE_MAX)


static func _id_list(grid: Array) -> Array:
	var out: Array = []
	for e in grid:
		var s := String(e)
		if s != "":
			out.append(s)
	return out


static func _counts_of(ids: Array) -> Dictionary:
	var out := {}
	for id0 in ids:
		out[String(id0)] = int(out.get(String(id0), 0)) + 1
	return out


## 一组材料对某条配方的贴合分：指定 id 命中 +3/件、材料族命中 +2/件（都按需求数量封顶）。
static func _score_of(rid: String, counts: Dictionary) -> int:
	var score := 0
	for nd in need_of(rid):
		var d := nd as Dictionary
		var want := int(d.get("n", 0))
		var want_id := String(d.get("id", ""))
		var fam := String(d.get("fam", ""))
		if want_id != "":
			score += mini(want, int(counts.get(want_id, 0))) * 3
		elif fam != "":
			var got := 0
			for id0 in counts.keys():
				if family_of(String(id0)) == fam:
					got += int(counts[id0])
			score += mini(want, got) * 2
	return score


## 记下自由搭配成功的配法（格子里的 id 排序后存，忽略位置）。
static func make_record(grid: Array, out_id: String) -> Dictionary:
	var ids := _id_list(grid)
	ids.sort()
	return {"need": ids, "out": out_id}


static func match_recorded(grid: Array, recorded: Array) -> Dictionary:
	var ids := _id_list(grid)
	ids.sort()
	for r0 in recorded:
		if r0 is Dictionary and (r0 as Dictionary).get("need", []) == ids:
			return r0 as Dictionary
	return {}


## 自由搭配预测：skill 为空则不限技能；返回 {ok, out, rate, mode, skill, reason}。
static func free_result(grid: Array, skill: String, lv: int, recorded: Array = []) -> Dictionary:
	var out := {"ok": false, "reason": "", "out": "", "rate": 0, "mode": "", "skill": skill}
	var ids := _id_list(grid)
	var counts := _counts_of(ids)
	var kinds := counts.size()
	if kinds < FREE_MIN_KINDS:
		out["reason"] = "自由搭配要放 %d~%d 种材料（现在 %d 种）。" % [
			FREE_MIN_KINDS, FREE_MAX_KINDS, kinds]
		return out
	if kinds > FREE_MAX_KINDS:
		out["reason"] = "自由搭配最多放 %d 种材料（现在 %d 种）。" % [FREE_MAX_KINDS, kinds]
		return out
	var best := ""
	var best_score := 0
	for rid0 in RECIPE_LIST.keys():
		var rid := String(rid0)
		var r: Dictionary = RECIPE_LIST[rid]
		if skill != "" and String(r.get("skill", "")) != skill:
			continue
		var sc := _score_of(rid, counts)
		if sc > best_score:
			best_score = sc
			best = rid
	if best == "" or best_score < FREE_MIN_SCORE:
		out["reason"] = "这组材料眼下搭不出成品（换个主料或再添一件试试）。"
		return out
	var req := int(RECIPE_LIST[best].get("req_lv", 0))
	if lv < req:
		var sname := "锻造" if skill == "forge" else ("制衣" if skill == "tailor" else "烹饪")
		out["reason"] = "「%s」要 %s Lv%d 才做得出来（现在 Lv%d）。" % [
			ItemDB.display_name(best), sname, req, lv]
		return out
	out["out"] = best
	out["skill"] = String(RECIPE_LIST[best].get("skill", skill))
	out["rate"] = free_rate(lv)
	out["ok"] = true
	out["mode"] = "free"
	var rec := match_recorded(grid, recorded)
	if not rec.is_empty() and String(rec.get("out", "")) == best:
		out["mode"] = "recorded"
		out["rate"] = 100
	return out


## 统一预测（界面实时显示 + main 结算共用同一入口）。
## 返回 {mode: "formula"/"free"/"recorded"/"", out, rate, ok, gate, msg, skill}。
static func evaluate(grid: Array, recorded: Array, levels: Dictionary,
		fail_streak: int = 0, tab: String = "") -> Dictionary:
	var res := {"mode": "", "out": "", "rate": 0, "ok": false, "gate": "", "msg": "", "skill": ""}
	var rid := match(grid)
	if rid != "":
		var r: Dictionary = RECIPE_LIST[rid]
		var skill := String(r.get("skill", "forge"))
		var lv := int(levels.get(skill, 0))
		var rt := rate(rid, lv, grid, fail_streak)
		res["mode"] = "formula"
		res["out"] = rid
		res["skill"] = skill
		res["rate"] = rt
		if rt < 0:
			res["gate"] = "「%s」要 Lv%d 才能造，你现在的技能等级不够。" % [
				ItemDB.display_name(rid), int(r.get("req_lv", 0))]
			res["msg"] = String(res["gate"])
			return res
		res["ok"] = true
		res["msg"] = "按方 · %s · 成功率 %d%%" % [ItemDB.display_name(rid), rt]
		return res
	var sk := tab if tab in ["forge", "tailor", "cook"] else ""
	var fr := free_result(grid, sk, int(levels.get(sk, 0)), recorded)
	if not bool(fr.get("ok", false)):
		res["gate"] = String(fr.get("reason", "搭不出成品。"))
		res["msg"] = String(res["gate"])
		return res
	res["mode"] = String(fr["mode"])
	res["out"] = String(fr["out"])
	res["skill"] = String(fr["skill"])
	res["rate"] = int(fr["rate"])
	res["ok"] = true
	res["msg"] = ("按记下的配法 · " if res["mode"] == "recorded" else "自由搭配 · ") + \
		"%s · 成功率 %d%%" % [ItemDB.display_name(String(res["out"])), int(res["rate"])]
	return res

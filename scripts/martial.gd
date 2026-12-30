extends RefCounted
## 武学数据 + 招式装配 + 江湖历练升级（武学页）。
##
## 数据来源：招式数值表 §1 槽位规范 / §5 轻功心法公共槽 / §8 武学品质。
## 四门武学直接复用秘籍的物品 id，品质走 quality_db 同一张表；
## 真气/CD 走 item_stats 的 skill_mp/skill_cd；外功威力按《属性关联表.md》§0 品阶威力表（见 POWER_TABLE）。
##
## 口径（2026-11-27 用户定，按参考图重排后；2026-12-09 倍率改威力 / 槽位改版）：
##   · 武学页只列"已习得"的四门，不列招式表里的示例套路。
##   · 四槽：外功×3 + 主内功×1（2026-12-09 删绝招槽与公共槽，见 SLOTS 上方注释）。
##   · 威力/真气/CD 全显示；被动没有的字段显示"—"。
##   · 江湖历练 = 独立经验池，开局给演示值；升级消耗随层数递增；
##     每升一层：重数 +1、威力按品阶成长（丙 +5 / 乙 +7），接进 B 公式的 W。
##   · 遗忘 = 武学退回未习得（层数归 1、卸下所有槽）；背包里还有对应秘籍就能重学。
##   · 装配本身不接战斗效果（战斗系统还没做），只有重数威力是数值。
##
## 不声明 class_name：新 class_name 要刷全局类缓存才生效，踩过 QualityDB 的坑。
## 由 main / inventory_ui 用 preload 常量注入。

signal changed

## 槽位顺序固定（界面和存档都按这个来；Dictionary 顺序不稳，别依赖遍历）。
## kind 决定哪类武学能装：skill→外功槽，passive→主内功槽。
##
## 2026-12-09 用户拍板（武学页新结构）：
##   · 出战外功 ×3：一个武学 = 一个招式，最多挑 3 门带进战斗；
##   · 主内功 ×1：装在这里的那门才算「运功」，主内功效果才激活；
##     内功的常驻被动仍按「已习得」全叠（derived_stats 读 learned），与槽位无关。
##   绝招槽、「公共（心法·轻功）」两槽随 2026-12-07 口径（无绝招 / 轻功并入内功）一并作废。
const SLOTS := [
	{"id": "skill1",        "label": "外功一", "kind": "skill"},
	{"id": "skill2",        "label": "外功二", "kind": "skill"},
	{"id": "skill3",        "label": "外功三", "kind": "skill"},
	{"id": "main_internal", "label": "主内功", "kind": "passive"},
]

## 四门武学（key = 秘籍物品 id）。learn 字段的完整武学名由 item_stats 给。
## effect 只写描述：技能两门按招式表 §8——丙/乙级无外功效果，固定威力即全部伤害；
## 被动两门的具体数值按《物品总表.md》§2 填在 item_stats 的 passive_* 字段，
## 由 passive_text_of() 拼成文案展示，不写死在这里。
## 旧表原件保留作备份/回滚（2026-12-14 迁 JSON）；运行时数据表是下面的 MARTIALS。
const LEGACY_MARTIALS := {
	# 2026-12-09《物品总表》§2：养元诀/踏草步都是内功（此前"心法""轻功"的旧文案作废）。
	"manual":          {"kind": "passive", "kind_label": "内功", "effect": "调息养气，行路之间缓缓回气"},
	"external_manual": {"kind": "skill",   "kind_label": "拳掌", "effect": "无附加效果（丙档固定威力）"},
	"internal_manual": {"kind": "passive", "kind_label": "内功", "effect": "步法轻灵，落脚如踩草尖"},
	"yellow_scroll":   {"kind": "skill",   "kind_label": "剑法", "effect": "无附加效果（乙档固定威力）"},
	# good9 批（2026-12-11）五门甲级武学。三门外功带状态：effect=状态 id、chance=触发率
	# （《招式数值表》§2.1：毒砂掌/缠丝手 60%、破甲击 50%），由 battle_field.build_skill_list
	# 读进 skill.effect/skill.chance，战斗核心按状态抗性削概率后施加。
	"poison_palm":         {"kind": "skill", "kind_label": "拳掌", "effect": "中毒（60%）", "status": "poison", "chance": 0.6},
	"entangle":            {"kind": "skill", "kind_label": "拳掌", "effect": "减速（60%）", "status": "slow", "chance": 0.6},
	"armor_break_strike":  {"kind": "skill", "kind_label": "刀法", "effect": "破甲（50%）", "status": "armor_break", "chance": 0.5},
	# 两门甲中心法：被动数值走 item_stats.passive_*；主内功效果（火/冰伤 +50%）
	# 由 talent_db 按内功 id 加成，见该表 MAIN_INTERNAL_ELEM。
	"jinli_fire": {"kind": "passive", "kind_label": "内功", "effect": "会心率 +5%；主内功：火伤 +50%"},
	"youxu_ice":  {"kind": "passive", "kind_label": "内功", "effect": "状态抗性 +10%；主内功：冰伤 +50%"},
}

## 被动效果字段 → 展示名。数值来自 item_stats.gd，和 skill_* 一样不在 martial 里另抄。
## 只列已填的项：日后加新被动字段，在这里补一行即可。
const PASSIVE_FIELDS := [
	{"key": "passive_mp", "label": "真气上限"},
	{"key": "passive_hp", "label": "生命上限"},
	{"key": "passive_def", "label": "防御"},
	{"key": "passive_knowledge", "label": "武学常识"},
	{"key": "passive_mp_regen", "label": "真气回复"},
	{"key": "passive_move", "label": "移动力"},
	# good9 批（2026-12-11）甲中心法的副效果：会心率 / 状态抗性。
	{"key": "passive_crit", "label": "会心率"},
	{"key": "passive_resist", "label": "状态抗性"},
]

## 品阶威力表（《属性关联表.md》§0，2026-12-09 定）：每项 [1 重基础威力, 每重成长]。
## 2026-12-09 用户定：战斗 + UI 全面从旧倍率改"外功威力 W"——一个武学=一个固定威力招式，
## 不设倍率。W = (基础 + (重数-1)×成长) × 上中下乘数（丙不分阶=×1.0），普攻 W=25。
const POWER_TABLE := {
	"bing":  [30, 5],    # 丙 1 重 30 / 每重 +5 / 满重 75
	"yi":    [40, 7],    # 乙 1 重 40 / 每重 +7 / 满重 103
	"jia":   [55, 10],   # 甲 1 重 55 / 每重 +10 / 满重 145
	"huang": [75, 15],   # 黄 1 重 75 / 每重 +15 / 满重 210
	"xuan":  [100, 20],  # 玄 1 重 100 / 每重 +20 / 满重 280
	"di":    [140, 30],  # 地 1 重 140 / 每重 +30 / 满重 410
	"tian":  [190, 40],  # 天 1 重 190 / 每重 +40 / 满重 550
}
const GRADE_POWER_MULT := {"下": 0.85, "中": 1.0, "上": 1.15}
const BASIC_ATTACK_POWER := 25   # 普攻固定威力（§0，不耗气、不吃加成）

## 旧倍率制（绝招倍率区间 × 0.55）已随 2026-12-09 改威力作废，常量保留仅为旧存档兼容。
## 新代码一律用 POWER_TABLE / power_of()，不要再引用下面三个。
const ULTIMATE_MUL_RANGE := {
	"bing":  [2.4, 2.5, 2.6], "yi": [2.6, 2.7, 2.8], "jia": [2.9, 3.0, 3.1],
	"huang": [3.2, 3.3, 3.4], "xuan": [3.5, 3.65, 3.8], "di": [3.9, 4.1, 4.3],
	"tian":  [4.4, 4.7, 5.0],
}
const SKILL_SLOT_RATIO := 0.55
const GRADES := ["下", "中", "上"]

## 开局预置的武学。**2026-11-28 用户定：改成空** —— 四本秘籍躺在背包里，
## 得去物品页对秘籍点"学习武功"才习得，武学页才有格子（读秘籍习得武学的江湖味）。
## 旧存档里已经学过的四门不受影响（from_dict 会还原 learned）。
## 留这个常量而不是删掉：reset() 和自检都还按它遍历，以后要恢复开局赠送改这里一行就行。
const STARTER_LEARNED := []

## 江湖历练：独立经验池。开局给 30，够升几次演示；升级消耗 = 10×当前层数。
const START_EXP := 30
const MAX_LEVEL := 9           # 重数上限（防一直点）
## LEVEL_MUL_STEP 已作废：每重威力成长改查 POWER_TABLE[阶][1]（见 growth_of）。
const UPGRADE_COST_BASE := 10  # 升到第 N+1 层消耗 10×N

## 直接 preload 两个静态数据表，不走注入：class_name 经变量转发调静态方法容易踩缓存坑。
const ITEM_STATS := preload("res://scripts/item_stats.gd")
const QUALITY_DB := preload("res://scripts/quality_db.gd")

## 运行时武学表：从 data/martials.json 加载，类首次加载即就绪；失败回退旧表。
const MARTIALS_PATH := "res://data/martials.json"
static var MARTIALS: Dictionary = _load_martials()

static func _load_martials() -> Dictionary:
	var f := FileAccess.open(MARTIALS_PATH, FileAccess.READ)
	if f == null:
		push_warning("martial: 打不开 %s，回退旧表（%d 条）" % [MARTIALS_PATH, LEGACY_MARTIALS.size()])
		return LEGACY_MARTIALS.duplicate(true)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY or (parsed as Dictionary).is_empty():
		push_warning("martial: %s 解析失败/空表，回退旧表" % MARTIALS_PATH)
		return LEGACY_MARTIALS.duplicate(true)
	return parsed

var learned: Array = []          # 已习得的武学 id（顺序按 STARTER_LEARNED）
var equipped: Dictionary = {}    # {slot_id: martial_id}，空串 = 该槽空着
var levels: Dictionary = {}      # {martial_id: int} 重数，从 1 起
var exp := START_EXP             # 江湖历练（升级消耗）


func _init() -> void:
	reset()


func reset() -> void:
	learned = STARTER_LEARNED.duplicate()
	equipped.clear()
	levels.clear()
	for s in SLOTS:
		equipped[String(s["id"])] = ""
	for id in STARTER_LEARNED:
		levels[String(id)] = 1
	exp = START_EXP
	changed.emit()


# ---------------- 查询 ----------------

static func slot_ids() -> Array:
	var out: Array = []
	for s in SLOTS:
		out.append(String(s["id"]))
	return out


static func slot_info(slot_id: String) -> Dictionary:
	for s in SLOTS:
		if String(s["id"]) == slot_id:
			return s
	return {}


static func slot_label(slot_id: String) -> String:
	return String(slot_info(slot_id).get("label", slot_id))


static func kind_of(id: String) -> String:
	return String(MARTIALS.get(id, {}).get("kind", ""))


static func kind_label_of(id: String) -> String:
	return String(MARTIALS.get(id, {}).get("kind_label", ""))


static func effect_of(id: String) -> String:
	return String(MARTIALS.get(id, {}).get("effect", ""))


## 完整武学名（"拳掌武学·青石拳"），来自 item_stats 的 learn 字段。
func full_name(id: String) -> String:
	return String(ITEM_STATS.value(id, "learn", id))


## 短名（"青石拳"）：去掉 learn 里 "拳掌武学·" 这类前缀。
func name_of(id: String) -> String:
	var n := full_name(id)
	var parts := n.split("·")
	return String(parts[parts.size() - 1]) if parts.size() > 0 else n


func require_of(id: String) -> String:
	return String(ITEM_STATS.value(id, "require", ""))


func time_of(id: String) -> int:
	return int(ITEM_STATS.value(id, "time", 0))


func level_of(id: String) -> int:
	return maxi(1, int(levels.get(id, 1)))


func level_text(id: String) -> String:
	## 参考图用"第一重/第二重"，这里把数字转中文（到九重）。
	const CN := ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
	var lv := mini(level_of(id), MAX_LEVEL)
	return "第%s重" % CN[lv] if lv < CN.size() else "第%d重" % lv


## 外功威力 W（《属性关联表.md》§0）：1 重基础 + (重数-1)×每重成长，再乘上中下档位。
## 丙不分上中下（×1.0）；被动武学没有外功威力 → 0。真气/CD 仍走 item_stats，不参与折算。
## 例：青石拳（丙 1 重）= 30，碎石剑法（乙·中 1 重）= 40。
func power_of(id: String) -> float:
	if kind_of(id) != "skill":
		return 0.0
	var tier := QUALITY_DB.tier_of(id)
	var row: Array = POWER_TABLE.get(tier, [])
	if row.is_empty():
		return 0.0
	var base := float(row[0]) + float(level_of(id) - 1) * float(row[1])
	var mult := 1.0
	if tier != "bing":
		mult = float(GRADE_POWER_MULT.get(QUALITY_DB.grade_of(id), 1.0))
	return floorf(base * mult)


## 每重威力成长（详情卡展示用）：丙 5 / 乙 7 / 甲 10 / 黄 15 / 玄 20 / 地 30 / 天 40。
func growth_of(id: String) -> int:
	var row: Array = POWER_TABLE.get(QUALITY_DB.tier_of(id), [])
	return int(row[1]) if row.size() >= 2 else 0


## 兼容旧调用点：旧名 mul_of/base_mul_of 现在一律返回威力值（绝不再返回 1.x 倍率）。
## 这样任何漏改的 UI / 战斗分支拿到的仍是新口径，不会出现"倍率混进威力公式"。
func base_mul_of(id: String) -> float:
	return power_of(id)


func mul_of(id: String) -> float:
	return power_of(id)


func mp_of(id: String) -> int:
	return int(ITEM_STATS.value(id, "skill_mp", 0))


func cd_of(id: String) -> int:
	return int(ITEM_STATS.value(id, "skill_cd", 0))


## 被动效果文案（"真气上限 +20"）：按 PASSIVE_FIELDS 顺序拼，没填的项跳过。
## 技能两门没有被动字段 → 返回空串，界面不会显示这行。
func passive_text_of(id: String) -> String:
	var parts: Array = []
	for f in PASSIVE_FIELDS:
		var key := String(f["key"])
		var n: int = int(ITEM_STATS.value(id, key, 0))
		if n != 0:
			parts.append("%s +%d" % [String(f["label"]), n])
	if parts.is_empty():
		return ""
	return "、".join(parts)


## 秘籍详情卡「主要属性」行：和武学页悬停弹窗共用同一份数据源，避免两处数字漂移。
## 技能：外功威力（含当前重数）/ 真气 / 冷却；被动：PASSIVE_FIELDS 里有值的项。
func detail_rows(id: String) -> Array:
	var rows: Array = []
	if not MARTIALS.has(id):
		return rows
	if kind_of(id) == "skill":
		rows.append({"label": "威力", "value": "%d（每重 +%d）" % [
			int(power_of(id)), growth_of(id)]})
		rows.append({"label": "真气", "value": "%d" % mp_of(id)})
		rows.append({"label": "冷却", "value": "%d 次行动" % cd_of(id)})
	else:
		for f in PASSIVE_FIELDS:
			var n: int = int(ITEM_STATS.value(id, String(f["key"]), 0))
			if n != 0:
				rows.append({"label": String(f["label"]), "value": "+%d" % n})
	return rows


static func has_martial(id: String) -> bool:
	return MARTIALS.has(id)


func quality_label(id: String) -> String:
	return String(QUALITY_DB.full_label(id))


func quality_color(id: String) -> Color:
	return QUALITY_DB.color_of(id)


# ---------------- 江湖历练 / 升级 ----------------

## 升重修为折扣（百分点）：由 main 按身上穿的秘宝 + 悟性阈值同步。
##   - 古纹三足铜熏（优品·上，《物品总表》§1.6）：升重所需修为 −15%
##   - 悟性「聪颖过人」（悟性 ≥10，《战斗数值与机制设计》§3）：升重所需修为 −30%
## 两者口径都是「减所需修为」，按百分比相加（−15% + −30% = −45%）。
var cost_discount_pct: float = 0.0

## 修为成长效率（百分点）：悟性「颖悟绝伦」（悟性 ≥25）→ +50%。
## 作用于一切修为入账（突破丹、武学命中的 +5）。
var exp_gain_pct: float = 0.0


## 升到下一层的消耗；已满级返回 -1。
func upgrade_cost(id: String) -> int:
	if not learned.has(id):
		return -1
	var lv := level_of(id)
	if lv >= MAX_LEVEL:
		return -1
	var raw := float(UPGRADE_COST_BASE * lv)
	## 折扣向下取整到整数修为，并保证至少 1（不能白升）。
	return maxi(1, int(floorf(raw * (1.0 - clampf(cost_discount_pct, 0.0, 90.0) / 100.0))))


func can_upgrade(id: String) -> bool:
	var cost := upgrade_cost(id)
	return cost >= 0 and exp >= cost


## 升级：重数 +1、扣江湖历练、威力随之涨（power_of 里按 level 算）。
func upgrade(id: String) -> bool:
	if not can_upgrade(id):
		return false
	exp -= upgrade_cost(id)
	levels[id] = level_of(id) + 1
	changed.emit()
	return true


## 增加修为池（突破丹用）。项目里「江湖历练」就是武学修为池，
## 不按武学分家；加到池子里即可用于任意一门升级。
func add_exp(n: int) -> void:
	if n <= 0:
		return
	## 成长效率（悟性「颖悟绝伦」+50%）：加在入账这一步，突破丹与战斗命中同口径。
	var real := n
	if exp_gain_pct > 0.0:
		real = int(roundf(float(n) * (1.0 + clampf(exp_gain_pct, 0.0, 200.0) / 100.0)))
	exp += maxi(1, real)
	changed.emit()


## 遗忘：退回未习得、层数归 1、卸下所有槽。背包里还有秘籍就能重学。
func forget(id: String) -> bool:
	if not learned.has(id):
		return false
	learned.erase(id)
	levels[id] = 1
	for s in SLOTS:
		var sid := String(s["id"])
		if skill_at(sid) == id:
			equipped[sid] = ""
	changed.emit()
	return true


## 重学：需要背包里有对应秘籍（由 UI 传入 has_item 判定）。
func relearn(id: String) -> bool:
	if learned.has(id) or not MARTIALS.has(id):
		return false
	learned.append(id)
	levels[id] = 1
	changed.emit()
	return true


# ---------------- 装配 ----------------

func skill_at(slot_id: String) -> String:
	return String(equipped.get(slot_id, ""))


func slot_of(id: String) -> String:
	for s in SLOTS:
		var sid := String(s["id"])
		if skill_at(sid) == id:
			return sid
	return ""


## 能不能把 id 装进 slot_id：已习得 + 槽位类型对得上 + 没装在别处。
func can_equip(slot_id: String, id: String) -> bool:
	if not learned.has(id) or not MARTIALS.has(id):
		return false
	if not slot_ids().has(slot_id):
		return false
	if not slot_of(id).is_empty():
		return false
	return String(slot_info(slot_id).get("kind", "")) == kind_of(id)


## 装配失败原因（给底部状态条用）。成功返回空串。
func equip_hint(slot_id: String, id: String) -> String:
	if not learned.has(id):
		return "还没习得这门武学"
	if not slot_of(id).is_empty():
		return "这门武学已经装在「%s」" % slot_label(slot_of(id))
	if not slot_ids().has(slot_id):
		return "没有这个槽位"
	if String(slot_info(slot_id).get("kind", "")) != kind_of(id):
		var need := "外功槽" if kind_of(id) == "skill" else "主内功槽"
		return "%s只能装进%s" % [kind_label_of(id), need]
	return ""


func equip(slot_id: String, id: String) -> bool:
	if not can_equip(slot_id, id):
		return false
	equipped[slot_id] = id
	changed.emit()
	return true


func unequip(slot_id: String) -> bool:
	if skill_at(slot_id).is_empty():
		return false
	equipped[slot_id] = ""
	changed.emit()
	return true


# ---------------- 存档 ----------------

func to_dict() -> Dictionary:
	return {
		"learned": learned.duplicate(),
		"equipped": equipped.duplicate(),
		"levels": levels.duplicate(),
		"exp": exp,
	}


## 老存档没有 martial 字段 → 保持默认（四门已习得、槽位空），不强行清空。
func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	var src_learned: Array = d.get("learned", [])
	var valid: Array = []
	for id in src_learned:
		var sid := String(id)
		if MARTIALS.has(sid) and not valid.has(sid):
			valid.append(sid)
	if not valid.is_empty():
		learned = valid
	var src_eq: Dictionary = (d.get("equipped", {}) as Dictionary).duplicate()
	# 2026-12-09 槽位改版迁移：绝招槽作废；公共一/二合并成「主内功」。
	# 老存档里还装在 common1/common2 的内功迁到 main_internal（只留一门，多的丢弃），
	# 否则读档后武学页会显示"已学但一个槽都没装"，等于把装配悄悄吞了。
	if String(src_eq.get("main_internal", "")).is_empty():
		for old in ["common1", "common2"]:
			var legacy := String(src_eq.get(old, ""))
			if not legacy.is_empty() and learned.has(legacy):
				src_eq["main_internal"] = legacy
				break
	for s in SLOTS:
		var sid := String(s["id"])
		var mid := String(src_eq.get(sid, ""))
		equipped[sid] = mid if (learned.has(mid) and can_equip(sid, mid)) else ""
	# 层数：老档没有就全 1；已遗忘的也归 1
	# 注意遍历的是 learned（不是 STARTER_LEARNED）：2026-11-28 起开局不预置，
	# 若还按 STARTER_LEARNED 遍历，读档后所有武学的重数都会退回一重，升级白升。
	var src_lv: Dictionary = d.get("levels", {})
	levels.clear()
	for id in learned:
		var sid := String(id)
		var lv := clampi(int(src_lv.get(sid, 1)), 1, MAX_LEVEL)
		levels[sid] = lv
	# 江湖历练：老档没有就给开局值
	exp = maxi(0, int(d.get("exp", START_EXP)))
	changed.emit()

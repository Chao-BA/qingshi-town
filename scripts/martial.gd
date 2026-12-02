extends RefCounted
## 武学数据 + 招式装配 + 江湖历练升级（武学页）。
##
## 数据来源：招式数值表 §1 槽位规范 / §5 轻功心法公共槽 / §8 武学品质。
## 四门武学直接复用秘籍的物品 id，品质走 quality_db 同一张表；
## 真气/CD 走 item_stats 的 skill_mp/skill_cd；倍率按品质档位从 §8 区间推算（见 ULTIMATE_MUL_RANGE）。
##
## 口径（2026-11-27 用户定，按参考图重排后）：
##   · 武学页只列"已习得"的四门，不列招式表里的示例套路。
##   · 六槽保留（技能×3 / 绝招×1 / 公共×2），外观换成参考图那种圆形大槽。
##   · 倍率/真气/CD 全显示；被动没有的字段显示"—"。
##   · 江湖历练 = 独立经验池，开局给演示值；升级消耗随层数递增；
##     每升一层：重数 +1、倍率 +0.1（正式接进战斗数值）。
##   · 遗忘 = 武学退回未习得（层数归 1、卸下所有槽）；背包里还有对应秘籍就能重学。
##   · 装配本身不接战斗效果（战斗系统还没做），只有重数倍率是数值。
##
## 不声明 class_name：新 class_name 要刷全局类缓存才生效，踩过 QualityDB 的坑。
## 由 main / inventory_ui 用 preload 常量注入。

signal changed

## 槽位顺序固定（界面和存档都按这个来；Dictionary 顺序不稳，别依赖遍历）。
## kind 决定哪类招式能装：skill→技能槽，passive→公共槽，ultimate→绝招槽。
const SLOTS := [
	{"id": "skill1",    "label": "技能一", "kind": "skill"},
	{"id": "skill2",    "label": "技能二", "kind": "skill"},
	{"id": "skill3",    "label": "技能三", "kind": "skill"},
	{"id": "ultimate",  "label": "绝招",   "kind": "ultimate"},
	{"id": "common1",   "label": "公共一", "kind": "passive"},
	{"id": "common2",   "label": "公共二", "kind": "passive"},
]

## 四门武学（key = 秘籍物品 id）。learn 字段的完整武学名由 item_stats 给。
## effect 只写描述：技能两门按招式表 §8 丙档 = 无附加效果（裸倍率）；
## 被动两门的具体数值按《物品数值填写.md》秘籍表填在 item_stats 的
## passive_mp / passive_move 字段，由 passive_text_of() 拼成文案展示，不写死在这里。
const MARTIALS := {
	"manual":          {"kind": "passive", "kind_label": "心法", "effect": "调息养气，行路之间缓缓回气"},
	"external_manual": {"kind": "skill",   "kind_label": "拳掌", "effect": "无附加效果（丙档裸倍率）"},
	"internal_manual": {"kind": "passive", "kind_label": "轻功", "effect": "步法轻灵，落脚如踩草尖"},
	"yellow_scroll":   {"kind": "skill",   "kind_label": "剑法", "effect": "无附加效果（丙档裸倍率）"},
}

## 被动效果字段 → 展示名。数值来自 item_stats.gd，和 skill_* 一样不在 martial 里另抄。
## 只列已填的项：日后加新被动字段，在这里补一行即可。
const PASSIVE_FIELDS := [
	{"key": "passive_mp", "label": "真气上限"},
	{"key": "passive_move", "label": "移动力"},
]

## 招式数值表 §8：品质 → 绝招倍率参考区间。每项 [下, 中, 上]。
## 文档只给了丙档单值 2.5，用户 2026-11-27 定补 2.4~2.6（中 2.5）让上/中/下能分开。
## 其余档照文档区间取低/中/高；技能槽倍率 = 绝招倍率 × SKILL_SLOT_RATIO。
const ULTIMATE_MUL_RANGE := {
	"bing":  [2.4, 2.5, 2.6],   # 丙 2.5（文档单值，补区间）
	"yi":    [2.6, 2.7, 2.8],   # 乙 2.6~2.8
	"jia":   [2.9, 3.0, 3.1],   # 甲 2.9~3.1
	"huang": [3.2, 3.3, 3.4],   # 黄 3.2~3.4
	"xuan":  [3.5, 3.65, 3.8],  # 玄 3.5~3.8
	"di":    [3.9, 4.1, 4.3],   # 地 3.9~4.3
	"tian":  [4.4, 4.7, 5.0],   # 天 4.4~5.0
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
const LEVEL_MUL_STEP := 0.1    # 每升一层倍率 +0.1
const UPGRADE_COST_BASE := 10  # 升到第 N+1 层消耗 10×N

## 直接 preload 两个静态数据表，不走注入：class_name 经变量转发调静态方法容易踩缓存坑。
const ITEM_STATS := preload("res://scripts/item_stats.gd")
const QUALITY_DB := preload("res://scripts/quality_db.gd")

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


## 技能基础倍率 = 品质对应绝招倍率（下/中/上取区间低/中/高）× 0.55。
## 例：丙·下 2.4×0.55=1.32，丙·上 2.6×0.55=1.43。
## 被动没有技能槽 → 返回 0。真气/CD 仍走 item_stats，不参与折算。
func base_mul_of(id: String) -> float:
	if kind_of(id) != "skill":
		return 0.0
	var tier := QUALITY_DB.tier_of(id)
	var grade := QUALITY_DB.grade_of(id)
	var rng: Array = ULTIMATE_MUL_RANGE.get(tier, [])
	if rng.is_empty():
		return 0.0
	var idx: int = maxi(0, GRADES.find(grade))
	idx = mini(idx, rng.size() - 1)
	return float(rng[idx]) * SKILL_SLOT_RATIO


## 倍率：被动没有 → 0；有则 = 品质基础倍率 + (层数-1)×0.1。
func mul_of(id: String) -> float:
	var base := base_mul_of(id)
	if base <= 0:
		return 0.0
	return base + float(level_of(id) - 1) * LEVEL_MUL_STEP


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
## 技能：倍率（含当前重数）/ 真气 / 冷却；被动：PASSIVE_FIELDS 里有值的项。
func detail_rows(id: String) -> Array:
	var rows: Array = []
	if not MARTIALS.has(id):
		return rows
	if kind_of(id) == "skill":
		rows.append({"label": "倍率", "value": "×%.2f" % mul_of(id)})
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

## 升到下一层的消耗；已满级返回 -1。
func upgrade_cost(id: String) -> int:
	if not learned.has(id):
		return -1
	var lv := level_of(id)
	if lv >= MAX_LEVEL:
		return -1
	return UPGRADE_COST_BASE * lv


func can_upgrade(id: String) -> bool:
	var cost := upgrade_cost(id)
	return cost >= 0 and exp >= cost


## 升级：重数 +1、扣江湖历练、倍率随之涨（mul_of 里按 level 算）。
func upgrade(id: String) -> bool:
	if not can_upgrade(id):
		return false
	exp -= upgrade_cost(id)
	levels[id] = level_of(id) + 1
	changed.emit()
	return true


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
		var need := "技能槽" if kind_of(id) == "skill" else "公共槽" if kind_of(id) == "passive" else "绝招槽"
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
	var src_eq: Dictionary = d.get("equipped", {})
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

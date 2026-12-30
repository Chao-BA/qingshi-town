extends RefCounted
## 二级属性（战斗面板）：由六维按《战斗数值与机制设计.md》§3 公式派生。
##
## 本期口径（用户 2026-11-27 定，11-28 补武学）：
##   - 20 项全列，数值 = 六维公式基础值 + 已穿装备的加成 + 已习得武学的被动加成（总和显示，不分段）。
##   - 六维=10 且没穿装备、没学武学时逐项对上文档参考值（气血 220 / 真气 70 / 攻击 40 / 防御 19 …）。
##   - 装备数值来自 scripts/item_stats.gd，按 EQUIP_FIELD 映射；六维本身不吃装备加成。
##   - 武道节点加成也并进总和（2026-11-28）：风派已点节点的 bonus 按等级累加，
##     由 wudao.gd 的 bonus_total 提供；没注入/没点就按 0 算。
##   - 武学加成只吃**已习得**的（martial.learned）：两门内功的真气/生命/防御/常识/移动力
##     五项常驻被动并进面板；「真气回复+2」是资源字段，不进 20 项面板，另由
##     martial_passive() 查询。遗忘会从 learned 里移除 → 加成自动消失（用户 11-28 要求）。
##     主动武学（青石拳/碎石剑法）没有 passive 字段，天然不加属性。
##   - **不接武学倍率、不接兵器熟练度**（熟练度是独立 8 项，只展示+存档）。
##   - 等级自动成长（2026-12-01）：每级 +30 气血 / +6 真气 / +5 攻击 / +3 防御，
##     由 level.gd 提供，按 level_bonus() 并入总和；其余 16 项不吃等级固定加值
##     （文档 §10：靠六维加点间接成长）。不注入 level 就按 L1（零加成）算。
##   - 只做展示，不接战斗系统 —— 和六维加点同一口径。
##
## 用 preload 注入，不声明 class_name：新 class_name 要刷全局类缓存才生效，
## 之前加 QualityDB 踩过（UI 脚本挂不上、退化成裸 CanvasLayer）。

const ITEM_STATS := preload("res://scripts/item_stats.gd")

## item_stats.gd 的装备字段名 → 二级属性 id。只映射二级属性里有的项：
## 福缘/定力/背包格/照明/走路倍率是六维或机制字段，不在这里（六维不接装备）。
## 注意 item_stats 用 crit_dmg / reduce / speed / resist / crit_resist，
## 而这里用 crit_damage / damage_reduce / qi_speed / status_res / crit_res，字段名不同。
const EQUIP_FIELD := {
	"atk": "atk", "def": "def", "hp": "hp", "mp": "mp",
	"crit": "crit", "crit_dmg": "crit_damage", "hit": "hit",
	"dodge": "dodge", "parry": "parry", "combo": "combo", "counter": "counter",
	"reduce": "damage_reduce", "move": "move", "speed": "qi_speed",
	"resist": "status_res", "crit_resist": "crit_res",
}

## 武器 id → 兵器熟练度 8 类（主角/敌人共用，避免各处另抄一份）。
## 没登记的武器按拳掌算；野兽类 mastery=0，不参与此映射。
const WEAPON_MASTERY := {
	"wooden_sword": "sword",
	"woodcutter_knife": "blade", "dagger": "blade",
	"long_whip": "soft", "folding_fan": "soft",
	"oil_paper_umbrella": "long",
	"writing_brush": "short",
	"iron_gloves": "fist",
	"fen_shui_dagger": "short", "boat_oar_staff": "long",
	"iron_sledgehammer": "long",
	"bandit_cleaver": "blade",
	"split_water_dagger": "short",
	"fenshui_sheathed_blade": "blade",  # 2026-12-23 沈观澜分水连鞘刀（刀法）
}

## 稳定顺序：界面、自检都按这个遍历（Dictionary 顺序不可靠）。
const ORDER := [
	"hp", "mp", "atk", "def", "damage_reduce",
	"crit", "crit_damage", "hit", "dodge", "parry", "combo", "counter",
	"move", "qi_speed", "status_res", "crit_res",
	"recover", "knowledge",
	# 属性伤害/抗性排在二级属性表最末两行（用户 2026-12-12 定）：
	# 面板里数值"—"、详情走悬停；这里只占位定序，value() 仍返回 0 兼容旧调用。
	"elem_damage", "elem_res",
]

const LABELS := {
	"hp": "气血上限", "mp": "真气上限", "atk": "攻击", "def": "防御",
	"damage_reduce": "免伤", "crit": "会心率", "crit_damage": "会心伤害",
	"hit": "命中率", "dodge": "闪避率", "parry": "招架率",
	"combo": "连击率", "counter": "反击率", "move": "移动力",
	"qi_speed": "集气速度", "status_res": "状态抗性", "crit_res": "会心抗性",
	"recover": "恢复能力", "elem_damage": "属性伤害", "elem_res": "属性抗性",
	"knowledge": "武学常识",
}
## 属性伤害/抗性（2026-12-12 定稿）：文档 §0 要求「按属性分池」，不是单一数值。
## 角色页二级属性表保留这两行（金色标签、数值"—"占位），完整分池详情改为鼠标悬停看，
## 由 inventory_ui._elem_tip_text() 从天赋亲和 + 主内功汇总逐属性生成。
## 这里 value() 保留返回 0 只为兼容旧自检调用，不再作为面板显示来源；
## 真值以天赋/战斗侧 affinity 字典为准。

## 百分比类的值以「百分点」存（4 表示 4%），显示时统一补 %。
const PERCENT_IDS := [
	"damage_reduce", "crit", "crit_damage", "hit", "dodge", "parry",
	"combo", "counter", "status_res", "crit_res", "elem_damage", "elem_res",
]

## 武学常识没有六维公式（文档说来自秘籍/修炼/奇遇），但闪避率公式含它、
## 且文档给六维=10 时闪避 16%（= 3 + 5 + 4 + 4），反推基准为 20（20×0.2%=4）。
## 现在项目里还没有秘籍派生数据，先取基准 20，等用户定了修炼系统再接真值。
const KNOWLEDGE_BASE := 20

## 武学被动字段（item_stats.gd）→ 二级属性 id。2026-12-09 按《物品总表.md》§2 +
## 《属性关联表》§2.2 补齐两门内功的全部 5 项常驻被动：
##   养元诀：真气+20 / 生命+30 / 防御+15 / 常识+10 / 真气回复+2
##   踏草步：真气+20 / 生命+30 / 防御+15 / 常识+10 / 移动力+1
## 其中「真气回复+2」文档明确不属于 20 项二级属性面板（那是六维派生的「恢复能力」），
## 只作为战斗资源字段留在 item_stats / martial，由 martial_passive() 按需查询，不进面板。
const MARTIAL_FIELD := {
	"passive_mp": "mp",
	"passive_hp": "hp",
	"passive_def": "def",
	"passive_knowledge": "knowledge",
	"passive_move": "move",
	# good9 批甲中心法副效果（2026-12-11）：会心率 / 状态抗性进面板。
	"passive_crit": "crit",
	"passive_resist": "status_res",
}

var _attrs              # 六维 Attributes（preload 注入）
var _equipment          # 装备栏（preload 注入），只用于算装备加成；不注入则按没穿装备算
var _martial            # 武学（preload 注入），只读 learned + item_stats 的 passive 字段
var _wudao              # 武道节点（preload 注入），只读 bonus_total；不注入则按没加点算
var _level              # 等级（preload 注入），只读 level；不注入则按 L1（零加成）算


func setup(attrs) -> void:
	_attrs = attrs


func setup_equipment(equipment) -> void:
	_equipment = equipment


## 武学注入：不注入就按"一门都没学"算（自检/纯公式校验都靠这条路）。
## 不做信号转发：UI 那边 martial.changed → _refresh → _refresh_derived 已经会重算。
func setup_martial(m) -> void:
	_martial = m


## 武道节点加成注入：不注入就按"没加点"算（自检/纯公式校验都靠这条路）。
## 武道加点 → changed → UI 的 _refresh → _refresh_derived 重算，和武学同一套路。
func setup_wudao(w) -> void:
	_wudao = w


func wudao_bonus(id: String) -> float:
	if _wudao == null:
		return 0.0
	return float(_wudao.bonus_total(id))


## 等级自动成长注入：不注入就按 L1 算（自检/纯公式校验都靠这条路）。
## 升级 → level.changed → UI 的 _refresh → _refresh_derived 重算，和武学/武道同一套路。
func setup_level(l) -> void:
	_level = l


func level_bonus(id: String) -> float:
	if _level == null:
		return 0.0
	return float(_level.bonus(id))


## 已习得武学某个被动字段的总和（不局限于 20 项面板）。
## 「真气回复+2」这类战斗资源字段走这里查，界面面板不显示。
## 遗忘把 id 从 learned 移除，这一项自然归零（不用另外通知谁）。
func martial_passive(field: String) -> float:
	if _martial == null:
		return 0.0
	var total := 0.0
	for mid in _martial.learned:
		var v: Variant = ITEM_STATS.value(String(mid), field, 0)
		if v is int or v is float:
			total += float(v)
	return total


## 已习得武学对某个二级属性的加成总额：按 MARTIAL_FIELD 找对应被动字段再求和。
func martial_bonus(id: String) -> float:
	var total := 0.0
	for field in MARTIAL_FIELD:
		if String(MARTIAL_FIELD[field]) == id:
			total += martial_passive(String(field))
	return total


## 某二级属性当前吃到的装备加成总额：遍历 14 槽，按 EQUIP_FIELD 映射字段。
## 同一物品只允许占一个槽（equipment.equip 保证），不用担心重复计数。
func equip_bonus(id: String) -> float:
	if _equipment == null:
		return 0.0
	var total := 0.0
	for slot in _equipment.SLOT_IDS:
		var item_id := String(_equipment.item_at(String(slot)))
		if item_id.is_empty():
			continue
		for field in EQUIP_FIELD:
			if String(EQUIP_FIELD[field]) != id:
				continue
			var v: Variant = ITEM_STATS.value(item_id, String(field), 0)
			if v is int or v is float:
				total += float(v)
	return total


func _v(id: String) -> float:
	if _attrs == null:
		return 10.0
	return float(_attrs.value(id))


## 六维=10 时最易在 UI 上直接看出的参考值，自检也用这张表。
const REFERENCE := {
	"hp": 220, "mp": 70, "atk": 40, "def": 19, "damage_reduce": 4,
	"crit": 14, "crit_damage": 150, "hit": 93, "dodge": 16, "parry": 10,
	"combo": 7, "counter": 7, "move": 4, "qi_speed": 180,
	"status_res": 10, "crit_res": 5, "recover": 6,
	"elem_damage": 0, "elem_res": 0, "knowledge": 20,
}


## 最终值 = 六维公式基础值 + 等级自动成长 + 装备加成 + 已习得武学的被动加成。界面、存档、自检都读这个总和。
func value(id: String) -> float:
	return base_value(id) + level_bonus(id) + equip_bonus(id) + martial_bonus(id) + wudao_bonus(id)


## 角色当前六维快照。键名与 attributes.gd 的 id 一致，供 base_from_six 消费。
func six_values() -> Dictionary:
	return {
		"strength": _v("strength"),
		"agility": _v("agility"),
		"constitution": _v("constitution"),
		"wisdom": _v("wisdom"),
		"fortune": _v("fortune"),
		"will": _v("will"),
	}


## 纯六维公式值（不含装备），自检用它比对文档参考值/加点联动。
func base_value(id: String) -> float:
	return base_from_six(six_values(), id)


## 六维 Dictionary → 二级属性公式值。**这是公式的唯一来源**：
## 角色面板走 base_value → 这里，敌人生成器（enemy_db）也走这里，别各写一份。
## 缺键按 10（文档"六维=10 为开局均值"）算 —— 杂兵只给简化 3 值时，
## 命中/闪避/招架这些没人给的项也能源出可用值，而不是 0。
static func base_from_six(six: Dictionary, id: String) -> float:
	var s := float(six.get("strength", 10))
	var a := float(six.get("agility", 10))
	var c := float(six.get("constitution", 10))
	var w := float(six.get("wisdom", 10))
	var f := float(six.get("fortune", 10))
	var d := float(six.get("will", 10))
	match id:
		"hp":             return 100.0 + c * 12.0
		"mp":             return maxf(20.0, 40.0 + d * 5.0 - w * 2.0)
		"atk":            return 10.0 + s * 2.0 + w
		"def":            return 4.0 + c + w * 0.5
		"damage_reduce":  return c * 0.4
		"crit":           return 5.0 + s * 0.5 + f * 0.4
		"crit_damage":    return 150.0
		"hit":            return 90.0 + w * 0.3
		"dodge":          return 3.0 + a * 0.5 + f * 0.4 + float(KNOWLEDGE_BASE) * 0.2
		"parry":          return 3.0 + f * 0.4 + d * 0.3
		"combo":          return f * 0.4 + d * 0.3
		"counter":        return f * 0.4 + d * 0.3
		"move":           return 3.0 + floorf(a / 10.0)
		"qi_speed":       return 100.0 + a * 8.0
		"status_res":     return d
		"crit_res":       return d * 0.5
		"recover":        return floorf(c * 0.3 + d * 0.3)
		"elem_damage":    return 0.0
		"elem_res":       return 0.0
		"knowledge":      return float(KNOWLEDGE_BASE)
	return 0.0


## 界面显示文本：整数直接给，百分比补 % 并去掉尾随 .0。
func display(id: String) -> String:
	var n: float = value(id)
	if PERCENT_IDS.has(id):
		return "%s%%" % _num(n)
	return _num(n)


func _num(n: float) -> String:
	if is_equal_approx(n, floorf(n)):
		return str(int(n))
	return ("%.1f" % n)

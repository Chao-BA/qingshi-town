extends RefCounted
## 天赋数据表 —— 《天赋与属性.md》§2.0（2026-12-13 全量对齐：66 普通 + 4 血脉 + 2 异火）。
##
## 定位：天赋 = 与六维、六品并列的第三根轴，先天/机缘获得的**被动**特性；
## 除数值外可带机制效果。灵根（属性亲和）是天赋的一种，不是独立系统。
##
## 口径（已与用户确认）：
##   - 稀有度 7 阶凡/良/优/珍/极/绝/神，不分上中下（与器物品质表不同）。
##   - 属性伤害倍率 = Σ 亲和加成%（无亲和 = 0 → 不触发），不是 1 + Σ。
##   - 免疫类机制同名不叠加；同名条件增伤取最高；不同机制可共存。
##   - 生活/探索向天赋（耐饿/粗识草药等）只登记数据，探索系统行为未接（用户 2026-12-13 定）。
##   - 血脉 / 异火 / 洗天赋物品在物品表未全定，这里登记定义与查询接口，不接获取流程。
##
## 纯数据 + 静态查询，不声明 class_name（新 class_name 要刷全局类缓存），用 preload 注入。

## 稀有度顺序：低 → 高。抽卡 5 档概率：凡35/良30/优20/珍10/极5（绝神不进池）。
const RARITIES := ["fan", "liang", "you", "zhen", "ji", "jue", "shen"]
const RARITY_NAMES := {
	"fan": "凡品", "liang": "良品", "you": "优品", "zhen": "珍品",
	"ji": "极品", "jue": "绝品", "shen": "神品",
}
const DRAW_WEIGHTS := {"fan": 35, "liang": 30, "you": 20, "zhen": 10, "ji": 5}

const CATEGORY_NAMES := {
	"affinity": "属性亲和", "stat": "数值被动",
	"mechanic": "机制被动", "life": "生活探索", "bloodline": "血脉", "exotic_fire": "异火",
}

## 稀有度 → 字体色，和器物七档品质色一一对应（凡灰白→神金）。
const RARITY_COLORS := {
	"fan": Color("c9c2b0"), "liang": Color("8ce06a"), "you": Color("7fc4e8"),
	"zhen": Color("b9a7d8"), "ji": Color("e8a85c"), "jue": Color("e07a6a"), "shen": Color("f2d47a"),
}

## 10 种属性（五行 + 5 变体），阴/阳归内功类型，不作属性伤害。
const ELEMENTS := ["metal", "wood", "water", "fire", "earth",
	"ice", "thunder", "wind", "poison", "blood"]
const ELEMENT_NAMES := {
	"metal": "金", "wood": "木", "water": "水", "fire": "火", "earth": "土",
	"ice": "冰", "thunder": "雷", "wind": "风", "poison": "毒", "blood": "血",
}

## 克制关系（攻方 → 被克方）：五行环完整；变体只登记文档明写的三条。
const COUNTERS := {
	"metal": "wood", "wood": "earth", "earth": "water",
	"water": "fire", "fire": "metal",
	"ice": "fire", "thunder": "water", "wind": "thunder",
}
const COUNTER_MULT := 1.2
const COUNTERED_MULT := 0.8

## 灵根四档：index = 阶（0 良 1 优 2 珍 3 极）→ 属性额外伤害加成小数。
const ROOT_TIERS := [
	{"rarity": "liang", "value": 0.20, "name": "下品"},
	{"rarity": "you",   "value": 0.30, "name": "中品"},
	{"rarity": "zhen",  "value": 0.40, "name": "上品"},
	{"rarity": "ji",    "value": 0.50, "name": "极品"},
]

## effects 字段名：
##   affinity       {属性: 加成%小数}  例 {"fire": 0.4} → 火伤 +40%
##   *_pct          资源/机制百分比（百分点），如 atk_pct=10 → 攻击 ×(1+10%)
##   *_flat         平值加成，如 move_flat=1
##   immune         免疫状态 id 数组（百毒不侵 / 不动明王）
##   on_kill_qi     击杀后集气（杀伐果断）
##   vs_status      对带某状态的目标增伤百分点（破军：破甲 +15%）
##   vs_weapon      用某类兵器时增伤百分点（粗通拳脚 fist +5 / 剑心通明 sword +15）
##   mastery_flat   某类兵器熟练度平值加成（剑心通明：剑法熟练度 +10）
##   life_tag       生活探索标记（只登记不接行为）
## 说明：面板百分比命中/会心抗等按百分点加；资源百分比按 ×(1+X%)。
## 旧表原件保留作备份/回滚（2026-12-14 迁 JSON）；运行时数据表是下面的 TALENTS。
const LEGACY_TALENTS := {
	# ============ 数值被动（10） ============
	"strong_body": {
		"name": "身强体健", "category": "stat", "rarity": "fan",
		"effects": {"hp_pct": 5.0}, "desc": "气血上限 +5%",
	},
	"keen_eyes": {
		"name": "耳聪目明", "category": "stat", "rarity": "fan",
		"effects": {"hit_pct": 2.0}, "desc": "命中率 +2%",
	},
	"steady_hand": {
		"name": "稳手", "category": "stat", "rarity": "fan",
		"effects": {"normal_hit_pct": 2.0}, "desc": "普攻命中率 +2%",
	},
	"calm_heart": {
		"name": "心不慌", "category": "stat", "rarity": "fan",
		"effects": {"crit_res_pct": 3.0}, "desc": "会心抗性 +3%",
	},
	"natural_strength": {
		"name": "天生神力", "category": "stat", "rarity": "you",
		"effects": {"atk_pct": 10.0}, "desc": "攻击 +10%",
	},
	"iron_skin": {
		"name": "铜皮铁骨", "category": "stat", "rarity": "you",
		"effects": {"def_pct": 10.0}, "desc": "防御 +10%",
	},
	"swift_wind": {
		"name": "疾风", "category": "stat", "rarity": "you",
		"effects": {"qi_speed_pct": 15.0}, "desc": "集气速度 +15%",
	},
	"strong_blood": {
		"name": "铁骨", "category": "stat", "rarity": "you",
		"effects": {"hp_pct": 10.0}, "desc": "气血上限 +10%",
	},
	"clear_mind": {
		"name": "灵台清明", "category": "stat", "rarity": "liang",
		"effects": {"status_res_pct": 10.0}, "desc": "状态抗性 +10%",
	},
	"divine_speed": {
		"name": "神行", "category": "stat", "rarity": "liang",
		"effects": {"move_flat": 1.0}, "desc": "移动力 +1",
	},

	# ============ 属性亲和（灵根）：10 属性 × 4 档 = 40 ============
	# 命名 root_<属性>_<阶>（阶 0 良 1 优 2 珍 3 极），如 root_fire_2 = 上品火灵根 +40%。
	"root_metal_0": {
		"name": "下品金灵根", "category": "affinity", "rarity": "liang",
		"effects": {"affinity": {"metal": 0.20}}, "desc": "金系额外伤害 +20%",
	},
	"root_metal_1": {
		"name": "中品金灵根", "category": "affinity", "rarity": "you",
		"effects": {"affinity": {"metal": 0.30}}, "desc": "金系额外伤害 +30%",
	},
	"root_metal_2": {
		"name": "上品金灵根", "category": "affinity", "rarity": "zhen",
		"effects": {"affinity": {"metal": 0.40}}, "desc": "金系额外伤害 +40%",
	},
	"root_metal_3": {
		"name": "极品金灵根", "category": "affinity", "rarity": "ji",
		"effects": {"affinity": {"metal": 0.50}}, "desc": "金系额外伤害 +50%",
	},
	"root_wood_0": {
		"name": "下品木灵根", "category": "affinity", "rarity": "liang",
		"effects": {"affinity": {"wood": 0.20}}, "desc": "木系额外伤害 +20%",
	},
	"root_wood_1": {
		"name": "中品木灵根", "category": "affinity", "rarity": "you",
		"effects": {"affinity": {"wood": 0.30}}, "desc": "木系额外伤害 +30%",
	},
	"root_wood_2": {
		"name": "上品木灵根", "category": "affinity", "rarity": "zhen",
		"effects": {"affinity": {"wood": 0.40}}, "desc": "木系额外伤害 +40%",
	},
	"root_wood_3": {
		"name": "极品木灵根", "category": "affinity", "rarity": "ji",
		"effects": {"affinity": {"wood": 0.50}}, "desc": "木系额外伤害 +50%",
	},
	"root_water_0": {
		"name": "下品水灵根", "category": "affinity", "rarity": "liang",
		"effects": {"affinity": {"water": 0.20}}, "desc": "水系额外伤害 +20%",
	},
	"root_water_1": {
		"name": "中品水灵根", "category": "affinity", "rarity": "you",
		"effects": {"affinity": {"water": 0.30}}, "desc": "水系额外伤害 +30%",
	},
	"root_water_2": {
		"name": "上品水灵根", "category": "affinity", "rarity": "zhen",
		"effects": {"affinity": {"water": 0.40}}, "desc": "水系额外伤害 +40%",
	},
	"root_water_3": {
		"name": "极品水灵根", "category": "affinity", "rarity": "ji",
		"effects": {"affinity": {"water": 0.50}}, "desc": "水系额外伤害 +50%",
	},
	"root_fire_0": {
		"name": "下品火灵根", "category": "affinity", "rarity": "liang",
		"effects": {"affinity": {"fire": 0.20}}, "desc": "火系额外伤害 +20%",
	},
	"root_fire_1": {
		"name": "中品火灵根", "category": "affinity", "rarity": "you",
		"effects": {"affinity": {"fire": 0.30}}, "desc": "火系额外伤害 +30%",
	},
	"root_fire_2": {
		"name": "上品火灵根", "category": "affinity", "rarity": "zhen",
		"effects": {"affinity": {"fire": 0.40}}, "desc": "火系额外伤害 +40%",
	},
	"root_fire_3": {
		"name": "极品火灵根", "category": "affinity", "rarity": "ji",
		"effects": {"affinity": {"fire": 0.50}}, "desc": "火系额外伤害 +50%",
	},
	"root_earth_0": {
		"name": "下品土灵根", "category": "affinity", "rarity": "liang",
		"effects": {"affinity": {"earth": 0.20}}, "desc": "土系额外伤害 +20%",
	},
	"root_earth_1": {
		"name": "中品土灵根", "category": "affinity", "rarity": "you",
		"effects": {"affinity": {"earth": 0.30}}, "desc": "土系额外伤害 +30%",
	},
	"root_earth_2": {
		"name": "上品土灵根", "category": "affinity", "rarity": "zhen",
		"effects": {"affinity": {"earth": 0.40}}, "desc": "土系额外伤害 +40%",
	},
	"root_earth_3": {
		"name": "极品土灵根", "category": "affinity", "rarity": "ji",
		"effects": {"affinity": {"earth": 0.50}}, "desc": "土系额外伤害 +50%",
	},
	"root_ice_0": {
		"name": "下品冰灵根", "category": "affinity", "rarity": "liang",
		"effects": {"affinity": {"ice": 0.20}}, "desc": "冰系额外伤害 +20%",
	},
	"root_ice_1": {
		"name": "中品冰灵根", "category": "affinity", "rarity": "you",
		"effects": {"affinity": {"ice": 0.30}}, "desc": "冰系额外伤害 +30%",
	},
	"root_ice_2": {
		"name": "上品冰灵根", "category": "affinity", "rarity": "zhen",
		"effects": {"affinity": {"ice": 0.40}}, "desc": "冰系额外伤害 +40%",
	},
	"root_ice_3": {
		"name": "极品冰灵根", "category": "affinity", "rarity": "ji",
		"effects": {"affinity": {"ice": 0.50}}, "desc": "冰系额外伤害 +50%",
	},
	"root_thunder_0": {
		"name": "下品雷灵根", "category": "affinity", "rarity": "liang",
		"effects": {"affinity": {"thunder": 0.20}}, "desc": "雷系额外伤害 +20%",
	},
	"root_thunder_1": {
		"name": "中品雷灵根", "category": "affinity", "rarity": "you",
		"effects": {"affinity": {"thunder": 0.30}}, "desc": "雷系额外伤害 +30%",
	},
	"root_thunder_2": {
		"name": "上品雷灵根", "category": "affinity", "rarity": "zhen",
		"effects": {"affinity": {"thunder": 0.40}}, "desc": "雷系额外伤害 +40%",
	},
	"root_thunder_3": {
		"name": "极品雷灵根", "category": "affinity", "rarity": "ji",
		"effects": {"affinity": {"thunder": 0.50}}, "desc": "雷系额外伤害 +50%",
	},
	"root_wind_0": {
		"name": "下品风灵根", "category": "affinity", "rarity": "liang",
		"effects": {"affinity": {"wind": 0.20}}, "desc": "风系额外伤害 +20%",
	},
	"root_wind_1": {
		"name": "中品风灵根", "category": "affinity", "rarity": "you",
		"effects": {"affinity": {"wind": 0.30}}, "desc": "风系额外伤害 +30%",
	},
	"root_wind_2": {
		"name": "上品风灵根", "category": "affinity", "rarity": "zhen",
		"effects": {"affinity": {"wind": 0.40}}, "desc": "风系额外伤害 +40%",
	},
	"root_wind_3": {
		"name": "极品风灵根", "category": "affinity", "rarity": "ji",
		"effects": {"affinity": {"wind": 0.50}}, "desc": "风系额外伤害 +50%",
	},
	"root_poison_0": {
		"name": "下品毒灵根", "category": "affinity", "rarity": "liang",
		"effects": {"affinity": {"poison": 0.20}}, "desc": "毒系额外伤害 +20%",
	},
	"root_poison_1": {
		"name": "中品毒灵根", "category": "affinity", "rarity": "you",
		"effects": {"affinity": {"poison": 0.30}}, "desc": "毒系额外伤害 +30%",
	},
	"root_poison_2": {
		"name": "上品毒灵根", "category": "affinity", "rarity": "zhen",
		"effects": {"affinity": {"poison": 0.40}}, "desc": "毒系额外伤害 +40%",
	},
	"root_poison_3": {
		"name": "极品毒灵根", "category": "affinity", "rarity": "ji",
		"effects": {"affinity": {"poison": 0.50}}, "desc": "毒系额外伤害 +50%",
	},
	"root_blood_0": {
		"name": "下品血灵根", "category": "affinity", "rarity": "liang",
		"effects": {"affinity": {"blood": 0.20}}, "desc": "血系额外伤害 +20%",
	},
	"root_blood_1": {
		"name": "中品血灵根", "category": "affinity", "rarity": "you",
		"effects": {"affinity": {"blood": 0.30}}, "desc": "血系额外伤害 +30%",
	},
	"root_blood_2": {
		"name": "上品血灵根", "category": "affinity", "rarity": "zhen",
		"effects": {"affinity": {"blood": 0.40}}, "desc": "血系额外伤害 +40%",
	},
	"root_blood_3": {
		"name": "极品血灵根", "category": "affinity", "rarity": "ji",
		"effects": {"affinity": {"blood": 0.50}}, "desc": "血系额外伤害 +50%",
	},

	# ============ 机制被动（6） ============
	"rough_fists": {
		"name": "粗通拳脚", "category": "mechanic", "rarity": "fan",
		"effects": {"vs_weapon": {"fist": 5.0}}, "desc": "用拳掌时伤害 +5%",
	},
	"poison_immunity": {
		"name": "百毒不侵", "category": "mechanic", "rarity": "liang",
		"effects": {"immune": ["poison"]}, "desc": "免疫中毒",
	},
	"sword_heart": {
		"name": "剑心通明", "category": "mechanic", "rarity": "zhen",
		"effects": {"mastery_flat": {"sword": 10.0}, "vs_weapon": {"sword": 15.0}},
		"desc": "剑法熟练度 +10、用剑时伤害 +15%",
	},
	"immovable": {
		"name": "不动明王", "category": "mechanic", "rarity": "zhen",
		"effects": {"immune": ["stun", "fear"]}, "desc": "免疫眩晕 / 恐惧",
	},
	"decisive": {
		"name": "杀伐果断", "category": "mechanic", "rarity": "liang",
		"effects": {"on_kill_qi": 100.0}, "desc": "击杀敌人后集气 +100",
	},
	"destroyer": {
		"name": "破军", "category": "mechanic", "rarity": "liang",
		"effects": {"vs_status": {"armor_break": 15.0}}, "desc": "对破甲目标伤害 +15%",
	},

	# ============ 生活 / 探索向（10，凡品；只登记数据，行为未接） ============
	"never_hungry": {
		"name": "耐饿", "category": "life", "rarity": "fan",
		"effects": {"life_tag": "stamina_cost_pct_-20"}, "desc": "体力消耗 −20%",
	},
	"steady_step": {
		"name": "步履平稳", "category": "life", "rarity": "fan",
		"effects": {"life_tag": "walk_time_pct_-10"}, "desc": "探索走路耗时 −10%（下限 0.5）",
	},
	"herb_eye": {
		"name": "粗识草药", "category": "life", "rarity": "fan",
		"effects": {"life_tag": "no_toxic_mushroom"}, "desc": "采药不会采到毒蘑菇",
	},
	"good_drinker": {
		"name": "善饮", "category": "life", "rarity": "fan",
		"effects": {"life_tag": "wine_buff_duration_+50"}, "desc": "酒类道具增益持续时长 +50%",
	},
	"long_walker": {
		"name": "惯走长路", "category": "life", "rarity": "fan",
		"effects": {"life_tag": "map_move_stamina_-20"}, "desc": "世界地图移动体力消耗 −20%",
	},
	"medical_knowledge": {
		"name": "粗晓医理", "category": "life", "rarity": "fan",
		"effects": {"life_tag": "self_pill_heal_+10"}, "desc": "自身服用丹药回血/回真气 +10%",
	},
	"hard_worker": {
		"name": "习于劳作", "category": "life", "rarity": "fan",
		"effects": {"life_tag": "bag_capacity_+3"}, "desc": "背包每类容量 +3 格",
	},
	"gentle_voice": {
		"name": "声线平和", "category": "life", "rarity": "fan",
		"effects": {"life_tag": "resident_favor_+20"}, "desc": "对普通居民好感获取 +20%",
	},
	"heat_tolerant": {
		"name": "耐暑", "category": "life", "rarity": "fan",
		"effects": {"life_tag": "hot_terrain_debuff_-30"}, "desc": "炎热地形负面效果 −30%",
	},
	"knot_skilled": {
		"name": "熟稔绳结", "category": "life", "rarity": "fan",
		"effects": {"life_tag": "trap_success_+15"}, "desc": "布置简单陷阱成功率 +15%",
	},

	# ============ 血脉（特殊位，4） ============
	"dragon_blood": {
		"name": "龙族血脉", "category": "bloodline", "rarity": "shen",
		"effects": {"affinity": {"water": 0.40}, "hp_pct": 20.0},
		"desc": "水伤 +40%、气血 +20%（觉醒「龙威」未接）",
	},
	"fox_blood": {
		"name": "九尾狐血脉", "category": "bloodline", "rarity": "jue",
		"effects": {"dodge_pct": 15.0},
		"desc": "攻击有几率附加魅惑、闪避 +15%（魅惑/觉醒未接）",
	},
	"asura_blood": {
		"name": "修罗血脉", "category": "bloodline", "rarity": "jue",
		"effects": {"affinity": {"blood": 0.40}},
		"desc": "血伤 +40%、吸血 +10%（吸血/觉醒未接）",
	},
	"half_demon_blood": {
		"name": "半妖血脉", "category": "bloodline", "rarity": "zhen",
		"effects": {},
		"desc": "获得妖力 + 妖怪属性（高武阶段开放，暂无数值）",
	},

	# ============ 异火（特殊位，2；炼化物品获得） ============
	"gold_fire": {
		"name": "金离火", "category": "exotic_fire", "rarity": "shen",
		"effects": {"affinity": {"fire": 1.00}},
		"desc": "火伤 +100% + 焚炎（灼烧掉血/易伤翻倍）",
	},
	"dark_ice": {
		"name": "幽墟冰", "category": "exotic_fire", "rarity": "shen",
		"effects": {"affinity": {"ice": 1.00}},
		"desc": "冰伤 +100% + 冰封（寒冷掉真气翻倍）",
	},
}

## 运行时天赋表：从 data/talents.json 加载，类首次加载即就绪；失败回退旧表。
const TALENTS_PATH := "res://data/talents.json"
static var TALENTS: Dictionary = _load_talents()

static func _load_talents() -> Dictionary:
	var f := FileAccess.open(TALENTS_PATH, FileAccess.READ)
	if f == null:
		push_warning("talent_db: 打不开 %s，回退旧表（%d 条）" % [TALENTS_PATH, LEGACY_TALENTS.size()])
		return LEGACY_TALENTS.duplicate(true)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY or (parsed as Dictionary).is_empty():
		push_warning("talent_db: %s 解析失败/空表，回退旧表" % TALENTS_PATH)
		return LEGACY_TALENTS.duplicate(true)
	return parsed

## 旧 id → 新 id（2026-12-13 全量对齐后的存档迁移；旧档天赋不丢）。
## 旧火灵根固定 +40% = 上品（阶 2）；其余三种旧灵根同样是 liang 档入口，映射到阶 2 保持数值。
const ID_MIGRATION := {
	"fire_root": "root_fire_2", "ice_root": "root_ice_2",
	"thunder_root": "root_thunder_2", "poison_root": "root_poison_2",
}

## 主角初始天赋：文档《属性关联表》§0 例子「朱瑶火灵根（火伤 +40%）」= 上品火灵根。
const HERO_START := ["root_fire_2"]

## 稳定顺序：界面/自检遍历用。
const ORDER_BASE := [
	"strong_body", "keen_eyes", "steady_hand", "calm_heart",
	"natural_strength", "iron_skin", "swift_wind", "strong_blood", "clear_mind", "divine_speed",
	"rough_fists", "poison_immunity", "sword_heart", "immovable", "decisive", "destroyer",
	"never_hungry", "steady_step", "herb_eye", "good_drinker", "long_walker",
	"medical_knowledge", "hard_worker", "gentle_voice", "heat_tolerant", "knot_skilled",
	"dragon_blood", "fox_blood", "asura_blood", "half_demon_blood",
	"gold_fire", "dark_ice",
]

static func has(id: String) -> bool:
	var migrated := String(ID_MIGRATION.get(id, id))
	return TALENTS.has(migrated)


static func def_of(id: String) -> Dictionary:
	return TALENTS.get(String(ID_MIGRATION.get(id, id)), {})


static func name_of(id: String) -> String:
	return String(def_of(id).get("name", id))


static func category_of(id: String) -> String:
	return String(def_of(id).get("category", ""))


static func rarity_of(id: String) -> String:
	return String(def_of(id).get("rarity", "fan"))


static func rarity_name(id: String) -> String:
	return String(RARITY_NAMES.get(rarity_of(id), "凡品"))


## 稀有度对应字体色。脏 id 走凡品灰白。
static func rarity_color(id: String) -> Color:
	return RARITY_COLORS.get(rarity_of(id), RARITY_COLORS["fan"]) as Color


static func effects_of(id: String) -> Dictionary:
	return def_of(id).get("effects", {})


## 迁移单个旧 id；新 id 原样返回。
static func migrate_id(id: String) -> String:
	return String(ID_MIGRATION.get(id, id))


## 迁移一组存档 id（去重、过滤脏数据）。
static func migrate_ids(ids: Array) -> Array:
	var out: Array = []
	for raw in ids:
		var mid := migrate_id(String(raw))
		if TALENTS.has(mid) and not out.has(mid):
			out.append(mid)
	return out


## 普通天赋池（抽卡用）：排除血脉/异火，排除生活向里"纯标记"也不排除（用户没说剔除，凡品也在池）。
static func draw_pool() -> Array:
	var out: Array = []
	for raw in ORDER:
		var cid := String(raw)
		var cat := category_of(cid)
		if cat != "bloodline" and cat != "exotic_fire":
			out.append(cid)
	return out


## 属性克制：克 ×1.2 / 被克 ×0.8 / 无 ×1.0。
static func counter_mult(attack_element: String, target_element: String) -> float:
	if target_element.is_empty():
		return 1.0
	if String(COUNTERS.get(attack_element, "")) == target_element:
		return COUNTER_MULT
	if String(COUNTERS.get(target_element, "")) == attack_element:
		return COUNTERED_MULT
	return 1.0


## 一组天赋对某属性的亲和加成总和（小数，0.4 = +40%）。
static func affinity_mult(talents: Array, element: String) -> float:
	var total := 0.0
	for raw in talents:
		var eff: Dictionary = effects_of(String(raw))
		var aff: Dictionary = eff.get("affinity", {})
		total += float(aff.get(String(element), 0.0))
	return total


## 一组天赋的某百分比字段总和（百分点）。
static func pct_total(talents: Array, field: String) -> float:
	var total := 0.0
	for raw in talents:
		total += float(effects_of(String(raw)).get(field, 0.0))
	return total


## 一组天赋的某平值字段总和。
static func flat_total(talents: Array, field: String) -> float:
	var total := 0.0
	for raw in talents:
		total += float(effects_of(String(raw)).get(field, 0.0))
	return total


## 免疫状态 id 汇总（同名去重）。
static func immunities(talents: Array) -> Array:
	var out: Array = []
	for raw in talents:
		var eff: Dictionary = effects_of(String(raw))
		for sid in (eff.get("immune", []) as Array):
			if not out.has(String(sid)):
				out.append(String(sid))
	return out


## 对「目标带某状态」的增伤百分点，同名状态取最高。
static func vs_status_pct(talents: Array, status_id: String) -> float:
	var best := 0.0
	for raw in talents:
		var eff: Dictionary = effects_of(String(raw))
		var m: Dictionary = eff.get("vs_status", {})
		best = maxf(best, float(m.get(String(status_id), 0.0)))
	return best


## 对「用某类兵器」的增伤百分点，同名兵器取最高（粗通拳脚/剑心通明）。
static func vs_weapon_pct(talents: Array, weapon_type: String) -> float:
	var best := 0.0
	for raw in talents:
		var eff: Dictionary = effects_of(String(raw))
		var m: Dictionary = eff.get("vs_weapon", {})
		best = maxf(best, float(m.get(String(weapon_type), 0.0)))
	return best


## 某类兵器的熟练度平值加成（剑心通明：剑 +10）。
static func mastery_bonus(talents: Array, weapon_type: String) -> float:
	var total := 0.0
	for raw in talents:
		var eff: Dictionary = effects_of(String(raw))
		var m: Dictionary = eff.get("mastery_flat", {})
		total += float(m.get(String(weapon_type), 0.0))
	return total


## 战斗单位需要的天赋派生快照（hero_from 直接塞进单位字典）。
static func battle_snapshot(talents: Array) -> Dictionary:
	var affinity: Dictionary = {}
	for elem in ELEMENTS:
		var m := affinity_mult(talents, String(elem))
		if m > 0.0:
			affinity[String(elem)] = m
	return {
		"talents": talents.duplicate(),
		"affinity": affinity,
		"immunities": immunities(talents),
		"on_kill_qi": pct_total(talents, "on_kill_qi"),
		"crit_damage_pct": pct_total(talents, "crit_damage_pct"),
		"vs_armor_break_pct": vs_status_pct(talents, "armor_break"),
	}


## 稳定顺序：普通 26 + 灵根 40 + 血脉 4 + 异火 2 = 72。
const ORDER: Array = ORDER_BASE + ["root_metal_0", "root_metal_1", "root_metal_2", "root_metal_3", "root_wood_0", "root_wood_1", "root_wood_2", "root_wood_3", "root_water_0", "root_water_1", "root_water_2", "root_water_3", "root_fire_0", "root_fire_1", "root_fire_2", "root_fire_3", "root_earth_0", "root_earth_1", "root_earth_2", "root_earth_3", "root_ice_0", "root_ice_1", "root_ice_2", "root_ice_3", "root_thunder_0", "root_thunder_1", "root_thunder_2", "root_thunder_3", "root_wind_0", "root_wind_1", "root_wind_2", "root_wind_3", "root_poison_0", "root_poison_1", "root_poison_2", "root_poison_3", "root_blood_0", "root_blood_1", "root_blood_2", "root_blood_3"]

extends RefCounted
class_name QualityDB

## 品质表（表化，像 QuestDB）：七档 × 每档三阶（上/中/下）。
##
## 档决定颜色（格子边框 + 名字文字），阶只用小字标记 —— 不引入额外颜色，
## 用户定："七个颜色就够了，阶用小字"。所以同一档的上/中/下共用一种颜色。
##
## **两套档名，同一套阶（2026-11-26 用户定）**：
##   器物（装备/消耗品/材料/杂物…）→ 凡品 / 良品 / 优品 / 珍品 / 极品 / 绝品 / 神品
##   秘籍（book 分类）            → 天 / 地 / 玄 / 黄 / 甲 / 乙 / 丙
## 两套都是 7 档 × 上中下 3 阶，颜色一一对应（最低档都是灰白、最高档都是金）。
## 秘籍用甲乙丙是武侠里"功法等第"的说法，跟器物的"凡良优"分开念才不别扭；
## 数据结构完全一样，所以下面的 tier_of / grade_of / color_of 一套代码管两边。
##
## 未列出的器物默认凡品·中；未列出的秘籍 = 不标等第（返回空串）。
## 秘籍表里**没登记的**才会回到"不标"，登记了就必须写全（自检会拦）。

const TIERS := [
	{"id": "white",  "name": "凡品", "color": Color("c9c2b0")},
	{"id": "green",  "name": "良品", "color": Color("8ce06a")},
	{"id": "blue",   "name": "优品", "color": Color("7fc4e8")},
	{"id": "purple", "name": "珍品", "color": Color("b9a7d8")},
	{"id": "orange", "name": "极品", "color": Color("e8a85c")},
	{"id": "red",    "name": "绝品", "color": Color("e07a6a")},
	{"id": "gold",   "name": "神品", "color": Color("f2d47a")},
]

## 秘籍专用档位：天 > 地 > 玄 > 黄 > 甲 > 乙 > 丙（顺序即从高到低）。
## 颜色和器物七档一一对应：天=金、地=红、玄=橙、黄=紫、甲=蓝、乙=绿、丙=灰白。
const BOOK_TIERS := [
	{"id": "tian",  "name": "天", "color": Color("f2d47a")},
	{"id": "di",    "name": "地", "color": Color("e07a6a")},
	{"id": "xuan",  "name": "玄", "color": Color("e8a85c")},
	{"id": "huang", "name": "黄", "color": Color("b9a7d8")},
	{"id": "jia",   "name": "甲", "color": Color("7fc4e8")},
	{"id": "yi",    "name": "乙", "color": Color("8ce06a")},
	{"id": "bing",  "name": "丙", "color": Color("c9c2b0")},
]

## 商店每日限购上限（2026-12-13 定，三家村店统一），按 tier_index 0~6 取档：
## 凡10 / 良5 / 优3 / 珍2 / 极1 / 绝1 / 神1。只按品阶档，不分上中下阶。
## 每种商品单独计、每家店单独算、跨天清零；详见 qingshi/NPC设定.md §1.1。
const SHOP_DAILY_CAP := [10, 5, 3, 2, 1, 1, 1]

const GRADES := ["下", "中", "上"]
const DEFAULT_TIER := "white"
const BOOK_DEFAULT_TIER := "bing"   # 秘籍没写档时按最低的丙
const DEFAULT_GRADE := "中"
const FALLBACK_COLOR := Color("ece2c8")   # 不标等第的物品：保持 UI 原字色

## 品质标注集中在这里（数据跟着这张表走）。
## 写法 "tier" = 中阶，"tier:上/中/下" = 指定阶。
## ItemDB 里早期占位写的 quality 字段不再读取，以本表为准。
##
## 2026-11-26 用户重排过一轮：装备整体下调（凡/良两档），优品只剩金银铜器；
## "前期不该满地优品兵器"。改这里之前先看一眼 docs/物品数值待填清单.md。
const LEGACY_ITEM_QUALITY := {
	# ---- 优品（蓝）：只剩贵金属、古董 ----
	"gold_ingot": "blue:上", "silver": "blue:中",
	"bronze_censer": "blue:上",
	# ---- 良品·中：像样兵器、玉件、古董、伤药、工具 ----
	"dagger": "green:中", "jade": "green:中",
	"bronze_mirror": "green:中", "healing_salve": "green:中",
	"medicinal_wine": "green:中",
	"bronze_lock": "green:中",
	# good7 批（good7，2026-12-02）：青石矿（原灵石）按好料算良品·中；
	# 灰铁矿用户定良品·上，杂铜矿良品·中。
	# 白玉玉牌用户定**凡品**（不登记即凡品·中），山贼旧货、狼身上的牙骨皮也都是凡品。
	"spirit_stone": "purple:中", "copper_ore": "green:中",
	# 采药小游戏（2026-12-02 用户定）：止血草良品·中；蒲公英、青穗草凡品（不登记）。
	"herb": "green:中",
	# 劣质储物袋（名字劣质、品质良品·中），占背包槽 +12 格
	"pouch_space": "green:中",
	# ---- 良品·下：粗使家伙与家常酒 ----
	"woodcutter_knife": "green:下", "oil_paper_umbrella": "green:下",
	"oil_lamp": "green:下", "fangfeng_grass": "green:下",
	# 酒 2026-11-27 改名「望禾酒」并升到良品·中（原良品·下）
	"wine": "green:中",
	# ---- 良品·上：一身里最好的那几件 ----
	"fine_wine": "green:上", "jade_pendant": "green:上", "stone_mortar": "green:上",
	"iron_ore": "green:上",
	# 青布软甲 2026-11-27 定良品·上（此前漏登记 → 默认凡品·中）。注意它是
	# "标上等、给中档数"的例外：数值按良品·中折算（hp 45 / mp 16），见 item_stats.gd。
	"blue_soft_armor": "green:上",
	# good8 批（2026-12-06，用户随图标标注的品阶）：
	# 良品·上：山贼刀、小型飞刀、铁制拳套；良品·中：毒液针管；良品·下：大酒桶、普通突破丹；
	# 优品·下：火符 / 雷符 / 藤蔓符。定身符、木弓、枯藤枝按凡品不登记。
	"bandit_cleaver": "green:上", "flying_dagger": "green:上", "iron_gloves": "green:上",
	"poison_needle": "green:中",
	"wine_barrel": "white:中", "breakthrough_pill": "green:下",
	"fire_talisman": "blue:下", "thunder_talisman": "blue:下", "vine_talisman": "blue:下",
	"ginseng": "orange:中",
	"lingzhi": "purple:中",
	"refine_stone": "blue:中",
	"bind_talisman": "blue:中",
	"prescription": "green:中",
	"gourd": "green:中",
	# good9 批：捕兽叉用户定良品·中（武器模板：良基准120 × 中阶1.0 × 武器槽位1.5 = 买180/卖54）。
	"beast_fork": "green:中",
	# 其余未列出的器物 = 凡品·中（草鞋、背篓、粗布衣裤、包子、铜钱、毛笔、木剑、折扇、
	# 粗布手套、水壶、钱袋、钱串……2026-11-26 从良品降下来的都落在这里）
	# 竹编筐（bamboo_basket）2026-11-27 用户定改凡品 → 从这里删掉登记即可（不写就是凡品），
	# 别再加回良品·中：它的 bag +6 本来就是凡品档，降到凡品后不再是"标上等、给中档数"的例外。
}


## 秘籍等第（天/地/玄/黄/甲/乙/丙 × 上中下）。和上面的 ITEM_QUALITY 分开两张表，
## 因为档名不同；取值逻辑共用。2026-11-26 定前期四本都是丙档；
## 2026-12-09 按《物品总表.md》/《交接日志.md》把碎石剑法改乙·中，其余三本仍是丙。
## 没登记的秘籍 = 不标等第（`has_quality` 返回 false，界面走默认字色）。
const LEGACY_BOOK_TIERS_MAP := {
	# 2026-12-09 严格按《物品总表.md》读表说明：丙不分上中下，只写「丙」。
	"manual": "bing",               # 养元诀（内功）
	"external_manual": "bing",      # 青石拳（拳掌）
	"internal_manual": "bing",      # 踏草步（轻功）
	"yellow_scroll": "yi:中",       # 碎石剑法（剑法）—— 乙中
	# good9 批（2026-12-11）：五门甲级武学（《招式数值表》§2 甲中）。
	"poison_palm": "jia:中", "entangle": "jia:中", "armor_break_strike": "jia:中",
	"jinli_fire": "jia:中", "youxu_ice": "jia:中",
}


## 品质标注：ITEM_QUALITY / BOOK_TIERS_MAP 从 data/quality.json 加载，失败回退 LEGACY_*。
## TIERS / BOOK_TIERS 带 Color，留在代码里（规则常量，不迁）。
const JSON_TABLE_LOADER := preload("res://tools/json_table_loader.gd")
const QUALITY_PATH := "res://data/quality.json"
static var _quality_data: Dictionary = JSON_TABLE_LOADER.load_table(QUALITY_PATH, {
	"ITEM_QUALITY": LEGACY_ITEM_QUALITY, "BOOK_TIERS_MAP": LEGACY_BOOK_TIERS_MAP,
})
static var ITEM_QUALITY: Dictionary = _quality_data.get("ITEM_QUALITY", LEGACY_ITEM_QUALITY)
static var BOOK_TIERS_MAP: Dictionary = _quality_data.get("BOOK_TIERS_MAP", LEGACY_BOOK_TIERS_MAP)


static func is_book(id: String) -> bool:
	return ItemMeta.category_of(id) == "book"


## 原始标注；取不到就返回空串表示"不标等第"。
static func _raw(id: String) -> String:
	if is_book(id):
		return String(BOOK_TIERS_MAP.get(id, ""))
	return String(ITEM_QUALITY.get(id, DEFAULT_TIER + ":" + DEFAULT_GRADE))


static func has_quality(id: String) -> bool:
	return _raw(id) != ""


## 这一件"不标等第"或标注非法时该退回哪一档：秘籍退丙，器物退凡品。
static func _fallback_tier(id: String) -> String:
	return BOOK_DEFAULT_TIER if is_book(id) else DEFAULT_TIER


static func tier_of(id: String) -> String:
	var raw := _raw(id)
	if raw == "":
		return _fallback_tier(id)
	var t := String(raw.split(":")[0]).strip_edges()
	if _tier_info(t) != null:
		return t
	return _fallback_tier(id)


static func grade_of(id: String) -> String:
	var raw := _raw(id)
	if raw == "":
		return DEFAULT_GRADE
	var parts := raw.split(":")
	if parts.size() >= 2:
		var g := String(parts[1]).strip_edges()
		if GRADES.has(g):
			return g
	return DEFAULT_GRADE


## 档位序号 0~6（凡 0 / 良 1 / 优 2 / 珍 3 / 极 4 / 绝 5 / 神 6），给需要「按品阶算系数」的
## 地方用（生活技能经验 §3.3）。只认器物七档；秘籍的天地玄黄落在 TIERS 里查不到，
## 按最保守的 0（凡品）返回 —— 生活技能不吃秘籍，正常也不会传秘籍 id 进来。
static func tier_index(id: String) -> int:
	var t := tier_of(id)
	for i in TIERS.size():
		if String((TIERS[i] as Dictionary).get("id", "")) == t:
			return i
	return 0


## 这件商品每天在一家店最多买几件（按品阶档）。秘籍档落回凡品 10 件，
## 但村里铺子本来就不卖秘籍，正常不会传进来。
static func shop_daily_cap(id: String) -> int:
	var ti := clampi(tier_index(id), 0, SHOP_DAILY_CAP.size() - 1)
	return int(SHOP_DAILY_CAP[ti])


## 两张档位表都查：器物用 TIERS，秘籍用 BOOK_TIERS，id 不重叠，不用先判断品类。
static func _tier_info(tier: String) -> Dictionary:
	for t in TIERS:
		var d: Dictionary = t
		if String(d.get("id", "")) == tier:
			return d
	for t in BOOK_TIERS:
		var b: Dictionary = t
		if String(b.get("id", "")) == tier:
			return b
	return {}


static func tier_name(tier: String) -> String:
	return String(_tier_info(tier).get("name", ""))


## 档颜色；不标等第的物品（未登记的秘籍、脏 id）走默认字色。
static func color_of(id: String) -> Color:
	if not has_quality(id):
		return FALLBACK_COLOR
	var d := _tier_info(tier_of(id))
	if d.is_empty():
		return FALLBACK_COLOR
	return d.get("color", FALLBACK_COLOR) as Color


## 名字后附的小字："·上" / "·中" / "·下"。
## 凡品不显示小字；秘籍的「丙」按《物品总表》不分上中下，也不显示小字。
## 这件器物是不是「不分上中下」：写法只写档名、不带 ":阶"（如通用丹药 "green"）。
## 目前只有炼丹通用丹药 21 件这么写（2026-12-16《物品总表》§3.6：丹药特殊化，4 档不分上中下）。
static func _no_grade(id: String) -> bool:
	return not is_book(id) and has_quality(id) and not String(_raw(id)).contains(":")


static func grade_suffix(id: String) -> String:
	if not has_quality(id) or tier_of(id) == DEFAULT_TIER:
		return ""
	if is_book(id) and tier_of(id) == "bing":
		return ""
	if _no_grade(id):
		return ""
	return "·" + grade_of(id)


## 完整品质名："良品·上" / 秘籍的 "乙·中" / "丙"。空串 = 不标等第。
## 凡品与秘籍丙档不分上中下，只显示档名。
static func full_label(id: String) -> String:
	if not has_quality(id):
		return ""
	var tier := tier_of(id)
	if tier == DEFAULT_TIER:
		return tier_name(tier)
	if is_book(id) and tier == "bing":
		return tier_name(tier)
	if _no_grade(id):
		return tier_name(tier)
	return tier_name(tier) + "·" + grade_of(id)

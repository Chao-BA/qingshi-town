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
const ITEM_QUALITY := {
	# ---- 优品（蓝）：只剩贵金属、古董 ----
	"gold_ingot": "blue:上", "silver": "blue:中",
	"bronze_censer": "blue:上",
	# ---- 良品·中：像样兵器、玉件、古董、伤药、工具 ----
	"dagger": "green:中", "jade": "green:中",
	"bronze_mirror": "green:中", "healing_salve": "green:中",
	"medicinal_wine": "green:中",
	"bronze_lock": "green:中",
	# 劣质储物袋（名字劣质、品质良品·中），占背包槽 +12 格
	"pouch_space": "green:中",
	# ---- 良品·下：粗使家伙与家常酒 ----
	"woodcutter_knife": "green:下", "oil_paper_umbrella": "green:下",
	"oil_lamp": "green:下",
	# 酒 2026-11-27 改名「望禾酒」并升到良品·中（原良品·下）
	"wine": "green:中",
	# ---- 良品·上：一身里最好的那几件 ----
	"fine_wine": "green:上", "jade_pendant": "green:上", "stone_mortar": "green:上",
	# 青布软甲 2026-11-27 定良品·上（此前漏登记 → 默认凡品·中）。注意它是
	# "标上等、给中档数"的例外：数值按良品·中折算（hp 45 / mp 16），见 item_stats.gd。
	"blue_soft_armor": "green:上",
	# 其余未列出的器物 = 凡品·中（草鞋、背篓、粗布衣裤、包子、铜钱、毛笔、木剑、折扇、
	# 粗布手套、水壶、钱袋、钱串……2026-11-26 从良品降下来的都落在这里）
	# 竹编筐（bamboo_basket）2026-11-27 用户定改凡品 → 从这里删掉登记即可（不写就是凡品），
	# 别再加回良品·中：它的 bag +6 本来就是凡品档，降到凡品后不再是"标上等、给中档数"的例外。
}


## 秘籍等第（天/地/玄/黄/甲/乙/丙 × 上中下）。和上面的 ITEM_QUALITY 分开两张表，
## 因为档名不同；取值逻辑共用。2026-11-26 用户定：前期四本秘籍都是丙档。
## 没登记的秘籍 = 不标等第（`has_quality` 返回 false，界面走默认字色）。
const BOOK_TIERS_MAP := {
	"manual": "bing:中",            # 养元诀（内功）
	"external_manual": "bing:下",   # 青石拳（拳掌）
	"internal_manual": "bing:中",   # 踏草步（轻功）
	"yellow_scroll": "bing:上",     # 碎石剑法（剑法）
}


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
## 凡品不显示小字（默认档不打扰视线）；秘籍的"丙"是**真档位**，所以丙·中照样带小字。
static func grade_suffix(id: String) -> String:
	if not has_quality(id) or tier_of(id) == DEFAULT_TIER:
		return ""
	return "·" + grade_of(id)


## 完整品质名："良品·上" / 秘籍的 "丙·中"，用于详情/提示。空串 = 不标等第。
## 凡品不分上中下，只显示"凡品"两字，不拼阶（用户定）；秘籍各档都拼阶。
static func full_label(id: String) -> String:
	if not has_quality(id):
		return ""
	var tier := tier_of(id)
	if tier == DEFAULT_TIER:
		return tier_name(tier)
	return tier_name(tier) + "·" + grade_of(id)

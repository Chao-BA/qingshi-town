extends RefCounted
## 生活技能（能力页）：来源 `d:/像素小游戏/2026-11-11-10-44-33/qingshi/生活技能.md`。
##
## 本期口径（用户 2026-11-29 拍板）：
##   - 9 个技能（文档标题写 10、表格只有 9 个、§6 也写 9，以表格为准）。
##   - 只做「展示 + 可升级」：等级 1~10、技能点升级、存档往返；**不接任何产出/战斗效果**。
##   - 体力只显示文档表格里的消耗数字，游戏里没有「当前体力」这个数，不扣减。
##   - 升级资源是**独立技能点**（开局 12），不碰铜钱、不依赖文档 §3 那三条尚未落地的途径。
##     12 点够把一个技能从 Lv1 拉满 Lv10（9 点）还剩 3 点，方便演示七档品阶。
##
## 品阶上限直接读 QualityDB.TIERS 的七档名字与颜色（凡品→神品），不另造一套：
## 能力页写「优品」时，物品页同一品阶也显示「优品」同色，不会分裂。
## 注：QualityDB 另有秘籍的天/地/玄/黄/甲/乙/丙，生活技能统一走器物口径。

signal changed

## 稳定顺序：UI、自检、存档都按这个遍历（Dictionary 顺序不可靠）。
## 以后要补第 10 个技能（最可能是把钓鱼从打猎里拆出来），只改 ORDER + DEFS 两处。
const ORDER := ["gather", "forge", "tailor", "alchemy", "cook",
				"hunt", "medicine", "tame", "identify"]

## icon 借 assets/icons/ 里现成的 32×32 物品图（语义贴近即可，不是专属技能图标）。
## verb 用于网格第二行「可{verb} {品阶}」：锻造=可打造、制衣=可缝制……
const DEFS := {
	"gather":   {"name": "采集", "stamina": 20, "verb": "采集", "icon": "basket",
		"desc": "采矿 / 伐木 / 采药，采材料"},
	"forge":    {"name": "锻造", "stamina": 30, "verb": "打造", "icon": "rusty_cleaver",
		"desc": "打造武器、副手、护手、项链、戒指等"},
	"tailor":   {"name": "制衣", "stamina": 30, "verb": "缝制", "icon": "cloth_shirt",
		"desc": "缝制内甲、外甲、裤子、头冠、鞋子、护手"},
	"alchemy":  {"name": "炼丹", "stamina": 30, "verb": "炼制", "icon": "qi_pill",
		"desc": "炼制丹药：回血 / 回真气 / 回体力 / 加 buff"},
	"cook":     {"name": "烹饪", "stamina": 15, "verb": "烹饪", "icon": "bowl",
		"desc": "烹饪食物：回体力 / 加临时 buff"},
	"hunt":     {"name": "打猎", "stamina": 25, "verb": "猎取", "icon": "animal_hide",
		"desc": "含钓鱼，猎食材 / 皮毛 / 鱼"},
	"medicine": {"name": "医毒", "stamina": 10, "verb": "调配", "icon": "healing_salve",
		"desc": "医毒同源：治疗 / 解毒 + 制毒 / 下毒"},
	"tame":     {"name": "御兽", "stamina": 40, "verb": "驯服", "icon": "bird_egg",
		"desc": "驯服野兽 / 妖兽当宠物（可助战）"},
	"identify": {"name": "鉴定", "stamina": 10, "verb": "鉴定", "icon": "bronze_mirror",
		"desc": "鉴定未鉴定装备 / 藏宝图 / 秘籍"},
}

const OPENING_POINTS := 12
const MAX_LEVEL := 10
const COST_PER_LEVEL := 1

## 等级 → 品阶档位下标（对应 QualityDB.TIERS）：
## Lv1-2 凡品 / 3-4 良品 / 5-6 优品 / 7 珍品 / 8 极品 / 9 绝品 / 10 神品。
const TIER_AT_LEVEL := [0, 0, 1, 1, 2, 2, 3, 4, 5, 6]

var points: int = OPENING_POINTS
var levels: Dictionary = {}


func _init() -> void:
	reset()


func reset() -> void:
	points = OPENING_POINTS
	levels.clear()
	for id in ORDER:
		levels[id] = 1
	changed.emit()


func has_id(id: String) -> bool:
	return ORDER.has(id)


func level(id: String) -> int:
	return clampi(int(levels.get(id, 1)), 1, MAX_LEVEL)


func can_raise(id: String) -> bool:
	return raise_block_reason(id).is_empty()


## 返回空串 = 可升；否则给 UI 直接显示的原因。
func raise_block_reason(id: String) -> String:
	if not has_id(id):
		return "未知技能"
	if level(id) >= MAX_LEVEL:
		return "已满级（Lv%d）" % MAX_LEVEL
	if points < COST_PER_LEVEL:
		return "技能点不足（需 %d，剩 %d）" % [COST_PER_LEVEL, points]
	return ""


func raise(id: String) -> bool:
	if not can_raise(id):
		return false
	levels[id] = level(id) + 1
	points -= COST_PER_LEVEL
	changed.emit()
	return true


func tier_of(id: String) -> int:
	return int(TIER_AT_LEVEL[level(id) - 1])


func tier_name(id: String) -> String:
	return String(QualityDB.TIERS[tier_of(id)]["name"])


func tier_color(id: String) -> Color:
	return QualityDB.TIERS[tier_of(id)]["color"]


## 详情页「下一级」那一行：满级 / 跨档 / 未跨档三种文案。
func next_unlock(id: String) -> String:
	var lv := level(id)
	if lv >= MAX_LEVEL:
		return "已满级 · %s" % tier_name(id)
	var nxt := lv + 1
	var cur_tier := tier_of(id)
	var next_tier := int(TIER_AT_LEVEL[nxt - 1])
	if next_tier > cur_tier:
		return "Lv%d → %s" % [nxt, String(QualityDB.TIERS[next_tier]["name"])]
	# 还没跨档：指出下一次解锁在几级，别让玩家一直点「+」却看不到变化
	for l in range(nxt, MAX_LEVEL + 1):
		var t := int(TIER_AT_LEVEL[l - 1])
		if t > cur_tier:
			return "Lv%d → 仍是%s（Lv%d 解锁%s）" % [
				nxt, tier_name(id), l, String(QualityDB.TIERS[t]["name"])]
	return "Lv%d → 仍是%s" % [nxt, tier_name(id)]


func to_dict() -> Dictionary:
	return {"points": points, "levels": levels.duplicate()}


func from_dict(d: Dictionary) -> void:
	reset()
	if d.has("points"):
		points = maxi(0, int(d["points"]))
	if d.has("levels") and d["levels"] is Dictionary:
		for id in ORDER:
			if d["levels"].has(id):
				levels[id] = clampi(int(d["levels"][id]), 1, MAX_LEVEL)
	changed.emit()

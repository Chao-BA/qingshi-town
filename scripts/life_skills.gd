extends RefCounted
## 生活技能（能力页）：来源 `d:/像素小游戏/2026-11-11-10-44-33/qingshi/生活技能.md`。
##
## 口径（2026-12-10 用户定稿，见文档 §3）：
##   - 9 个技能，各自 **0~10 级（初始 0）**、独立经验，与人物等级 / 武学重数互不相通。
##   - 升到第 k 级需 `k × 100` 经验；累计 Lv1 100 / Lv2 300 / Lv5 1500 / Lv10 5500。
##   - 经验只来自该技能的行为：每次成功 +10 × 品阶系数（凡1/良1.5/优2/珍3/极4/绝5/神6，
##     向下取整），失败不给；满级后不再获得。
##   - **等级不单独存**，由累计经验反推；存档只存 `exp`（累计值）。
##   - 老档（Lv1~10 + 技能点 12）迁移：等级不掉、经验补到该级累计需求，技能点直接丢弃（文档 §3.7）。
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

const MAX_LEVEL := 10
## 每次有效行为的基础经验（再乘品阶系数）。
const EXP_PER_ACTION := 10
## 品阶系数：凡 1 / 良 1.5 / 优 2 / 珍 3 / 极 4 / 绝 5 / 神 6（下标 = QualityDB.TIERS 顺序）。
const TIER_MULT := [1.0, 1.5, 2.0, 3.0, 4.0, 5.0, 6.0]
## 等级 → 品阶档位下标（对应 QualityDB.TIERS）。下标就是等级，0~10 共 11 项：
## Lv0~1 凡品 / Lv2~4 良品 / Lv5~6 优品 / Lv7 珍品 / Lv8 极品 / Lv9 绝品 / Lv10 神品。
## 2026-12-10 用户定：**良品从 Lv2 起解锁**（原来 Lv3），其余档位不动。理由是开局 Lv1 要挖
## 50 次才见铁矿太长，良品三连（Lv2/3/4）也给同档内留了升级空间。
const TIER_AT_LEVEL := [0, 0, 1, 1, 1, 2, 2, 3, 4, 5, 6]
## 请教（文档 §3.4）：NPC 四档固定经验，铜钱 = 经验 × 1。
const ADVICE_EXP := [100, 200, 500, 700]
## 读书（文档 §3.5）：技能书按品阶给经验，上限 100。
const BOOK_EXP := [20, 30, 40, 60, 80, 90, 100]

## id -> 累计经验（0 ~ exp_cap()）。等级由它反推，不再单独存。
var exp: Dictionary = {}


func _init() -> void:
	reset()


func reset() -> void:
	exp.clear()
	for id in ORDER:
		exp[id] = 0
	changed.emit()


func has_id(id: String) -> bool:
	return ORDER.has(id)


## 升到第 lv 级**累计**需要多少经验：Σ(k×100, k=1..lv) = 50·lv·(lv+1)。
## Lv0 = 0 / Lv1 = 100 / Lv2 = 300 / Lv5 = 1500 / Lv10 = 5500。
static func exp_to_reach(lv: int) -> int:
	var n := clampi(lv, 0, MAX_LEVEL)
	return 50 * n * (n + 1)


func exp_cap() -> int:
	return exp_to_reach(MAX_LEVEL)


func exp_of(id: String) -> int:
	return clampi(int(exp.get(id, 0)), 0, exp_cap())


## 当前等级：由累计经验反推（满级 10 封顶）。
func level(id: String) -> int:
	var e := exp_of(id)
	var lv := 0
	while lv < MAX_LEVEL and e >= exp_to_reach(lv + 1):
		lv += 1
	return lv


## 本级进度：in_level = 本级已攒，need = 升下一级所需（满级 need = 0）。
func exp_progress(id: String) -> Dictionary:
	var lv := level(id)
	var base := exp_to_reach(lv)
	if lv >= MAX_LEVEL:
		return {"in_level": 0, "need": 0, "total": exp_of(id)}
	return {"in_level": exp_of(id) - base, "need": exp_to_reach(lv + 1) - base,
		"total": exp_of(id)}


## 距下一级还差多少经验（满级返回 0）。
func exp_to_next(id: String) -> int:
	var p := exp_progress(id)
	return maxi(0, int(p["need"]) - int(p["in_level"]))


## 按品阶给一次行为的经验：10 × 系数，向下取整（凡10/良15/优20/珍30/极40/绝50/神60）。
static func exp_for_tier(tier: int) -> int:
	return int(floor(EXP_PER_ACTION * float(TIER_MULT[clampi(tier, 0, 6)])))


## 加经验。返回 {"gain", "from", "to"}：gain 是**实际**加到的量（满级 / 封顶会小于 amount）。
func add_exp(id: String, amount: int) -> Dictionary:
	var out := {"gain": 0, "from": level(id), "to": level(id)}
	if not has_id(id) or amount <= 0:
		return out
	var before := exp_of(id)
	var after := mini(exp_cap(), before + amount)
	exp[id] = after
	out["gain"] = after - before
	out["to"] = level(id)
	if int(out["gain"]) > 0:
		changed.emit()
	return out


## 测试 / 调试用：把某技能直接设到 lv 级（经验补到该级累计需求）。
func set_level(id: String, lv: int) -> void:
	if not has_id(id):
		return
	exp[id] = exp_to_reach(clampi(lv, 0, MAX_LEVEL))
	changed.emit()


func tier_of(id: String) -> int:
	return int(TIER_AT_LEVEL[level(id)])


func tier_name(id: String) -> String:
	return String(QualityDB.TIERS[tier_of(id)]["name"])


func tier_color(id: String) -> Color:
	return QualityDB.TIERS[tier_of(id)]["color"]


## 详情页「下一级」那一行：满级 / 跨档 / 未跨档三种文案。
func next_unlock(id: String) -> String:
	var lv := level(id)
	var cur_tier := tier_of(id)
	if lv >= MAX_LEVEL:
		return "已满级 · %s" % tier_name(id)
	var nxt := lv + 1
	var next_tier := int(TIER_AT_LEVEL[nxt])
	if next_tier > cur_tier:
		return "Lv%d → %s" % [nxt, String(QualityDB.TIERS[next_tier]["name"])]
	# 还没跨档：指出下一次解锁在几级，别让玩家白升一级却看不到变化
	for l in range(nxt, MAX_LEVEL + 1):
		var t := int(TIER_AT_LEVEL[l])
		if t > cur_tier:
			return "Lv%d → 仍是%s（Lv%d 解锁%s）" % [
				nxt, tier_name(id), l, String(QualityDB.TIERS[t]["name"])]
	return "Lv%d → 仍是%s" % [nxt, tier_name(id)]


## 存档只写累计经验；等级由经验反推，不重复存（免得两份数据打架）。
func to_dict() -> Dictionary:
	return {"exp": exp.duplicate()}


func from_dict(d: Dictionary) -> void:
	reset()
	if d.has("exp") and d["exp"] is Dictionary:
		for id in ORDER:
			if d["exp"].has(id):
				exp[id] = clampi(int(d["exp"][id]), 0, exp_cap())
	elif d.has("levels") and d["levels"] is Dictionary:
		# 老档迁移（文档 §3.7）：旧 Lv1~10 原样保留，经验补到该级累计需求；
		# 旧「技能点 points」不再使用，直接丢弃（未花掉的点不折经验）。
		for id in ORDER:
			if d["levels"].has(id):
				exp[id] = exp_to_reach(clampi(int(d["levels"][id]), 0, MAX_LEVEL))
	changed.emit()

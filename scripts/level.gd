extends RefCounted
## 主角等级与自动成长（《战斗数值与机制设计.md》§10「升级自动成长」）。
##
## 文档口径：
##   - 每升 1 级，除加点外**自动**获得：气血 +30 / 真气 +6 / 攻击 +5 / 防御 +3。
##   - 其余二级属性不设固定加值（靠六维加点间接成长，保留 build 差异）。
##   - 每升 1 级另有 **+1 点**自由加点。
##
## 本脚本只持三个数：level / exp / （派生）need。气血等加成不进这里，
## 由 derived_stats.level_bonus() 按 level 一次性折出来，避免两处各存一份。
##
## 文档没写的两处，先按这里定，改只改常量：
##   1. 等级上限：文档只写六维硬上限 30，没写等级上限。暂定 30 级。
##   2. 升级经验曲线：文档未给，暂定 need = 100 + 50 × (L−1)（L1→2 要 100，L2→3 要 150）。
##      经验来源暂未接（等战斗击杀/任务奖励），add_exp 已就绪，接的时候直接调。

signal changed
signal leveled_up(new_level: int)

const START_LEVEL := 1
const MAX_LEVEL := 30
const POINTS_PER_LEVEL := 1
const EXP_STEP := 50
const EXP_BASE := 100

## 每级自动成长。只有这四项，别往里加命中/闪避 —— 文档明确其余靠六维。
const GROWTH := {
	"hp": 30, "mp": 6, "atk": 5, "def": 3,
}

var level := START_LEVEL
var exp := 0


## 从 lv 升到 lv+1 所需经验。满级返回 0（表示不再需要）。
func need_exp(lv: int = -1) -> int:
	var at := level if lv < 0 else lv
	if at >= MAX_LEVEL:
		return 0
	return EXP_BASE + EXP_STEP * (at - START_LEVEL)


## 某二级属性的自动成长总额：L1 为 0，L2 起每级累加。
## 非 GROWTH 里的 id（命中/闪避/移动/集气…）恒为 0，文档要求不做固定加值。
func bonus(id: String) -> float:
	return growth_at(level, id)


## 静态版：给定等级直接算成长额。角色型敌人（可入队/可敌对）也走这里，
## 保证"她当队友时的面板"和"她当敌人时的面板"是同一套公式，不会前后打架。
static func growth_at(lv: int, id: String) -> float:
	if not GROWTH.has(id):
		return 0.0
	return float(int(GROWTH[id]) * (maxi(1, lv) - START_LEVEL))


## 累计成长总值（给定等级）。
static func growth_at_total(lv: int) -> int:
	var t := 0
	for id in GROWTH:
		t += int(GROWTH[id]) * (maxi(1, lv) - START_LEVEL)
	return t


## 累计自动成长总值（界面/自检用，不参与结算）。
func growth_total() -> int:
	return growth_at_total(level)


## 加经验。可能连升多级；满级后经验清零、不再累。
## 返回本次升了几级（0 表示没升）。
func add_exp(n: int) -> int:
	if n <= 0 or level >= MAX_LEVEL:
		return 0
	exp += n
	var ups := 0
	while level < MAX_LEVEL and exp >= need_exp():
		exp -= need_exp()
		level += 1
		ups += 1
		leveled_up.emit(level)
	if level >= MAX_LEVEL:
		exp = 0
	changed.emit()
	return ups


func to_dict() -> Dictionary:
	return {"level": level, "exp": exp}


## 读档：老档没有 level 字段 → 保持 L1 / 0 经验，不报错、不补偿。
func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	level = clampi(int(d.get("level", START_LEVEL)), START_LEVEL, MAX_LEVEL)
	exp = maxi(0, int(d.get("exp", 0)))
	# 满级不应再挂经验；脏档（等级超上限但经验溢出）也在这里收敛
	if level >= MAX_LEVEL:
		exp = 0
	changed.emit()

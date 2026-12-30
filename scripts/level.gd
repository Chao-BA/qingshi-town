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
## 2026-12-17 改：对齐文档（《战斗数值与机制设计.md》§10 / 交接日志 §28）——
##   1. 等级上限 100（原暂定 30 作废）。
##   2. 升级曲线 need(L→L+1) = L × 60（原 100+50×(L−1) 作废）。
##   3. 瓶颈 20/40/60/80/90：到瓶颈经验照攒但等级不再升，需突破（breakthrough）后继续。
##      瓶颈规则在 breakthrough.gd，本脚本只通过 bt 引用询问"下一瓶颈"来拦截升级。

signal changed
signal leveled_up(new_level: int)
signal bottleneck_reached(new_level: int)   # 刚卡到瓶颈时广播一次（弹提示用）

const START_LEVEL := 1
const MAX_LEVEL := 100
const POINTS_PER_LEVEL := 1
const EXP_PER_LEVEL := 60        # need = L × 60（交接日志 §28 / 战斗数值 §10）

## 突破规则实例，由 main 注入；未注入时按"无瓶颈"跑（自检/旧调用兼容）。
var bt = null

## 每级自动成长。只有这四项，别往里加命中/闪避 —— 文档明确其余靠六维。
const GROWTH := {
	"hp": 30, "mp": 6, "atk": 5, "def": 3,
}

var level := START_LEVEL
var exp := 0


## 从 lv 升到 lv+1 所需经验。满级返回 0（表示不再需要）。
## 曲线：need = L × 60（L 为当前等级）。L1→2 要 60，L99→100 要 5940。
func need_exp(lv: int = -1) -> int:
	var at := level if lv < 0 else lv
	if at >= MAX_LEVEL:
		return 0
	return at * EXP_PER_LEVEL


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


## 当前是否卡在未突破的瓶颈上（经验照攒、等级不升）。
func at_bottleneck() -> bool:
	return bt != null and bt.has_method("is_bottleneck_level") and bt.is_bottleneck_level(level)


## 加经验。可能连升多级；满级后经验清零、不再累。
## 瓶颈：到达瓶颈级后等级停住，exp 继续累加，等突破后一次性消化。
## 返回本次升了几级（0 表示没升）。
func add_exp(n: int) -> int:
	if n <= 0 or level >= MAX_LEVEL:
		return 0
	exp += n
	var ups := 0
	while level < MAX_LEVEL and exp >= need_exp() and not at_bottleneck():
		exp -= need_exp()
		level += 1
		ups += 1
		leveled_up.emit(level)
		# 刚升到瓶颈级：广播一次（若 exp 还够，停在这里等突破）
		if at_bottleneck():
			bottleneck_reached.emit(level)
			break
	if level >= MAX_LEVEL:
		exp = 0
	changed.emit()
	return ups


## 突破成功后调用：瓶颈已解除，把囤在瓶颈的经验一次性消化（可能连升数级）。
## 返回本次升了几级。
func flush_exp() -> int:
	if level >= MAX_LEVEL or exp <= 0:
		return 0
	var ups := 0
	while level < MAX_LEVEL and exp >= need_exp() and not at_bottleneck():
		exp -= need_exp()
		level += 1
		ups += 1
		leveled_up.emit(level)
		if at_bottleneck():
			bottleneck_reached.emit(level)
			break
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

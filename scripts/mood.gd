extends RefCounted
## 心情值：来源 `d:/像素小游戏/2026-11-11-10-44-33/qingshi/金钱时间心情.md` §3。
##
## 本期口径（用户 2026-11-29 拍板）：
##   - 0~100，≥70 心情愉悦 / 30~69 平常 / <30 心情低落。
##   - 只影响效率，不影响能不能行动；efficiency() 算好但**不接** derived_stats 与战斗，
##     与六维、武道、生活技能同一口径：先展示 + 存档，玩法效果后续再接。
##   - 开局 70（用户 17:53 定），一开局就能看到高档位，也方便演示掉档。
##   - 变化入口只接项目里真实存在的行为：歇一晚 +8、完成任务 +3。
##     吃好食物/喝酒/奇遇/做好事、挨饿/体力耗尽/任务失败/被欺辱都留位，本期没有对应系统。
##   - 不声明 class_name，由 main preload 注入（新 class_name 要刷全局类缓存，之前踩过坑）。

signal changed

const MIN := 0
const MAX := 100
const OPENING := 70

var value: int = OPENING


func _init() -> void:
	value = OPENING


func reset() -> void:
	value = OPENING
	changed.emit()


## 三档文案（底行显示「心情 愉悦 82」用的是短名，不带「心情」两字）。
func state() -> String:
	if value >= 70:
		return "愉悦"
	if value >= 30:
		return "平常"
	return "低落"


## 三档颜色：愉悦绿 / 平常浅色 / 低落暗红。
func tint() -> Color:
	if value >= 70:
		return Color("9fd18a")
	if value >= 30:
		return Color("ece2c8")
	return Color("d97a6a")


## 文档 §3 的效率倍率：+5% / 无 / −10%。只算不接，见文件头。
func efficiency() -> float:
	if value >= 70:
		return 1.05
	if value >= 30:
		return 1.0
	return 0.9


## 夹到 0~100 后发出 changed；没变化不发，避免无谓刷新。
func add(delta: int, _reason: String = "") -> void:
	var next := clampi(value + delta, MIN, MAX)
	if next == value:
		return
	value = next
	changed.emit()


func to_dict() -> Dictionary:
	return {"value": value}


## 老档缺字段走开局值；越界夹一下再收。
func from_dict(d: Dictionary) -> void:
	value = clampi(int(d.get("value", OPENING)), MIN, MAX)
	changed.emit()

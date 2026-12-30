extends RefCounted
## 兵器熟练度（专精轴）：《战斗数值与机制设计.md》§2.3，8 类各 0~100。
##
## 本期口径（用户 2026-11-27 定）：
##   - 开局值照 char-preview.html 演示值：刀10/剑30/拳掌15/长兵5，其余 0。
##   - 用户要求并进二级属性表（同一张表 28 项），所以这里只管数据与存档。
##   - 数值只做展示 + 存档；**不接战斗伤害乘区、装备门槛、武学学习门槛**
##     （战斗系统还没做，和六维/武学倍率同一口径）。
##   - 成长方式文档写"战斗中反复使用累积"，项目没有战斗，暂不实现累积。

signal changed

## 稳定顺序：界面、自检、存档都按这个遍历（Dictionary 顺序不可靠）。
const ORDER := ["blade", "sword", "fist", "long", "short", "bow", "soft", "music"]

const LABELS := {
	"blade": "刀法", "sword": "剑法", "fist": "拳掌", "long": "长兵",
	"short": "短兵", "bow": "弓", "soft": "软兵", "music": "音律",
}

## 熟练度无上限（《属性关联表》§0）。这里的 9999 只是防脏数据的兜底，
## 不是成长上限；门槛（学习丙10…天100 / 装备优20…神100）只卡入门。
const MASTERY_MAX := 9999

## 设计稿 char-preview.html 的演示开局值（其余 4 类为 0）。
const OPENING := {
	"blade": 10, "sword": 30, "fist": 15, "long": 5,
	"short": 0, "bow": 0, "soft": 0, "music": 0,
}

var values: Dictionary = {}


func _init() -> void:
	reset()


func reset() -> void:
	values = OPENING.duplicate()
	changed.emit()


func value(id: String) -> int:
	return int(values.get(id, 0))


## 战斗累积（《属性关联表》§0「兵器熟练度成长」）：命中 +0.2 / 每场用过 +1。
## **熟练度无上限**（门槛只是准入线，不是上限），内部按浮点存，面板与门槛仍取整。
func add(id: String, amount: float) -> void:
	if amount == 0.0 or not ORDER.has(id):
		return
	values[id] = maxf(0.0, float(values.get(id, 0.0)) + amount)
	changed.emit()


func set_value(id: String, v: int) -> void:
	if not ORDER.has(id):
		return
	values[id] = clampi(v, 0, MASTERY_MAX)
	changed.emit()


func display(id: String) -> String:
	return str(value(id))


func to_dict() -> Dictionary:
	return values.duplicate()


func from_dict(d: Dictionary) -> void:
	reset()
	for id in ORDER:
		if d.has(id):
			values[id] = clampi(int(d[id]), 0, MASTERY_MAX)
	changed.emit()

extends RefCounted
## 六维属性数据（力量/敏捷/体质/悟性/福缘/定力）。
##
## 本期只做"角色界面能加点"的展示层：加一点，数字涨、剩余点数减、存档记住。
## 不接任何玩法效果 —— 加了力量不改负重、加了敏捷不改移速，那些等用户后面一步步说。
## 数据结构留好，将来要接效果时只需在 _recalc_stats() 里读 values。
##
## 用 preload 注入，不声明 class_name：新 class_name 要刷全局类缓存才生效，
## 上次加 QualityDB 时踩过这个坑（UI 脚本挂不上、退化成裸 CanvasLayer）。

signal changed

## 六维顺序固定，界面和存档都按这个来（Dictionary 顺序不稳，别依赖遍历）。
const ORDER := ["strength", "agility", "constitution", "wisdom", "fortune", "will"]
const NAMES := {
	"strength": "力量", "agility": "敏捷", "constitution": "体质",
	"wisdom": "悟性", "fortune": "福缘", "will": "定力",
}
## 界面上的一行小字说明：说清这维"将来"管什么，但本期不生效。
const HINTS := {
	"strength": "膂力 · 负重", "agility": "身法 · 脚程", "constitution": "根骨 · 耐力",
	"wisdom": "心智 · 领悟", "fortune": "气运 · 机缘", "will": "心志 · 定力",
}
const BASE_VALUE := 10         # 开局六维均值 10（用户 2026-11-26 定的数值口径）
const START_POINTS := 6        # 开局可分配点数（演示用，够点几下又不至于多得没处花）
const MAX_VALUE := 30          # 单维硬上限（用户 2026-11-26 定；资质丹/奇遇才突破）

var values := {}               # {id: int}
var points := START_POINTS     # 剩余可分配点数


func _init() -> void:
	reset()


func reset() -> void:
	values.clear()
	for id in ORDER:
		values[id] = BASE_VALUE
	points = START_POINTS
	changed.emit()


func value(id: String) -> int:
	return int(values.get(id, BASE_VALUE))


func can_allocate(id: String) -> bool:
	return ORDER.has(id) and points > 0 and value(id) < MAX_VALUE


## 加一点：点数 -1、该维 +1。成功返回 true，失败（点数不够/满级/无效id）返回 false。
func allocate(id: String) -> bool:
	if not can_allocate(id):
		return false
	values[id] = value(id) + 1
	points -= 1
	changed.emit()
	return true


func to_dict() -> Dictionary:
	return {"values": values.duplicate(), "points": points}


## 读档：老存档没有 attributes 字段就保持默认；有则逐维校验范围，防止脏数据。
func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	var src: Dictionary = d.get("values", {})
	for id in ORDER:
		if src.has(id):
			values[id] = clampi(int(src[id]), 0, MAX_VALUE)
	points = clampi(int(d.get("points", 0)), 0, 999)
	changed.emit()

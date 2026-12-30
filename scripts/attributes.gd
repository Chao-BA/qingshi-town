extends RefCounted
## 六维属性数据（力量/敏捷/体质/悟性/福缘/定力）。
##
## 角色界面加点：加一点，数字涨、剩余点数减、存档记住。
## 六维是二级属性的唯一公式来源（derived_stats.base_from_six 读这里的值）。
## 2026-12-09 起「敏捷」另接探索走路耗时倍率 = 1 − 敏捷×1%（《物品总表.md》字段说明
## walk_speed 已过时后的替代口径），main.gd 的 _walk_speed_mult() 读这里；
## 力量/负重等其余玩法效果仍未接，等用户后面一步步说。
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
## 开局六维默认值。
## 2026-12-11 建卡界面上线：基准 0，建卡给 15 点自由分配（单项 ≤ 6，UI 层限制）。
## 这里保留 0/15 作为「没走建卡」时的新档默认（自检/截图/老档缺字段）；
## 真正建卡结果由 title_screen.gd 写 newchar.json、main.gd 的 _apply_newchar_if_any 覆盖。
## 注意：只改默认值，公式里"六维=10 为参考基准"（derived_stats.REFERENCE）不变——
## 那张表是文档 §3 的中后期参考面板，自检会显式把六维设成 10 去对账。
const BASE_VALUE := 0
const START_POINTS := 15       # 建卡可分配点数（文档 §5.4①）
const BUILD_CAP := 6           # 建卡单项上限（仅建卡界面用；硬上限仍是 MAX_VALUE）
const MAX_VALUE := 30          # 初始境界（淬体）单维硬上限；随境界动态提升走 attr_cap()
## 2026-12-17：六维上限随境界 30→40→50→60→70→80（交接日志 §28）。
## 未注入 bt 时退回 MAX_VALUE（自检/旧调用兼容）。
var bt = null

var values := {}               # {id: int}
var points := START_POINTS     # 剩余可分配点数


## 当前单维上限：注入突破规则则读境界上限，否则 30。
func attr_cap() -> int:
	if bt != null and bt.has_method("attr_cap"):
		return int(bt.attr_cap())
	return MAX_VALUE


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
	return ORDER.has(id) and points > 0 and value(id) < attr_cap()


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
			values[id] = clampi(int(src[id]), 0, attr_cap())
	points = clampi(int(d.get("points", 0)), 0, 999)
	changed.emit()

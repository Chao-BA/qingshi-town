extends RefCounted
## 任务日志数据层（对应 qingshi/任务日志面板.md，用户 2026-12-16 拍板）。
##
## 四类记录，容量/落档口径按用户确认：
##   系统  全局提示流水，环形 50 条，不落档（仅本次游戏有效）
##   战斗  对战履历，环形 20 场，不落档（仅本次游戏有效）
##   日常  主线支线任务事件，永久落档，按现实日期分组
##   剧情  对话回放，永久落档
##
## 边界：
##   - 只存"发生过什么"的流水，不改任务真值（真值仍在 QuestDB/main.quests）；
##   - 江湖事（journal.gd）是全量任务/见闻/线索清单，本类是事件视角，两者互补；
##   - 时间一律取现实系统时间（用户明确"现实里的一天"），不用游戏内时辰；
##   - 存档只写日常 + 剧情；系统/战斗关游戏即弃。

signal changed

const SYS_CAP := 50
const BATTLE_CAP := 20

var system_notes: Array = []   # [{t:String, text:String}]
var battles: Array = []        # [{t, foe, result, rounds, gain, log:Array}]
var daily_events: Array = []   # [{day:String, t:String, quest:String, kind:String, text:String}]
var story_notes: Array = []    # [{t:String, who:String, lines:Array}]


# ---------------- 写入 ----------------
func add_system(text: String) -> void:
	if text.is_empty():
		return
	system_notes.append({"t": _now_time(), "text": text})
	if system_notes.size() > SYS_CAP:
		system_notes.pop_front()
	changed.emit()


func add_battle(foe: String, result: String, rounds: int, gain: String, log: Array) -> void:
	battles.append({
		"t": _now_time(),
		"foe": foe,
		"result": result,     # victory / defeat / retreat（调用方给中文标签亦可）
		"rounds": rounds,
		"gain": gain,
		"log": log.duplicate(),
	})
	if battles.size() > BATTLE_CAP:
		battles.pop_front()
	changed.emit()


func add_daily(quest_id: String, kind: String, text: String) -> void:
	daily_events.append({
		"day": _today(),
		"t": _now_time(),
		"quest": quest_id,
		"kind": kind,         # 接取 / 完成
		"text": text,
	})
	changed.emit()


func add_story(who: String, lines: Array) -> void:
	if lines.is_empty():
		return
	var clean: Array = []
	for ln in lines:
		var s := String(ln).strip_edges()
		if not s.is_empty():
			clean.append(s)
	if clean.is_empty():
		return
	story_notes.append({"t": _now_time(), "who": who, "lines": clean})
	changed.emit()


# ---------------- 查询 ----------------
func system_count() -> int:
	return system_notes.size()


func battle_count() -> int:
	return battles.size()


func daily_count() -> int:
	return daily_events.size()


func story_count() -> int:
	return story_notes.size()


## 日常页按现实日期分组：返回 [{day:String, items:Array}]，日期新→旧，组内保持写入顺序（新→旧倒序）。
func daily_by_day() -> Array:
	var groups: Dictionary = {}
	var order: Array = []
	for e in daily_events:
		var day := String(e.get("day", ""))
		if not groups.has(day):
			groups[day] = []
			order.append(day)
		(groups[day] as Array).append(e)
	order.sort()
	order.reverse()   # 新日期在前
	var out: Array = []
	for day in order:
		var items: Array = (groups[day] as Array).duplicate()
		items.reverse()   # 同一天里最新的在上
		out.append({"day": String(day), "items": items})
	return out


func daily_days() -> Array:
	var out: Array = []
	for g in daily_by_day():
		out.append(String((g as Dictionary).get("day", "")))
	return out


func system_lines() -> Array:
	var out: Array = system_notes.duplicate()
	out.reverse()
	return out


func battle_lines() -> Array:
	var out: Array = battles.duplicate()
	out.reverse()
	return out


func story_lines() -> Array:
	var out: Array = story_notes.duplicate()
	out.reverse()
	return out


# ---------------- 存档：只日常 + 剧情 ----------------
func to_dict() -> Dictionary:
	return {
		"daily_events": daily_events.duplicate(true),
		"story_notes": story_notes.duplicate(true),
	}


func from_dict(d: Variant) -> void:
	if not (d is Dictionary):
		return
	var src: Dictionary = d
	daily_events.clear()
	var de: Variant = src.get("daily_events", [])
	if de is Array:
		for e in (de as Array):
			if e is Dictionary:
				daily_events.append((e as Dictionary).duplicate(true))
	story_notes.clear()
	var sn: Variant = src.get("story_notes", [])
	if sn is Array:
		for e in (sn as Array):
			if e is Dictionary:
				story_notes.append((e as Dictionary).duplicate(true))
	changed.emit()


func reset() -> void:
	system_notes.clear()
	battles.clear()
	daily_events.clear()
	story_notes.clear()
	changed.emit()


# ---------------- 现实时间 ----------------
func _now_time() -> String:
	var dt: Dictionary = Time.get_datetime_dict_from_system()
	return "%02d:%02d" % [int(dt.get("hour", 0)), int(dt.get("minute", 0))]


func _today() -> String:
	var dt: Dictionary = Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d" % [int(dt.get("year", 1970)), int(dt.get("month", 1)), int(dt.get("day", 1))]

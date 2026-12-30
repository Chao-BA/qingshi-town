extends RefCounted
## 江湖事数据层：任务 / 见闻 / 线索（来源 `记事页面设计.md` 草案 v1）。
##
## 边界：
##   - 这里只管江湖事条目、发现状态、追踪上限（3 条）和存档结构；
##   - 大事记走「江湖手札」独立书本页，成就单独页面，都不塞进这里；
##   - 任务的状态/进度不从本类硬编码，而是由 main 注入 status_provider / progress_provider，
##     避免任务条、QuestDB、记事页各存一份真值。
##
## 见闻/线索有发现制：未发现的条目不出现在列表。
## 任务：未接取（unaccepted）的也不出现在记事里（用户 2026-12-11 定）——
## 任务要靠 NPC 头顶感叹号引导玩家去接，接了才进记事；接取/交付状态变更后即显示。

signal changed

const QUEST_DB := preload("res://scripts/quest_db.gd")
const ITEM_DB := preload("res://scripts/item_db.gd")

const CAT_TASK := "任务"
const CAT_RUMOR := "见闻"
const CAT_CLUE := "线索"
const CATEGORIES := [CAT_TASK, CAT_RUMOR, CAT_CLUE]
const PLACES := ["淮陵城", "青石镇", "全州"]

const ST_UNACCEPTED := "unaccepted"
const ST_ACTIVE := "active"
const ST_DONE := "done"
const ST_FAILED := "failed"
const ST_NOTE := "note"

const TRACK_LIMIT := 3

var entries: Dictionary = {}          # id -> 条目静态定义
var discovered: Dictionary = {}       # 见闻/线索的发现状态
var tracked: Array = []               # 追踪中的 id，最多 3 条
var status_overrides: Dictionary = {} # 可选：剧情强行覆盖状态

var status_provider: Callable = Callable()    # main 注入：func(id) -> "unaccepted"/"active"/"done"/"failed"
var progress_provider: Callable = Callable()  # main 注入：func(id) -> {"cur":int,"max":int,"text":String}


func _init() -> void:
	_seed_entries()
	reset()


# ---------------- 基础查询 ----------------
func has_entry(id: String) -> bool:
	return entries.has(id)


func category_of(id: String) -> String:
	var e: Dictionary = entries.get(id, {})
	return String(e.get("category", CAT_TASK))


func place_of(id: String) -> String:
	var e: Dictionary = entries.get(id, {})
	return String(e.get("place", "青石镇"))


func title_of(id: String) -> String:
	var e: Dictionary = entries.get(id, {})
	return String(e.get("title", id))


func type_of(id: String) -> String:
	var e: Dictionary = entries.get(id, {})
	return String(e.get("type", category_of(id)))


func desc_of(id: String) -> String:
	var e: Dictionary = entries.get(id, {})
	return String(e.get("desc", ""))


func goal_of(id: String) -> String:
	var e: Dictionary = entries.get(id, {})
	return String(e.get("goal", ""))


func reward_of(id: String) -> String:
	var e: Dictionary = entries.get(id, {})
	return String(e.get("reward", ""))


func related_of(id: String) -> Array:
	var e: Dictionary = entries.get(id, {})
	var raw: Array = e.get("related", [])
	var out: Array = []
	for v in raw:
		var s := String(v)
		if not s.is_empty() and not out.has(s):
			out.append(s)
	return out


func field_of(id: String, key: String, fallback: String = "") -> String:
	var e: Dictionary = entries.get(id, {})
	return String(e.get(key, fallback))


func is_visible(id: String) -> bool:
	if not entries.has(id):
		return false
	if category_of(id) == CAT_TASK:
		# 未接取的任务不进记事（接了才显示）；进行中/已完成/失败都保留。
		return status_of(id) != ST_UNACCEPTED
	return discovered.has(id)


func is_discovered(id: String) -> bool:
	return discovered.has(id)


func discover(id: String, notify: bool = true) -> bool:
	if not entries.has(id) or discovered.has(id):
		return false
	discovered[id] = true
	if notify:
		changed.emit()
	return true


func discover_all(notify: bool = true) -> void:
	for id in entries:
		discovered[String(id)] = true
	if notify:
		changed.emit()


func status_of(id: String) -> String:
	if status_overrides.has(id):
		return String(status_overrides[id])
	if category_of(id) == CAT_TASK and status_provider.is_valid():
		return String(status_provider.call(id))
	var e: Dictionary = entries.get(id, {})
	return String(e.get("status", ST_NOTE))


func status_label_of(id: String) -> String:
	match status_of(id):
		ST_ACTIVE:
			return "进行中"
		ST_DONE:
			return "已完成"
		ST_FAILED:
			return "失败"
		ST_UNACCEPTED:
			return "未接"
		ST_NOTE:
			return "已记下"
	return "记录"


func status_dot_of(id: String) -> String:
	match status_of(id):
		ST_ACTIVE:
			return "●"
		ST_DONE:
			return "○"
		ST_FAILED:
			return "◆"
		ST_UNACCEPTED:
			return "◇"
	return "◇"


## 进度文本：任务由 main 按 quests + 背包现算；见闻/线索没有进度就空串。
func progress_text_of(id: String) -> String:
	if not progress_provider.is_valid():
		return ""
	var v: Variant = progress_provider.call(id)
	if not (v is Dictionary):
		return ""
	var p: Dictionary = v
	var cur: int = int(p.get("cur", 0))
	var mx: int = int(p.get("max", 0))
	var text := String(p.get("text", ""))
	if not text.is_empty():
		return text
	if mx > 0:
		return "%d/%d" % [cur, mx]
	return ""


# ---------------- 分组 / 筛选 ----------------
## 返回可见条目 id，按 进行中 > 未接/记录 > 已完成 > 失败 排；同档按标题。
func visible_entries(category: String = "", place: String = "") -> Array:
	var out: Array = []
	for id in entries:
		if not is_visible(String(id)):
			continue
		if not category.is_empty() and category_of(String(id)) != category:
			continue
		if not place.is_empty() and place_of(String(id)) != place:
			continue
		out.append(String(id))
	out.sort_custom(func(a, b):
		var ra := _sort_rank(a)
		var rb := _sort_rank(b)
		if ra != rb:
			return ra < rb
		return title_of(a) < title_of(b)
	)
	return out


func visible_count(category: String = "", place: String = "") -> int:
	return visible_entries(category, place).size()


func active_count(category: String = "", place: String = "") -> int:
	var n := 0
	for id in visible_entries(category, place):
		if status_of(String(id)) == ST_ACTIVE:
			n += 1
	return n


func _sort_rank(id: String) -> int:
	match status_of(id):
		ST_ACTIVE:
			return 0
		ST_UNACCEPTED, ST_NOTE:
			return 1
		ST_DONE:
			return 2
		ST_FAILED:
			return 3
	return 1


# ---------------- 追踪 ----------------
func is_tracked(id: String) -> bool:
	return tracked.has(id)


func tracked_count() -> int:
	return tracked.size()


func tracked_ids() -> Array:
	return tracked.duplicate()


## 返回 {"ok":bool,"tracking":bool,"reason":String}
func toggle_track(id: String) -> Dictionary:
	if not is_visible(id):
		return {"ok": false, "tracking": false, "reason": "这条记事还没记进册子"}
	if is_tracked(id):
		tracked.erase(id)
		changed.emit()
		return {"ok": true, "tracking": false, "reason": ""}
	if tracked.size() >= TRACK_LIMIT:
		return {"ok": false, "tracking": false, "reason": "最多同时追踪 3 条"}
	tracked.append(id)
	changed.emit()
	return {"ok": true, "tracking": true, "reason": ""}


func tracked_details() -> Array:
	var out: Array = []
	for id in tracked:
		var sid := String(id)
		if not is_visible(sid):
			continue
		out.append({
			"id": sid,
			"title": title_of(sid),
			"status": status_of(sid),
			"progress": progress_text_of(sid),
		})
	return out


# ---------------- 存档 ----------------
func to_dict() -> Dictionary:
	return {
		"discovered": discovered.keys(),
		"tracked": tracked.duplicate(),
		"status_overrides": status_overrides.duplicate(),
	}


func from_dict(d: Variant) -> void:
	if not (d is Dictionary):
		return
	var src: Dictionary = d
	discovered.clear()
	for id in src.get("discovered", []):
		var sid := String(id)
		if entries.has(sid):
			discovered[sid] = true
	tracked.clear()
	for id in src.get("tracked", []):
		var sid := String(id)
		if entries.has(sid) and not tracked.has(sid) and tracked.size() < TRACK_LIMIT:
			tracked.append(sid)
	status_overrides.clear()
	var ov: Variant = src.get("status_overrides", {})
	if ov is Dictionary:
		for id in (ov as Dictionary):
			var sid := String(id)
			if entries.has(sid):
				status_overrides[sid] = String((ov as Dictionary)[id])
	changed.emit()


func reset() -> void:
	discovered.clear()
	# 开局默认听过镇名来历；淮陵城传闻和老者线索要等剧情/对话解锁。
	discovered["rumor_qingshi_name"] = true
	tracked.clear()
	status_overrides.clear()
	changed.emit()


# ---------------- 静态条目 ----------------
## ItemDB 是 preload 的脚本常量（不是实例），不能直接做 Callable 的接收者；
## 需要"物品 id → 名字"的回调时统一用这个。
func _item_name(id: String) -> String:
	return ITEM_DB.display_name(id)

func _seed_entries() -> void:
	entries.clear()
	# 任务：直接读 QuestDB，避免任务详情在两处各写一份。
	for qid in QUEST_DB.ORDER:
		var qid_s := String(qid)
		var q: Dictionary = QUEST_DB.QUESTS.get(qid_s, {})
		if q.is_empty():
			continue
		# 2026-12-10：需求可能是好几样（木材 × 3 + 绳子 × 1），统一走 QuestDB.needs_text
		# 2026-12-24：杀敌委托是「击杀」而非「交付」，换个说法别写成"把击杀山贼交给陈大山"
		var needs: Array = QUEST_DB.needs_of(q)
		var goal := ""
		if not needs.is_empty():
			var all_kill := true
			for nd in needs:
				if not (nd as Dictionary).has("kill"):
					all_kill = false
			if all_kill:
				goal = "%s，向%s回报" % [
					QUEST_DB.needs_text(q, Callable(self, "_item_name")), String(q.get("turnin_name", "对方"))]
			else:
				goal = "把「%s」交给%s" % [
					QUEST_DB.needs_text(q, Callable(self, "_item_name")), String(q.get("turnin_name", "对方"))]
		_add_entry(qid_s, {
			"category": CAT_TASK,
			"type": "主线",
			"place": "青石镇",
			"title": String(q.get("title", qid_s)),
			"goal": goal,
			"desc": String(q.get("desc", "")),
			"reward": _reward_text(q.get("reward", [])),
			"related": [String(q.get("giver", "")), String(q.get("turnin", ""))],
			"status": ST_UNACCEPTED,
		})

	# 见闻：道听途说，记录即可，不做「未证实」状态。
	_add_entry("rumor_qingshi_name", {
		"category": CAT_RUMOR,
		"type": "传闻",
		"place": "青石镇",
		"title": "青石镇的名字",
		"goal": "问一问老树下的老者",
		"desc": "镇上人说，青石镇的名字是从老树脚下那块青石来的。到底是不是，没人能说准。",
		"reward": "",
		"related": ["laozhe"],
		"status": ST_NOTE,
	})
	_add_entry("rumor_huilu_caravan", {
		"category": CAT_RUMOR,
		"type": "传闻",
		"place": "淮陵城",
		"title": "淮陵城的商队",
		"goal": "以后到淮陵城再打听",
		"desc": "有人说淮陵城每月都有南来的商队，带货也带消息。青石镇离得远，这里只听得到零言碎语。",
		"reward": "",
		"related": [],
		"status": ST_NOTE,
	})
	_add_entry("rumor_chenpopo", {
		"category": CAT_RUMOR,
		"type": "传闻",
		"place": "青石镇",
		"title": "陈婆婆的金疮药",
		"goal": "送完包子后再去问问她",
		"desc": "陈婆婆年轻时跟人学过配金疮药。镇上磕了碰了，都还记得她那一手。",
		"reward": "",
		"related": ["chenpopo"],
		"status": ST_NOTE,
	})

	# 线索：指向具体目标的情报，不做「未证实」。
	_add_entry("clue_old_man", {
		"category": CAT_CLUE,
		"type": "线索",
		"place": "青石镇",
		"title": "树下老者似乎在等人",
		"goal": "带着草药方子去问老者",
		"desc": "陈婆婆说，金疮药的方子是树下老者年轻时教她的。那老者像是在等一个能把话说完的人。",
		"reward": "",
		"related": ["laozhe", "chenpopo"],
		"status": ST_NOTE,
	})
	_add_entry("clue_herb_salve", {
		"category": CAT_CLUE,
		"type": "线索",
		"place": "全州",
		"title": "金疮药的来历",
		"goal": "沿商路打听老者年轻时的旧事",
		"desc": "一张民间药方，能从青石镇传到州里，背后多半有一段走镖的旧事。",
		"reward": "",
		"related": ["laozhe"],
		"status": ST_NOTE,
	})


func _add_entry(id: String, data: Dictionary) -> void:
	var e := data.duplicate()
	e["id"] = id
	entries[id] = e


func _reward_text(raw: Variant) -> String:
	var parts: Array = []
	if raw is Array:
		for r in (raw as Array):
			if not (r is Dictionary):
				continue
			var item_id := String((r as Dictionary).get("item", ""))
			var count := int((r as Dictionary).get("count", 1))
			if item_id.is_empty():
				continue
			parts.append("%s ×%d" % [ITEM_DB.display_name(item_id), count])
	if parts.is_empty():
		return ""
	return " · ".join(PackedStringArray(parts))

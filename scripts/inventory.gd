class_name Inventory
extends RefCounted
## 背包数据模型：6 大分类各有独立格子（用户 2026-11-26 定：每类 18 格）。
## 只管数据（增删查、堆叠合并），不碰界面；界面监听 changed 刷新。
##
## slots 是扁平数组，按 CATEGORIES 顺序分区，每类预留 MAX_PER_CAT 格。
## 当前每类可用 cat_cap 格（18 起，穿容器后按加成放宽），没开放的格子留空不用。
## 这样扩容只是改 cat_cap，不需要搬动任何已有物品 —— 存档也不会错位。

signal changed

const CATEGORIES := ["equip", "book", "consum", "material", "map", "other"]
const BASE_PER_CAT := 18
## 每类网格上限。《装备数值表》§6：容器按品阶给每类 +6/+12/+18/+30/+42/+54/+72，
## 神品封顶 90 格/分类（15 行），所以 18 + 72 = 90 才是数组要预留的长度。
## 2026-11-27 之前写死 24（只按背篓的 +6 算）：劣质储物袋 +12 想扩到 30 时会被
## clampi 悄悄截到 24，于是"穿上容器却没加格子"。
const MAX_PER_CAT := 90

var cat_cap: int = BASE_PER_CAT
var capacity: int = BASE_PER_CAT * 6   # 总可用格数（108 / 穿背篓 144）
var slots: Array = []                  # 长度恒 6×24=144，每格 {"id","count"} 或 {}


func _init(cap: int = BASE_PER_CAT) -> void:
	cat_cap = clampi(cap, BASE_PER_CAT, MAX_PER_CAT)
	capacity = cat_cap * CATEGORIES.size()
	slots.resize(MAX_PER_CAT * CATEGORIES.size())
	for i in slots.size():
		slots[i] = {}


## 某分类在 slots 里的 [起始, 结束) 区间（UI 靠它只显示当前分类的格子）
func cat_range(cat: String) -> Vector2i:
	var off := _offset(cat)
	return Vector2i(off, off + cat_cap)


func _offset(cat: String) -> int:
	var i := CATEGORIES.find(cat)
	if i < 0:
		i = CATEGORIES.size() - 1   # 未登记的分类塞进「其他」，绝不越界
	return i * MAX_PER_CAT


func _indices() -> Array:
	var out: Array = []
	for cat in CATEGORIES:
		var off := _offset(cat)
		for i in range(off, off + cat_cap):
			out.append(i)
	return out


## 放入物品，返回没放下的数量（0 = 全放进去了）
func add(id: String, n: int = 1) -> int:
	if n <= 0 or not ItemDB.has_item(id):
		return n
	var left := n
	# 只在本分类的格子里找堆叠和空位 —— 装备永远不会挤到秘籍区去
	var off := _offset(ItemMeta.category_of(id))
	for i in range(off, off + cat_cap):
		if left <= 0:
			break
		var s: Dictionary = slots[i]
		if s.is_empty() or String(s["id"]) != id:
			continue
		var room: int = ItemDB.MAX_STACK - int(s["count"])
		if room <= 0:
			continue
		var put: int = mini(room, left)
		s["count"] = int(s["count"]) + put
		left -= put
	for i in range(off, off + cat_cap):
		if left <= 0:
			break
		var s2: Dictionary = slots[i]
		if not s2.is_empty():
			continue
		var put2: int = mini(ItemDB.MAX_STACK, left)
		slots[i] = {"id": id, "count": put2}
		left -= put2
	if left != n:
		changed.emit()
	return left


## 取出物品，数量不够则不放回、返回 false
func remove(id: String, n: int = 1) -> bool:
	if n <= 0:
		return true
	if count_of(id) < n:
		return false
	var left := n
	for i in _indices():
		if left <= 0:
			break
		var s: Dictionary = slots[i]
		if s.is_empty() or String(s["id"]) != id:
			continue
		var take: int = mini(int(s["count"]), left)
		s["count"] = int(s["count"]) - take
		left -= take
		if int(s["count"]) <= 0:
			slots[i] = {}
	# 取走就当场压实（只在自己分类的区间里），不留下"石头 | 空 | 蘑菇"的窟窿
	compact()
	changed.emit()
	return true


## 自动整理：每类内部把非空格向前压实，保留获得顺序，不跨分类搬动。
func compact() -> void:
	for cat in CATEGORIES:
		var off := _offset(cat)
		var write := off
		for i in range(off, off + cat_cap):
			var s: Dictionary = slots[i]
			if s.is_empty():
				continue
			if i != write:
				slots[write] = s
				slots[i] = {}
			write += 1


## 改每类格数（穿容器 18→30 / 卸下回 18 / 读档还原）。已有物品原样留在原格，
## 因为数组是按 MAX_PER_CAT(90) 预留的，扩容只是把后面的格子开放出来。
## 缩容要先压实，否则可见区外的物品会掉进看不见的格子里（卸下容器时最容易踩到）。
func resize(per_cat: int) -> void:
	var new_cap := clampi(per_cat, BASE_PER_CAT, MAX_PER_CAT)
	if new_cap < cat_cap:
		new_cap = _compact_for_shrink(new_cap)
	if new_cap == cat_cap:
		return
	cat_cap = new_cap
	capacity = cat_cap * CATEGORIES.size()
	changed.emit()


## 缩容前把 [new_cap, cat_cap) 里的物品搬回同类 [0, new_cap) 的空位（同 id 就并堆）。
## 返回实际能缩到的每类格数：某分类真塞不下时保住它的最小格数，绝不把物品藏起来。
func _compact_for_shrink(new_cap: int) -> int:
	var keep := new_cap
	for cat in CATEGORIES:
		var off := _offset(cat)
		for i in range(off + new_cap, off + cat_cap):
			var src: Dictionary = slots[i]
			if src.is_empty():
				continue
			for j in range(off, off + new_cap):
				if src.is_empty():
					break
				var t: Dictionary = slots[j]
				if t.is_empty():
					slots[j] = src
					slots[i] = {}
					src = {}          # 只是断掉本地引用，slots[j] 里那份不动
				elif String(t["id"]) == String(src["id"]):
					var room: int = ItemDB.MAX_STACK - int(t["count"])
					if room <= 0:
						continue
					var put: int = mini(room, int(src["count"]))
					t["count"] = int(t["count"]) + put
					src["count"] = int(src["count"]) - put
					if int(src["count"]) <= 0:
						slots[i] = {}
						src = {}
			if not (slots[i] as Dictionary).is_empty():
				keep = maxi(keep, i - off + 1)
	return keep


## 清空（读档前用：先清掉开局的示例物品，再按存档重建）
func clear() -> void:
	for i in slots.size():
		slots[i] = {}
	changed.emit()


func count_of(id: String) -> int:
	var c := 0
	for i in _indices():
		var s: Dictionary = slots[i]
		if not s.is_empty() and String(s["id"]) == id:
			c += int(s["count"])
	return c


func used_slots() -> int:
	var n := 0
	for i in _indices():
		if not (slots[i] as Dictionary).is_empty():
			n += 1
	return n


func is_empty() -> bool:
	return used_slots() == 0

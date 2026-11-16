class_name Inventory
extends RefCounted
## 背包数据模型：固定格数，物品按格堆叠
## 只管数据（增删查、堆叠合并），不碰界面；界面监听 changed 刷新

signal changed

var capacity: int = 20
var slots: Array = []      # 每格：{"id": String, "count": int} 或 {}（空）


func _init(cap: int = 20) -> void:
	capacity = cap
	slots.resize(capacity)
	for i in capacity:
		slots[i] = {}


## 放入物品，返回没放下的数量（0 = 全放进去了）
func add(id: String, n: int = 1) -> int:
	if n <= 0 or not ItemDB.has_item(id):
		return n
	var left := n
	# 先补已有同类堆叠
	for s in slots:
		if left <= 0:
			break
		if s.is_empty() or s["id"] != id:
			continue
		var room: int = ItemDB.MAX_STACK - int(s["count"])
		if room <= 0:
			continue
		var put: int = mini(room, left)
		s["count"] = int(s["count"]) + put
		left -= put
	# 再开新格
	for i in capacity:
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
	for i in capacity:
		if left <= 0:
			break
		var s: Dictionary = slots[i]
		if s.is_empty() or s["id"] != id:
			continue
		var take: int = mini(int(s["count"]), left)
		s["count"] = int(s["count"]) - take
		left -= take
		if int(s["count"]) <= 0:
			slots[i] = {}
	changed.emit()
	return true


func count_of(id: String) -> int:
	var c := 0
	for s in slots:
		if not s.is_empty() and s["id"] == id:
			c += int(s["count"])
	return c


func used_slots() -> int:
	var n := 0
	for s in slots:
		if not s.is_empty():
			n += 1
	return n


func is_empty() -> bool:
	return used_slots() == 0

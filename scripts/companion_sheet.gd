extends RefCounted
## 伙伴的「角色页数据套」：六维 / 等级 / 装备 / 武学 / 武道 / 熟练度 / 实战 / 天赋。
## 每套对应一个可入队伙伴（目前只有乐绾宁），初始数值照角色卡（companion_db），
## 之后在角色页里像主角一样加点/换装/装武学/点武道，改动只落在这套数据上、可存档。
##
## 注意：出战助战仍走 companion_db.make() 的固定战斗单位（用户 2026-12-14 定），
## 这里的数据只服务角色页展示与编辑，两处数值互不影响（编辑页时已向用户说明）。
##
## 数据类一律 preload 复用项目现成实现，不另写公式、不声明 class_name。

const ATTRIBUTES := preload("res://scripts/attributes.gd")
const LEVEL := preload("res://scripts/level.gd")
const EQUIPMENT := preload("res://scripts/equipment.gd")
const MARTIAL := preload("res://scripts/martial.gd")
const WUDAO := preload("res://scripts/wudao.gd")
const MASTERY := preload("res://scripts/weapon_mastery.gd")
const COMPANION_DB := preload("res://scripts/companion_db.gd")

## 角色卡写明的火系七节点（气力/刚力/神力/猛火/会心/暴击/灼热）各 1 级。
## 这些 id 与 wudao.gd 的 FIRE_NODES 一致；前端六门页据此直接进火派树。
const LN_WUDAO_NODES := ["刚力", "神力", "猛火", "气力", "会心", "暴击", "灼热"]

var attributes
var level
var equipment
var martial
var wudao
var mastery
var practice: int = 0
var talents: Array = []


func _init() -> void:
	attributes = ATTRIBUTES.new()
	level = LEVEL.new()
	equipment = EQUIPMENT.new()
	martial = MARTIAL.new()
	wudao = WUDAO.new()
	mastery = MASTERY.new()


## 按角色卡把这套数据灌成乐绾宁：六维 7/4/5/2/3/3、等级 10、火道七节点、
## 四件装备、五门武学（主内功金离火 + 外功青石拳）、三天赋、拳掌熟练 55。
func init_leining() -> void:
	for id in COMPANION_DB.LEINNING_SIX:
		attributes.values[String(id)] = int(COMPANION_DB.LEINNING_SIX[id])
	# 角色卡 §3 写明六维 24 点 = 建卡 15 + 升级 9，已经全部分配完（7/4/5/2/3/3）。
	# 2026-12-14 用户指出伙伴不该凭空多出可分配点：这里归零，六维照角色卡成形。
	# 编辑能力仍保留（装备/武学/武道可改、可存档），只是不再有自由点。
	attributes.points = 0
	level.level = 10
	level.exp = 0
	for it in COMPANION_DB.LEINNING_EQUIP:
		equipment.equip(String(it))
	for id in COMPANION_DB.LEINNING_MARTIALS:
		if not martial.learned.has(String(id)):
			martial.learned.append(String(id))
		martial.levels[String(id)] = 1
	# 主内功金离火、外功一青石拳（角色卡 §5）
	martial.equipped["main_internal"] = COMPANION_DB.LEINNING_MAIN_INTERNAL
	martial.equipped["skill1"] = COMPANION_DB.LEINNING_SKILL1
	wudao.path = "火"
	for id in LN_WUDAO_NODES:
		wudao.node_levels[String(id)] = 1
	wudao.points = 0
	mastery.set_value("fist", 55)
	practice = 0
	talents = COMPANION_DB.LEINNING_TALENTS.duplicate()


func to_dict() -> Dictionary:
	return {
		"attributes": attributes.to_dict(),
		"level": level.to_dict(),
		"equipment": equipment.to_dict(),
		"martial": martial.to_dict(),
		"wudao": wudao.to_dict(),
		"mastery": mastery.to_dict(),
		"practice": practice,
		"talents": talents.duplicate(),
	}


## 读档：缺字段回落到角色卡初值（老档没有伙伴数据时走 init_leining）。
## 装备读档会退回背包里放不下的件——伙伴没有独立背包，这里忽略退回值即可。
func from_dict(d: Dictionary) -> void:
	init_leining()
	if d.is_empty():
		return
	if d.has("attributes"):
		attributes.from_dict(d["attributes"])
	if d.has("level"):
		level.from_dict(d["level"])
	if d.has("equipment"):
		equipment.from_dict(d["equipment"])
	if d.has("martial"):
		martial.from_dict(d["martial"])
	if d.has("wudao"):
		wudao.from_dict(d["wudao"])
	if d.has("mastery"):
		mastery.from_dict(d["mastery"])
	practice = maxi(0, int(d.get("practice", 0)))
	var t: Array = d.get("talents", [])
	if not t.is_empty():
		talents = t.duplicate()

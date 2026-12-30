extends RefCounted
class_name PropKinds
## 原型「轻量分类」真源（2026-12-27）。
##
## 背景：游戏 main.gd 的 PROPS 与搭图编辑器的 DEFAULT_PROPS 都是平铺表，
## 所有视觉实体最终挂在同一个 Entities / Props 容器里；分类实际已经体现在
## 四种脚本类（IsoProp / Npc / WorldEnemy / PickupItem）与 block/interact/bg_wall
## 等散落字段上，但缺少一个显式的「行为类型」。
##
## 本文件只做一件事：给每个原型一个稳定的 kind，供导出、审计与后续功能按类处理。
## 不改动场景树、不改动 y-sort、不改动布局 JSON 的既有字段含义；
## 布局里的 kind 是可选字段，老布局没有也能按名字查表推断，完全向后兼容。
##
## 分类按「行为」而非「美术素材」划分，共 7 类：
##   building 建筑/墙体  · terrain 岩体/岩壁  · fence 围栏
##   resource 可采集资源 · fixture 摆设/功能设施 · portal 传送/出入口 · actor 活体敌人

const ORDER := [
	"building", "terrain", "fence", "resource", "fixture", "portal", "actor",
]

const LABELS := {
	"building": "建筑墙体",
	"terrain": "岩体岩壁",
	"fence": "围栏",
	"resource": "采集资源",
	"fixture": "摆设设施",
	"portal": "传送出口",
	"actor": "活体敌人",
}

## 72 个原型按行为显式归类；两个原型表（main / editor）共享这一份。
const GROUPS := {
	"building": [
		"民居墙体", "民居屋顶", "工坊民居", "新民居", "棚屋", "茅屋",
		"茅屋左墙", "茅屋右墙", "家园左木墙", "家园右木墙",
		"山贼茅屋", "山贼茅屋二", "山贼屋左墙", "山贼屋右墙",
		"茅屋·南", "茅屋·东", "小茅屋·南", "小茅屋·东",
	],
	"terrain": [
		"巨石", "碎石·岩",
		"岩柱·低", "岩柱·中", "岩柱·高",
		"岩壁·直u2", "岩壁·直v2", "岩壁·长u4", "岩壁·长v4",
		"岩壁·左转", "岩壁·右转", "岩壁·外凸", "岩壁·内凹",
		"岩壁·端帽", "岩壁·端帽低",
	],
	"fence": ["左篱笆", "右篱笆",
		"耕地栅栏·左上", "耕地栅栏·右上", "耕地栅栏·左下", "耕地栅栏·右下",
		"木围墙·左上", "木围墙·右上", "木围墙·左下", "木围墙·右下"],
	"resource": [
		"古树", "圆冠树", "高冠树一", "高冠树二",
		"阔冠树一", "阔冠树二", "阔冠树三", "矿脉", "草药丛",
	],
	"fixture": [
		"工作台", "篝火", "铁火盆", "吊锅篝火", "池塘", "桌子", "大陶缸", "石灯", "石灯·右",
		"包子", "储物箱", "茅屋木桌", "茅屋木椅", "粗木碎屑堆", "虎皮地毯", "山贼长桌",
	],
	"portal": [
		"后山入口牌", "回镇牌", "民居进门", "室内出门", "茅屋出门", "山贼屋出门",
		"山寨后山碑", "秘境出口牌", "山寨后山关底碑",
		"废弃矿洞碑", "码头货栈碑",
	],
	"actor": ["镇上野狗", "青蛇", "野狼", "山贼", "黑大风"],
}

## 有意重叠白名单：屋顶与墙体是同一栋建筑的两层；包子是摆在桌上的食物。
## 审计时对这两对不报重叠，其余重叠照常提示。
const OVERLAP_ALLOWED := [
	["民居墙体", "民居屋顶"],
	["包子", "桌子"],
]

static var _by_name: Dictionary = {}


static func _ensure() -> void:
	if not _by_name.is_empty():
		return
	for k in ORDER:
		for n in GROUPS.get(k, []):
			if _by_name.has(n):
				push_warning("[PropKinds] 原型重复归类：", n)
			_by_name[n] = k


## 传原型名 String 或原型字典 Dictionary，返回 kind；未登记返回空串。
static func kind_of(v: Variant) -> String:
	_ensure()
	if v is Dictionary:
		var k := String((v as Dictionary).get("kind", ""))
		if ORDER.has(k):
			return k
		return String(_by_name.get(String((v as Dictionary).get("name", "")), ""))
	if v is String:
		return String(_by_name.get(v, ""))
	return ""


static func label_of(kind: String) -> String:
	return String(LABELS.get(kind, "未分类"))


static func all_names() -> Array:
	_ensure()
	return _by_name.keys()


static func names_in(kind: String) -> Array:
	return GROUPS.get(kind, []).duplicate()


## 审计静态原型表：返回 {"unknown": [...], "dup": [...], "total": n}
static func check_prototype_names(names: Array) -> Dictionary:
	_ensure()
	var unknown: Array = []
	var seen: Dictionary = {}
	var dup: Array = []
	for v in names:
		var n := String(v)
		if not _by_name.has(n):
			unknown.append(n)
		if seen.has(n):
			dup.append(n)
		seen[n] = true
	return {"unknown": unknown, "dup": dup, "total": names.size()}


static func _overlap_allowed(a: String, b: String) -> bool:
	for pair in OVERLAP_ALLOWED:
		if (a == pair[0] and b == pair[1]) or (a == pair[1] and b == pair[0]):
			return true
	return false


## 审计一份布局的 props 数组（只读取，不修改）。
## 返回 {"counts": {}, "unknown": [...], "overlaps": [...], "oob": [...], "total": n}
static func audit_layout(props: Array, w: int = 0, h: int = 0) -> Dictionary:
	_ensure()
	var out := {"counts": {}, "unknown": [], "overlaps": [], "oob": [], "total": props.size()}
	var occ: Dictionary = {}
	for item in props:
		if not (item is Dictionary):
			continue
		var d := item as Dictionary
		var n := String(d.get("name", ""))
		var k := kind_of(d)
		if k.is_empty():
			out["unknown"].append(n)
		else:
			out["counts"][k] = int(out["counts"].get(k, 0)) + 1
		var x := int(d.get("x", 0))
		var y := int(d.get("y", 0))
		var fw := maxi(1, int(d.get("fw", 1)))
		var fh := maxi(1, int(d.get("fh", 1)))
		if w > 0 and h > 0 and (x >= w or y >= h or x - fw + 1 < 0 or y - fh + 1 < 0):
			out["oob"].append([n, x, y, fw, fh])
		for dx in fw:
			for dy in fh:
				var c := Vector2i(x - dx, y - dy)
				if occ.has(c):
					var prev: String = occ[c]
					if not _overlap_allowed(prev, n):
						out["overlaps"].append([[c.x, c.y], prev, n])
				else:
					occ[c] = n
	return out

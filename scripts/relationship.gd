extends RefCounted
## 人物好感度（关系页）：来源 `d:/像素小游戏/2026-11-11-10-44-33/qingshi/好感度系统.md`
## 与 `关系页面设计.md`（草案 v2，州→城镇→势力→人物）。
##
## 本期口径（用户 2026-11-30 拍板）：
##   - 数据层 + 页面一起做；关系树**只做青石镇**（王婶 / 陈婆婆 / 树下老者，普通居民档）。
##   - 势力声望与行囊底栏的「声望」是**两套独立数值**：本脚本只管人物好感，不碰势力声望。
##   - 发现机制（隐藏制）：未发现的人物完全不入列表；对话过才发现。
##   - 好感全局唯一（同一人物只有一份），范围 −100~+100，六档。
##   - 日常方式（送礼等）最多刷到 80（信赖满）；**80 以上（至交/情缘）只能靠剧情突破**。
##     故档位判定用 60..80=信赖、>80=至交（文档表格写「80~100 至交」，按 §3 的
##     「80 是信赖满、80 以上才是至交」解释，避免日常刷到 80 就显示至交）。
##   - 招募/拜师/折扣/情缘等玩法本期只给档位与接口，不接战斗或队伍。
##   - 不声明 class_name，由 main preload 注入（新 class_name 要刷全局类缓存，踩过坑）。

signal changed

const MIN := -100
const MAX := 100
const DAILY_CAP := 80          # 送礼/帮忙等日常途径的天花板（信赖满）
const OPENING := 0             # 开局陌生

## 稳定顺序：UI、自检、存档都按它遍历（Dictionary 顺序不可靠）。
## 以后加人物只改 ORDER + DEFS 两处。
const ORDER := ["wangshe", "chenpopo", "laozhe", "wufu", "leinning", "shifu", "chenDashan"]

## identity 是「阶段性文本」：下标 = 主线阶段，超出用最后一条。
## 树下老者按文档 §7：主线解锁后身份介绍会变动。
## likes 是喜好物品 id（取项目 item_db.gd 里真实存在的物品）。
## 旧表原件保留作备份/回滚（2026-12-14 迁 JSON）；运行时数据表是下面的 DEFS。
const LEGACY_DEFS := {
	"wangshe": {
		"name": "王婶", "org": "普通居民", "portrait": "res://assets/portraits/wangshe.png",
		"likes": ["baozi", "wine", "fine_wine"],
		"note": "包子铺掌柜，爱听镇上的闲话。",
		"identity": ["青石镇包子铺掌柜"],
	},
	"chenpopo": {
		"name": "陈婆婆", "org": "普通居民", "portrait": "res://assets/portraits/chenpopo.png",
		"likes": ["medicinal_wine", "qi_pill", "herb"],
		"note": "镇西头养老，腿脚不便，懂些药理。",
		"identity": ["青石镇医者，替人抓药看诊"],
	},
	"laozhe": {
		"name": "树下老者", "org": "普通居民", "portrait": "",
		"likes": ["dried_flower", "fine_wine", "bronze_mirror"],
		"note": "常在古树下坐着，说些没头没尾的话。",
		"identity": ["常坐古树下的老者", "隐居的武林故人（身份已明）"],
	},
	"wufu": {
		"name": "武夫", "org": "江湖武人", "portrait": "",
		"likes": ["medicinal_wine", "fine_wine", "dry_ration"],
		"note": "在镇南空地扎马步，见人就想切磋，下手点到为止。",
		"identity": ["青石镇的江湖武夫"],
	},
	# 乐绾宁（2026-12-13）：可邀请队友（乐绾宁.md 角色卡）。立绘/头像已就位。
	# 喜好按角色卡 §2「美食 / 酒 / 首饰」，取 item_db 里真实存在的物品：
	#   美食 = 包子(baozi)；酒 = 望禾酒(wine)/佳酿(fine_wine)；
	#   首饰 = 玉平安扣(jade_pendant)/安绳佩链(cord_pendant)。
	# identity 第二段 = 入队后身份（招募成功时 advance_identity 推进）。
	"leinning": {
		"name": "乐绾宁", "org": "江湖武人", "age": "十八", "portrait": "res://assets/portraits/leinning.png",
		"likes": ["baozi", "wine", "fine_wine", "jade_pendant", "cord_pendant"],
		"note": "寄居青石镇的双马尾女子，性子开朗、爱笑，出手利落。使拳掌，一身刚猛火功。",
		"identity": ["青石镇的江湖女子", "乐绾宁 · 同行的伙伴"],
	},
	# 老师傅（送礼面板上线后登记）：喜好按「认材料不认人」取三种矿石。
	"shifu": {
		"name": "老师傅", "org": "普通居民", "portrait": "res://assets/portraits/shifu.png",
		"likes": ["iron_ore", "copper_ore", "spirit_stone"],
		"note": "村东铁匠铺的老师傅，认材料不认人，最看不起花架子。",
		"identity": ["青石镇铁匠铺的老师傅"],
	},
}

## 六档：范围用「上界」表示，从低到高遍历，第一个满足 value <= 上界 的就是当前档。
## 注意 80 归入信赖（= 信赖满），>80 才是至交，理由见文件头。
const TIERS := [
	{"max": -60, "name": "仇敌", "color": Color("d9574a")},
	{"max": -20, "name": "厌恶", "color": Color("c48a5a")},
	{"max":  20, "name": "陌生", "color": Color("9a9280")},
	{"max":  60, "name": "友好", "color": Color("9fd18a")},
	{"max":  80, "name": "信赖", "color": Color("d8bb78")},
	{"max": 100, "name": "至交", "color": Color("e0a3c8")},
]

## 送礼增减：送对喜好大幅 +，送错小幅 +（文档 §4「送错 → 小幅 + 或 −」取小幅 +）。
const GIFT_LIKE := 12
const GIFT_MISS := 3

## 运行时人物表：从 data/npcs.json 加载，类首次加载即就绪；失败回退旧表。
const DEFS_PATH := "res://data/npcs.json"
static var DEFS: Dictionary = _load_defs()

static func _load_defs() -> Dictionary:
	var f := FileAccess.open(DEFS_PATH, FileAccess.READ)
	if f == null:
		push_warning("relationship: 打不开 %s，回退旧表（%d 条）" % [DEFS_PATH, LEGACY_DEFS.size()])
		return LEGACY_DEFS.duplicate(true)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY or (parsed as Dictionary).is_empty():
		push_warning("relationship: %s 解析失败/空表，回退旧表" % DEFS_PATH)
		return LEGACY_DEFS.duplicate(true)
	return parsed

## id -> {v: 好感, d: 是否已发现, s: 身份阶段, r: 信赖奖励已领位掩码}
## r 的每一位对应 data/npc_interact.json 里该人 perks 数组的下标，送礼跨档时由 main 领奖。
var _data: Dictionary = {}


func _init() -> void:
	reset()


func reset() -> void:
	_data.clear()
	for id in ORDER:
		_data[id] = {"v": OPENING, "d": false, "s": 0, "r": 0}
	changed.emit()


## ---------------- 查询 ----------------

func has_person(id: String) -> bool:
	return _data.has(id)


func value_of(id: String) -> int:
	if not _data.has(id):
		return OPENING
	return int(_data[id]["v"])


func is_discovered(id: String) -> bool:
	if not _data.has(id):
		return false
	return bool(_data[id]["d"])


func identity_stage(id: String) -> int:
	if not _data.has(id):
		return 0
	return int(_data[id]["s"])


func tier_of(value: int) -> String:
	return String(_tier(value)["name"])


func tier_color(value: int) -> Color:
	return _tier(value)["color"]


func _tier(value: int) -> Dictionary:
	for t in TIERS:
		if value <= int(t["max"]):
			return t
	return TIERS[TIERS.size() - 1]


func name_of(id: String) -> String:
	if not DEFS.has(id):
		return id
	return String(DEFS[id]["name"])


func org_of(id: String) -> String:
	if not DEFS.has(id):
		return "普通居民"
	return String(DEFS[id]["org"])


func portrait_of(id: String) -> String:
	if not DEFS.has(id):
		return ""
	return String(DEFS[id]["portrait"])


func likes_of(id: String) -> Array:
	if not DEFS.has(id):
		return []
	return DEFS[id]["likes"]


func note_of(id: String) -> String:
	if not DEFS.has(id):
		return ""
	return String(DEFS[id]["note"])


## 阶段性身份文本：阶段超出就取最后一条（树下老者主线解锁后身份会变）。
func identity_of(id: String) -> String:
	if not DEFS.has(id):
		return ""
	var arr: Array = DEFS[id]["identity"]
	if arr.is_empty():
		return ""
	var s := clampi(identity_stage(id), 0, arr.size() - 1)
	return String(arr[s])


func discovered_count() -> int:
	var n := 0
	for id in ORDER:
		if is_discovered(id):
			n += 1
	return n


func total_count() -> int:
	return ORDER.size()


## ---------------- 变更 ----------------

## 对话过即发现。重复发现不发信号。
func discover(id: String) -> bool:
	if not _data.has(id) or bool(_data[id]["d"]):
		return false
	_data[id]["d"] = true
	changed.emit()
	return true


## 身份阶段推进（主线解锁时由 main 调）；只接受更高的阶段。
func advance_identity(id: String, stage: int) -> bool:
	if not _data.has(id):
		return false
	var next := maxi(int(_data[id]["s"]), stage)
	if next == int(_data[id]["s"]):
		return false
	_data[id]["s"] = next
	changed.emit()
	return true


## 好感增减。story=true 才允许突破 DAILY_CAP（日常途径一律夹到 80）。
## 没变化不发信号，避免无谓刷新。
func add(id: String, delta: int, story: bool = false) -> int:
	if not _data.has(id):
		return 0
	var cap := MAX if story else DAILY_CAP
	var next := clampi(int(_data[id]["v"]) + delta, MIN, cap)
	var real := next - int(_data[id]["v"])
	if real == 0:
		return 0
	_data[id]["v"] = next
	changed.emit()
	return real


## 送礼：返回 {delta, liked, capped}。是否扣物品由 main/UI 负责，本层只算好感。
## 未发现的人不能送（列表里本就看不到，防止绕过 UI 调接口）。
func gift(id: String, item_id: String) -> Dictionary:
	var out := {"delta": 0, "liked": false, "capped": false}
	if not is_discovered(id):
		return out
	var liked: bool = likes_of(id).has(item_id)
	out["liked"] = liked
	var delta := GIFT_LIKE if liked else GIFT_MISS
	var before := value_of(id)
	out["delta"] = add(id, delta)
	out["capped"] = (not liked or before + delta > DAILY_CAP) and out["delta"] < delta
	return out


## 信赖奖励领取状态：第 idx 条 perks 是否已领（跨档时由 main 调 mark_reward 并给物品）。
func reward_claimed(id: String, idx: int) -> bool:
	if not _data.has(id) or idx < 0 or idx >= 32:
		return false
	return (int(_data[id]["r"]) & (1 << idx)) != 0


## 标记已领，返回 true 表示这次是真的新领（重复调用不再发奖励）。
func mark_reward(id: String, idx: int) -> bool:
	if reward_claimed(id, idx):
		return false
	if not _data.has(id) or idx < 0 or idx >= 32:
		return false
	_data[id]["r"] = int(_data[id]["r"]) | (1 << idx)
	changed.emit()
	return true


## ---------------- 存档 ----------------

func to_dict() -> Dictionary:
	var d: Dictionary = {}
	for id in ORDER:
		var e: Dictionary = _data[id]
		d[id] = {"v": int(e["v"]), "d": bool(e["d"]), "s": int(e["s"]), "r": int(e.get("r", 0))}
	return d


## 老档没有 relationship 字段 → 全员未发现、好感 0；缺失的键各自兜底。
func from_dict(d: Dictionary) -> void:
	_data.clear()
	for id in ORDER:
		var e: Dictionary = d.get(id, {})
		_data[id] = {
			"v": clampi(int(e.get("v", OPENING)), MIN, MAX),
			"d": bool(e.get("d", false)),
			"s": maxi(0, int(e.get("s", 0))),
			"r": maxi(0, int(e.get("r", 0))),
		}
	changed.emit()

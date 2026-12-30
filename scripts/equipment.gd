extends RefCounted
## 装备数据（真正的穿脱系统）：14 个槽位，每件物品穿在里面、不在背包格子里。
##
## 槽位状态是独立的 —— 和旧版"包里有=穿着"不同，草鞋/背篓只有穿在对应槽位才生效。
## 用 preload 注入、不声明 class_name（沿用 attributes.gd 的教训：新 class_name 要刷类缓存，
## 漏刷时 UI 脚本会静默退化）。
##
## 界面只持有本对象并读写槽位；背包增删和效果重算由 main 负责（见 main.gd 的
## _equip_item / _unequip_slot），免得两边状态不一致。

signal changed

## 槽位 id 顺序和 inventory_ui 的 EQUIP_SLOTS 一一对应：左 7 + 右 7。
## 「秘宝」是护身法器类（目前只有古铜镜能穿），放在最右一列末尾，让左右两列等高。
## 「配饰」×2 原来是「戒指」×2——项目里从没有戒指类道具，两格永远空；改成配饰后
## 能装的东西宽得多（挂件、玉佩、香囊这类），后续加新的配饰道具直接往 ITEM_SLOT 补一行。
const SLOT_IDS := [
	"head", "necklace", "inner", "outer", "waist", "pants", "shoes",
	"weapon", "offhand", "gloves", "acc1", "acc2", "bag", "relic",
]
const SLOT_LABELS := {
	"head": "头冠", "necklace": "项链", "inner": "内甲", "outer": "外甲",
	"waist": "腰间配饰", "pants": "裤子", "shoes": "鞋子",
	"weapon": "武器", "offhand": "副手", "gloves": "护手",
	"acc1": "配饰", "acc2": "配饰", "bag": "背包", "relic": "秘宝",
}

## 每件物品能穿到哪个槽位。覆盖 ItemMeta 里所有 equip 分类物品。
## 2026-11-27 修正：布钱袋 `coin_pouch` / 铜钱串 `coin_string` 从腰间配饰里摘掉 ——
## 它们本来就是"点开就得铜钱"的消耗品（item_stats 里只有 money/money_min），穿上没有任何效果，
## 却因为这张表被列进了「行囊装备」。用户看出来了：那不是装备。
## 「行囊装备」那栏的判据就是"有没有槽位映射"，所以摘掉就同时从列表消失、也穿不上。
## 槽位语义（用户 2026-11-25 订正）：
##   内甲 = 穿在衣服里面的内衬；外甲 = 外面的衣服/披挂（粗布上衣、蓑衣）；
##   副手 = 随手拿着用的照明/杂件（火折子、马灯），不是第二把刀 —— 匕首归武器。
const ITEM_SLOT := {
	"bamboo_hat": "head",
	"jade": "acc1", "jade_pendant": "acc2",
	"cord_pendant": "necklace", "blue_soft_armor": "inner",
	"cloth_shirt": "outer",
	"straw_cape": "outer",
	"cloth_pants": "pants",
	"straw_shoes": "shoes",
	"wooden_sword": "weapon", "woodcutter_knife": "weapon",
	"oil_paper_umbrella": "weapon", "folding_fan": "weapon",
	"dagger": "weapon",
	# 毛笔：2026-11-26 用户定为武器（判官笔那一路），复用原 writing_brush 的 id。
	"writing_brush": "weapon",
	# 副手：随身照路/护身的杂件。火折子吹一口就着，马灯能提在手上走夜路；
	# 以后加盾牌也挂这里 —— 行囊「装备 → 副手」小分类正好等于这张副手清单（自检会核对两边）。
	"firestarter": "offhand", "oil_lamp": "offhand",
	"cloth_gloves": "gloves", "wooden_gloves": "gloves",
	# 竹编筐（2026-11-27 用户定）：正式当"背包装备"，和背篓/储物袋同槽三选一。
	# 数值给 bag +6、品质凡品（用户同日改的）—— 和背篓同档，是 16 文储物袋（+12）的低配版。
	"basket": "bag", "bamboo_basket": "bag",
	# 劣质储物袋（2026-11-27）：和背篓争同一个背包槽，穿上只按一件算容量
	"pouch_space": "bag",
	# 秘宝：护身法器。铜镜照影镇宅，是青石镇里最像"镇物"的旧物。
	# 古铜镜 2026-11-27 起直接可穿（用户定：做成秘宝，免伤 3% / 状态抗性 5%）。
	"bronze_mirror": "relic",
	# 古纹三足铜熏（2026-12-09《物品总表》§1.6）：同样归秘宝槽
	"bronze_censer": "relic",
	# good7 批（good7，2026-12-02）：山贼身上扒下来的衣裤；长鞭是牛皮软兵，走武器槽；
	# 白玉玉牌是素面玉件，和"玉""玉平安扣"同抢两个配饰槽。
	"bandit_coat": "outer", "bandit_pants": "pants",
	"long_whip": "weapon", "white_jade": "acc1",
	# good8 批（2026-12-06）：山贼刀/木弓走武器槽，铁拳套走护手槽
	# 2026-12-17 用户改：铁制拳套从护手改成武器（护手类别本身保留，给布/木手套）。
	"bandit_cleaver": "weapon", "wooden_bow": "weapon", "iron_gloves": "weapon",
	# 普通葫芦（2026-12-09 §1.4）：文档归「腰间配饰」，waist 槽此前一直空着，正好给它。
	"gourd": "waist",
	# good9 批（2026-12-11）：捕兽叉走武器槽（长兵），兽皮外衣走外甲槽。
	"beast_fork": "weapon", "hide_coat": "outer",
	# 2026-12-23 漕帮线（漕帮打手/船手共用）：短褂外甲、绑腿裤子、腰带腰饰、短刀/短棍武器。
	"cloth_short_coat": "outer", "cloth_leg_wraps": "pants",
	"cloth_waist_belt": "waist",
	"fen_shui_dagger": "weapon", "boat_oar_staff": "weapon",
	# 2026-12-23 采石场把头·石大夯：皮坎肩外甲、皮裤裤子、厚皮手套护手、开山铁锤武器、小凿子副手。
	"tanned_leather_vest": "outer", "tanned_leather_pants": "pants",
	"thick_leather_gloves": "gloves", "iron_sledgehammer": "weapon",
	"small_chisel": "offhand",
	# 2026-12-23 漕帮舵主·沈观澜：青灰内甲、缆绳护肩外甲、水蟒护腕、竹编斗笠（复用）、分水连鞘刀。
	"qinghui_sailor_robe": "inner", "cable_shoulder_guard": "outer",
	"watersnake_bracer": "gloves", "fenshui_sheathed_blade": "weapon",
}

var slots := {}   # {slot_id: item_id}，空槽存 ""


# ---------------- 穿戴门槛（《属性关联表》§9.1 / 《装备数值表》§5）----------------
const QUALITY_DB := preload("res://scripts/quality_db.gd")

## 武器 id → 兵器熟练度类别。§9.1 的武器门槛要按类型查（刀/枪/棍看力量，
## 剑/弓/软兵/音律/短兵看敏捷），战斗里的「命中 +0.2 熟练度」也按这把武器的类别记。
## 新增武器记得补一行，否则门槛会按敏捷算、熟练度也不涨。
const WEAPON_MASTERY := {
	"wooden_sword": "sword", "dagger": "short", "woodcutter_knife": "blade",
	"oil_paper_umbrella": "short", "writing_brush": "short", "folding_fan": "short",
	"long_whip": "soft", "bandit_cleaver": "blade", "wooden_bow": "bow",
	"beast_fork": "long",   # 捕兽叉是长兵（力量系，good9 批）
	"iron_gloves": "fist",  # 2026-12-17：铁制拳套升为武器，按拳掌类（熟练度/门槛都算拳掌）
	"fen_shui_dagger": "short", "boat_oar_staff": "long",  # 2026-12-23 漕帮短兵/长兵
	"iron_sledgehammer": "long",   # 2026-12-23 石大夯开山铁锤走长兵
	"fenshui_sheathed_blade": "blade",  # 2026-12-23 沈观澜分水连鞘刀走刀法
}
## 力量系武器：刀 / 枪 / 棍；其余武器类型一律按敏捷。
const STR_MASTERY := ["blade", "long"]

const TIER_ORDER := ["white", "green", "blue", "purple", "orange", "red", "gold"]
## 优/珍/极/绝/神 的六维门槛（凡、良为 0 = 无要求）。
const REQ_SIX := [0, 0, 8, 12, 16, 20, 24]
## 武器的兵器熟练度门槛（双门槛之一）。
const REQ_MASTERY := [0, 0, 20, 40, 60, 80, 100]


## 武器 → 兵器熟练度类别（非武器返回空串）。
static func mastery_of(item_id: String) -> String:
	return String(WEAPON_MASTERY.get(item_id, ""))


## 这件装备的穿戴要求：{} = 无要求；否则
## {stat, label, value, mastery, mastery_value}（mastery 只有武器才有）。
## 凡品/良品人人可穿；优品起 武器看力量/敏捷 + 熟练度、外甲看体质、秘宝看定力，
## 其余槽位（副手/护手/内甲/裤子/头冠/鞋子/首饰/背包）不设门槛。
func requirement_of(item_id: String) -> Dictionary:
	var s := slot_of(item_id)
	if s.is_empty():
		return {}
	var tier := TIER_ORDER.find(QUALITY_DB.tier_of(item_id))
	if tier < 2:
		return {}
	var req := {"value": int(REQ_SIX[tier])}
	match s:
		"weapon":
			var m := mastery_of(item_id)
			var str_based := STR_MASTERY.has(m)
			req["stat"] = "strength" if str_based else "agility"
			req["label"] = "力量" if str_based else "敏捷"
			req["mastery"] = m
			req["mastery_value"] = int(REQ_MASTERY[tier])
		"outer":
			req["stat"] = "constitution"
			req["label"] = "体质"
		"relic":
			req["stat"] = "will"
			req["label"] = "定力"
		_:
			return {}
	return req

func _init() -> void:
	reset()


func reset() -> void:
	slots.clear()
	for s in SLOT_IDS:
		slots[s] = ""


func slot_of(item_id: String) -> String:
	return String(ITEM_SLOT.get(item_id, ""))


func item_at(slot_id: String) -> String:
	return String(slots.get(slot_id, ""))


## 穿上一件：返回它占的槽位 id；物品不在可穿表里返回空串。
func equip(item_id: String) -> String:
	var s := slot_of(item_id)
	if s.is_empty():
		return ""
	slots[s] = item_id
	changed.emit()
	return s


## 卸下某槽：返回卸下的 item_id；空槽返回空串。
func unequip(slot_id: String) -> String:
	var id := item_at(slot_id)
	if id.is_empty():
		return ""
	slots[slot_id] = ""
	changed.emit()
	return id


## 某件物品是否已穿在身上（按 id 找，不按槽）。
func has_equipped(item_id: String) -> bool:
	for s in SLOT_IDS:
		if item_at(s) == item_id:
			return true
	return false


func to_dict() -> Dictionary:
	var d := {}
	for s in SLOT_IDS:
		var id := item_at(s)
		if not id.is_empty():
			d[s] = id
	return d


## 读档：只接受合法槽位 + 可穿物品，脏数据跳过，避免坏档把界面整崩。
## 返回"没能归位的物品 id 列表"，由调用方退回背包 —— 槽位语义改过之后
## （粗布上衣 内甲→外甲、匕首 副手→武器、副手改放火折子/马灯），老档里放错槽的件
## 不能凭空消失：能挪到新槽就挪，挪不了（新槽已占）就交回去。
## 老存档若还带着 ring1/ring2 键（戒指时代），值必然是空串——项目从没有能穿进戒指槽的
## 道具，slot_of 从来返回不到这两个 id，所以直接跳过即可，不需要写迁移代码。
func from_dict(d: Dictionary) -> Array:
	reset()
	var returned := []
	for s in SLOT_IDS:
		if not d.has(s):
			continue
		var id := String(d[s])
		if id.is_empty():
			continue
		var want := slot_of(id)
		if want == s:
			slots[s] = id
		elif not want.is_empty() and item_at(want).is_empty():
			slots[want] = id          # 语义调整过：自动挪到新槽，玩家仍然穿着
		else:
			returned.append(id)       # 挪不过去（新槽已被占 / 物品已不可穿）→ 退回背包
	return returned

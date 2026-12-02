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
}

var slots := {}   # {slot_id: item_id}，空槽存 ""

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

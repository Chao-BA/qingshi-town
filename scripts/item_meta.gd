extends RefCounted
class_name ItemMeta

## 物品分类的**唯一来源**：行囊（inventory_ui.gd）和图鉴（codex_ui.gd）都引用这里。
## 以前这张表写在 inventory_ui.gd 里，图鉴要再抄一份，迟早两边漂移。

## 六个大分类。「任务」不再单独占一个页签（用户 2026-11-25 定），
## 而是降级成「其他」下面的小分类 —— 页签一多，分类栏就挤成一条。
## 原来的「特殊」小类就是"副手候选"，2026-11-26 副手独立成「装备→副手」后已撤掉。
const CATEGORIES := [
	{"id": "equip", "label": "装备"},
	{"id": "book", "label": "秘籍"},
	{"id": "consum", "label": "消耗品"},
	{"id": "material", "label": "材料"},
	{"id": "map", "label": "地图"},
	{"id": "other", "label": "其他"},
]

const CATEGORY_OF := {
	"straw_shoes": "equip", "basket": "equip",
	# 劣质储物袋 2026-11-27：占背包槽扩容量，和背篓同一类（装备→佩饰）
	"pouch_space": "equip",
	"wooden_sword": "equip", "wooden_gloves": "equip", "dagger": "equip", "jade": "equip",
	"cloth_shirt": "equip", "cloth_pants": "equip",
	"bamboo_hat": "equip", "straw_cape": "equip", "woodcutter_knife": "equip",
	"oil_paper_umbrella": "equip",
	"manual": "book", "external_manual": "book", "internal_manual": "book",
	"map": "map",
	"baozi": "other", "dry_ration": "consum", "healing_salve": "consum",
	# 2026-11-27 用户定：紫薯/胡萝卜/土豆/止血草算材料（食材/药材），不再放消耗品。
	"purple_yam": "material", "carrot": "material", "potato": "material", "herb": "material",
	"water_flask": "consum",
	"qi_pill": "consum", "medicinal_wine": "consum", "wine": "consum",
	# 2026-11-27 用户定：灵芝、老山参也算材料（药材），不再放消耗品。
	# 两件都只有 harvest+sell、没有食用/药用效果，本来就是"挖来卖钱"的山货。
	"wild_veg": "material", "lingzhi": "material", "ginseng": "material", "firewood": "material", "mushroom": "material",
	# 木材：伐木小游戏的产出（2026-12-01），和柴火同属材料·木材
	"wood": "material",
	"stone_piece": "material", "rope": "material", "dead_branch": "material", "poison_mushroom": "material",
	"animal_hide": "material", "honeycomb": "material", "chestnut": "material", "bird_egg": "material",
	"bamboo_tube": "material",
	# 副手（火折子、马灯、将来的盾牌）：能穿进 offhand 的随身照明/护身杂件。
	# 2026-11-26 用户要求从「其他→特殊」挪到「装备→副手」—— 它本来就是身上的一格。
	# 和 equipment.gd 的 ITEM_SLOT 一一对应，自检会核对两边。
	"firestarter": "equip", "oil_lamp": "equip",
	# 钱银 / 钥匙 / 小玩意：贴身但穿不上身，归「其他」大类。
	"copper_coin": "other", "gold_ingot": "other", "silver": "other",
	"windmill": "other", "iron_key": "other",
	# 药方归消耗品里的「配方」小类（它是一张能照着抓药的方子，不是杂物）
	"prescription": "consum",
	# 任务物品也降级成「其他 → 任务」小类
	"old_letter": "other",
	"bundle": "other", "bowl": "other",
	# 第四批（豆包出图，16 件）
	"jade_pendant": "equip", "cloth_gloves": "equip", "folding_fan": "equip",
	"yellow_scroll": "book",
	# 布钱袋 / 铜钱串能穿进腰饰槽，但**刻意留在消耗品**（用户 2026-11-25 定）：
	# 它们是能卖能用的货物，不是身上装备。分类按"这是什么"走，不按"能不能穿"走；
	# 唯一的例外是副手（火折子/马灯），它们除了"提在手上"没别的用途，所以归装备。
	"fine_wine": "consum", "coin_pouch": "consum", "coin_string": "consum",
	"dried_flower": "material",
	# 毛笔 2026-11-26 从「其他→杂物」挪到「装备→武器」：它当判官笔使，能穿 weapon 槽。
	"writing_brush": "equip",
	"gourd": "other",
	"bronze_censer": "other", "stone_mortar": "other",
	"bronze_lock": "other",
	# 竹编筐 2026-11-27 用户定：升格为"背包装备"（bag +6），归装备 → 佩饰，
	# 和背篓/劣质储物袋一样占 bag 槽。分类必须跟着挪，否则"能穿的东西躺在杂物页"。
	"bamboo_basket": "equip",
	# 古铜镜 2026-11-27 用户定：直接做成秘宝（良品·中不变），不再走待鉴定流程。
	"bronze_mirror": "equip",
	"blue_soft_armor": "equip", "cord_pendant": "equip",
}

const CATEGORY_COLOR := {
	"equip": Color("8ce06a"), "book": Color("b9a7d8"),
	"consum": Color("e8d79a"), "material": Color("c7c8c2"),
	"map": Color("9fc4d8"), "other": Color("9a9280"),
}

## 子分类：大分类下面那排小标签（参考大侠立志传物品页）。
## 分法由用户 2026-11-25 定稿，2026-11-26 按用户要求把「副手」从「其他→特殊」提到
## 「装备」下面单独成一类 —— 副手本来就是穿在身上的槽位，跟武器并列才找得到：
##   装备  → 武器 / 副手 / 衣甲 / 佩饰 / 秘宝
##   秘籍  → 内功 / 拳掌 / 轻功 / 剑法 / 刀法 / 长兵 / 短兵 / 软兵 / 弓法 / 音律
##   消耗品 → 消耗 / 药物 / 宝箱 / 配方 / 其他
##   材料  → 食材 / 肉食 / 水产 / 药材 / 矿石 / 木材
##   地图  → 地图 / 藏宝图
##   其他  → 任务 / 珍品 / 其他
## 允许某小类当前没有物品（宝箱、水产、藏宝图都是给以后的玩法留的位），
## 但**不允许有物品没有归属** —— 自检会核对。
## 「全部」由界面自己补，不写进这张表，免得每类都抄一遍。
const SUBGROUPS := {
	"equip": [
		{"id": "weapon", "label": "武器"},
		{"id": "offhand", "label": "副手"},
		{"id": "armor", "label": "衣甲"},
		{"id": "accessory", "label": "佩饰"},
		{"id": "relic", "label": "秘宝"},
	],
	"book": [
		{"id": "internal", "label": "内功"},
		{"id": "palm", "label": "拳掌"},
		# 轻功是 2026-11-26 用户定：踏草步这类"身法/步法"的秘籍既不是内功也不是拳脚，
		# 单列一格才放得进去（原来只能硬塞进内功）。
		{"id": "lightfoot", "label": "轻功"},
		{"id": "sword", "label": "剑法"},
		{"id": "blade", "label": "刀法"},
		{"id": "polearm", "label": "长兵"},
		{"id": "short", "label": "短兵"},
		{"id": "soft", "label": "软兵"},
		{"id": "bow", "label": "弓法"},
		{"id": "music", "label": "音律"},
	],
	"consum": [
		{"id": "use", "label": "消耗"},
		{"id": "medicine", "label": "药物"},
		{"id": "chest", "label": "宝箱"},
		{"id": "recipe", "label": "配方"},
		{"id": "misc", "label": "其他"},
	],
	"material": [
		{"id": "food", "label": "食材"},
		{"id": "meat", "label": "肉食"},
		{"id": "fish", "label": "水产"},
		{"id": "herb", "label": "药材"},
		{"id": "ore", "label": "矿石"},
		{"id": "wood", "label": "木材"},
	],
	"map": [
		{"id": "region", "label": "地图"},
		{"id": "treasure", "label": "藏宝图"},
	],
	"other": [
		{"id": "quest", "label": "任务"},
		{"id": "treasure", "label": "珍品"},
		{"id": "misc", "label": "其他"},
	],
}

## 物品 → 子分类。装备类**按穿在哪个槽归并**（和 equipment.gd 的 ITEM_SLOT 对应），
## 秘籍类按武功门类归。未列出的物品 sub_of() 返回空串，只在「全部」里出现；
## 自检会拦"某分类定义了子类、却有物品没登记"的情况，漏登记会直接报错。
const SUB_OF := {
	# ---- 装备（武器 / 副手 / 衣甲 / 佩饰 / 秘宝）----
	"wooden_sword": "weapon", "dagger": "weapon", "woodcutter_knife": "weapon",
	"folding_fan": "weapon", "oil_paper_umbrella": "weapon",
	# 毛笔当判官笔使（2026-11-26 用户定：把原有的 writing_brush 直接改成武器，
	# 不另建新 id）。所以它从「其他→杂物」搬到「装备→武器」。
	"writing_brush": "weapon",
	# 副手槽：照明/护身杂件，跟"第二把刀"无关（匕首仍归武器）
	"firestarter": "offhand", "oil_lamp": "offhand",
	"bamboo_hat": "armor", "cloth_shirt": "armor", "straw_cape": "armor",
	"blue_soft_armor": "armor",
	"cloth_pants": "armor", "straw_shoes": "armor",
	"cloth_gloves": "armor", "wooden_gloves": "armor",
	"jade": "accessory", "jade_pendant": "accessory", "cord_pendant": "accessory",
	# 背篓穿在"背囊"槽，没有「杂物」小类了，归佩饰（随身挂带类）
	"basket": "accessory",
	# 劣质储物袋同样穿背包槽，归佩饰（和背篓二选一）
	"pouch_space": "accessory",
	# 竹编筐 2026-11-27 从「其他→杂物」挪来：正式当背包装备（bag +6），三个容器同槽三选一
	"bamboo_basket": "accessory",
	# 古铜镜：护身法器，穿秘宝槽（2026-11-27 起直接可穿）
	"bronze_mirror": "relic",

	# ---- 秘籍（内功 + 轻功 + 七门武功）----
	"manual": "internal",
	"external_manual": "palm",
	# 踏草步是身法，2026-11-26 起单归「轻功」（原来是硬塞在内功里的）
	"internal_manual": "lightfoot",
	"yellow_scroll": "sword",
	# ---- 消耗品（消耗 / 药物 / 宝箱 / 配方 / 其他）----
	"dry_ration": "use",
	"water_flask": "use", "wine": "use", "medicinal_wine": "use", "fine_wine": "use",
	"healing_salve": "medicine", "qi_pill": "medicine",
	"prescription": "recipe",
	# 钱袋 / 钱串是能卖能用的货物，既不是吃的也不是药，"其他"兜底
	"coin_pouch": "misc", "coin_string": "misc",
	# ---- 材料（食材 / 肉食 / 水产 / 药材 / 矿石 / 木材）----
	"wild_veg": "food", "mushroom": "food", "chestnut": "food",
	"purple_yam": "food", "carrot": "food", "potato": "food",
	"animal_hide": "meat", "bird_egg": "meat", "honeycomb": "meat",
	"poison_mushroom": "herb", "dried_flower": "herb", "herb": "herb",
	# 灵芝 / 老山参 2026-11-27 从「消耗品→药物」挪来，归药材
	"lingzhi": "herb", "ginseng": "herb",
	"stone_piece": "ore",
	"firewood": "wood", "dead_branch": "wood", "bamboo_tube": "wood", "rope": "wood",
	"wood": "wood",
	# ---- 地图（地图 / 藏宝图）----
	"map": "region",
	# ---- 其他（任务 / 珍品 / 其他）----
	"baozi": "quest", "old_letter": "quest",
	"gold_ingot": "treasure", "silver": "treasure", "bronze_censer": "treasure",
	"copper_coin": "misc", "windmill": "misc", "iron_key": "misc", "bundle": "misc",
	"bowl": "misc", "gourd": "misc",
	"stone_mortar": "misc", "bronze_lock": "misc",
}


static func category_of(id: String) -> String:
	return String(CATEGORY_OF.get(id, "other"))


## 某个大分类下的子分类（不含「全部」）。
static func subgroups_of(cat: String) -> Array:
	return SUBGROUPS.get(cat, []) as Array


## 某件物品属于哪个子分类；空串 = 不归任何子类（只在「全部」里出现）。
static func sub_of(id: String) -> String:
	return String(SUB_OF.get(id, ""))


## 子分类名（"weapon" → "武器"），用于状态条反馈。
static func sub_label_of(cat: String, sub: String) -> String:
	if sub == "all":
		return "全部"
	for d in subgroups_of(cat):
		if String((d as Dictionary).get("id", "")) == sub:
			return String((d as Dictionary).get("label", sub))
	return sub


static func label_of(cat: String) -> String:
	for c in CATEGORIES:
		if String((c as Dictionary).get("id", "")) == cat:
			return String((c as Dictionary).get("label", cat))
	return cat


## 图鉴排序：先按分类顺序，同类的 id 按物品表里的先后。
static func ordered_ids(ids: Array) -> Array:
	var out: Array = []
	for c in CATEGORIES:
		var cat := String((c as Dictionary).get("id", ""))
		for id in ids:
			if category_of(String(id)) == cat:
				out.append(String(id))
	return out

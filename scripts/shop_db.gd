extends RefCounted
## 商店货单：按商人分化（《NPC设定.md》§1~§4 + 《金钱时间心情.md》§1 商店表）。
##
## 2026-12-10 用户定：**严格按文档分化，村子不卖的成品等城市商人**。
## 之前全服共用一张 `SHOP_STOCK`，王婶、陈婆婆、老师傅谁开口都是同一批货 ——
## 铁匠张嘴卖包子、医馆卖木剑，货单也一路膨胀到 46 件。
##
## 现在的口径（文档原文）：
##   · 王婶 · 杂货铺：食材、饮品、日用、杂物、简单道具（不卖装备/秘籍/马灯）
##   · 陈婆婆 · 医馆：丹药、药材、制药工具
##   · 老师傅 · 铁匠铺：矿石、燃料、柄材（不卖成品装备）
##   · 收购：**也是分家的**（2026-12-10 用户定，原「三家共用一张白名单」作废）——
##     王婶只收食材 + 即食饮品；陈婆婆只收药材（不收成丹）；老师傅只收矿石。
##     其它东西（装备 / 秘籍 / 木材 / 皮毛 / 符箓 / 任务品）村子没人收，等城市商人 / 陈大山。
##   · 营业：白天开门、夜晚关门（§1），由 main 的 _open_shop_ui 统一拦。
##
## 村子「本不该卖」的成品放 `CITY_PENDING`：它们是城市商人/拍卖会的货，
## 城市商店还没做（《NPC设定.md》§8 占位）。这份名单是**已知缺口登记**，
## 不是货单 —— shop-test 会验它和三家货单不重叠。

# ---------------- 王婶 · 杂货铺 ----------------
## 文档 §2.1 食材/饮品 9 件 + §2.2 日用杂物 6 件 + §2.3 简单道具 5 件。
## 毒蘑菇只卖不收（sell=0），粗瓷碗/风车/古铜锁/背篓/竹编筐/储物袋/地图 也是只卖不收。
const LEGACY_WANGSHE_STOCK := [
	# §2.1 食材 / 饮品
	"purple_yam", "carrot", "potato", "dried_flower", "poison_mushroom",
	"dry_ration", "water_flask", "baozi", "wine", "fine_wine",
	# §2.2 日用 / 杂物
	"rope", "dead_branch", "bamboo_tube", "bowl", "windmill", "bronze_lock",
	# §2.3 简单道具（照明 / 背包 / 地图）
	"firestarter", "basket", "bamboo_basket", "pouch_space", "map",
	# 2026-12-25 捕鱼线：四档鱼竿（品质决定可钓鱼品阶上限，不耗饵）
	"fishing_rod", "fishing_rod_green", "fishing_rod_blue", "fishing_rod_purple",
]

# ---------------- 陈婆婆 · 医馆 ----------------
## 文档 §3.1 丹药 5 件里 `exp_pill`（普通突破丹）物品库还没建，实际只有 4 件；
## §3.2 药材 4 件；§3.3 工具 1 件（石臼与杵）。
const LEGACY_CHENPOPO_STOCK := [
	"healing_salve", "qi_pill", "medicinal_wine", "breakthrough_pill",
	"herb", "dandelion", "qingsui_grass", "fangfeng_grass",
	# 炼丹小游戏（2026-12-16）：两张丹方 + 石臼与杵（玄炁鼎不卖，来自后山秘境）
	"prescription", "qi_pill_formula", "stone_mortar",
]

# ---------------- 老师傅 · 铁匠铺 ----------------
## 文档 §4.1 材料 9 件。枯树枝王婶也卖（§2.2 备注「铁匠也卖」），两边都在。
const LEGACY_SHIFU_STOCK := [
	"stone_piece", "raw_stone", "brick", "whetstone",
	"iron_ore", "copper_ore",
	"firewood", "wood", "dead_branch",
	# 木剑配方（2026-12-13 用户定「配方放在交易里买」）：买的是配方道具，用掉才永久学会。
	# glove_recipe 仍走活计奖励，不入货架。
	"sword_recipe",
]

## 村子不卖、等城市商人的成品（《NPC设定.md》§8 / 《物品总表.md》读表说明）。
## 这里只登记，不做货架；城市商店上线时把这几组搬过去即可。
##   · 装备：村里靠「锻造小游戏」自己做，城市才卖成品（§1「村子不卖成品装备」）
##   · 秘籍：四本新手武学走任务/探索，铺子一律不卖（§2.3 尾注）
##   · 符箓/暗器/洗练石：城市铺子的货（《金钱时间心情.md》§1 城市商人 / 拍卖会）
##   · 金元宝/碎银：城市货币，村里只流通铜钱
const LEGACY_CITY_PENDING := [
	# 成品装备（鞋 / 武器 / 衣裤 / 护手 / 配饰）
	"straw_shoes", "wooden_sword", "dagger", "wooden_gloves",
	"cloth_shirt", "cloth_pants", "iron_gloves", "cloth_gloves",
	"bandit_cleaver", "wooden_bow", "writing_brush",
	"jade", "gourd",
	# 容器 / 宝箱 / 货币
	"wine_barrel", "bundle", "coin_pouch", "coin_string",
	"gold_ingot", "silver",
	# 秘籍（任务 / 探索获得）
	"manual", "external_manual", "internal_manual",
	# 暗器 / 符箓 / 洗练石
	"flying_dagger", "poison_needle",
	"bind_talisman", "fire_talisman", "thunder_talisman", "vine_talisman",
	"refine_stone",
]

# ---------------- 收购白名单（2026-12-10 用户定：谁收谁的） ----------------
## 只放**能收**的东西；卖价 0 的（毒蘑菇等）本来就不在列。
## 卖侧界面只列本店白名单 ∩ 背包里有货，别家的一件都不出现。

## 王婶：材料·食材 6 件 + 消耗品里「能入口的」5 件（干粮 / 水壶 / 三种酒）。
## 刻意**不收**：符纸 / 飞刀 / 毒针 / 洗练石（战斗品）、木材（她卖但不回收）、皮毛（等陈大山）。
const LEGACY_WANGSHE_BUYS := [
	"wild_veg", "mushroom", "chestnut", "purple_yam", "carrot", "potato",
	"dry_ration", "water_flask", "baozi", "wine", "fine_wine", "medicinal_wine",
	"veg_soup", "yam_cake", "wolf_stew", "honey_snake",
	# 2026-12-25 捕鱼线：四种河鱼（材料·水产）+ 两道鱼菜
	"crucian_carp", "grass_carp", "yellow_catfish", "silver_bream",
	"fish_soup", "braised_fish",
]

## 陈婆婆：材料·药材 7 件。**不收成丹**（用户 2026-12-10 定：卖药可以，退药不行）。
const LEGACY_CHENPOPO_BUYS := [
	"dandelion", "qingsui_grass", "fangfeng_grass", "herb",
	"dried_flower", "lingzhi", "ginseng",
]

## 老师傅：材料·矿石 7 件。**不收木材**（用户 2026-12-10 定），柴火/木料只卖不收。
const LEGACY_SHIFU_BUYS := [
	"stone_piece", "raw_stone", "brick", "whetstone",
	"iron_ore", "copper_ore", "spirit_stone",
]

## 陈大山（2026-12-15 烹饪线）：猎货摊，卖山货（NPC设定 §5.1 蜂巢/鸟蛋/兽皮/狼皮/狼牙/狼骨）
## + 4 张菜谱（烹饪小游戏 §3）；收肉食/皮毛牙骨。
const LEGACY_CHENDASHAN_STOCK := [
	"honeycomb", "bird_egg", "animal_hide", "gray_wolf_pelt", "wolf_fang", "wolf_bone",
	"recipe_veg_soup", "recipe_yam_cake", "recipe_wolf_stew", "recipe_honey_snake",
]
const LEGACY_CHENDASHAN_BUYS := [
	"wolf_meat", "snake_meat", "bird_egg", "honeycomb",
	"animal_hide", "gray_wolf_pelt", "wolf_fang", "wolf_bone", "snake_fang",
]

const LEGACY_SHOPS := {
	"wangshe": {
		"name": "王婶",
		"title": "王婶的杂货铺",
		"greet": "王婶：看上什么了？吃食、山货我都收。",
		"sell_head": "— 卖 · 食材与吃食 —",
		"stock": LEGACY_WANGSHE_STOCK,
		"buys": LEGACY_WANGSHE_BUYS,
	},
	"chenpopo": {
		"name": "陈婆婆",
		"title": "陈婆婆的医馆",
		"greet": "陈婆婆：抓药，还是卖药？药材我收，成丹不收。",
		"sell_head": "— 卖 · 药材 —",
		"stock": LEGACY_CHENPOPO_STOCK,
		"buys": LEGACY_CHENPOPO_BUYS,
	},
	"shifu": {
		"name": "老师傅",
		"title": "老师傅的铁匠铺",
		"greet": "老师傅：要料就直说，别磨蹭。矿石收，木头别往这儿搬。",
		"sell_head": "— 卖 · 矿石 —",
		"stock": LEGACY_SHIFU_STOCK,
		"buys": LEGACY_SHIFU_BUYS,
	},
	"chenDashan": {
		"name": "陈大山",
		"title": "陈大山的猎货摊",
		"greet": "陈大山：想要啥？肉食山货我收，菜谱也只此一家。",
		"sell_head": "— 卖 · 山货与菜谱 —",
		"stock": LEGACY_CHENDASHAN_STOCK,
		"buys": LEGACY_CHENDASHAN_BUYS,
	},
}

## NPC id → 店铺 id。四个店主各对应自己那家（id 同名，先留映射免得以后改）。
const NPC_OF_SHOP_LEGACY := {"wangshe": "wangshe", "chenpopo": "chenpopo", "shifu": "shifu", "chenDashan": "chenDashan"}

## 商店数据：从 data/shops.json 整体加载，失败回退 LEGACY_*。
## 原 SHOPS 是 const 且引用各 stock/buys const（const 不能引用 var），故整体拆包：
## 9 张表各自暴露为 static var，SHOPS 内的 stock/buys 用 JSON 里的快照数组，不再互相引用。
## 外部以 SHOP_DB.CITY_PENDING / SHOP_DB.SHOPS 直接访问，名字保持不变。
const JSON_TABLE_LOADER := preload("res://tools/json_table_loader.gd")
const SHOPS_PATH := "res://data/shops.json"
static var _shop_data: Dictionary = JSON_TABLE_LOADER.load_table(SHOPS_PATH, {
	"WANGSHE_STOCK": LEGACY_WANGSHE_STOCK, "CHENPOPO_STOCK": LEGACY_CHENPOPO_STOCK,
	"SHIFU_STOCK": LEGACY_SHIFU_STOCK, "CHENDASHAN_STOCK": LEGACY_CHENDASHAN_STOCK,
	"CITY_PENDING": LEGACY_CITY_PENDING,
	"WANGSHE_BUYS": LEGACY_WANGSHE_BUYS, "CHENPOPO_BUYS": LEGACY_CHENPOPO_BUYS,
	"SHIFU_BUYS": LEGACY_SHIFU_BUYS, "CHENDASHAN_BUYS": LEGACY_CHENDASHAN_BUYS,
	"SHOPS": LEGACY_SHOPS, "NPC_OF_SHOP": NPC_OF_SHOP_LEGACY,
})
static var WANGSHE_STOCK: Array = _shop_data.get("WANGSHE_STOCK", LEGACY_WANGSHE_STOCK)
static var CHENPOPO_STOCK: Array = _shop_data.get("CHENPOPO_STOCK", LEGACY_CHENPOPO_STOCK)
static var SHIFU_STOCK: Array = _shop_data.get("SHIFU_STOCK", LEGACY_SHIFU_STOCK)
static var CHENDASHAN_STOCK: Array = _shop_data.get("CHENDASHAN_STOCK", LEGACY_CHENDASHAN_STOCK)
static var CITY_PENDING: Array = _shop_data.get("CITY_PENDING", LEGACY_CITY_PENDING)
static var WANGSHE_BUYS: Array = _shop_data.get("WANGSHE_BUYS", LEGACY_WANGSHE_BUYS)
static var CHENPOPO_BUYS: Array = _shop_data.get("CHENPOPO_BUYS", LEGACY_CHENPOPO_BUYS)
static var SHIFU_BUYS: Array = _shop_data.get("SHIFU_BUYS", LEGACY_SHIFU_BUYS)
static var CHENDASHAN_BUYS: Array = _shop_data.get("CHENDASHAN_BUYS", LEGACY_CHENDASHAN_BUYS)
static var SHOPS: Dictionary = _shop_data.get("SHOPS", LEGACY_SHOPS)
static var NPC_OF_SHOP: Dictionary = _shop_data.get("NPC_OF_SHOP", NPC_OF_SHOP_LEGACY)


static func has_shop(shop_id: String) -> bool:
	return SHOPS.has(shop_id)


static func info_of(shop_id: String) -> Dictionary:
	return SHOPS.get(shop_id, {})


static func stock_of(shop_id: String) -> Array:
	return (SHOPS.get(shop_id, {}) as Dictionary).get("stock", []).duplicate()


static func keeper_of(shop_id: String) -> String:
	return String((SHOPS.get(shop_id, {}) as Dictionary).get("name", ""))


static func title_of(shop_id: String) -> String:
	return String((SHOPS.get(shop_id, {}) as Dictionary).get("title", ""))


static func greet_of(shop_id: String) -> String:
	return String((SHOPS.get(shop_id, {}) as Dictionary).get("greet", ""))


static func sell_head_of(shop_id: String) -> String:
	return String((SHOPS.get(shop_id, {}) as Dictionary).get("sell_head", ""))


## NPC 对着玩家说话时该开哪家店（不是店主就返回空）。
static func shop_of_npc(npc_id: String) -> String:
	return String(NPC_OF_SHOP.get(npc_id, ""))


## 三家货单的并集（去重、保序）。自检拿它验「村子能买到的东西」总表。
static func all_stock() -> Array:
	var out: Array = []
	for sid in SHOPS.keys():
		for id in (SHOPS[sid] as Dictionary)["stock"]:
			if not out.has(id):
				out.append(id)
	return out


## 这家店收哪些 id（卖侧白名单，保序）。没登记就返回空 —— 宁可少列，也别让它默认全收。
static func buys_of(shop_id: String) -> Array:
	return ((SHOPS.get(shop_id, {}) as Dictionary).get("buys", []) as Array).duplicate()


## 这家店收不收这件。界面和结算两处都问它，免得 UI 漏筛就把矿石卖给了王婶。
static func buys(shop_id: String, id: String) -> bool:
	return buys_of(shop_id).has(id)

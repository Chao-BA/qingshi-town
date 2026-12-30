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
	"baozi": "consum", "dry_ration": "consum", "healing_salve": "consum",
	# 2026-11-27 用户定：紫薯/胡萝卜/土豆/止血草算材料（食材/药材），不再放消耗品。
	"purple_yam": "material", "carrot": "material", "potato": "material", "herb": "material",
	# 2026-12-02 采药小游戏的三种新草药，同归材料·药材。
	"dandelion": "material", "qingsui_grass": "material", "fangfeng_grass": "material",
	"water_flask": "consum",
	"qi_pill": "consum", "medicinal_wine": "consum", "wine": "consum",
	"veg_soup": "consum", "yam_cake": "consum", "wolf_stew": "consum", "honey_snake": "consum",
	# 2026-11-27 用户定：灵芝、老山参也算材料（药材），不再放消耗品。
	# 两件都只有 harvest+sell、没有食用/药用效果，本来就是"挖来卖钱"的山货。
	"wild_veg": "material", "lingzhi": "material", "ginseng": "material", "firewood": "material", "mushroom": "material",
	# 木材：伐木小游戏的产出（2026-12-01），和柴火同属材料·木材
	"wood": "material",
	# 合成台失败的通用残次品（2026-12-10）：材料大类下的「其他」，卖得掉、不能当配方料。
	"defect": "material",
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
	# 布包袱 2026-12-09 归消耗品·宝箱（原杂物）
	"bundle": "consum", "bowl": "other",
	# 第四批（豆包出图，16 件）
	"jade_pendant": "equip", "cloth_gloves": "equip", "folding_fan": "equip",
	"yellow_scroll": "book",
	# 布钱袋 / 铜钱串能穿进腰饰槽，但**刻意留在消耗品**（用户 2026-11-25 定）：
	# 它们是能卖能用的货物，不是身上装备。分类按"这是什么"走，不按"能不能穿"走；
	# 唯一的例外是副手（火折子/马灯），它们除了"提在手上"没别的用途，所以归装备。
	# 2026-12-09：钱袋/钱串并入消耗品·宝箱（§3.4）
	"fine_wine": "consum", "coin_pouch": "consum", "coin_string": "consum",
	"dried_flower": "material",
	# 毛笔 2026-11-26 从「其他→杂物」挪到「装备→武器」：它当判官笔使，能穿 weapon 槽。
	"writing_brush": "equip",
	# 2026-12-09《物品总表》§1.4/§1.6：普通葫芦归装备（腰间配饰）、古纹三足铜熏归装备（秘宝）。
	"gourd": "equip", "bronze_censer": "equip",
	"stone_mortar": "other",
	"bronze_lock": "other",
	# 竹编筐 2026-11-27 用户定：升格为"背包装备"（bag +6），归装备 → 佩饰，
	# 和背篓/劣质储物袋一样占 bag 槽。分类必须跟着挪，否则"能穿的东西躺在杂物页"。
	"bamboo_basket": "equip",
	# 古铜镜 2026-11-27 用户定：直接做成秘宝（良品·中不变），不再走待鉴定流程。
	"bronze_mirror": "equip",
	"blue_soft_armor": "equip", "cord_pendant": "equip",
	# good7 批（good7，15 件，2026-12-02）：11 材料 + 4 装备
	# 木头已用 wood 这个老 id（用户定：木头替换木材），所以这里没有 wood_log。
	"twig_branch": "material", "raw_stone": "material",
	"pine_wood": "material", "brick": "material", "iron_ore": "material",
	"copper_ore": "material", "spirit_stone": "material", "whetstone": "material",
	"gray_wolf_pelt": "material", "wolf_fang": "material", "wolf_bone": "material",
	"bandit_coat": "equip", "bandit_pants": "equip",
	"long_whip": "equip", "white_jade": "equip",
	# good8 批（2026-12-06）：2 装备 + 1 突破丹（药物）+ 5 暗器符箓（消耗）+ 2 材料 + 大酒桶（杂物）
	"bandit_cleaver": "equip", "iron_gloves": "equip", "wooden_bow": "equip",
	"breakthrough_pill": "consum",
	"flying_dagger": "consum", "poison_needle": "consum",
	"bind_talisman": "consum", "fire_talisman": "consum",
	"thunder_talisman": "consum", "vine_talisman": "consum",
	# 洗练石（2026-12-09《物品总表.md》补入）：装备词条洗练用消耗品
	"refine_stone": "consum",
	"withered_vine": "material",
	# 大酒桶 2026-12-09《物品总表》§6.1 归「其他·任务」（原杂物·其他）
	"wine_barrel": "other",
	# good9 批（2026-12-11）：装备 2（捕兽叉武器 / 兽皮外衣衣甲）、秘籍 6（甲中五门+两张配方道具放消耗）、
	# 材料 3（蛇肉狼肉=肉食、蛇牙=其他）、配方道具 2（消耗·配方）。
	"beast_fork": "equip", "hide_coat": "equip",
	"poison_palm": "book", "entangle": "book", "armor_break_strike": "book",
	"jinli_fire": "book", "youxu_ice": "book",
	"snake_meat": "material", "wolf_meat": "material", "snake_fang": "material",
	"glove_recipe": "consum", "sword_recipe": "consum",
	# 烹饪食谱道具（2026-12-15，陈大山售卖，用了学会对应菜谱）
	"recipe_veg_soup": "consum", "recipe_yam_cake": "consum",
	"recipe_wolf_stew": "consum", "recipe_honey_snake": "consum",
	# good11 批（2026-12-15）：肉蛋饼（食物）、两种矿石。
	"meat_cake": "consum",
	"earth_ore": "material", "rift_stone": "material",
	# 炼丹小游戏（2026-12-16）：通用丹药 21 件（6 族 × 4 档 + 清毒丹 1 档）走消耗·药物；
	# 回气丹方（用了学会丹方）走消耗·配方；玄炁鼎、废丹归其他·杂物。
	"pill_heal_0": "consum", "pill_heal_1": "consum", "pill_heal_2": "consum",
	"pill_heal_3": "consum", "pill_guard_0": "consum", "pill_guard_1": "consum",
	"pill_guard_2": "consum", "pill_guard_3": "consum", "pill_atk_0": "consum",
	"pill_atk_1": "consum", "pill_atk_2": "consum", "pill_atk_3": "consum",
	"pill_break_0": "consum", "pill_break_1": "consum", "pill_break_2": "consum",
	"pill_break_3": "consum", "pill_poison_0": "consum", "pill_poison_1": "consum",
	"pill_poison_2": "consum", "pill_poison_3": "consum", "pill_cure_0": "consum",
	"qi_pill_formula": "consum",
	"xuanqi_ding": "other", "waste_pill": "other",
	# 等级突破材料 16 件（2026-12-17，交接日志 §28）：主材料7 / 精魄4 / 怪掉落5，均归材料。
	"heifeng_token": "material", "shanxiao_heart": "material", "kuishi_thread": "material",
	"shuangyuan_tendon": "material", "xuanchi_core": "material", "qingming_tassel": "material",
	"jiaoxin_scale": "material",
	"spirit_dust": "material", "spirit_shard": "material", "spirit_chunk": "material", "spirit_jade": "material",
	"wood_chip": "material", "dried_sinew": "material", "quenched_sand": "material",
	"cold_steel_ingot": "material", "starwood": "material",
	# good10 批新增采集/山货 4 件（2026-12-18）：均归材料。
	"qingcui_grass": "material", "vein_ore": "material",
	"ancient_cypress": "material", "frost_reishi": "material",
	# 2026-12-23 漕帮线：5 件装备 + 两门丙档秘籍（浪里推拳/摇桨棍法）
	"cloth_short_coat": "equip", "cloth_leg_wraps": "equip",
	"cloth_waist_belt": "equip", "fen_shui_dagger": "equip", "boat_oar_staff": "equip",
	"langli_tuiquan": "book", "yaojiang_gunfa": "book",
	# 2026-12-23 采石场把头·石大夯：5 件装备 + 3 门乙档秘籍 + 漕帮地区特色掉落。
	"tanned_leather_vest": "equip", "tanned_leather_pants": "equip",
	"thick_leather_gloves": "equip", "iron_sledgehammer": "equip", "small_chisel": "equip",
	"lieshi_chuifa": "book", "banshan_jin": "book", "panshi_zhuang": "book",
	"soaked_hemp": "material",
	# 2026-12-23 山贼/黑大风武学：拦山绊（丙·拳掌）、斧劈山门（乙中·刀）、狂岚劲（乙中·内功）
	"lanshan_ban": "book", "fupishanmen": "book", "kuanglan_jin": "book",
	# 2026-12-23 漕帮舵主·沈观澜：4 件新装备 + 4 门武学秘籍 + 河蚌珠屑/江腥沉香。
	"qinghui_sailor_robe": "equip", "cable_shoulder_guard": "equip",
	"watersnake_bracer": "equip", "fenshui_sheathed_blade": "equip",
	"duanshui_dao": "book", "langshen_bu": "book",
	"qianhe_xi": "book", "hengjiang_duandu": "book",
	"hebang_zhuxie": "material", "jiangxing_chenxiang": "material",
	# 2026-12-25 捕鱼线：鱼竿走「其他」，四条河鱼走「材料」，两道鱼菜走「消耗品」
	"fishing_rod": "other", "fishing_rod_green": "other",
	"fishing_rod_blue": "other", "fishing_rod_purple": "other",
	"crucian_carp": "material", "grass_carp": "material",
	"yellow_catfish": "material", "silver_bream": "material",
	"fish_soup": "consum", "braised_fish": "consum",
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
##   材料  → 食材 / 肉食 / 水产 / 药材 / 矿石 / 木材 / 其他（分不进就兜这格）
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
		# 「轻功」小分类 2026-12-10 删除：踏草步已按《物品总表》§2.1 归入内功，
		# 这一格没有任何物品，界面上是个永远空白的筛选钮。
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
		# 2026-12-02 用户定：**材料分不进上面几类的，一律放「其他」**（不再单开小类）。
		# 目前住这格的：兽皮、狼皮（原来挤在肉食）、狼牙、狼骨。
		{"id": "misc", "label": "其他"},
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
	# 普通葫芦（2026-12-09）：文档 §1.4 腰间配饰 → 佩饰
	"gourd": "accessory",
	# 背篓穿在"背囊"槽，没有「杂物」小类了，归佩饰（随身挂带类）
	"basket": "accessory",
	# 劣质储物袋同样穿背包槽，归佩饰（和背篓二选一）
	"pouch_space": "accessory",
	# 竹编筐 2026-11-27 从「其他→杂物」挪来：正式当背包装备（bag +6），三个容器同槽三选一
	"bamboo_basket": "accessory",
	# 古铜镜：护身法器，穿秘宝槽（2026-11-27 起直接可穿）
	"bronze_mirror": "relic",
	# 古纹三足铜熏（2026-12-09 §1.6）：同样穿秘宝槽
	"bronze_censer": "relic",
	# good7 批装备（2026-12-02）：槽位见 equipment.gd ITEM_SLOT
	"bandit_coat": "armor", "bandit_pants": "armor",
	"long_whip": "weapon", "white_jade": "accessory",
	# good8 批：山贼刀/木弓走武器；铁拳套原走护手，2026-12-17 用户改 armor→weapon（护手类别保留给布/木手套）。
	"bandit_cleaver": "weapon", "wooden_bow": "weapon", "iron_gloves": "weapon",
	# 2026-12-23 漕帮线：短褂/绑腿/腰带=衣甲或佩饰，短刀/船桨=武器
	"cloth_short_coat": "armor", "cloth_leg_wraps": "armor",
	"cloth_waist_belt": "accessory",
	"fen_shui_dagger": "weapon", "boat_oar_staff": "weapon",
	"qinghui_sailor_robe": "armor", "cable_shoulder_guard": "armor",
	"watersnake_bracer": "armor", "fenshui_sheathed_blade": "weapon",

	# ---- 秘籍（内功 + 七门武功；「轻功」小分类 2026-12-10 已删）----
	"manual": "internal",
	"external_manual": "palm",
	# 踏草步 2026-12-09《物品总表》§2.1 归入「内功」（此前单列"轻功"，本次按文档挪回）
	"internal_manual": "internal",
	"yellow_scroll": "sword",
	# ---- 消耗品（消耗 / 药物 / 宝箱 / 配方 / 其他）----
	"baozi": "use",
	"dry_ration": "use",
	"water_flask": "use", "wine": "use", "medicinal_wine": "use", "fine_wine": "use",
	"veg_soup": "use", "yam_cake": "use", "wolf_stew": "use", "honey_snake": "use",
	"healing_salve": "medicine", "qi_pill": "medicine",
	"prescription": "recipe",
	# 钱袋 / 钱串 2026-12-09 归「宝箱」（§3.4：开钱掉落物）
	"coin_pouch": "chest", "coin_string": "chest",
	# 布包袱 2026-12-09 归「宝箱」（开 2~3 凡品材料）
	"bundle": "chest",
	# 2026-12-29 用户定：小型飞刀/毒液针管/四张符纸统一归「消耗品·其他」（原「消耗·暗器/符箓」）
	"flying_dagger": "misc", "poison_needle": "misc",
	"bind_talisman": "misc", "fire_talisman": "misc",
	"thunder_talisman": "misc", "vine_talisman": "misc",
	"refine_stone": "use",   # 洗练石：装备词条洗练用消耗品
	"breakthrough_pill": "medicine",
	# ---- 材料（食材 / 肉食 / 水产 / 药材 / 矿石 / 木材 / 其他）----
	"wild_veg": "food", "mushroom": "food", "chestnut": "food",
	"purple_yam": "food", "carrot": "food", "potato": "food",
	# 2026-12-02 用户定：皮、牙、骨这类分不进上面几类的，统一丢「材料·其他」
	"animal_hide": "misc", "bird_egg": "meat", "honeycomb": "meat",
	"poison_mushroom": "herb", "dried_flower": "herb", "herb": "herb",
	"dandelion": "herb", "qingsui_grass": "herb", "fangfeng_grass": "herb",
	# 灵芝 / 老山参 2026-11-27 从「消耗品→药物」挪来，归药材
	"lingzhi": "herb", "ginseng": "herb",
	"stone_piece": "ore",
	"firewood": "wood", "dead_branch": "wood", "bamboo_tube": "wood", "rope": "wood",
	"wood": "wood",
	# good7 批材料（2026-12-02）：树枝归木材，石货归矿石，皮/牙/骨归材料·其他
	"twig_branch": "wood", "pine_wood": "wood",
	"raw_stone": "ore", "iron_ore": "ore", "copper_ore": "ore",
	"whetstone": "ore", "spirit_stone": "ore", "brick": "ore",
	"gray_wolf_pelt": "misc", "wolf_fang": "misc", "wolf_bone": "misc",
	"withered_vine": "wood",
	# ---- 地图（地图 / 藏宝图）----
	"map": "region",
	# ---- 其他（任务 / 珍品 / 其他）----
	"old_letter": "quest",
	# 大酒桶 2026-12-09 §6.1 归「任务」
	"wine_barrel": "quest",
	"gold_ingot": "treasure", "silver": "treasure",
	"copper_coin": "misc", "windmill": "misc", "iron_key": "misc",
	"bowl": "misc",
	"stone_mortar": "misc", "bronze_lock": "misc",
	"defect": "misc",
	# good9 批：装备按槽（捕兽叉武器 / 兽皮外衣衣甲）；三门外功按拳掌/刀法，两门心法内功；
	# 肉食、材料其他；两张配方道具走消耗·配方。
	"beast_fork": "weapon", "hide_coat": "armor",
	"poison_palm": "palm", "entangle": "palm", "armor_break_strike": "blade",
	"jinli_fire": "internal", "youxu_ice": "internal",
	"snake_meat": "meat", "wolf_meat": "meat", "snake_fang": "misc",
	"glove_recipe": "recipe", "sword_recipe": "recipe",
	"recipe_veg_soup": "recipe", "recipe_yam_cake": "recipe",
	"recipe_wolf_stew": "recipe", "recipe_honey_snake": "recipe",
	# good11 批：肉蛋饼走消耗·消耗（食物）；两矿石走材料·矿石。
	"meat_cake": "use",
	"earth_ore": "ore", "rift_stone": "ore",
	# 炼丹小游戏（2026-12-16）：通用丹药 21 件走消耗·药物；回气丹方走消耗·配方；鼎/废丹归其他·杂物。
	"pill_heal_0": "medicine", "pill_heal_1": "medicine", "pill_heal_2": "medicine",
	"pill_heal_3": "medicine", "pill_guard_0": "medicine", "pill_guard_1": "medicine",
	"pill_guard_2": "medicine", "pill_guard_3": "medicine", "pill_atk_0": "medicine",
	"pill_atk_1": "medicine", "pill_atk_2": "medicine", "pill_atk_3": "medicine",
	"pill_break_0": "medicine", "pill_break_1": "medicine", "pill_break_2": "medicine",
	"pill_break_3": "medicine", "pill_poison_0": "medicine", "pill_poison_1": "medicine",
	"pill_poison_2": "medicine", "pill_poison_3": "medicine", "pill_cure_0": "medicine",
	"qi_pill_formula": "recipe",
	"xuanqi_ding": "misc", "waste_pill": "misc",
	# 等级突破材料 16 件（2026-12-17）：材料大类分不进食材/肉食/药材/矿石/木材，走「其他」。
	"heifeng_token": "misc", "shanxiao_heart": "misc", "kuishi_thread": "misc",
	"shuangyuan_tendon": "misc", "xuanchi_core": "misc", "qingming_tassel": "misc",
	"jiaoxin_scale": "misc",
	"spirit_dust": "misc", "spirit_shard": "misc", "spirit_chunk": "misc", "spirit_jade": "misc",
	"wood_chip": "misc", "dried_sinew": "misc", "quenched_sand": "misc",
	"cold_steel_ingot": "misc", "starwood": "misc",
	# good10 批新增采集/山货 4 件（2026-12-18）：草/灵芝归药材，矿归矿石，残木归木材。
	"qingcui_grass": "herb", "vein_ore": "ore",
	"ancient_cypress": "wood", "frost_reishi": "herb",
	# 2026-12-23 漕帮线：浪里推拳=拳掌、摇桨棍法=长兵
	"langli_tuiquan": "palm", "yaojiang_gunfa": "polearm",
	# 2026-12-23 石大夯：裂石锤法=长兵、搬山劲=拳掌、磐石桩=内功；水浸麻絮=材料其他。
	"lieshi_chuifa": "polearm", "banshan_jin": "palm", "panshi_zhuang": "internal",
	"soaked_hemp": "misc",
	"lanshan_ban": "palm", "fupishanmen": "blade", "kuanglan_jin": "internal",
	# 2026-12-23 沈观澜：两门甲/乙刀法、两门内功；河蚌珠屑=药材、江腥沉香=材料其他。
	"duanshui_dao": "blade", "hengjiang_duandu": "blade",
	"langshen_bu": "internal", "qianhe_xi": "internal",
	"hebang_zhuxie": "herb", "jiangxing_chenxiang": "misc",
	# 2026-12-23 石大夯 5 件装备（此前漏登子类，2026-12-24 一并补齐）
	"tanned_leather_vest": "armor", "tanned_leather_pants": "armor",
	"thick_leather_gloves": "armor", "iron_sledgehammer": "weapon",
	"small_chisel": "offhand",
	# 2026-12-25 捕鱼线：竿=其他·其他，四鱼=材料·水产，两菜=消耗品·消耗
	"fishing_rod": "misc", "fishing_rod_green": "misc",
	"fishing_rod_blue": "misc", "fishing_rod_purple": "misc",
	"crucian_carp": "fish", "grass_carp": "fish",
	"yellow_catfish": "fish", "silver_bream": "fish",
	"fish_soup": "use", "braised_fish": "use",
}



## 第三级「标签」（2026-12-24 用户定）：大类 · 子类 · 细类，如
##   「野菜汤：消耗品·消耗·汤」「木剑：装备·武器·剑」。
## 物品悬停卡、行囊详情、图鉴详情、交易/私物悬浮介绍统一显示三级；
## 同时它决定小游戏配方列表用哪一张「共用配方图标」——细类相同即共用。
## 自检核对：每件物品都必须有标签。
const TAG_OF := {
	"wooden_sword": "剑",
	"dagger": "匕首",
	"woodcutter_knife": "刀",
	"bandit_cleaver": "刀",
	"fen_shui_dagger": "刀",
	"fenshui_sheathed_blade": "刀",
	"oil_paper_umbrella": "伞",
	"folding_fan": "扇",
	"writing_brush": "笔",
	"long_whip": "鞭",
	"iron_gloves": "拳套",
	"wooden_bow": "弓",
	"beast_fork": "叉",
	"boat_oar_staff": "棍",
	"iron_sledgehammer": "锤",
	"small_chisel": "凿",
	"firestarter": "照明",
	"oil_lamp": "照明",
	"straw_shoes": "鞋",
	"cloth_shirt": "上衣",
	"bandit_coat": "外衣",
	"hide_coat": "外衣",
	"tanned_leather_vest": "坎肩",
	"cloth_short_coat": "短褂",
	"qinghui_sailor_robe": "短袍",
	"cloth_pants": "裤子",
	"bandit_pants": "裤子",
	"tanned_leather_pants": "裤子",
	"cloth_leg_wraps": "绑腿",
	"bamboo_hat": "斗笠",
	"straw_cape": "披风",
	"blue_soft_armor": "软甲",
	"wooden_gloves": "手套",
	"cloth_gloves": "手套",
	"thick_leather_gloves": "手套",
	"cable_shoulder_guard": "护肩",
	"watersnake_bracer": "护腕",
	"basket": "背囊",
	"pouch_space": "背囊",
	"bamboo_basket": "背囊",
	"jade": "玉饰",
	"jade_pendant": "玉饰",
	"white_jade": "玉饰",
	"cord_pendant": "玉饰",
	"gourd": "葫芦",
	"cloth_waist_belt": "腰带",
	"bronze_mirror": "法器",
	"bronze_censer": "法器",
	"manual": "心法",
	"internal_manual": "心法",
	"jinli_fire": "心法",
	"youxu_ice": "心法",
	"panshi_zhuang": "心法",
	"kuanglan_jin": "心法",
	"langshen_bu": "心法",
	"qianhe_xi": "心法",
	"external_manual": "招式",
	"yellow_scroll": "招式",
	"poison_palm": "招式",
	"entangle": "招式",
	"armor_break_strike": "招式",
	"langli_tuiquan": "招式",
	"yaojiang_gunfa": "招式",
	"lieshi_chuifa": "招式",
	"banshan_jin": "招式",
	"lanshan_ban": "招式",
	"fupishanmen": "招式",
	"duanshui_dao": "招式",
	"hengjiang_duandu": "招式",
	"veg_soup": "汤",
	"wolf_stew": "汤",
	"yam_cake": "饼",
	"meat_cake": "饼",
	"baozi": "点心",
	"dry_ration": "干粮",
	"water_flask": "酒水",
	"wine": "酒水",
	"fine_wine": "酒水",
	"medicinal_wine": "酒水",
	"flying_dagger": "其他",
	"poison_needle": "其他",
	"bind_talisman": "其他",
	"fire_talisman": "其他",
	"thunder_talisman": "其他",
	"vine_talisman": "其他",
	"refine_stone": "洗练石",
	"healing_salve": "药",
	"pill_cure_0": "药",
	"pill_poison_0": "药",
	"pill_poison_1": "药",
	"pill_poison_2": "药",
	"pill_poison_3": "药",
	"qi_pill": "丹",
	"breakthrough_pill": "丹",
	"pill_heal_0": "丹",
	"pill_heal_1": "丹",
	"pill_heal_2": "丹",
	"pill_heal_3": "丹",
	"pill_guard_0": "丹",
	"pill_guard_1": "丹",
	"pill_guard_2": "丹",
	"pill_guard_3": "丹",
	"pill_atk_0": "丹",
	"pill_atk_1": "丹",
	"pill_atk_2": "丹",
	"pill_atk_3": "丹",
	"pill_break_0": "丹",
	"pill_break_1": "丹",
	"pill_break_2": "丹",
	"pill_break_3": "丹",
	"coin_pouch": "钱袋",
	"coin_string": "钱袋",
	"bundle": "包袱",
	"prescription": "药",
	"glove_recipe": "手套",
	"sword_recipe": "剑",
	"recipe_veg_soup": "汤",
	"recipe_wolf_stew": "汤",
	"recipe_yam_cake": "饼",
	"honey_snake": "菜",
	"recipe_honey_snake": "菜",
	"qi_pill_formula": "丹",
	"wild_veg": "菜蔬",
	"carrot": "菜蔬",
	"mushroom": "菌菇",
	"purple_yam": "薯芋",
	"potato": "薯芋",
	"chestnut": "坚果",
	"snake_meat": "兽肉",
	"wolf_meat": "兽肉",
	"bird_egg": "蛋",
	"honeycomb": "蜜",
	"herb": "草药",
	"dandelion": "草药",
	"qingsui_grass": "草药",
	"fangfeng_grass": "草药",
	"qingcui_grass": "草药",
	"dried_flower": "草药",
	"lingzhi": "参芝",
	"ginseng": "参芝",
	"frost_reishi": "参芝",
	"poison_mushroom": "毒菌",
	"hebang_zhuxie": "珠屑",
	"stone_piece": "石料",
	"raw_stone": "石料",
	"brick": "石料",
	"whetstone": "石料",
	"iron_ore": "金属矿",
	"copper_ore": "金属矿",
	"earth_ore": "金属矿",
	"vein_ore": "金属矿",
	"spirit_stone": "灵矿",
	"rift_stone": "灵矿",
	"wood": "木料",
	"firewood": "木料",
	"dead_branch": "木料",
	"twig_branch": "木料",
	"pine_wood": "木料",
	"ancient_cypress": "木料",
	"bamboo_tube": "竹藤",
	"withered_vine": "竹藤",
	"rope": "绳",
	"animal_hide": "兽材",
	"gray_wolf_pelt": "兽材",
	"wolf_fang": "兽材",
	"wolf_bone": "兽材",
	"snake_fang": "兽材",
	"dried_sinew": "兽材",
	"spirit_dust": "精魄",
	"spirit_shard": "精魄",
	"spirit_chunk": "精魄",
	"spirit_jade": "精魄",
	"quenched_sand": "矿材",
	"cold_steel_ingot": "矿材",
	"heifeng_token": "腰牌",
	"defect": "残次品",
	"shanxiao_heart": "异材",
	"kuishi_thread": "异材",
	"shuangyuan_tendon": "异材",
	"xuanchi_core": "异材",
	"qingming_tassel": "异材",
	"jiaoxin_scale": "异材",
	"wood_chip": "异材",
	"starwood": "异材",
	"soaked_hemp": "异材",
	"jiangxing_chenxiang": "异材",
	"map": "舆图",
	"old_letter": "书信",
	"wine_barrel": "酒桶",
	"gold_ingot": "钱币",
	"silver": "钱币",
	"copper_coin": "钱币",
	"bowl": "器皿",
	"windmill": "风车",
	"iron_key": "钥匙",
	"bronze_lock": "锁具",
	"stone_mortar": "药臼",
	"xuanqi_ding": "丹鼎",
	"waste_pill": "废丹",
	# 2026-12-25 捕鱼线（鱼竿归「其他 · 其他」，2026-12-25 用户定）
	"fishing_rod": "其他", "fishing_rod_green": "其他",
	"fishing_rod_blue": "其他", "fishing_rod_purple": "其他",
	"crucian_carp": "鱼", "grass_carp": "鱼",
	"yellow_catfish": "鱼", "silver_bream": "鱼",
	"fish_soup": "汤", "braised_fish": "菜",
}

## 细类标签 → 共用「食谱 / 配方道具」图标的代表 id（图标文件在 assets/icons/<id>.png）。
## 同细类的食谱道具共用一张图：野菜汤食谱与狼肉土豆煲食谱同为「汤」→ recipe_veg_soup.png，
## 木剑配方为「剑」→ sword_recipe.png。
## 注意（2026-12-24 用户澄清）：小游戏配方列表不用这张表，直接用产出物自身图标
## （野菜汤→veg_soup.png、狼肉土豆煲→wolf_stew.png、木剑→wooden_sword.png）。
const RECIPE_ICON_OF_TAG := {
	"汤": "recipe_veg_soup",
	"饼": "recipe_yam_cake",
	"菜": "recipe_honey_snake",
	"剑": "sword_recipe",
	"手套": "glove_recipe",
	"丹": "qi_pill_formula",
	"药": "prescription",
	# 2026-12-24 good13：按武器类别共用的六类通用配方图
	"刀": "recipe_blade",
	"拳": "recipe_palm",
	"拳掌": "recipe_palm",
	"拳套": "recipe_palm",
	"长兵": "recipe_polearm",
	"棍": "recipe_polearm",
	"叉": "recipe_polearm",
	"锤": "recipe_polearm",
	"短兵": "recipe_short",
	"匕首": "recipe_short",
	"软兵": "recipe_soft",
	"鞭": "recipe_soft",
	"扇": "recipe_soft",
	"弓": "recipe_bow",
}

static func category_of(id: String) -> String:
	return String(CATEGORY_OF.get(id, "other"))


## 永久一次性购买的商品（2026-12-14 用户定）：背包三件 + 折叠地图 + 副手两件 + 其他类杂物。
## 这些东西只买一次就够，买过永久显示「售罄」，跨天不恢复。
## 判定口径：
##   - 「地图」「其他」整个大分类（折叠地图 / 粗瓷碗 / 风车 / 古铜锁 / 石臼等杂物）；
##   - 背包三件（basket / bamboo_basket / pouch_space）与副手两件（firestarter / oil_lamp）；
##   - 配方子类（sub=recipe，含 sword_recipe / 4 张烹饪食谱）：2026-12-15 用户按文档定
##     「商店配方只卖一次，已学会显示售罄」，故归一次性而非每日限购。
## 显式列背包/副手而不是按 equip 大类判定：装备大类里还有玉佩/武器等，
## 那些真进了城市商店应能补买，不能被这条规则连坐。
## 消耗品 / 材料 / 食材 / 秘籍仍走每日限购（锻造要 3 木头+1 绳子，材料必须能反复买）。
## 注意配方道具虽挂在 consum 大类下，但靠 sub=recipe 单独识别。
const ONCE_BUY_EXPLICIT := ["basket", "bamboo_basket", "pouch_space", "firestarter", "oil_lamp"]


static func is_once_buy(id: String) -> bool:
	if ONCE_BUY_EXPLICIT.has(id):
		return true
	if sub_of(id) == "recipe":
		return true
	return category_of(id) == "map" or category_of(id) == "other"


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


## 物品的第三级细类标签；未登记返回空串（自检会拦）。
static func tag_of(id: String) -> String:
	return String(TAG_OF.get(id, ""))


## 三级完整标签：「消耗品 · 消耗 · 汤」「装备 · 武器 · 剑」。
static func full_label_of(id: String) -> String:
	var cat := category_of(id)
	var out := label_of(cat)
	var sub_label := sub_label_of(cat, sub_of(id))
	# 「其他 · 其他」保留二级显示（2026-12-25 用户定鱼竿归其他-其他），
	# 其余大类仍按旧口径在子类名与大类同名时去重（如「地图 · 地图」）。
	if sub_label != "" and sub_label != "全部" and (cat == "other" or sub_label != out):
		out += " · " + sub_label
	var tag := tag_of(id)
	if tag != "" and tag != sub_label:
		out += " · " + tag
	return out


## 由细类标签找到该细类「食谱 / 配方道具」共用的图标道具 id；无则返回原 id。
static func recipe_icon_of(out_id: String) -> String:
	var icon_id := String(RECIPE_ICON_OF_TAG.get(tag_of(out_id), ""))
	return icon_id if icon_id != "" else out_id

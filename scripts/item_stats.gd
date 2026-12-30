extends RefCounted

## 物品数值表 —— 用户 2026-11-26 给的《物品数值填写.md》逐件照抄。
##
## 字段名和文档一一对应：
##   装备   atk 攻击 / def 防御 / hp 气血 / mp 真气 / crit 会心率% / crit_dmg 会心伤害%
##          hit 命中% / dodge 闪避% / parry 招架% / combo 连击% / counter 反击%
##          reduce 免伤% / move 移动力 / speed 集气速度 / resist 状态抗性%
##          crit_resist 会心抗性% / fuyuan 福缘 / dingli 定力 / bag 背包格数 / light 照明格数
##   消耗品 hp_restore / mp_restore / stamina / mood / money / cure / buff
##   秘籍   learn 学会武学 / require 门槛 / time 耗时（时辰）
##   工具   recipe 关联配方
##
## 额外字段：
##   thrown_power —— 暗器/符箓威力（《物品总表》§3.5 / 《属性关联表》§0 威力表）。
##   martial_exp  —— 突破丹给的武学修为（项目里修为池 = martial.exp）。
##   passive_*    —— 内功被动数值（真气/生命/防御/常识/真气回复/移动力）。
## 2026-12-09 按《物品总表.md》严格回填：walk_speed 已过时（探索走路改由敏捷派生），
## 草鞋不再保留 speed/walk_speed；装备只留总表列出的主属性与武器固有属性。
## 古铜镜 2026-11-27 用户定为直接可穿的秘宝，原来的 identify_to/identify_stats
## 待鉴定字段已删除，改成正式的 reduce/resist 数值。
##
## 凡品不分上中下（用户文档 §4）；良品/优品的上中下用 ×1.15 / ×1.0 / ×0.85 折算，
## 表格里的数已经是折算后的结果，不用再乘一次。

const LEGACY_STATS := {
	# ---------- 装备 · 武器（9）2026-12-09《物品总表.md》§1.1 + 附录 C.4 ----------
	# 武器 = 攻击（主属性）+ 类型固有属性（不乘上中下）。
	"wooden_sword": {"atk": 15, "combo": 1},       # 剑：连击 +1%
	"dagger": {"atk": 22, "speed": 12},            # 短兵：集气 +12
	"woodcutter_knife": {"atk": 18, "crit": 2},    # 刀：会心 +2%
	"oil_paper_umbrella": {"atk": 18, "speed": 12},
	"writing_brush": {"atk": 15, "speed": 6},
	"folding_fan": {"atk": 15, "speed": 6},
	"long_whip": {"atk": 15, "slow": 10},          # 软兵：命中时 10% 减速
	"bandit_cleaver": {"atk": 25, "crit": 2},      # 良品·上刀，固有属性仍按良品 2%
	"wooden_bow": {"atk": 15, "hit": 1},           # 弓：命中 +1%
	# 捕兽叉（good9 批，良品·中长兵）：主属性攻击按良中武器档 22（同铁匕首），
	# 固有属性按《物品总表》附录 C.4 长兵（枪/棍）= 招架 +2%（良档）。买180/卖54 按良中武器模板推。
	"beast_fork": {"atk": 22, "parry": 2},
	# ---------- 装备 · 副手（2）2026-12-09《物品总表.md》§1.2 ----------
	# 文档定稿：副手 = 攻击（主属性，约武器一半）+ 固定照明效果（写死、不吃词条）。
	# 2026-12-09 22:15 用户确认按文档加攻击（此前"只照明"的旧口径作废）。
	"firestarter": {"atk": 8, "light": 1},
	"oil_lamp": {"atk": 10, "light": 2},
	# ---------- 装备 · 衣甲（11）2026-12-09 严格按总表：一条主属性，删旧副属性 ----------
	"bamboo_hat": {"def": 5},
	"cloth_shirt": {"def": 9},
	"straw_cape": {"def": 9},
	"cloth_pants": {"def": 5},
	"straw_shoes": {"dodge": 3},
	"cloth_gloves": {"atk": 6},
	"wooden_gloves": {"atk": 6},
	"bandit_coat": {"def": 9},
	"bandit_pants": {"def": 5},
	"iron_gloves": {"atk": 10},
	"blue_soft_armor": {"hp": 78},
	"hide_coat": {"def": 9},   # 兽皮外衣（good9 批）：凡品外甲，防御 +9（同粗布上衣/蓑衣）
	# ---------- 配饰（5）2026-12-09：四件“任选其一”由我按文档数值错开安排 ----------
	# 白玦佩→集气、安绳佩链→真气、玉平安扣→气血、白玉玉牌→攻击。
	"jade": {"speed": 12},
	"cord_pendant": {"mp": 15},
	"jade_pendant": {"hp": 43},
	"white_jade": {"atk": 3},
	"basket": {"bag": 6},                       # 每分类 +6（背包改造后生效）
	# 劣质储物袋：良品·中，按《装备数值表》§6 的品质阶梯取良品档 +12（凡品 6 / 良品 12 / 珍品 18）。
	# 和背篓同占 bag 槽，二选一 —— 不是叠加，穿一件只按一件算。
	"pouch_space": {"bag": 12},
	# 竹编筐（2026-11-27 用户定）：正式当背包装备，和背篓同档 +6（背篓的低配版）。
	# 品质 2026-11-27 晚些时候用户又定为**凡品** —— 于是 +6 正好是凡品档，
	# 不再算"标上等、给中档数"的例外（那条只剩青布软甲一件）。
	"bamboo_basket": {"bag": 6},
	# ---------- 消耗品（9）----------
	# 紫薯/胡萝卜/土豆 2026-11-27 改归材料（食材），按用户要求不再给数值。
	"healing_salve": {"hp_restore": 60, "cure": "bleeding"},
	"qi_pill": {"mp_restore": 30},
	"dry_ration": {"stamina": 15},
	"water_flask": {"stamina": 15},
	"baozi": {"stamina": 15, "mood": 2},
	# 望禾酒（原名"酒"）：2026-11-27 升良品·中，数值按 ×1.0 折算 18/6（原良品·下 15/5）。
	# 2026-12-13 加「微醺」buff（属性结算设计 §5.1 首例）；2026-12-14 按通用 BUFF 品阶表良品档调为攻击 +8%。
	"wine": {"stamina": 25, "mood": 6, "buff": {
		"id": "tipsy", "name": "微醺", "stat": "atk",
		"value": 8.0, "is_percent": true, "duration": 2, "unit": "round",
	}},
	"medicinal_wine": {"stamina": 25, "cure": "chill"},   # 文档的"寒冷"→ chill 状态
	"fine_wine": {"stamina": 30, "mood": 10},
	"coin_pouch": {"money_min": 20, "money_max": 30},
	"coin_string": {"money": 10},
	# 布包袱（《物品总表.md》§3.4 宝箱）：打开获得 2~3 个凡品材料，不是给钱 ——
	# 之前表里有口径、代码里没接，使用只会弹「眼下还用不上」；2026-12-10 补上。
	"bundle": {"bundle_min": 2, "bundle_max": 3},
	# ---------- 秘籍（4）2026-12-09《物品总表.md》§2 ----------
	# 两门内功的 5 项被动全部入表；技能两门只写真气/CD，威力仍由 martial.gd 按品阶算。
	"manual": {"learn": "内功·养元诀", "require": "真气上限≥40", "time": 1,
		"passive_mp": 20, "passive_hp": 30, "passive_def": 15,
		"passive_knowledge": 10, "passive_mp_regen": 2},
	"external_manual": {"learn": "拳掌武学·青石拳", "require": "拳掌熟练≥10", "time": 1,
		"skill_mp": 10, "skill_cd": 0},
	"internal_manual": {"learn": "内功·踏草步", "require": "真气上限≥40", "time": 1,
		"passive_mp": 20, "passive_hp": 30, "passive_def": 15,
		"passive_knowledge": 10, "passive_move": 1},
	"yellow_scroll": {"learn": "剑法武学·碎石剑法", "require": "剑法熟练≥30", "time": 1,
		"skill_mp": 20, "skill_cd": 0},
	# ---------- good9 批五门甲级武学（2026-12-11，《招式数值表》§2 甲中）----------
	# 外功三门甲中：威力走 martial POWER_TABLE["jia"]（1重55/每重+10，×中1.0），
	# 真气 35、冷却甲 1；状态效果（中毒/减速/破甲）写在 martial.MARTIALS 的 effect/chance，
	# 由 battle_field.build_skill_list 带进战斗核心的 skill.effect。
	"poison_palm": {"learn": "拳掌武学·毒砂掌", "require": "拳掌熟练≥50", "time": 1,
		"skill_mp": 35, "skill_cd": 1},
	"entangle": {"learn": "拳掌武学·缠丝手", "require": "拳掌熟练≥50", "time": 1,
		"skill_mp": 35, "skill_cd": 1},
	"armor_break_strike": {"learn": "刀法武学·破甲击", "require": "刀法熟练≥50", "time": 1,
		"skill_mp": 35, "skill_cd": 1},
	# 内功两门甲中：真气+45/生命+70/防御+32/常识+20；主内功效果（火伤+50%/冰伤+50%）
	# 与副效果（会心率+5%/状态抗性+10%）走 martial 的 passive 字段，见下与 talent。
	"jinli_fire": {"learn": "内功·金离火心法", "require": "真气上限≥90", "time": 1,
		"passive_mp": 45, "passive_hp": 70, "passive_def": 32,
		"passive_knowledge": 20, "passive_crit": 5},
	"youxu_ice": {"learn": "内功·幽墟冰元录", "require": "真气上限≥90", "time": 1,
		"passive_mp": 45, "passive_hp": 70, "passive_def": 32,
		"passive_knowledge": 20, "passive_resist": 10},
	# ---------- 工具（2）----------
	"stone_mortar": {"recipe": "研磨"},
	# ---------- 秘宝（1）----------
	# 古铜镜（良品·中）：护身向，挡伤害与邪祟。用户 2026-11-27 定。
	"bronze_mirror": {"reduce": 2, "resist": 5},
	"bronze_censer": {"reduce": 3, "resist": 8},   # 免伤 +3%、状态抗性 +8%
	"gourd": {"speed": 12},   # 集气速度 +12（文档主属性）
	# ---------- 暗器 / 符箓 2026-12-09《物品总表》§3.5 + 交接日志 §11 ----------
	# thrown_kind: physical=走 B(威力,A,D) 物理吃防御 / elem=属性公式不吃防御 / control=无伤害必中。
	# thrown_chance: 附加状态触发率（暗器 50%，控制符必中 100%）。
	# thrown_fixed 旧字段保留兼容，新公式一律用 thrown_power（暗器23/20、符箓22）。
	"flying_dagger": {"thrown": true, "thrown_kind": "physical", "thrown_effect": "armor_break",
		"thrown_chance": 0.5, "thrown_fixed": 6, "thrown_power": 23},
	"poison_needle": {"thrown": true, "thrown_kind": "physical", "thrown_effect": "poison",
		"thrown_chance": 0.5, "thrown_fixed": 4, "thrown_power": 20},
	# 定身符：控制类，无伤害，眩晕必中（八风不动/免疫仍可挡，由 STATUS.apply 判）
	"bind_talisman": {"thrown": true, "thrown_kind": "control", "thrown_effect": "stun",
		"thrown_chance": 1.0, "thrown_fixed": 0, "thrown_power": 0},
	# 火符/雷符：属性伤害，威力22 × 克制 × (1−抗性)，不吃防御/会心/招架。
	# 火符按《招式数值表》§2.1 保留灼烧（必中，沿用已验收的灼烧展示）；雷符《物品总表》§3.5 无附加状态。
	"fire_talisman": {"thrown": true, "thrown_kind": "elem", "thrown_elem": "fire",
		"thrown_effect": "burn", "thrown_chance": 1.0, "thrown_fixed": 0, "thrown_power": 22},
	# 雷符《物品总表》§3.5 只写"雷属性伤害 威力22"，无附加状态（旧版眩晕已删）
	"thunder_talisman": {"thrown": true, "thrown_kind": "elem", "thrown_elem": "thunder",
		"thrown_effect": "slow", "thrown_chance": 1.0, "thrown_fixed": 0, "thrown_power": 22},
	# 藤蔓符：控制类，无伤害，禁止移动 2 次必中（root 状态 dur=2）
	"vine_talisman": {"thrown": true, "thrown_kind": "control", "thrown_effect": "root",
		"thrown_chance": 1.0, "thrown_fixed": 0, "thrown_power": 0},
	# 洗练石：机制数据字段（装备词条重掷另轮实现）
	"refine_stone": {"reroll": true},
	# 药物（2026-12-09：突破丹 +200 修为，项目修为池 = martial.exp）
	"breakthrough_pill": {"martial_exp": 200},
}


## 数值表：从 data/item_stats.json 加载（类首次加载即读），失败回退 LEGACY_STATS。
## 加载器以 LEGACY 为类型模板，把 JSON 读回的整数 float 还原成 int，避免战斗数值类型漂移。
const JSON_TABLE_LOADER := preload("res://tools/json_table_loader.gd")
const STATS_PATH := "res://data/item_stats.json"
static var _stats_data: Dictionary = JSON_TABLE_LOADER.load_table(STATS_PATH, {"STATS": LEGACY_STATS})
static var STATS: Dictionary = _stats_data.get("STATS", LEGACY_STATS)


static func of(id: String) -> Dictionary:
	return STATS.get(id, {})


static func value(id: String, key: String, fallback: Variant = 0) -> Variant:
	return of(id).get(key, fallback)


# ---------------- 详情卡「主要属性」显示 ----------------
# 用户 2026-11-27 定：装备 + 消耗品的数值都显示，机制类字段用文字说明。
# 顺序即显示顺序；百分比字段加 %，普通字段加 +，文字字段直接给文案。
# 秘籍 learn/require/time、工具 recipe 不在这里（界面/系统另有位置）；
# 秘籍的武学数值（威力/真气/冷却/被动）走 martial.gd 的 detail_rows()，也不在这里另抄。

## 战斗/六维数值：label + 是否百分比
const NUM_FIELDS := [
	{"key": "atk", "label": "攻击", "percent": false},
	{"key": "def", "label": "防御", "percent": false},
	{"key": "hp", "label": "气血上限", "percent": false},
	{"key": "mp", "label": "真气上限", "percent": false},
	{"key": "crit", "label": "会心率", "percent": true},
	{"key": "crit_dmg", "label": "会心伤害", "percent": true},
	{"key": "hit", "label": "命中率", "percent": true},
	{"key": "dodge", "label": "闪避率", "percent": true},
	{"key": "parry", "label": "招架率", "percent": true},
	{"key": "slow", "label": "减速触发率", "percent": true},
	{"key": "combo", "label": "连击率", "percent": true},
	{"key": "counter", "label": "反击率", "percent": true},
	{"key": "reduce", "label": "免伤", "percent": true},
	{"key": "speed", "label": "集气速度", "percent": false},
	{"key": "move", "label": "移动力", "percent": false},
	{"key": "resist", "label": "状态抗性", "percent": true},
	{"key": "crit_resist", "label": "会心抗性", "percent": true},
	{"key": "fuyuan", "label": "福缘", "percent": false},
	{"key": "dingli", "label": "定力", "percent": false},
	{"key": "hp_restore", "label": "回复气血", "percent": false},
	{"key": "mp_restore", "label": "回复真气", "percent": false},
	{"key": "stamina", "label": "回复体力", "percent": false},
	{"key": "mood", "label": "心情", "percent": false},
]

## 机制类字段：给一条文字说明。顺序即显示顺序。
const TEXT_FIELDS := [
	{"key": "money", "label": "得铜钱"},
	{"key": "money_min", "label": "得铜钱"},
	{"key": "cure", "label": "解状态"},
	{"key": "bag", "label": "背包扩容"},
	{"key": "light", "label": "照明范围"},
	{"key": "thrown_power", "label": "暗器威力"},
	{"key": "martial_exp", "label": "武学修为"},
	{"key": "bundle_min", "label": "开袋内容"},
	{"key": "reroll", "label": "词条洗练"},
]

## 布包袱能开出的山货池（《物品总表.md》§3.4「零零碎碎装着些山货」）。
## 全部是 material 分类的凡品材料；灵芝/人参这类贵重药材不进来。
const BUNDLE_POOL := [
	"mushroom", "chestnut", "bird_egg", "firewood", "honeycomb",
	"animal_hide", "herb", "twig_branch", "bamboo_tube", "wild_veg",
]

const CURE_LABELS := {"bleeding": "流血", "chill": "寒冷"}


## 取某物品要显示的数值行：[{"label":..., "value":...}, ...]。
## 空 Dictionary（秘籍/工具）返回空数组，详情卡属性区就留空。
static func display_rows(id: String) -> Array:
	var s: Dictionary = of(id)
	var rows: Array = []
	for f in NUM_FIELDS:
		var key := String(f["key"])
		if not s.has(key):
			continue
		var n: Variant = s[key]
		if not (n is int or n is float):
			continue
		var suffix := "%" if bool(f["percent"]) else ""
		var num_text: String = _fmt_num(float(n))
		rows.append({"label": String(f["label"]), "value": "+%s%s" % [num_text, suffix]})
	for f in TEXT_FIELDS:
		var key := String(f["key"])
		if not s.has(key):
			continue
		var v: Variant = s[key]
		var text := ""
		match key:
			"money":
				text = "+%d" % int(v)
			"money_min":
				# 有上限就合成区间 "20~30"，否则单独显示
				text = "+%s" % (_fmt_num(float(v)))
				if s.has("money_max"):
					text = "+%s~%s" % [_fmt_num(float(v)), _fmt_num(float(s["money_max"]))]
			"cure":
				text = "解除「%s」" % String(CURE_LABELS.get(String(v), String(v)))
			"bag":
				text = "每类 +%d 格" % int(v)
			"light":
				text = "+%d 格" % int(v)
			"thrown_power":
				if int(v) > 0:
					text = "%d" % int(v)
				else:
					continue
			"martial_exp":
				text = "一门武学 +%d" % int(v)
			"bundle_min":
				text = "凡品材料 %d~%d 件" % [int(v), int(s.get("bundle_max", v))]
			"reroll":
				text = "重置一条已解锁词条" if bool(v) else ""
			_:
				text = str(v)
		rows.append({"label": String(f["label"]), "value": text})
	return rows


static func _fmt_num(n: float) -> String:
	if is_equal_approx(n, floorf(n)):
		return str(int(n))
	return ("%.1f" % n)

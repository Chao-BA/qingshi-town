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
## 两个额外字段：
##   walk_speed —— 草鞋的探索走路倍率（0.8 = 每格耗时 ×0.8）。文档没这字段，
##                 但用户 2026-11-26 明确要求保留现有走路加速，从 main.gd 的
##                 SHOES_SPEEDUP 常量迁进来（连硬编码一起删）。
## 古铜镜 2026-11-27 用户定为直接可穿的秘宝，原来的 identify_to/identify_stats
## 待鉴定字段已删除，改成正式的 reduce/resist 数值。
##
## 凡品不分上中下（用户文档 §4）；良品/优品的上中下用 ×1.15 / ×1.0 / ×0.85 折算，
## 表格里的数已经是折算后的结果，不用再乘一次。

const STATS := {
	# ---------- 装备 · 武器（6）----------
	"wooden_sword": {"atk": 10, "crit": 2},
	"folding_fan": {"atk": 10, "crit": 2},
	"writing_brush": {"atk": 10, "crit": 2},
	"woodcutter_knife": {"atk": 13, "crit": 2},
	"oil_paper_umbrella": {"atk": 13, "crit": 2},
	"dagger": {"atk": 15, "crit": 3},
	# ---------- 装备 · 副手（2）----------
	# 副手照明：用户 2026-11-27 定只保留照明范围，不提供攻击/招架加成。
	"firestarter": {"light": 1},
	"oil_lamp": {"light": 2},
	# ---------- 装备 · 衣甲（7）----------
	"bamboo_hat": {"def": 3, "dingli": 2},
	"cloth_shirt": {"def": 6, "hp": 15},
	"straw_cape": {"def": 6, "hp": 15},
	"cloth_pants": {"def": 3, "dodge": 2},
	"straw_shoes": {"dodge": 2, "speed": 5, "walk_speed": 0.8},
	"cloth_gloves": {"atk": 4, "parry": 2, "crit_dmg": 5},
	"wooden_gloves": {"atk": 4, "parry": 2, "crit_dmg": 5},
	# ---------- 装备 · 配饰/项链/内甲/背包（5）----------
	# 2026-11-27 用户定：三件配饰的福缘各降一档（品阶标注不变）。
	# 理由：三槽（acc1/acc2/necklace）能同时穿，原本合计福缘 +9，等于 9 个等级的
	# 自由加点（六维硬上限 30、开局 10、每级 +1），一旦福缘接进会心/闪避/招架/
	# 连击/反击 五条公式就会一次性膨胀。降到 2/3/1 后合计 +6。
	# 副属性（会心抗性 +2%、真气 +10）本来就是凡品档最低值，没有更低一档可降，保留不动。
	"jade": {"fuyuan": 2},
	"jade_pendant": {"fuyuan": 3, "crit_resist": 2},
	"cord_pendant": {"fuyuan": 1, "mp": 10},
	# 青布软甲：品质 2026-11-27 定良品·上（原来漏登记，落到凡品·中），
	# 但数值按用户要求"再降一降"，取良品·中的折算值 45 / 16（原 52 / 18 = 良品·上 ×1.15）。
	# 即"标上等、给中档数"，是刻意的例外，别照着折算表改回去。
	"blue_soft_armor": {"hp": 45, "mp": 16},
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
	"dry_ration": {"stamina": 40},
	"water_flask": {"stamina": 10},
	# 望禾酒（原名"酒"）：2026-11-27 升良品·中，数值按 ×1.0 折算 18/6（原良品·下 15/5）。
	"wine": {"stamina": 18, "mood": 6},
	"medicinal_wine": {"stamina": 15, "cure": "chill"},   # 文档的"散寒"→ chilly 状态，系统以后做
	"fine_wine": {"stamina": 20, "mood": 10},
	"coin_pouch": {"money_min": 20, "money_max": 30},
	"coin_string": {"money": 10},
	# ---------- 秘籍（4）----------
	# 青石拳/碎石剑法文档只写"技能槽"，没给倍率；按招式表 §8 丙档绝招 2.5
	# × 技能槽系数 0.55 算 ≈ 1.4。真气/CD 取二式规范（15/0）。用户 22:47 定：先写进数据。
	# 被动数值按《物品数值填写.md》秘籍表：养元诀 真气上限+20、踏草步 移动力+1。
	# 技能两门文档只写"技能槽"：真气/CD 取二式规范 15/0；
	# 倍率不在本表写死，由 martial.gd 按品质（丙·下/丙·上）从 §8 区间推算，避免两份数据漂移。
	"manual": {"learn": "心法·养元诀", "require": "武学常识≥10", "time": 1,
		"passive_mp": 20},
	"external_manual": {"learn": "拳掌武学·青石拳", "require": "拳掌熟练≥10", "time": 1,
		"skill_mp": 15, "skill_cd": 0},
	"internal_manual": {"learn": "轻功·踏草步", "require": "武学常识≥10", "time": 1,
		"passive_move": 1},
	"yellow_scroll": {"learn": "剑法武学·碎石剑法", "require": "剑法熟练≥10", "time": 1,
		"skill_mp": 15, "skill_cd": 0},
	# ---------- 工具（1）----------
	"stone_mortar": {"recipe": "研磨"},
	# ---------- 秘宝（1）----------
	# 古铜镜（良品·中）：护身向，挡伤害与邪祟。用户 2026-11-27 定。
	"bronze_mirror": {"reduce": 3, "resist": 5},
}


static func of(id: String) -> Dictionary:
	return STATS.get(id, {})


static func value(id: String, key: String, fallback: Variant = 0) -> Variant:
	return of(id).get(key, fallback)


# ---------------- 详情卡「主要属性」显示 ----------------
# 用户 2026-11-27 定：装备 + 消耗品的数值都显示，机制类字段用文字说明。
# 顺序即显示顺序；百分比字段加 %，普通字段加 +，文字字段直接给文案。
# 秘籍 learn/require/time、工具 recipe 不在这里（界面/系统另有位置）；
# 秘籍的武学数值（倍率/真气/冷却/被动）走 martial.gd 的 detail_rows()，也不在这里另抄。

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
	{"key": "walk_speed", "label": "探索移动"},
]

const CURE_LABELS := {"bleeding": "流血", "chill": "散寒"}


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
			"walk_speed":
				text = "每格耗时 ×%.1f" % float(v)
			_:
				text = str(v)
		rows.append({"label": String(f["label"]), "value": text})
	return rows


static func _fmt_num(n: float) -> String:
	if is_equal_approx(n, floorf(n)):
		return str(int(n))
	return ("%.1f" % n)

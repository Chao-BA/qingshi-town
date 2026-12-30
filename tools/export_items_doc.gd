extends SceneTree

## 导出工具：把 item_db / item_meta / quality_db / item_stats / equipment
## 五张表合成一份人读的《物品总表.md》。
## 走项目自己的 API（display_rows / full_label / slot_of），保证文档里的数值
## 和游戏内详情卡显示的是同一份，不手工抄。

const DB := preload("res://scripts/item_db.gd")
const META := preload("res://scripts/item_meta.gd")
const QUAL := preload("res://scripts/quality_db.gd")
const STATS := preload("res://scripts/item_stats.gd")
const EQUIP := preload("res://scripts/equipment.gd")
const STATUS := preload("res://scripts/status_effects.gd")

const OUT_PATH := "res://docs/物品总表.md"

func _initialize() -> void:
	call_deferred("_run")


func _cell(s: String) -> String:
	return s.replace("|", "／").replace("\n", " ").strip_edges()


func _price(n: int) -> String:
	return "—" if n <= 0 else str(n)


func _status_name(sid: String) -> String:
	var d: Dictionary = STATUS.DEFS.get(sid, {})
	return String(d.get("name", sid))


func _slot_label(id: String) -> String:
	var s := String(EQUIP.ITEM_SLOT.get(id, ""))
	if s.is_empty():
		return "—"
	return String(EQUIP.SLOT_LABELS.get(s, s))


func _stat_text(id: String) -> String:
	var s: Dictionary = STATS.of(id)
	var parts := PackedStringArray()
	if s.has("learn"):
		parts.append("学会「%s」" % String(s["learn"]))
		if s.has("require"):
			parts.append("门槛 %s" % String(s["require"]))
		if s.has("time"):
			parts.append("耗时 %d 时辰" % int(s["time"]))
		if s.has("skill_mp"):
			parts.append("真气 %d" % int(s["skill_mp"]))
		if s.has("skill_cd"):
			parts.append("冷却 %d 手" % int(s["skill_cd"]))
		if s.has("passive_mp"):
			parts.append("被动 真气上限 +%d" % int(s["passive_mp"]))
		if s.has("passive_move"):
			parts.append("被动 移动力 +%d" % int(s["passive_move"]))
	if s.has("recipe"):
		parts.append("可用于「%s」" % String(s["recipe"]))
	if bool(s.get("thrown", false)):
		parts.append("战斗消耗品·回合内额外投掷（不结束行动）")
		var fixed := int(s.get("thrown_fixed", 0))
		if fixed > 0:
			parts.append("伤害 = 攻击×0.5 + %d" % fixed)
		else:
			parts.append("无直接伤害")
		var eff := String(s.get("thrown_effect", ""))
		if eff != "":
			parts.append("命中附加「%s」" % _status_name(eff))
	for r in STATS.display_rows(id):
		var key := String(r["label"])
		# 「探索移动 每格耗时 ×0.8」拼起来别扭，单独写成一句。
		if key == "探索移动":
			parts.append("探索走路：%s" % String(r["value"]))
			continue
		parts.append("%s %s" % [key, String(r["value"])])
	if parts.is_empty():
		return "—"
	return "、".join(parts)


## 每个大分类下面那句说明：这东西怎么用、数值怎么读。
const CAT_BLURB := {
	"equip": "装备只有穿在对应槽位上才生效（放在背包里不算）。「数值与效果」是这件装备给角色加的属性，多件叠加。",
	"book": "秘籍读一次即学会对应武学，之后占用技能槽。「被动」是学会后常驻的加成；「真气 / 冷却」是这一招出手的消耗。",
	"consum": "在背包里点「使用」生效。其中暗器与符箓是战斗消耗品：不占主行动，每回合可额外投掷，次数 = 1 + 敏捷/20。",
	"material": "材料没有战斗数值，主要用于卖钱（卖价 > 0 的才能卖给王婶），以及将来的配方 / 制药 / 打造。",
	"map": "探索与任务用的道具。",
	"other": "杂物、任务品与珍品。任务品刻意不可出售，免得顺手卖穿任务。",
}


## 按 SUBGROUPS 顺序分组；没登记子类的进「未归类」。
func _group(items: Array, cat: String) -> Array:
	var out: Array = []
	var known := {}
	for sg in META.subgroups_of(cat):
		var sid := String((sg as Dictionary)["id"])
		known[sid] = true
		var arr: Array = []
		for id in items:
			if META.sub_of(String(id)) == sid:
				arr.append(String(id))
		if not arr.is_empty():
			out.append({"label": String((sg as Dictionary)["label"]), "ids": arr})
	var rest: Array = []
	for id in items:
		var s := META.sub_of(String(id))
		if s == "" or not known.has(s):
			rest.append(String(id))
	if not rest.is_empty():
		out.append({"label": "未归类", "ids": rest})
	return out


func _table(rows: Array, with_slot: bool) -> Array:
	var out: Array = []
	# 整组都没数值时省掉「数值与效果」这一列（材料/地图/其他大多如此），表更清爽。
	var any_stat := false
	for raw in rows:
		if _stat_text(String(raw)) != "—":
			any_stat = true
			break
	var head := PackedStringArray(["名称", "id", "品质"])
	var sep := PackedStringArray(["---", "---", "---"])
	if with_slot:
		head.append("槽位")
		sep.append("---")
	head.append("买价")
	head.append("卖价")
	sep.append("---")
	sep.append("---")
	if any_stat:
		head.append("数值与效果")
		sep.append("---")
	head.append("介绍")
	sep.append("---")
	out.append("| " + " | ".join(head) + " |")
	out.append("| " + " | ".join(sep) + " |")
	for raw in rows:
		var id := String(raw)
		var q := QUAL.full_label(id)
		if q == "":
			q = "—"
		var cells := PackedStringArray([_cell(DB.display_name(id)), "`%s`" % id, q])
		if with_slot:
			cells.append(_slot_label(id))
		cells.append(_price(DB.buy_price(id)))
		cells.append(_price(DB.sell_price(id)))
		if any_stat:
			cells.append(_cell(_stat_text(id)))
		cells.append(_cell(DB.description(id)))
		out.append("| " + " | ".join(cells) + " |")
	return out


func _run() -> void:
	var ids: Array = DB.ITEMS.keys()
	var by_cat := {}
	for raw in ids:
		var id := String(raw)
		var c := META.category_of(id)
		if not by_cat.has(c):
			by_cat[c] = []
		(by_cat[c] as Array).append(id)

	var out: Array = []
	out.append("# 青石镇 · 物品总表")
	out.append("")
	out.append("> **用途**：逐件核对 / 完善数值与文案。你改完这份文档发回来，我按它回填")
	out.append("> `item_db.gd`（名称/介绍/买卖价）、`item_stats.gd`（数值）、`quality_db.gd`（品质）、")
	out.append("> `equipment.gd`（槽位），再更新背包与详情卡的显示。")
	out.append(">")
	out.append("> **数据来源**：`scripts/item_db.gd`、`item_meta.gd`、`quality_db.gd`、")
	out.append("> `item_stats.gd`、`equipment.gd` —— 本文档由这几张表直接导出，")
	out.append("> 所以表里的数值就是游戏内详情卡显示的数值，没有手工抄写误差。")
	out.append(">")
	out.append("> **不包含地图实体**：大陶缸这类占地格、不可拾取的场景物件不进物品表，")
	out.append("> 它们在 `main.gd` 的 `PROPS` 与 `assets/layout_v2.json` 里。")
	out.append("")
	out.append("全库共 **%d 件**。" % ids.size())
	out.append("")
	out.append("| 大分类 | 件数 |")
	out.append("| --- | --- |")
	for c in META.CATEGORIES:
		var cid := String((c as Dictionary)["id"])
		var n: int = (by_cat.get(cid, []) as Array).size()
		out.append("| %s | %d |" % [String((c as Dictionary)["label"]), n])
	out.append("")
	out.append("---")
	out.append("")

	out.append("## 读表说明")
	out.append("")
	out.append("**品质**：器物用「凡品 / 良品 / 优品 / 珍品 / 极品 / 绝品 / 神品」七档，")
	out.append("秘籍用「天 / 地 / 玄 / 黄 / 甲 / 乙 / 丙」七档，每档分上中下三阶。")
	out.append("凡品不分阶（只显示「凡品」），其余显示「良品·上」这种。")
	out.append("")
	out.append("**价格**：单位铜钱。买价 = 王婶铺子售价（0 表示铺子不进货）；")
	out.append("卖价 = 卖给王婶能得的钱（只有能采集/战利品的东西才收，任务品卖不掉，显示「—」）。")
	out.append("")
	out.append("**数值与效果**：和背包详情卡「主要属性」一栏同源。")
	out.append("`+` 表示加成值，`%` 表示百分比，机制类效果直接写文字。")
	out.append("")
	out.append("**槽位**：装备能穿进哪个身体槽（武器 / 副手 / 衣甲 / 佩饰 / 秘宝）。")
	out.append("")
	out.append("---")
	out.append("")

	var cat_no := 0
	for c in META.CATEGORIES:
		var cid := String((c as Dictionary)["id"])
		var clabel := String((c as Dictionary)["label"])
		var items: Array = by_cat.get(cid, [])
		if items.is_empty():
			continue
		cat_no += 1
		out.append("## %d、%s（%d 件）" % [cat_no, clabel, items.size()])
		out.append("")
		out.append("> " + String(CAT_BLURB.get(cid, "")))
		out.append("")
		var groups := _group(items, cid)
		var sub_no := 0
		for g in groups:
			sub_no += 1
			var gd: Dictionary = g
			var gids: Array = gd["ids"]
			out.append("### %d.%d %s（%d 件）" % [cat_no, sub_no, String(gd["label"]), gids.size()])
			out.append("")
			for line in _table(gids, cid == "equip"):
				out.append(String(line))
			out.append("")
		out.append("")

	out.append("---")
	out.append("")
	out.append("## 附录 A：已知占位值 / 待定项")
	out.append("")
	out.append("下面这些是**当前代码里明确标了 TODO 或占位**的地方，优先改这些最有效：")
	out.append("")
	out.append("1. **good8 批 13 件的买卖价**（山贼刀、飞刀、毒针、四张符、铁拳套、大酒桶、")
	out.append("   木弓、突破丹、枯藤枝）—— 按同类物品拍的，没按你的经济曲线核过。")
	out.append("2. **普通突破丹的效果** —— 现在临时给了「回复真气 +20」，真正效果待定。")
	out.append("3. **火符的「灼烧」状态** —— 数值是「每次行动掉 4% 气血上限、持续 3 次」，")
	out.append("   图标暂借火符图，等专属图。")
	out.append("4. **暗器/符箓的品阶固定伤害**（表里 `伤害 = 攻击×0.5 + N` 的 N）—— 按 §2.1 拍的。")
	out.append("5. **武器与武学的绑定**：目前只做了「武器类型 × 武学品质 → 攻击方向/范围」，")
	out.append("   「剑招必须持剑」这类硬门槛还没落地，等《属性关联表》。")
	out.append("6. **消耗品的持续效果**（buff 字段）—— 表里有字段，战斗里还没接。")
	out.append("7. **卖不掉的药材**：止血草、青石碎片这类明明能采到，却没标「可卖」，")
	out.append("   卖价显示「—」。要么给个卖价，要么确认它们就是纯任务/材料消耗品。")
	out.append("8. **部分物品买价为空**：干粮、金疮药、药方、旧信等在铺子里买不到。")
	out.append("   如果它们应该能买到，把买价补上即可。")
	out.append("")
	out.append("## 附录 B：数值字段速查")
	out.append("")
	out.append("| 字段 | 含义 |")
	out.append("| --- | --- |")
	out.append("| atk | 攻击 |")
	out.append("| def | 防御 |")
	out.append("| hp | 气血上限 |")
	out.append("| mp | 真气上限 |")
	out.append("| crit | 会心率 % |")
	out.append("| crit_dmg | 会心伤害 % |")
	out.append("| hit | 命中率 % |")
	out.append("| dodge | 闪避率 % |")
	out.append("| parry | 招架率 % |")
	out.append("| combo | 连击率 % |")
	out.append("| counter | 反击率 % |")
	out.append("| reduce | 免伤 % |")
	out.append("| speed | 集气速度 |")
	out.append("| move | 移动力 |")
	out.append("| resist | 状态抗性 % |")
	out.append("| crit_resist | 会心抗性 % |")
	out.append("| fuyuan | 福缘 |")
	out.append("| dingli | 定力 |")
	out.append("| bag | 背包每类扩容格数 |")
	out.append("| light | 照明格数 |")
	out.append("| walk_speed | 探索走路耗时倍率 |")
	out.append("| hp_restore | 回复气血 |")
	out.append("| mp_restore | 回复真气 |")
	out.append("| stamina | 回复体力 |")
	out.append("| mood | 心情 |")
	out.append("| money / money_min+max | 使用得铜钱 |")
	out.append("| cure | 解除状态 |")
	out.append("| learn / require / time | 秘籍：学会什么 / 门槛 / 耗时 |")
	out.append("| passive_mp / passive_move | 秘籍被动：真气上限 / 移动力 |")
	out.append("| skill_mp / skill_cd | 秘籍招式：真气消耗 / 冷却 |")
	out.append("| thrown / thrown_effect / thrown_fixed | 暗器：是否投掷 / 附加状态 / 固定伤害 |")
	out.append("")

	var f := FileAccess.open(OUT_PATH, FileAccess.WRITE)
	if f == null:
		print("[dump] FAIL 打不开 ", OUT_PATH)
		quit(1)
		return
	f.store_string("\n".join(out))
	f.close()
	print("[dump] ok lines=", out.size(), " items=", ids.size(), " path=", OUT_PATH)
	quit()

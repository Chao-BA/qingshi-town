extends RefCounted
## 训练人偶三档预设 —— 数值直接抄《战斗系统实现计划书.md》§5（2026-12-04）。
##
## 本轮范围（计划书 §2 / §8）：
##   - 站桩还手：轮到它时自动普攻，不走位、不集火（AI 是后续里程碑）。
##   - 只挂命中/会心/闪避；招架/破防/状态/武学倍率/装备加成本轮不暴露。
##   - 不写存档：击杀不发经验、不掉物品。
##
## 气血/攻/防/集气速度/移动/会心都按 §5 表；命中与闪避表未给，暂定 85/5。

const DEFS: Dictionary = {
	## practice = 该档对手的实战值（《属性结算设计》§6）：野兽/山贼算杂兵 30，头目 800。
	## 2026-12-09 用户定：训练人偶带档位实战值以便当场验证增伤/减伤公式，
	## 但打赢不发实战、不写存档，界面仍写「无经验/掉落」。
	## 2026-12-10：三档一律标 "training": true —— 演武场全是训练人偶，
	## 打赢不产修为/熟练度、不写存档。此前只靠 tier 名等于 "dummy" 判断，
	## 而这三档 tier 是 beast/bandit/boss，导致演武场实战胜负会真发成长（P0）。
	"beast": {
		"name": "普通野兽", "hp": 150.0, "atk": 24.0, "def": 12.0,
		"qi_speed": 140.0, "move": 3, "crit": 5.0, "practice": 30, "training": true,
		"desc": "练手：打得到，也不太疼。",
	},
	"bandit": {
		"name": "山贼", "hp": 150.0, "atk": 28.0, "def": 12.0,
		"qi_speed": 150.0, "move": 3, "crit": 5.0, "practice": 30, "training": true,
		"desc": "有威胁：出手比野兽快一点。",
	},
	"boss": {
		"name": "山贼头目", "hp": 280.0, "atk": 55.0, "def": 27.0,
		"qi_speed": 180.0, "move": 4, "crit": 10.0, "practice": 800, "training": true,
		"desc": "验证高难：硬、疼、还动得快。",
	},
}

const ORDER: Array = ["beast", "bandit", "boss"]


static func label(id: String) -> String:
	var d: Dictionary = DEFS.get(id, {})
	return String(d.get("name", id))


static func desc_of(id: String) -> String:
	var d: Dictionary = DEFS.get(id, {})
	return String(d.get("desc", ""))


## 按 §5 数值造一个 battle_core 能直接吃的单位字典。
static func make(id: String, pos: Array = [10, 5]) -> Dictionary:
	var d: Dictionary = DEFS.get(id, DEFS["beast"])
	var hp := float(d.get("hp", 150.0))
	return {
		"id": "dummy_" + id,
		"name": String(d.get("name", "训练人偶")),
		"tier": id,
		"hp": hp,
		"hp_max": hp,
		"mp": 0.0,
		"mp_max": 0.0,
		"atk": float(d.get("atk", 24.0)),
		"def": float(d.get("def", 12.0)),
		"qi_speed": float(d.get("qi_speed", 140.0)),
		"move": int(d.get("move", 3)),
		"crit": float(d.get("crit", 5.0)),
		"crit_damage": 150.0,
		"hit": 85.0,
		"dodge": 5.0,
		# 本轮暂缓的判定一律置零：招架/免伤/抗性/知识/熟练度。
		"parry": 0.0,
		"damage_reduce": 0.0,
		"crit_res": 0.0,
		"status_res": 0.0,
		"knowledge": 0.0,
		"mastery": 0.0,
		"practice": int(d.get("practice", 0)),
		# 训练人偶显式声明（new_battle 读这个字段，不再靠 tier 名碰运气）：
		# 凡遵守本表造出来的一律不产成长；真敌人走 enemy_db，不给这个字段。
		"training": bool(d.get("training", true)),
		"pos": pos.duplicate(),
		"facing": "W",
		"qi": 0.0,
		"statuses": [],
		"alive": true,
		"skill": {
			"id": "punch", "name": "扑击", "power": 25.0, "mul": 1.0, "mp": 0,
			"range": 1, "effect": "", "chance": 0.0, "pierce": false,
		},
	}

class_name QuestDB
extends RefCounted
## 任务表：一条任务的台词、条件、奖励、HUD 文案都写在这一处。
##
## 为什么要有它：原先一条"一笼热包子"的知识散在四处 ——
## _npc_pages() 的台词、_on_dialogue_closed() 的结算、右上角任务条的文案、
## 外加两个常量。改一处忘一处就是 bug，加第二条任务要同时改四遍。
## 现在加任务 = 往 QUESTS 里加一段，main.gd 的解释器一个字都不用动。
##
## 约定：
##   giver      谁发布（可接任务时用它的 script）
##   turnin     交给谁（交付时用它的 script）
##   require_done  前置任务 id，空 = 无条件
##   need       交付要扣的东西 {item, count}
##   reward     交付给的东西 [{item, count}]
##   stages[st] 该任务在状态 st 下，各 NPC 怎么说
##     每个 NPC 一个变体数组，按顺序取第一条满足 if_has 的
##     action: "accept" 接任务 / "deliver" 交付 / 其它字符串原样交给 main 当特殊行为
##   hud[st]    该状态的一句话摘要，同样支持 if_has 变体
##              （旧的右上角任务条已移除，现在只有 hud_text() 还在备用，主界面不再画它）

const Q0 := 0    # 未接
const Q1 := 1    # 进行中
const Q2 := 2    # 已完成

## HUD 显示顺序 = 接任务的先后顺序
const ORDER := ["baozi_delivery", "herb_gather"]

const QUESTS := {
	"baozi_delivery": {
		"title": "一笼热包子",
		"giver": "wangshe",
		"turnin": "chenpopo",
		# 记事里显示的称呼与交代（giver/turnin 是 npc id，界面上要给人名）
		"giver_name": "王婶",
		"turnin_name": "陈婆婆",
		"desc": "王婶刚出屉一笼肉包子，想请人趁热给镇西的陈婆婆送去。她腿脚不便，已经许久没出门了。",
		"require_done": "",
		"need": {"item": "baozi", "count": 1},
		"reward": [{"item": "copper_coin", "count": 8}],
		"accept_toast": "接受任务：一笼热包子",
		"done_toast": "任务完成：一笼热包子（+8 铜钱）　王婶铺子可买卖了",
		"script": {
			"wangshe": {
				0: [{
					"pages": [
						"哟，面生得很。刚搬来青石镇的吧？",
						"我这儿蒸的肉包子，镇上就属这一笼最香。",
						"……劳你件事。镇西头住着陈婆婆，腿脚不便，你把这笼热的给她捎过去。",
						"桌上那笼刚出屉，拿了就走，别撂凉了。",
					],
					"action": "accept",
				}],
				1: [
					{
						"if_has": "baozi",
						"pages": ["包子还热着吧？陈婆婆在镇西头，顺着石板路一直往西走就是。"],
						"action": "",
					},
					{
						"pages": ["你手里空着呢——桌上那笼，先拿上再走。"],
						"action": "",
					},
				],
				# 任务做完才开张：她这会儿正忙，玩家也没钱。完成之后回来才发现
				# "她这儿能买卖"——这就是给那 8 文铜钱找的出口。
				2: [{
					"pages": [
						"陈婆婆吃上了？那就好。",
						"往后嘴馋了随时来，给你留一笼。",
						"……对了，你要是手头有山货想出手，我也收；鞋帽背篓，铺子里也有几样。",
					],
					"action": "open_shop",
				}],
			},
			"chenpopo": {
				0: [{
					"pages": [
						"……（她眯着眼晒太阳，半晌才抬眼看你）",
						"王婶的包子铺在街东头。嘴馋就往东走，闻着味儿就到了。",
					],
					"action": "",
				}],
				1: [
					{
						"if_has": "baozi",
						"pages": [
							"哎哟，还热着手呢。是王婶让你送来的？",
							"……难为她还记着我这把老骨头。",
							"替我谢她一声。这点铜钱你拿着，路上买碗茶。",
						],
						"action": "deliver",
					},
					{
						"pages": ["孩子，你手里是空的呀。是不是落哪儿了？"],
						"action": "",
					},
				],
				# 任务完成后她家就是"歇一晚"的入口：第二天山货再生，
				# 让"采→卖→买"这条环能一天一天重复，而不是捡完 6 处就没了。
				2: [{
					"pages": [
						"吃过了，吃过了。你忙你的去罢。",
						"（天色渐晚，远处鸡叫了两声——若想歇一晚，明日山货又会长出来。）",
					],
					"action": "rest_offer",
				}],
			},
			"laozhe": {
				0: [{
					"pages": [
						"这棵树比我年纪还大。听老人说，青石镇的名字，就是从它脚下的青石来的。",
						"镇上人不多，你来我往的，日子倒也过得去。",
					],
					"action": "",
				}],
				1: [{
					"pages": [
						"往西去？过了石板路第二户就是陈婆婆家。",
						"这棵树比我年纪还大。青石镇的名字，就是从它脚下的青石来的。",
					],
					"action": "",
				}],
				2: [{
					"pages": [
						"这棵树比我年纪还大。听老人说，青石镇的名字，就是从它脚下的青石来的。",
						"镇上人不多，你来我往的，日子倒也过得去。",
					],
					"action": "",
				}],
			},
		},
		"hud": [
			[{"text": "街上有个包子铺，王婶像是想找人说句话"}],
			[
				{"if_has": "baozi", "text": "【一笼热包子】把包子送给镇西的陈婆婆"},
				{"text": "【一笼热包子】桌上那笼包子，先拿上"},
			],
			[{"text": "【一笼热包子】已完成　·　王婶铺子可买卖"}],
		],
	},
	"herb_gather": {
		"title": "陈婆婆的草药",
		"giver": "chenpopo",
		"turnin": "chenpopo",
		"giver_name": "陈婆婆",
		"turnin_name": "陈婆婆",
		"desc": "陈婆婆腿脚不中用了，往年都是自己去镇外采止血草。她想托你采三株回来，好调一瓶金疮药给镇上人用。",
		"require_done": "baozi_delivery",   # 送完包子、跟她混了个脸熟才开口求你
		"need": {"item": "herb", "count": 3},
		"reward": [
			{"item": "healing_salve", "count": 1},
			{"item": "copper_coin", "count": 10},
		],
		"accept_toast": "接受任务：陈婆婆的草药",
		"done_toast": "任务完成：陈婆婆的草药（得金疮药 · 10 铜钱）",
		"script": {
			"chenpopo": {
				0: [{
					"pages": [
						"（她把药臼搁下，揉了揉膝盖）",
						"老骨头不中用了。镇子边上那几味止血草，往年都是我自己去采，如今走不动喽。",
						"你若是路过，替我采三株回来？我调些金疮药，镇上人磕了碰了都用得上。",
					],
					"action": "accept",
				}],
				1: [
					{
						"if_count": {"item": "herb", "count": 3},
						"pages": [
							"（她接过那三株草，凑近闻了闻）",
							"……是它，就是这个味儿。",
							"你等着，我给你调一瓶。",
						],
						"action": "deliver",
					},
					{
						"pages": ["还差些。镇子西边、北边那块巨石底下，都长着止血草。"],
						"action": "",
					},
				],
				2: [{
					"pages": [
						"这瓶金疮药你收着，是我谢你的。",
						"……对了，你若得闲，去问问树下那位老先生。这方子还是他年轻时教我的，他知道的比我多。",
					],
					"action": "",
				}],
			},
			# 第二环：交完药去找老者，他把方子的来历讲给你听。
			# 他只是讲故事、不改状态，所以放在 Q2 的收尾台词里。
			"laozhe": {
				2: [{
					"pages": [
						"（他捻着胡须，笑了）金疮药？那是陈婆婆抬举我。",
						"年轻时我在外头跑镖，跌打损伤见得多，方子是那时候一点点攒下的。",
						"这棵树比我年纪还大。青石镇的名字，就是从它脚下的青石来的。",
					],
					"action": "",
				}],
			},
		},
		"hud": [
			[{"text": "陈婆婆像是有什么话想说"}],
			[{"text": "【陈婆婆的草药】采止血草交给她"}],
			[{"text": "【陈婆婆的草药】已完成　·　去问问树下老者"}],
		],
	},
}


## 取某个任务、某个 NPC、某个状态下该说的话。返回 {} 表示这个 NPC 此刻没词。
## 变体按顺序第一条满足条件的胜出：
##   if_has   背包里有这件东西（>0）
##   if_count 背包里够这个数量
## 都不满足就返回 {}。
static func entry(qid: String, npc_id: String, st: int, count_of: Callable) -> Dictionary:
	var q: Dictionary = QUESTS.get(qid, {})
	var npc_map: Dictionary = q.get("script", {}).get(npc_id, {})
	var variants: Array = npc_map.get(st, [])
	for v in variants:
		var d := v as Dictionary
		var need_item := String(d.get("if_has", ""))
		if need_item != "" and int(count_of.call(need_item)) <= 0:
			continue
		var ic: Dictionary = d.get("if_count", {})
		if not ic.is_empty():
			if int(count_of.call(String(ic.get("item", "")))) < int(ic.get("count", 1)):
				continue
		return v
	return {}


## 该任务此刻能不能接（前置做完了没）
static func available(qid: String, state_of: Callable) -> bool:
	var q: Dictionary = QUESTS.get(qid, {})
	var pre := String(q.get("require_done", ""))
	if pre == "":
		return true
	return int(state_of.call(pre)) == Q2


## 某状态下 HUD 那行字；没有就返回空串
static func hud_text(qid: String, st: int, count_of: Callable) -> String:
	var q: Dictionary = QUESTS.get(qid, {})
	var rows: Array = q.get("hud", [])
	if st < 0 or st >= rows.size():
		return ""
	for v in rows[st]:
		var d := v as Dictionary
		var need_item := String(d.get("if_has", ""))
		if need_item != "" and int(count_of.call(need_item)) <= 0:
			continue
		var ic: Dictionary = d.get("if_count", {})
		if not ic.is_empty():
			if int(count_of.call(String(ic.get("item", "")))) < int(ic.get("count", 1)):
				continue
		return String(d.get("text", ""))
	return ""

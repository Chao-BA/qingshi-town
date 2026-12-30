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
## 2026-12-24 追加杀敌委托链（陈大山发布/交付，enemy_kills 计进度，与敌人录同源）：
##   bandit_hunt → quarry_tyrant → dock_scourge，前置串成一条，同时最多一条可接。
const ORDER := ["baozi_delivery", "herb_gather", "new_gloves",
	"bandit_hunt", "quarry_tyrant", "dock_scourge"]

## 击杀需求要显示敌人中文名，直接读敌人库（enemy_db 不依赖 quest_db，无循环）
const ENEMY_DB := preload("res://scripts/enemy_db.gd")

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
						"……对了，你要是手头有山货想出手，我也收；吃喝日用，铺子里也有几样。",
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
		"desc": "陈婆婆要调一瓶金疮药给镇上人用。主药她还存着，就缺三株青穗草做引子——往年都是自己去镇外采，如今腿脚不中用了。",
		"require_done": "baozi_delivery",   # 送完包子、跟她混了个脸熟才开口求你
		# 2026-12-10 改：原来要止血草（良品·中），但采集开局是 Lv1、上限凡品，采不到；
		#   良品 Lv2 才解锁（300 经验 ≈ 20 次采集），开局任务还是等不起。改要青穗草（凡品），
		#   开局采药就能出。止血草留作 Lv2 之后的高价药材（可卖 8 文）。
		"need": {"item": "qingsui_grass", "count": 3},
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
						"老骨头不中用了。金疮药的主药我还存着，就缺几株青穗草做引子——",
						"往年都是我自己去镇外采，如今走不动喽。你若是路过，替我采三株回来？",
						"我调些金疮药，镇上人磕了碰了都用得上。",
					],
					"action": "accept",
				}],
				1: [
					{
						"if_count": {"item": "qingsui_grass", "count": 3},
						"pages": [
							"（她接过那三把青穗草，凑近闻了闻）",
							"……是它，就是这个味儿。",
							"你等着，我给你调一瓶。",
						],
						"action": "deliver",
					},
					{
						"pages": ["还差些。镇子西边、北边那块巨石底下，那丛青穗草长得最好。"],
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
			[{"text": "【陈婆婆的草药】采青穗草交给她"}],
			[{"text": "【陈婆婆的草药】已完成　·　去问问树下老者"}],
		],
	},
	# 老师傅的活计（锻造小游戏.md §6）：交木材×3 + 绳子×1 → 木制手套配方 + 20 文。
	# 制衣在村里只有这一条配方，所以这条任务就是制衣的入口。
	# needs 是数组（一条任务要好几样东西），和老的 need 单条写法并存，见 needs_of()。
	"new_gloves": {
		"title": "一副新手套",
		"giver": "shifu",
		"turnin": "shifu",
		"giver_name": "老师傅",
		"turnin_name": "老师傅",
		"desc": "老师傅是镇上打了半辈子铁的铁匠，脾气倔，认材料不认人。他的旧手套烤得发脆，虎口早磨穿了，嘴上说不要紧，抡锤时却总避开右手。",
		"require_done": "",
		# 2026-12-13 用户定：改成只采木头×3（去绳子），走「闲聊」自然触发。
		"needs": [
			{"fam": "wood", "count": 3},
		],
		"reward": [{"item": "copper_coin", "count": 20}],
		"reward_recipe": "wooden_gloves",
		"accept_toast": "接受任务：一副新手套",
		"done_toast": "任务完成：一副新手套（+20 铜钱 · 得到配方道具「木制手套配方」）",
		"script": {
			"shifu": {
				0: [{
					"pages": [
						"（炉火正旺，他停下手里的活，拿汗巾抹了把脸。）",
						"「我是这镇上打铁的，炉子边混了大半辈子。生人？站远点，火星子溅着你。」",
						"（他把右手往围裙后头缩了缩。）",
						"「……手套？烤脆了，凑合使。」",
						"「你要真闲得慌，给我凑三根木头。我缝一副，省得你看着碍眼。」",
					],
					"action": "accept",
				}],
				1: [
					{
						"if_count": {"fam": "wood", "count": 3},
						"pages": [
							"（他瞥了眼你手里的料，哼了一声）",
							"「凑齐了？搁这儿吧。」",
						],
						"action": "deliver",
					},
					{
						"pages": ["「三根木头。别拿破柴火糊弄我。」"],
						"action": "",
					},
				],
				2: [{
					"pages": [
						"（新缝的手套绑在掌上，木片还带着刨花香）",
						"「……还行。这张谱子给你，自己缝去。缝歪了别赖我。」",
						"（递过来一张米白纸，上面印着护手的针脚记号。）",
					],
					"action": "shifu_menu",
				}],
			},
		},
		"hud": [
			[{"text": "老师傅的手套磨破了，他像是缺些木料"}],
			[{"text": "【一副新手套】凑木材 ×3 给老师傅"}],
			[{"text": "【一副新手套】已完成　·　得到「木制手套配方」道具"}],
		],
	},

	# ---------------- 杀敌委托链（2026-12-24） ----------------
	# 进度直接读 main.enemy_kills（与敌人录击杀数同源），不新增存档字段；
	# 需求写作 {"kill": "<enemy_db id>", "count": n}，与物品/族需求共用 needs_of/has_all/progress_sum。
	"bandit_hunt": {
		"title": "清剿山贼",
		"giver": "chenDashan",
		"turnin": "chenDashan",
		"giver_name": "陈大山",
		"turnin_name": "陈大山",
		"desc": "后山山寨的山贼近来常下山劫猎户的货担。陈大山托你替镇上除去这伙人。",
		"require_done": "new_gloves",
		"needs": [{"kill": "bandit", "count": 3}],
		"reward": [{"item": "copper_coin", "count": 25}, {"item": "wood_chip", "count": 2}],
		"accept_toast": "接受任务：清剿山贼",
		"done_toast": "任务完成：清剿山贼（+25 铜钱 · 粗木碎屑 ×2）",
		"script": {
			"chenDashan": {
				0: [{
					"pages": [
						"（陈大山把肩上的猎叉往地上一顿。）",
						"「后山那伙山贼越来越不象话，前几日连我挑下山的两张狼皮都抢了。」",
						"「少侠若有胆气，替镇上除掉三个山贼。山寨后山那条路，往西进后山就是。」",
					],
					"action": "accept",
				}],
				1: [
					{
						"if_count": {"kill": "bandit", "count": 3},
						"pages": [
							"「听说山贼已经清了三个？好身手。」",
							"「这点心意收下，往后山里客气多了。」",
						],
						"action": "deliver",
					},
					{
						"pages": ["「山贼还没除够三个呢，后山往西走，别硬闯石大夯那头。」"],
						"action": "",
					},
				],
				2: [{
					"pages": [
						"「山货路总算清静了。要买肉食山货、菜谱，随时来我摊上。」",
					],
					"action": "",
				}],
			},
		},
		"hud": [
			[{"text": "陈大山念叨后山山贼劫了货担"}],
			[
				{"if_count": {"kill": "bandit", "count": 3}, "text": "【清剿山贼】已除掉 3 名山贼，回陈大山处交差"},
				{"text": "【清剿山贼】击杀山贼 ×3（后山·山寨后山）"},
			],
			[{"text": "【清剿山贼】已完成"}],
		],
	},

	"quarry_tyrant": {
		"title": "采石场的石大夯",
		"giver": "chenDashan",
		"turnin": "chenDashan",
		"giver_name": "陈大山",
		"turnin_name": "陈大山",
		"desc": "废弃采石场的把头石大夯仗着力大，封了猎户进山的石道。陈大山请你去会会他。",
		"require_done": "bandit_hunt",
		"needs": [{"kill": "quarry_foreman", "count": 1}],
		"reward": [
			{"item": "copper_coin", "count": 40},
			{"item": "quenched_sand", "count": 2},
			{"item": "small_chisel", "count": 1},
		],
		"accept_toast": "接受任务：采石场的石大夯",
		"done_toast": "任务完成：采石场的石大夯（+40 铜钱 · 淬铁砂 ×2 · 小凿子）",
		"script": {
			"chenDashan": {
				0: [{
					"pages": [
						"「山贼退了，可采石场那个石大夯还堵着进山的石道。」",
						"「那人身量跟石碾子似的，一柄铁锤舞得虎虎生风。你要是能压下他，我给他那把小凿子就归你。」",
						"「后山的废弃矿洞碑能进采石场，当心他砸下来那几锤。」",
					],
					"action": "accept",
				}],
				1: [
					{
						"if_count": {"kill": "quarry_foreman", "count": 1},
						"pages": [
							"「石大夯真让你放倒了？我早瞧他那把铁锤不顺眼。」",
							"「拿好这把小凿子，挖矿时兴许用得上。」",
						],
						"action": "deliver",
					},
					{
						"pages": ["「石大夯还立着呢。他血厚，别跟他硬拼真气。」"],
						"action": "",
					},
				],
				2: [{
					"pages": ["「石道通了。往后进山卖山货，也不用绕远了。」"],
					"action": "",
				}],
			},
		},
		"hud": [
			[{"text": "石大夯封了进山的石道，陈大山在等消息"}],
			[
				{"if_count": {"kill": "quarry_foreman", "count": 1}, "text": "【采石场的石大夯】已击败石大夯，回陈大山处交差"},
				{"text": "【采石场的石大夯】击败石大夯 ×1（废弃采石场）"},
			],
			[{"text": "【采石场的石大夯】已完成"}],
		],
	},

	"dock_scourge": {
		"title": "漕帮扰码头",
		"giver": "chenDashan",
		"turnin": "chenDashan",
		"giver_name": "陈大山",
		"turnin_name": "陈大山",
		"desc": "淮水漕帮占着码头货栈，连山货挑到河边都要交「过路钱」。陈大山请你清理打手与船手。",
		"require_done": "quarry_tyrant",
		"needs": [
			{"kill": "caobang_thug", "count": 2},
			{"kill": "caobang_boatman", "count": 1},
		],
		"reward": [
			{"item": "copper_coin", "count": 80},
			{"item": "soaked_hemp", "count": 3},
			{"item": "spirit_stone", "count": 2},
		],
		"accept_toast": "接受任务：漕帮扰码头",
		"done_toast": "任务完成：漕帮扰码头（+80 铜钱 · 水浸麻絮 ×3 · 青石矿 ×2）",
		"script": {
			"chenDashan": {
				0: [{
					"pages": [
						"「石道通了，可货到了码头还得挨漕帮的宰。」",
						"「打手加船手，三人一伙守着货栈。替我把这几个撂倒，剩下的舵主我另想办法。」",
						"「去后山的码头货栈碑寻他们，水边的功夫滑，脚底下留神。」",
					],
					"action": "accept",
				}],
				1: [
					{
						"if_all_count": [
							{"kill": "caobang_thug", "count": 2},
							{"kill": "caobang_boatman", "count": 1},
						],
						"pages": [
							"「打手两个、船手一个，都办妥了？痛快！」",
							"「这些铜钱和料你收着，码头这一段暂且太平了。」",
						],
						"action": "deliver",
					},
					{
						"pages": ["「漕帮打手要两个、船手要一个，一个都不能少。」"],
						"action": "",
					},
				],
				2: [{
					"pages": [
						"「漕帮的爪牙散了，可舵主沈观澜还在货栈里坐着。」",
						"「等哪日你想替镇上拔掉这根刺，再来找我。」",
					],
					"action": "",
				}],
			},
		},
		"hud": [
			[{"text": "漕帮卡着码头货栈，陈大山想清理打手"}],
			[
				{"if_all_count": [
					{"kill": "caobang_thug", "count": 2},
					{"kill": "caobang_boatman", "count": 1},
				], "text": "【漕帮扰码头】已清干净，回陈大山处交差"},
				{"text": "【漕帮扰码头】击败漕帮打手 ×2 + 船手 ×1（码头货栈）"},
			],
			[{"text": "【漕帮扰码头】已完成"}],
		],
	},
}


## 该任务要交的东西，统一成数组（一条可能要好几种料）。
##   "needs": [{"fam": "wood", "count": 3}, {"item": "rope", "count": 1}]
##   "need":  {"item": "qingsui_grass", "count": 3}     ← 老写法，等价于只有一条
## 元素里带 "fam" 就是「这一族任意件都算」（族表在 CraftDB.FAMILY_IDS）；
## 带 "item" 就是指定物品。两者可以混。
static func needs_of(q: Dictionary) -> Array:
	var arr: Array = q.get("needs", [])
	if not arr.is_empty():
		return arr
	var one: Dictionary = q.get("need", {})
	if one.is_empty():
		return []
	return [one]


## 一条需求要什么：族给「木材」，指定物品给物品名，击杀给「击杀山贼」
## （name_of 由调用方给，通常是 ItemDB.display_name）
static func need_label(nd: Dictionary, name_of: Callable = Callable()) -> String:
	if nd.has("kill"):
		var eid := String(nd["kill"])
		return "击杀" + String(ENEMY_DB.DEFS.get(eid, {}).get("name", eid))
	if nd.has("fam"):
		return String(CraftDB.FAMILY_LABEL.get(String(nd["fam"]), String(nd["fam"])))
	var id := String(nd.get("item", ""))
	return String(name_of.call(id)) if name_of.is_valid() else id


## 「木材 ×3 + 绳子 ×1」
static func needs_text(q: Dictionary, name_of: Callable = Callable()) -> String:
	var parts: Array = []
	var kill_seen := false
	for nd in needs_of(q):
		var d := nd as Dictionary
		var lbl := need_label(d, name_of)
		if d.has("kill") and kill_seen and lbl.begins_with("击杀"):
			lbl = lbl.substr(2)   # 多条击杀需求只在第一条写「击杀」
		if d.has("kill"):
			kill_seen = true
		parts.append("%s × %d" % [lbl, int(d.get("count", 1))])
	return " + ".join(PackedStringArray(parts))


## 这一条已经有多少：击杀 → enemy_kills；族 → 该族所有件数之和；物品 → 背包数量。
## count_of 由调用方提供（main / quest_ui），约定击杀类传 "kill:<敌人id>"。
static func have_of(nd: Dictionary, count_of: Callable) -> int:
	if nd.has("kill"):
		return int(count_of.call("kill:" + String(nd["kill"])))
	if nd.has("fam"):
		var n := 0
		for id in CraftDB.ids_in(String(nd["fam"])):
			n += int(count_of.call(String(id)))
		return n
	return int(count_of.call(String(nd.get("item", ""))))


## 够不够交，全部需求都要满足
static func has_all(q: Dictionary, count_of: Callable) -> bool:
	for nd in needs_of(q):
		var d := nd as Dictionary
		if have_of(d, count_of) < int(d.get("count", 1)):
			return false
	return true


## 详情页的进度：「木材 2/3　绳子 0/1」
static func progress_text(q: Dictionary, count_of: Callable, name_of: Callable = Callable()) -> String:
	var parts: Array = []
	for nd in needs_of(q):
		var d := nd as Dictionary
		var want := int(d.get("count", 1))
		parts.append("%s %d/%d" % [need_label(d, name_of), mini(have_of(d, count_of), want), want])
	return "　".join(PackedStringArray(parts))


## 概览用的「总进度」：各条之和，给江湖事的 cur/max 用
static func progress_sum(q: Dictionary, count_of: Callable) -> Dictionary:
	var cur := 0
	var mx := 0
	for nd in needs_of(q):
		var d := nd as Dictionary
		var want := int(d.get("count", 1))
		mx += want
		cur += mini(have_of(d, count_of), want)
	return {"cur": cur, "max": mx}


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
		if not _if_count_ok(d, count_of):
			continue
		return v
	return {}


## if_count 的条件：{"item": id, "count": n} / {"fam": 族, "count": n} / {"kill": 敌人id, "count": n}
## if_all_count：多条同时满足（如「打手 ×2 + 船手 ×1」的交付判定）
static func _if_count_ok(d: Dictionary, count_of: Callable) -> bool:
	var all: Array = d.get("if_all_count", [])
	if not all.is_empty():
		for c in all:
			if have_of(c as Dictionary, count_of) < int((c as Dictionary).get("count", 1)):
				return false
		return true
	var ic: Dictionary = d.get("if_count", {})
	if ic.is_empty():
		return true
	return have_of(ic, count_of) >= int(ic.get("count", 1))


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
		if not _if_count_ok(d, count_of):
			continue
		return String(d.get("text", ""))
	return ""

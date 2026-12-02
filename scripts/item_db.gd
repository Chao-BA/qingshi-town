class_name ItemDB
extends RefCounted
## 物品定义表（数据驱动）：id → 名称 / 描述 / 堆叠上限 / 像素图标
## 图标用字符画现画（与角色贴图同一套做法），不依赖额外美术素材

const SCALE := 4          # 每个字符像素放大倍数（8×8 → 32×32）
const MAX_STACK := 99

## 新物品走真 PNG（assets/icons/<id>.png），不必再写字符画；
## 但图标万一缺失，icon() 回退到这个"布包"占位，避免 def["px"] 崩掉。
const DEFAULT_PX := [
	"yyyyyyyy",
	"yYYYYYYy",
	"yYiiiiYy",
	"yYiYYiYy",
	"yYiYYiYy",
	"yYiiiiYy",
	"yYYYYYYy",
	"yyyyyyyy",
]

# 字符 → 颜色（"." 为透明）
const PAL := {
	".": Color(0, 0, 0, 0),
	"g": Color("6f757d"), "G": Color("b6bcc4"), "d": Color("3f444b"),
	"a": Color("3f7a3a"), "A": Color("7fbf5f"),
	"y": Color("a97c1f"), "Y": Color("ecc95a"),
	"w": Color("f0e3c0"), "p": Color("e9e6d8"), "i": Color("6b6656"),
}

const ITEMS := {
	"stone_piece": {
		"name": "青石碎片",
		"desc": "路边的碎青石，棱角还算齐整，能垫门槛也能当投石。",
		"px": [
			"..gGGg..",
			".gGGGGg.",
			"gGGggGGg",
			"gGgggGGg",
			"gGGgGGGg",
			"gGGGGGGg",
			".gGGGGg.",
			"..gggg..",
		],
	},
	"herb": {
		"name": "止血草",
		"desc": "镇外随处可见的野草，嚼碎敷在伤口上能止血。",
		"px": [
			"...A....",
			"..AaA...",
			".AaAAa..",
			"AaAAAAa.",
			".AaAAa..",
			"..AaA...",
			"...a....",
			"...a....",
		],
	},
	"healing_salve": {
		"name": "金疮药",
		"desc": "陈婆婆按老方子调的伤药，瓷瓶封口，揭开一股浓重的药香。",
		"px": [
			"...YY...",
			"..yYYy..",
			".wwwwww.",
			"wppppppw",
			"wpiiiipw",
			"wpiiiipw",
			".wppppw.",
			"..wwww..",
		],
	},
	"dry_ration": {
		"name": "干粮",
		"desc": "硬得硌牙的饼子，走远路时顶一顿。",
		"px": [
			"..YYYY..",
			".YwwwwY.",
			"YwwwwwwY",
			"YwwwwwwY",
			"YwwwwwwY",
			"YwwwwwwY",
			".YwwwwY.",
			"..YYYY..",
		],
	},
	"copper_coin": {
		"name": "铜钱",
		"desc": "镇里通行的零钱，方孔圆钱，一串一百文。",
		"px": [
			"..yyyy..",
			".yYYYYy.",
			"yYYYYYYy",
			"yYY..YYy",
			"yYY..YYy",
			"yYYYYYYy",
			".yYYYYy.",
			"..yyyy..",
		],
	},
	"baozi": {
		"name": "包子",
		"desc": "刚出锅的肉包子，还冒着热气。",
		"px": [
			"..wwww..",
			".wwwwww.",
			"wwiwwiww",
			"wwwwwwww",
			"wwiwwiww",
			"wwwwwwww",
			".pwwwwp.",
			"..pppp..",
		],
	},
	"old_letter": {
		"name": "旧信",
		"desc": "边角发脆的信纸，字迹被水洇开了一半，落款只剩一个「陈」字。",
		"px": [
			".pppppp.",
			".piiipp.",
			".pppppp.",
			".piiipp.",
			".pppppp.",
			".piipp..",
			".pppppp.",
			"........",
		],
	},
	# ---------------- 采集物（地上长的，能卖给王婶） ----------------
	# sell = 卖价（铜钱）。只有 harvest=true 的东西能在铺子里出手，
	# 免得玩家把任务用的包子、旧信也卖掉。
	"wild_veg": {
		"name": "野菜",
		"desc": "镇外草地里随手就能掐一把的嫩叶，回去焯水就能上桌。",
		"sell": 1, "harvest": true,
		# 中间亮绿、外圈暗绿：草地本身是中绿，只用一种绿会糊进背景，
		# 明暗两层才在草地上立得起来（第一版画成米白"白菜"，远看像一团云）
		# 两簇叶子中间留缝：对称的"上尖下宽"会读成一棵小树，散开才像一把野菜
		"px": [
			"A....A..",
			"AA..AA..",
			".AA.AA..",
			"..AAA...",
			"..AaA...",
			".AAaAA..",
			"...i....",
			"...i....",
		],
	},
	"firewood": {
		"name": "柴火",
		"desc": "干透的松枝，掰断时有股清苦的香气，灶上正缺这个。",
		"sell": 2, "harvest": true,
		# 两根交叉的枯枝。原来画成"方框 + 两条腿"，在 32px 下读成一张小桌子/人脸
		"px": [
			"iy....yi",
			".iy..yi.",
			"..iyyi..",
			"...yy...",
			"..iyyi..",
			".iy..yi.",
			"iy....yi",
			"........",
		],
	},
	"wood": {
		"name": "木材",
		"desc": "刚伐下的圆木，断面还是湿的白茬，得晾些日子才能用。",
		"sell": 3, "harvest": true,
		# 两根叠放的木条：深褐边、棕色芯，横竖错开一格，32px 下才读得出"木材"
		"px": [
			"........",
			"iiiiii..",
			"iyyyyi..",
			"iiiiii..",
			"..iiiiii",
			"..iyyyyi",
			"..iiiiii",
			"........",
		],
	},
	"mushroom": {
		"name": "山菇",
		"desc": "老树根下冒出来的伞菇，肉厚味浓，配肉馅最香。",
		"sell": 3, "harvest": true,
		# 伞盖整片亮黄、下沿一条深棕（读成"伞的厚度"）、柄用米白：
		# 第一版在伞上点了几颗深色斑点想做出菌盖纹理，32px 下只剩噪点，远看像一朵黄花
		"px": [
			"..YYYY..",
			".YYYYYY.",
			"YYYYYYYY",
			"YYYYYYYY",
			"yyyyyyyy",
			"...pp...",
			"..pppp..",
			"........",
		],
	},
	# ---------------- 铺子里的货（花钱的出口） ----------------
	"straw_shoes": {
		"name": "草鞋",
		"desc": "新编的稻草鞋，轻便合脚。穿上走路快了不少。",
		"buy": 6, "wear": true,
		# 一只侧看的鞋：上沿黄、鞋膛米白、底边棕，比"两个小方块"好认
		"px": [
			"........",
			"........",
			".yyyyyy.",
			"yYYYYYYy",
			"yYwwwwYy",
			"yYYYYYYy",
			".yyyyyy.",
			"........",
		],
	},
	"basket": {
		"name": "背篓",
		"desc": "竹篾编的背篓，能多装不少东西。",
		"buy": 5, "wear": true,
		"px": [
			"..y..y..",
			".y.YY.y.",
			"yYYYYYYy",
			"YyYyYyYY",
			"YyyyyyyY",
			".YyyyyY.",
			"..YyyY..",
			"........",
		],
	},
	# 2026-11-27 用户定：绿色抽绳布袋，名叫「劣质储物袋」（名字劣质、品质良品·中），
	# 占背包槽、每分类 +12 格（良品档，见《装备数值表》§6 的 6/12/18 阶梯）。
	# 图标原本是 assets/icons/ 里一直没条目的备用图 pouch_space，这次直接拿来当正式 id。
	"pouch_space": {
		"name": "劣质储物袋",
		"desc": "灰绿粗麻缝的抽绳袋，袋口的绳结打得歪歪扭扭。往里塞东西时总觉得它比看上去能装——大概是因为袋底那片补丁。",
		"buy": 16, "wear": true,
	},
	# ---------------- 铺子杂物（让行囊六类都能填上，图标来自用户手抠图集） ----------------
	# 这几件无特殊效果，纯粹让"秘籍/地图"两个空分类有内容、行囊不再是半个空架。
	# 定价都 ≥6 文：shop-test 第 4 条验"剩 4 文买不起任何东西"，不能被新货破坏。
	"manual": {
		"name": "养元诀", "desc": "线装旧卷，纸页泛黄。至于里面写的什么，得静下心慢慢参。",
		"buy": 12, "px": ["........", ".pppppp.", ".piiipp.", ".pppppp.", ".piiipp.", ".pppppp.", ".pppppp.", "........"],
	},
	"map": {
		"name": "折叠地图", "desc": "手绘的青石镇一带山川图，边角磨得起了毛。",
		"buy": 8, "px": [".pppppp.", ".piiipp.", ".pppppp.", ".piiipp.", ".pppppp.", ".piiipp.", ".pppppp.", "........"],
	},
	"bundle": {
		"name": "布包袱", "desc": "蓝布包的包袱，系了个死结。出门在外，总得有个装东西的。",
		"buy": 6, "px": ["..yyyy..", ".yYYYYy.", "yYYYYYYy", "YyYYYYyY", "YYYYYYYY", ".YyyyyY.", "..yyyy..", "........"],
	},
	"firestarter": {
		"name": "火折子", "desc": "竹筒装的火折，吹一口就着。走夜路时揣一个心里踏实。",
		"buy": 6, "px": ["..yyyy..", ".yYYYYy.", "yYyyyyYy", "yYyyYyYy", "yYyyyyYy", "yYYYYYYy", ".yyyyyy.", "........"],
	},
	"bowl": {
		"name": "粗瓷碗", "desc": "青边粗瓷碗，碗底有个小豁口。镇上人家吃饭都使这个。",
		"buy": 7, "px": ["..GGGG..", ".GwwwwG.", "GwwwwwwG", "GwwwwwwG", "GwwwwwwG", ".GwwwwG.", "..GGGG..", "........"],
	},
	# ---------------- 第二批手抠图标（用户修图，16 件） ----------------
	# 全部走 assets/icons/<id>.png 真图，无字符画；描述按图意写，价均 ≥5 文。
	# 装备
	"wooden_sword": {
		"name": "木剑", "desc": "整块木头削的练习剑，剑脊还留着刀痕。习武先从它开始。",
		"buy": 8,
	},
	"wooden_gloves": {
		"name": "木制手套", "desc": "木片串成的护手，绑在掌上沉甸甸的。练掌力时戴着。",
		"buy": 7,
	},
	"dagger": {
		"name": "铁匕首", "desc": "短刃寸许，刃口泛着冷光。揣在怀里防身，比长剑利落。",
		"buy": 14,
	},
	"jade": {
		"name": "白玦佩", "desc": "温白玉环，系着红绳。镇上人家的定情信物，捡着了可得还回去。",
		"buy": 18,
	},
	# 秘籍
	"external_manual": {
		"name": "青石拳", "desc": "手绘的拳谱，一路路拳架都画着人形小图，旁注「沉肩、坠肘」。页角被人翻得起了毛。",
		"buy": 16,
	},
	"internal_manual": {
		"name": "踏草步", "desc": "羊皮卷轴，画着落脚换步的图样，一张接一张，像在草尖上踩出的路。看不懂，但看着就值钱。",
		"buy": 20,
	},
	# 消耗品 / 吃食
	"purple_yam": {
		"name": "紫薯", "desc": "蒸熟了又香又面，掰开是紫心。赶路时揣一个顶饿。",
		"buy": 6,
	},
	"carrot": {
		"name": "胡萝卜", "desc": "带着缨子的新鲜胡萝卜，生吃脆甜。",
		"buy": 5,
	},
	"potato": {
		"name": "土豆", "desc": "从土里刨出来的疙瘩，烤熟了喷香。镇上的主食。",
		"buy": 5,
	},
	"water_flask": {
		"name": "水壶", "desc": "粗陶带盖的水壶，灌满能喝一路。走远路少不了。",
		"buy": 9,
	},
	# 材料（采集物，可卖）
	"rope": {
		"name": "绳子", "desc": "搓得结实的麻绳，捆柴绑行李都用得上。",
		"buy": 6, "sell": 3, "harvest": true,
	},
	"dead_branch": {
		"name": "枯树枝", "desc": "风干的老枝，一折就断。拿回去当柴烧正好。",
		"buy": 5, "sell": 2, "harvest": true,
	},
	"poison_mushroom": {
		"name": "毒蘑菇", "desc": "伞盖鲜红带白点，越好看越碰不得。王婶说这玩意儿她不收。",
		"buy": 7, "sell": 0, "harvest": true,
	},
	# 其他 / 奇物
	"gold_ingot": {
		"name": "金元宝", "desc": "沉甸甸的金元宝，元宝底下刻着银楼的记号。发财了。",
		"buy": 30,
	},
	"silver": {
		"name": "碎银子", "desc": "几块剪开的碎银，买东西时按分量花。比铜钱值钱多了。",
		"buy": 15,
	},
	"windmill": {
		"name": "风车", "desc": "竹纸糊的小风车，插在杆上呼呼转。孩子见了走不动道。",
		"buy": 10,
	},
	# 粗布衣裤（用户手抠图，装备类）
	"cloth_shirt": {
		"name": "粗布上衣", "desc": "厚实的粗布短褂，斜襟束腰。下地干活穿的，耐磨耐脏。",
		"buy": 12,
	},
	"cloth_pants": {
		"name": "粗布裤子", "desc": "同色粗布裁的裤子，裤脚束紧。配一身正好，走山路不绊腿。",
		"buy": 10,
	},
	# ---- 第三批（图标待 AI 出图，见 docs/prompts_items_batch3.md）----
	# 先登记：assets/icons/<id>.png 一放进去就自动替换字符画，不用改代码。
	# 采集类（harvest=true）能卖给王婶；任务类（无 harvest/buy）卖不掉，免得顺手卖穿任务。
	"lingzhi": {
		"name": "灵芝", "desc": "赤褐色的扇盖，边缘一圈米白。山里的老辈说，这东西长在背阴的石缝里。",
		"harvest": true, "sell": 6,
	},
	"ginseng": {
		"name": "老山参", "desc": "有个人形的根，须子长得像胡须。真参要长十几年，挖的时候得用竹签一点点剔土。",
		"harvest": true, "sell": 8,
	},
	"qi_pill": {
		"name": "回气丹", "desc": "赭红的丸药装在一只粗陶小瓶里，塞子是旧布卷的。跑远路的人揣一瓶在怀里，撑不住时倒一颗含着。",
		"buy": 25,
		# 2026-11-27 已补真图（药瓶），px 只作图标缺失时的兜底。
		"px": ["........", "..yyyy..", ".yYYYYy.", "yYYwwYYy",
			"yYYwwYYy", ".yYYYYy.", "..yyyy..", "........"],
	},
	"medicinal_wine": {
		"name": "药酒", "desc": "陶坛封着红布，泡的是祛风的草药。抿一口从喉咙烧到胃里，寒气散得快。",
		"buy": 18,
	},
	"wine": {
		"name": "望禾酒", "desc": "青石镇自家酿的米酒，坛口扎着红布。酒色微浑，回甘里带一点新米的甜，赶山路前喝一碗，胆气壮些。",
		"buy": 12, "sell": 4,
	},
	"animal_hide": {
		"name": "兽皮", "desc": "灰褐色的短毛皮子，里子是浅褐的鞣革。做鞋面、补裤子都用得上。",
		"harvest": true, "sell": 9,
	},
	"honeycomb": {
		"name": "蜂巢", "desc": "掰下来的一块野蜂巢，巢房里还挂着蜜。甜得发齁，就是容易招蚂蚁。",
		"harvest": true, "sell": 5,
	},
	"chestnut": {
		"name": "山栗", "desc": "深褐色的壳，底面平平的。搁在火塘边烤到裂口，剥出来是金黄的。",
		"harvest": true, "sell": 3,
	},
	"bird_egg": {
		"name": "鸟蛋", "desc": "蛋壳上带着细褐色斑点，还温着。掏鸟窝这事，老人说损阴德。",
		"harvest": true, "sell": 2,
	},
	"bamboo_tube": {
		"name": "竹筒", "desc": "一节青竹，木塞封口，麻绳一提就能走。装水装米都成，比陶罐经摔。",
		"buy": 6,
	},
	"bamboo_hat": {
		"name": "斗笠", "desc": "竹篾编的锥形宽檐帽。日头毒、雨点急，往头上一扣就成。",
		"buy": 14,
	},
	"straw_cape": {
		"name": "蓑衣", "desc": "草茎一层压一层编的披肩，雨天背上不渗水。沉是沉，胜在管用。",
		"buy": 18,
	},
	"woodcutter_knife": {
		"name": "柴刀", "desc": "厚背短刃，砍柴劈竹都靠它。刃口卷了就在石头上蹭两下。",
		"buy": 22,
	},
	"oil_paper_umbrella": {
		"name": "油纸伞", "desc": "竹骨撑起来的油纸伞，米黄的伞面上过桐油。收起来细长一条，挂在背上不碍事。",
		"buy": 16,
	},
	"prescription": {
		"name": "药方", "desc": "一张发黄的方子，竖排的墨字已经淡了，右下角盖着朱印。陈婆婆说，是老先生年轻时教她的。",
	},
	"iron_key": {
		"name": "铁钥匙", "desc": "老式铁钥匙，齿口磨圆了。不知道开哪把锁——反正镇上锁着的门不多。",
	},
	# ---- 第四批：豆包出图、用户手抠，16 件；图标 assets/icons/<id>.png ----
	# 全部为新物品，不替换任何旧 id。
	# quality 字段先把品质数据存下来，品质框 UI 尚未做；
	# 开钱 / 制药 / 照亮等效果先写进 desc，玩法系统未接。
	"fine_wine": {
		"name": "佳酿", "buy": 20, "sell": 7, "harvest": true,
		"desc": "品质优良的好酒，酒色清亮，入口绵长，寻常浊酒比不得。（优良品质·绿）",
	},
	"gourd": {
		"name": "葫芦", "buy": 8,
		"desc": "晒干的葫芦，掏空了能盛水盛酒。系在腰间，走山路时灌一口。",
	},
	"bronze_mirror": {
		"name": "古铜镜", "buy": 15, "sell": 5, "harvest": true,
		"desc": "背面铸着镇宅花纹的古铜镜，镜面磨得温润，照人清清楚楚。贴身带着，邪祟近不了身。",
		# 2026-11-27 用户定：直接做成秘宝（装备→秘宝），不再走待鉴定流程。
	},
	"blue_soft_armor": {
		"name": "青布软甲", "buy": 20,
		"desc": "靛青细布纳的软甲，贴身穿不压人。针脚密，护得住肋下。",
		"px": ["........", "..gGGg..", ".gGGGGg.", "gGGwwGGg",
			"gGGwwGGg", ".gGGGGg.", "..gGGg..", "........"],
	},
	"cord_pendant": {
		"name": "安绳佩链", "buy": 12,
		"desc": "老绳结上系着一枚小玉，贴胸挂着。绳磨得发亮，玉还温润。",
		"px": ["........", "..yyyy..", ".yyGGyy.", ".yGwwGy.",
			".yGwwGy.", "..yyyy..", "...yy...", "........"],
	},
	"coin_pouch": {
		"name": "布钱袋", "buy": 25,
		"desc": "鼓囊囊的粗布钱袋，扎着口。打开能抖出二三十文钱——打开可得 20~30 文。",
	},
	"jade_pendant": {
		"name": "玉平安扣", "buy": 22, "sell": 7, "harvest": true,
		"desc": "一枚温润的玉环，中心圆孔，取平安如意之意。贴在身上凉丝丝的。",
	},
	"writing_brush": {
		"name": "毛笔", "buy": 10,
		"desc": "狼毫小楷笔，笔杆是旧竹的。写惯了才算顺手，搁久了笔锋就塌了。武人也有拿它点穴的——笔杆硬，点得准。",
	},
	"bronze_censer": {
		"name": "青铜香炉", "buy": 18, "sell": 6, "harvest": true,
		"desc": "三足小香炉，铜绿斑驳。点一炷香，烟气袅袅，屋里就静了下来。",
	},
	"coin_string": {
		"name": "铜钱串", "buy": 12,
		"desc": "麻绳穿着一串铜钱，方孔对得齐齐整整。使用可得 10 文钱。",
	},
	"cloth_gloves": {
		"name": "粗布手套", "buy": 9,
		"desc": "厚布缝的护手，掌心纳了密线。干活时戴着，不磨手也不扎刺。",
	},
	"yellow_scroll": {
		"name": "碎石剑法", "buy": 14, "sell": 5, "harvest": true,
		"desc": "青石村一位武夫留下的剑谱，写在黄纸上，一路路剑式画得歪斜，字迹潦草。",
	},
	"bamboo_basket": {
		"name": "竹编筐", "buy": 8,
		"desc": "竹篾编的敞口筐，编得密实。装菜装柴都使得，比布袋挺括。",
	},
	"stone_mortar": {
		"name": "石臼与杵", "buy": 16,
		"desc": "石臼配一根木杵，臼底磨得发亮。有了它才能把草药捣成粉——可用于制药。",
	},
	"oil_lamp": {
		"name": "煤油马灯", "buy": 20, "sell": 7, "harvest": true,
		"desc": "带玻璃罩的马灯，捻亮灯芯能照一屋子。走夜路、进暗处都离不得——可照亮黑暗。",
	},
	"dried_flower": {
		"name": "干花枝", "buy": 6,
		"desc": "风干的野花枝，花瓣还留着一点残色。插在瓶里能摆一整个冬天。",
	},
	"bronze_lock": {
		"name": "古铜锁", "buy": 12,
		"desc": "老式铜锁，锁梁上锈得发绿。配的钥匙早不知丢哪儿去了。",
	},
	"folding_fan": {
		"name": "折扇", "buy": 18, "sell": 6, "harvest": true,
		"desc": "竹骨纸面的折扇，收起一握，抖开一片清凉。习武人拿它当兵器使——武器。",
	},
}

## AI 生成的 32×32 像素图标目录；缺哪个就回退到下面的字符画现画，
## 所以老存档/临时物品不会因为少一张图就渲染失败。
const ICON_DIR := "res://assets/icons/"

static var _tex_cache := {}


static func has_item(id: String) -> bool:
	return ITEMS.has(id)


static func display_name(id: String) -> String:
	return String(ITEMS.get(id, {}).get("name", id))


static func description(id: String) -> String:
	return String(ITEMS.get(id, {}).get("desc", ""))


## 卖价（0 = 铺子不收）。只有 harvest=true 的采集物能卖，
## 任务道具（包子、旧信）不会被顺手卖掉。
static func sell_price(id: String) -> int:
	var d: Dictionary = ITEMS.get(id, {})
	if not bool(d.get("harvest", false)):
		return 0
	return int(d.get("sell", 0))


## 买价（0 = 铺子里没有）
static func buy_price(id: String) -> int:
	return int(ITEMS.get(id, {}).get("buy", 0))


## 图标纹理：优先加载 assets/icons/<id>.png（32×32 像素图），
## 找不到才回退到 8×8 字符画放大，按 id 缓存。
static func icon(id: String) -> Texture2D:
	if _tex_cache.has(id):
		return _tex_cache[id]
	var def: Dictionary = ITEMS.get(id, {})
	if def.is_empty():
		return null
	var icon_path := ICON_DIR + id + ".png"
	if ResourceLoader.exists(icon_path):
		var real_tex := load(icon_path) as Texture2D
		if real_tex != null:
			_tex_cache[id] = real_tex
			return real_tex
	# 回退：字符画现画（8×8 放大 4 倍，最近邻采样）；新物品无 px 时用默认占位
	var art: Array = def.get("px", DEFAULT_PX)
	var w: int = (art[0] as String).length()
	var h: int = art.size()
	var ow := w * SCALE
	var oh := h * SCALE
	var data := PackedByteArray()
	data.resize(ow * oh * 4)
	for y in h:
		var line: String = art[y]
		for x in w:
			var k := line.substr(x, 1)
			var c: Color = PAL.get(k, Color(0, 0, 0, 0))
			if c.a8 == 0:
				continue
			for sy in SCALE:
				for sx in SCALE:
					var i := ((y * SCALE + sy) * ow + (x * SCALE + sx)) * 4
					data[i] = int(c.r8)
					data[i + 1] = int(c.g8)
					data[i + 2] = int(c.b8)
					data[i + 3] = 255
	var img := Image.create_from_data(ow, oh, false, Image.FORMAT_RGBA8, data)
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[id] = tex
	return tex

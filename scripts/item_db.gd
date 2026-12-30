class_name ItemDB
extends RefCounted
## 物品定义表（数据驱动）：id → 名称 / 描述 / 堆叠上限 / 像素图标
## 图标用字符画现画（与角色贴图同一套做法），不依赖额外美术素材

const SCALE := 4          # 每个字符像素放大倍数（8×8 → 32×32）
const MAX_STACK := 999        # 用户 2026-12-11 定：一格上限 99 → 999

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

## 旧表原件保留作备份/回滚用（2026-12-14 迁 JSON）。运行时数据表是下面的 ITEMS。
## 真要回滚：把 ITEMS 的初始化改回直接指向 LEGACY_ITEMS 即可，数据一条没删。
const LEGACY_ITEMS := {
	"refine_stone": {
		"name": "洗练石", "buy": 60, "sell": 18,
		"desc": "一块温润的灰白石子，握在掌心微微发凉。以它摩挲器身，旧痕尽去、锋芒重铸——只是重铸成什么，全凭运气。",
		"px": [
			"..wwww..",
			".wWWWWw.",
			"wWwwwwWw",
			"wWwwwwWw",
			"wWwwwwWw",
			"wWwwwwWw",
			".wWWWWw.",
			"..wwww..",
		],
	},
	"stone_piece": {
		"name": "青石碎片", "sell": 3, "buy": 6,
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
	# 2026-12-10：陈婆婆任务改要青穗草后，止血草不再被任务锁着，按物品总表放开可卖（8 文）。
	"herb": {
		"name": "止血草", "sell": 8, "buy": 16, "harvest": true,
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
	# 2026-12-02 采药小游戏掉落：图标先用纯色方块占位，用户之后会换成手抠素材。
	# icon() 优先读 assets/icons/<id>.png，图一放进去就会自动覆盖这里的 px。
	"dandelion": {
		"name": "蒲公英", "buy": 4, "sell": 2, "harvest": true,
		"desc": "顶着黄花的小草，风一吹白絮就散了。晒干泡水，清火。",
		"px": [
			"yyyyyyyy", "yyyyyyyy", "yyyyyyyy", "yyyyyyyy",
			"yyyyyyyy", "yyyyyyyy", "yyyyyyyy", "yyyyyyyy",
		],
	},
	"qingsui_grass": {
		"name": "青穗草", "buy": 4, "sell": 2, "harvest": true,
		"desc": "穗子泛青的野草，茎细而韧。镇上药铺收它做药引。",
		"px": [
			"AAAAAAAA", "AAAAAAAA", "AAAAAAAA", "AAAAAAAA",
			"AAAAAAAA", "AAAAAAAA", "AAAAAAAA", "AAAAAAAA",
		],
	},
	"fangfeng_grass": {
		"name": "防风草", "buy": 16, "sell": 8, "harvest": true,
		"desc": "根须粗壮的草药，闻着有股辛香。老辈人说能祛风。",
		"px": [
			"iiiiiiii", "iiiiiiii", "iiiiiiii", "iiiiiiii",
			"iiiiiiii", "iiiiiiii", "iiiiiiii", "iiiiiiii",
		],
	},
	"healing_salve": {
		"name": "金疮药", "sell": 7, "buy": 25,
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
		"name": "干粮", "sell": 3, "buy": 10,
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
		"name": "包子", "sell": 3, "buy": 10,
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
	# sell = 卖价（铜钱）。2026-12-10 起不再用 harvest 当"能不能卖"的闸门 ——
	# 收不收由 ShopDB 白名单按商人定；任务用的包子、旧信不写 sell，自然卖不掉。
	"wild_veg": {
		"name": "野菜",
		"desc": "镇外草地里随手就能掐一把的嫩叶，回去焯水就能上桌。",
		"sell": 3, "harvest": true,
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
		"name": "柴火", "buy": 4,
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
	# 2026-12-02 用户定：用户手抠的「木头」图替换原来的字符画「木材」——
	# id 仍是 wood（伐木小游戏、老存档、卖货表都用这个 id，不迁移），只换名字与图。
	"wood": {
		"name": "木头", "buy": 4,
		"desc": "刚伐下的一节圆木，断面还是湿的白茬，得晾些日子才能用。",
		"sell": 2, "harvest": true,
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
		"name": "草鞋", "sell": 15,
		"desc": "新编的稻草鞋，轻便合脚。",
		"buy": 50, "wear": true,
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
		"buy": 0, "px": ["........", ".pppppp.", ".piiipp.", ".pppppp.", ".piiipp.", ".pppppp.", ".pppppp.", "........"],
	},
	"map": {
		"name": "折叠地图", "desc": "手绘的青石镇一带山川图，边角磨得起了毛。",
		"buy": 8, "px": [".pppppp.", ".piiipp.", ".pppppp.", ".piiipp.", ".pppppp.", ".piiipp.", ".pppppp.", "........"],
	},
	"bundle": {
		"name": "布包袱", "desc": "蓝布包的包袱，系了个死结。解开一看，里面零零碎碎装着些山货。",
		"buy": 0, "px": ["..yyyy..", ".yYYYYy.", "yYYYYYYy", "YyYYYYyY", "YYYYYYYY", ".YyyyyY.", "..yyyy..", "........"],
	},
	"firestarter": {
		"name": "火折子", "sell": 15, "desc": "竹筒装的火折，吹一口就着。",
		"buy": 50, "px": ["..yyyy..", ".yYYYYy.", "yYyyyyYy", "yYyyYyYy", "yYyyyyYy", "yYYYYYYy", ".yyyyyy.", "........"],
	},
	"bowl": {
		"name": "粗瓷碗", "desc": "青边粗瓷碗，碗底有个小豁口。镇上人家吃饭都使这个。",
		"buy": 7, "px": ["..GGGG..", ".GwwwwG.", "GwwwwwwG", "GwwwwwwG", "GwwwwwwG", ".GwwwwG.", "..GGGG..", "........"],
	},
	# ---------------- 第二批手抠图标（用户修图，16 件） ----------------
	# 全部走 assets/icons/<id>.png 真图，无字符画；描述按图意写，价均 ≥5 文。
	# 装备
	"wooden_sword": {
		"name": "木剑", "sell": 22, "desc": "整块木头削的练习剑，剑脊还留着刀痕。",
		"buy": 75,
	},
	"wooden_gloves": {
		"name": "木制手套", "sell": 15, "desc": "木片串成的护手，绑在掌上沉甸甸的。",
		"buy": 50,
	},
	# 通用残次品（2026-12-10 合成台上线）：锻造/制衣失败都给这一件，不分配方。
	# 卖价按「成品 20%」取凡品档（木剑 22 → 4，手套 15 → 3），统一取 4。
	# 不写 harvest：它只值几文，不进采集图鉴的掉落表。
	"defect": {
		"name": "残次品", "sell": 4,
		"desc": "锤偏了、缝歪了的坯子，勉强还算件东西。收废料的肯给几文。",
		"px": [
			"..dddd..",
			".diggid.",
			"dig..gid",
			"di.gi.gd",
			"digg..id",
			".dggiid.",
			"..dddd..",
			"........",
		],
	},
	"dagger": {
		"name": "铁匕首", "sell": 54, "desc": "短刃寸许，刃口泛着冷光。",
		"buy": 180,
	},
	"jade": {
		"name": "白玦佩", "sell": 36, "desc": "温白玉环，系着红绳。",
		"buy": 120,
	},
	# 秘籍
	"external_manual": {
		"name": "青石拳", "desc": "手绘的拳谱，一路路拳架都画着人形小图，旁注「沉肩、坠肘」。页角被人翻得起了毛。",
		"buy": 0,
	},
	"internal_manual": {
		"name": "踏草步", "desc": "羊皮卷轴，画着落脚换步的图样，一张接一张，像在草尖上踩出的路。看不懂，但看着就值钱。",
		"buy": 0,
	},
	# 消耗品 / 吃食
	"purple_yam": {
		"name": "紫薯", "sell": 3, "desc": "蒸熟了又香又面，掰开是紫心。赶路时揣一个顶饿。",
		"buy": 6,
	},
	"carrot": {
		"name": "胡萝卜", "sell": 3, "desc": "带着缨子的新鲜胡萝卜，生吃脆甜。",
		"buy": 5,
	},
	"potato": {
		"name": "土豆", "sell": 3, "desc": "从土里刨出来的疙瘩，烤熟了喷香。镇上的主食。",
		"buy": 5,
	},
	"water_flask": {
		"name": "水壶", "sell": 3, "desc": "粗陶带盖的水壶，灌满能喝一路。走远路少不了。",
		"buy": 10,
	},
	# 材料（采集物，可卖）
	"rope": {
		"name": "绳子", "desc": "搓得结实的麻绳，捆柴绑行李都用得上。",
		"buy": 6, "sell": 2, "harvest": true,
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
		"name": "粗布上衣", "sell": 22, "desc": "厚实的粗布短褂，斜襟束腰。",
		"buy": 75,
	},
	"cloth_pants": {
		"name": "粗布裤子", "sell": 15, "desc": "同色粗布裁的裤子，裤脚束紧。",
		"buy": 50,
	},
	# ---- 第三批（图标待 AI 出图，见 docs/prompts_items_batch3.md）----
	# 先登记：assets/icons/<id>.png 一放进去就自动替换字符画，不用改代码。
	# harvest 只表示"这件是地上采来的"（掉落表/图鉴用）；能不能卖给谁看 ShopDB.buys。
	# 任务类不写 sell，卖价恒为 0，免得顺手卖穿任务。
	"lingzhi": {
		"name": "灵芝", "desc": "赤褐色的扇盖，边缘一圈米白。山里的老辈说，这东西长在背阴的石缝里。",
		"harvest": true, "sell": 50,
	},
	"ginseng": {
		"name": "老山参", "desc": "有个人形的根，须子长得像胡须。真参要长十几年，挖的时候得用竹签一点点剔土。",
		"harvest": true, "sell": 120,
	},
	"qi_pill": {
		"name": "回气丹", "sell": 3, "desc": "赭红的丸药装在一只粗陶小瓶里，塞子是旧布卷的。跑远路的人揣一瓶在怀里，撑不住时倒一颗含着。",
		"buy": 10,
		# 2026-11-27 已补真图（药瓶），px 只作图标缺失时的兜底。
		"px": ["........", "..yyyy..", ".yYYYYy.", "yYYwwYYy",
			"yYYwwYYy", ".yYYYYy.", "..yyyy..", "........"],
	},
	"medicinal_wine": {
		"name": "药酒", "sell": 7, "desc": "陶坛封着红布，泡的是祛风的草药。抿一口从喉咙烧到胃里，寒气散得快。",
		"buy": 25,
	},
	"wine": {
		"name": "望禾酒", "desc": "青石镇自家酿的米酒，坛口扎着红布。酒色微浑，回甘里带一点新米的甜，赶山路前喝一碗，胆气壮些。",
		"buy": 25, "sell": 7,
	},
	"animal_hide": {
		"name": "兽皮", "buy": 12, "desc": "灰褐色的短毛皮子，里子是浅褐的鞣革。做鞋面、补裤子都用得上。",
		"harvest": true, "sell": 6,
	},
	"honeycomb": {
		"name": "蜂巢", "buy": 6, "desc": "掰下来的一块野蜂巢，巢房里还挂着蜜。甜得发齁，就是容易招蚂蚁。",
		"harvest": true, "sell": 3,
	},
	"chestnut": {
		"name": "山栗", "desc": "深褐色的壳，底面平平的。搁在火塘边烤到裂口，剥出来是金黄的。",
		"harvest": true, "sell": 3,
	},
	"bird_egg": {
		"name": "鸟蛋", "buy": 6, "desc": "蛋壳上带着细褐色斑点，还温着。掏鸟窝这事，老人说损阴德。",
		"harvest": true, "sell": 3,
	},
	"bamboo_tube": {
		"name": "竹筒", "sell": 2, "desc": "一节青竹，木塞封口，麻绳一提就能走。装水装米都成，比陶罐经摔。",
		"buy": 6,
	},
	"bamboo_hat": {
		"name": "斗笠", "sell": 15, "desc": "竹篾编的锥形宽檐帽。",
		"buy": 50,
	},
	"straw_cape": {
		"name": "蓑衣", "sell": 22, "desc": "草茎一层压一层编的披肩，雨天背上不渗水。",
		"buy": 75,
	},
	"woodcutter_knife": {
		"name": "柴刀", "sell": 45, "desc": "厚背短刃，砍柴劈竹都靠它。",
		"buy": 153,
	},
	"oil_paper_umbrella": {
		"name": "油纸伞", "sell": 45, "desc": "竹骨撑起来的油纸伞，米黄的伞面上过桐油。",
		"buy": 153,
	},
	"prescription": {
		"name": "金疮药药方", "desc": "一张发黄的方子，竖排的墨字已经淡了，右下角盖着朱印。陈婆婆说，是老先生年轻时教她的。",
	},
	"iron_key": {
		"name": "铁钥匙", "desc": "老式铁钥匙，齿口磨圆了。不知道开哪把锁——反正镇上锁着的门不多。",
	},
	# ---- 第四批：豆包出图、用户手抠，16 件；图标 assets/icons/<id>.png ----
	# 全部为新物品，不替换任何旧 id。
	# quality 字段先把品质数据存下来，品质框 UI 尚未做；
	# 开钱 / 制药 / 照亮等效果先写进 desc，玩法系统未接。
	"fine_wine": {
		"name": "佳酿", "buy": 28, "sell": 8, "harvest": true,
		"desc": "品质优良的好酒，酒色清亮，入口绵长，寻常浊酒比不得。（优良品质·绿）",
	},
	"gourd": {
		"name": "普通葫芦", "sell": 36, "buy": 120,
		"desc": "晒干的葫芦，掏空了能盛水盛酒，系在腰间轻快不坠手。",
	},
	"bronze_mirror": {
		"name": "菱花铜镜", "buy": 15, "sell": 5, "harvest": true,
		"desc": "背面铸着菱花纹的铜镜，镜面磨得温润。贴身带着，镜面清明，邪祟近不了身——更有说法，能照破瘴气，驱散一身毒秽。",
		# 2026-11-27 用户定：直接做成秘宝（装备→秘宝），不再走待鉴定流程。
	},
	"blue_soft_armor": {
		"name": "青布软甲", "sell": 62, "buy": 207,
		"desc": "靛青细布纳的软甲，贴身穿不压人。",
		"px": ["........", "..gGGg..", ".gGGGGg.", "gGGwwGGg",
			"gGGwwGGg", ".gGGGGg.", "..gGGg..", "........"],
	},
	"cord_pendant": {
		"name": "安绳佩链", "sell": 15, "buy": 50,
		"desc": "老绳结上系着一枚小玉，贴胸挂着。",
		"px": ["........", "..yyyy..", ".yyGGyy.", ".yGwwGy.",
			".yGwwGy.", "..yyyy..", "...yy...", "........"],
	},
	"coin_pouch": {
		"name": "布钱袋", "buy": 0,
		"desc": "鼓囊囊的粗布钱袋，扎着口。打开能抖出二三十文钱——打开可得 20~30 文。",
	},
	"jade_pendant": {
		"name": "玉平安扣", "buy": 138, "sell": 41, "harvest": true,
		"desc": "一枚温润的玉环，中心圆孔。",
	},
	"writing_brush": {
		"name": "毛笔", "sell": 22, "buy": 75,
		"desc": "狼毫小楷笔，笔杆是旧竹的。",
	},
	"bronze_censer": {
		"name": "古纹三足铜熏", "buy": 18, "sell": 6, "harvest": true,
		"desc": "三足铜熏炉，炉身錾着古纹，铜绿斑驳。点一炷香，烟气袅袅，闻之凝神静气，于内功修行大有裨益。",
	},
	"coin_string": {
		"name": "铜钱串", "buy": 0,
		"desc": "麻绳穿着一串铜钱，方孔对得齐齐整整。使用可得 10 文钱。",
	},
	"cloth_gloves": {
		"name": "粗布手套", "sell": 15, "buy": 50,
		"desc": "厚布缝的护手，掌心纳了密线。",
	},
	"yellow_scroll": {
		"name": "碎石剑法", "buy": 0, "sell": 5, "harvest": true,
		"desc": "青石村一位武夫留下的剑谱，写在黄纸上，一路路剑式画得歪斜，字迹潦草。",
	},
	"bamboo_basket": {
		"name": "竹编筐", "buy": 8,
		"desc": "竹篾编的敞口筐，编得密实。装菜装柴都使得，比布袋挺括。",
	},
	"stone_mortar": {
		"name": "石臼与杵", "buy": 16,
		"desc": "石臼配一根木杵，臼底磨得发亮。有了它才能把草药捣成粉——炼丹、制药都使得。",
	},
	"oil_lamp": {
		"name": "煤油马灯", "buy": 102, "sell": 30, "harvest": true,
		"desc": "带玻璃罩的马灯，捻亮灯芯能照一屋子。",
	},
	"dried_flower": {
		"name": "干花枝", "sell": 2, "buy": 6,
		"desc": "风干的野花枝，花瓣还留着一点残色。插在瓶里能摆一整个冬天。",
	},
	"bronze_lock": {
		"name": "古铜锁", "buy": 12,
		"desc": "老式铜锁，锁梁上锈得发绿。配的钥匙早不知丢哪儿去了。",
	},
	"folding_fan": {
		"name": "折扇", "buy": 75, "sell": 22, "harvest": true,
		"desc": "竹骨纸面的折扇，收起一握，抖开一片清凉。",
	},
	# ---- good7 批：用户手抠 good7 图，16 件；图标 assets/icons/<id>.png ----
	# 12 件材料（harvest=true 才卖得出去）+ 4 件装备。
	# 装备**只给 sell 不给 buy**：都是山贼身上扒下来的旧货，铺子里不进货。
	"twig_branch": {
		"name": "树枝", "sell": 2, "harvest": true,
		"desc": "带几片叶子的细枝，一折就断。引火、扎篱笆都使得。",
	},
	"raw_stone": {
		"name": "石头", "buy": 6, "sell": 3, "harvest": true,
		"desc": "路边随手捡的石块，青灰里带白点。压纸、垫脚、砸核桃都行。",
	},
	"pine_wood": {
		"name": "一节松木", "sell": 2, "harvest": true,
		"desc": "纹理里浸着松脂的一节木料，凑近有股清苦的香。烧起来火旺，还耐烧。",
	},
	"brick": {
		"name": "一块板砖", "buy": 6, "sell": 3, "harvest": true,
		"desc": "灰扑扑的青砖，边上磕掉一个角。垫床脚、堵墙洞，急眼了也能抡——砖就是砖。",
	},
	"iron_ore": {
		"name": "灰铁矿", "buy": 24, "sell": 12, "harvest": true,
		"desc": "沉手的一块矿石，断口泛着铁青的光。镇上铁匠看了两眼，说是好料。",
	},
	"copper_ore": {
		"name": "杂铜矿", "buy": 24, "sell": 12, "harvest": true,
		"desc": "石头缝里夹着铜锈，绿斑斑的一层。炼出来能打铜器。",
	},
	"spirit_stone": {
		"name": "青石矿", "sell": 80, "harvest": true,
		"desc": "青石镇的稀有特产，只有青石后山深处的秘境里才有。通体透青，里头像封着一缕光，握久了掌心发热。",
	},
	"whetstone": {
		"name": "磨石", "buy": 6, "sell": 3, "harvest": true,
		"desc": "长条青石，中间磨得凹下去一道。刀钝了在上头蹭两下，刃口就回来了。",
	},
	# 2026-12-02 用户定：狼皮与老的「兽皮」是两件东西，各自独立，都归材料·其他。
	"gray_wolf_pelt": {
		"name": "狼皮", "buy": 12, "sell": 6, "harvest": true,
		"desc": "整张剥下来的灰狼皮，毛还竖着。鞣过之后能缝皮袄，也能包刀柄。",
	},
	"wolf_fang": {
		"name": "狼牙", "buy": 12, "sell": 6, "harvest": true,
		"desc": "一枚弯尖的狼牙，齿根发黄。山民拿来串成项圈，说能压邪。",
	},
	"wolf_bone": {
		"name": "狼骨", "buy": 12, "sell": 6, "harvest": true,
		"desc": "半截狼腿骨，骨腔里还带髓。熬汤能顶一天，磨粉是味药引。",
	},
	# 4 件装备（数值见 item_stats.gd，槽位见 equipment.gd 的 ITEM_SLOT）
	"bandit_coat": {
		"name": "山贼外衣", "sell": 22, "harvest": true,
		"desc": "粗麻裁的对襟短褂，袖口磨出毛边。",
	},
	"bandit_pants": {
		"name": "山贼裤子", "sell": 15, "harvest": true,
		"desc": "裤脚扎带、膝盖加了一层补丁的粗布裤。",
	},
	"long_whip": {
		"name": "长鞭", "sell": 22, "harvest": true,
		"desc": "牛皮编的长鞭，鞭梢缠着红布条。",
	},
	# 2026-12-02 用户定：定名「白玉玉牌」，凡品（quality_db 不登记即凡品·中）
	"white_jade": {
		"name": "白玉玉牌", "sell": 15, "harvest": true,
		"desc": "一枚素面白玉牌，边角磨得温润。",
	},
	# ---- good8 批（2026-12-06，用户手工图集 4×4，16 格）----
	# 青穗草/防风草/蒲公英三件沿用上面的老 id（只换 32×32 图标，不重复定义）。
	# 这里补 13 件新物品。买卖价先按同类占位（TODO：等《物品数值待填清单》回填）。
	"bandit_cleaver": {
		"name": "山贼刀", "sell": 62, "harvest": true,
		"desc": "山贼腰间挂的宽刃刀，刃口崩了两个豁。",
	},
	"flying_dagger": {
		"name": "小型飞刀", "buy": 28, "sell": 8, "harvest": true,
		"desc": "巴掌长的薄刃，握在手里趁手，甩出去更趁手。暗器，能在回合里额外掷一次。",
	},
	"poison_needle": {
		"name": "毒液针管", "buy": 25, "sell": 7, "harvest": true,
		"desc": "细竹管接一枚淬毒的针，针尖泛着绿。放出后见血封喉，是江湖上不入流的手段。",
	},
	"bind_talisman": {
		"name": "符纸（定）", "buy": 60, "sell": 18, "harvest": true,
		"desc": "黄纸上朱砂画着定字符。贴上便如钉在原地，动弹不得。消耗品。",
	},
	"fire_talisman": {
		"name": "符纸（火）", "buy": 51, "sell": 15, "harvest": true,
		"desc": "黄纸朱砂画火纹，一捏就自燃。掷出去是一团火，烧得人跳脚。消耗品。",
	},
	"thunder_talisman": {
		"name": "符纸（雷电）", "buy": 51, "sell": 15, "harvest": true,
		"desc": "黄纸上雷纹扭曲，掷出时炸出一声脆响。阴邪之物最怕这个。消耗品。",
	},
	"vine_talisman": {
		"name": "符纸（藤蔓）", "buy": 51, "sell": 15, "harvest": true,
		"desc": "黄纸画的缠藤纹，落地生出青藤绊人。消耗品。",
	},
	"iron_gloves": {
		"name": "铁制拳套", "buy": 138, "sell": 41, "harvest": true,
		"desc": "熟铁片铆在厚皮上，戴上出拳沉了几分。",
	},
	"wine_barrel": {
		"name": "大酒桶", "buy": 0, "sell": 0, "harvest": true,
		"desc": "整木箍的大酒桶，滚起来隆隆响。镇上酒坊常拿来暂存新酿。",
	},
	"wooden_bow": {
		"name": "木制弓", "buy": 75, "sell": 22, "harvest": true,
		"desc": "一张素木弓，弓臂还带着木纹。",
	},
	"breakthrough_pill": {
		"name": "普通突破丹", "sell": 6, "buy": 21, "harvest": true,
		"desc": "药铺配的普通丹丸，服下后气机松动，修行时能进一小步。",
	},
	"withered_vine": {
		"name": "枯藤枝", "sell": 2, "harvest": true,
		"desc": "风干了的老藤条，弯弯曲曲。编筐或引火都能用。",
	},
	# ---- good9 批（2026-12-11，用户手抠图集 4×4，16 格）----
	# 洗练石/残次品沿用老 id（只换 32×32 图）；其余为新物品。
	# 六门新武学的秘籍 id = 技能图 id（poison_palm/entangle/armor_break_strike/jinli_fire/youxu_ice），
	# 这样行囊露书封面（assets/icons/）、武学页露招式符号（assets/icons_skill/），两个目录同名不冲突。
	# 甲中秘籍暂不入铺子（用户 12-11 定「先只入表可学解锁」，获取途径以后再挂任务/商店）。
	# 肉食/药材按《物品总表》§4.2/§4.6；捕兽叉文档未列，按良品·中武器模板推（买180/卖54，见 quality_db）。
	"snake_meat": {
		"name": "蛇肉", "sell": 3, "harvest": true,
		"desc": "一段白嫩的蛇肉，清炖最鲜，就是收拾起来费事。",
	},
	"wolf_meat": {
		"name": "狼肉", "sell": 3, "harvest": true,
		"desc": "剥下来的一扇狼肉，腥气重，得下重料去膻。",
	},
	"beast_fork": {
		"name": "捕兽叉", "buy": 180, "sell": 54, "harvest": true,
		"desc": "短木柄的铁叉，叉头磨得发黑。设陷阱、搏野兽都靠它，山民进山常带一把。",
	},
	"snake_fang": {
		"name": "蛇牙", "sell": 6, "harvest": true,
		"desc": "一枚细弯的蛇牙，齿根带小沟。磨碎是味药，也能串成饰。",
	},
	"hide_coat": {
		"name": "兽皮外衣", "sell": 22, "harvest": true,
		"desc": "整张兽皮鞣软了裁的外衣，毛面向里，挡风又耐磨。",
	},
	# 配方道具（2026-12-11 用户定：买了/做任务得到道具，在背包里用了才永久学会）：
	# 使用后学对应配方，不写 sell（免得误卖）；无 buy（老师傅菜单/任务发放，不入铺货架）。
	"glove_recipe": {
		"name": "木制手套配方",
		"desc": "一张米白纸，像素纹印着一副护手的轮廓和针脚记号。看懂了就能缝木制手套。",
	},
	# 2026-12-13 用户定：木剑配方搬进老师傅「交易」货架（买的是配方道具，用掉才学会）。
	"sword_recipe": {
		"name": "木剑配方", "buy": 30,
		"desc": "一张米白纸，画着一柄木剑的削法与尺寸记号。照着做，谁都能削出一把练习剑。",
	},
	# 六门甲中武学秘籍（读一次即学会；招式/心法数值见 item_stats.gd，战斗状态见 status_effects.gd）。
	# 三门外功的封面从用户早先给的 good5/good6 书图挑，符号图在 icons_skill/。
	"poison_palm": {
		"name": "毒砂掌",
		"desc": "墨绿掌印的拳谱，掌心画着细密毒砂。练成了掌风带毒，中人浑身溃烂。",
	},
	"entangle": {
		"name": "缠丝手",
		"desc": "一本旧拳册，画着双手缠丝的擒拿路子。丝劲绕处，人被绊得动弹不得。",
	},
	"armor_break_strike": {
		"name": "破甲击",
		"desc": "刀谱残页，一记直劈正落在甲片裂纹上。专破重甲，寻常铜铁挡不住。",
	},
	"jinli_fire": {
		"name": "金离火心法",
		"desc": "赭石色旧书，封面烫着暗金火焰纹。行的是至阳一路，炼到深处，掌心能起火。",
	},
	"youxu_ice": {
		"name": "幽墟冰元录",
		"desc": "一卷米白卷轴，两端灰绿，面上结着淡冰蓝的冰晶纹。修炼后周身寒气萦绕。",
	},
	# 大陶缸（clay_jar）是地图场景物件、占地一格、不可拾取 —— 不进物品表，见 main.gd PROPS。
}

## AI 生成的 32×32 像素图标目录；缺哪个就回退到下面的字符画现画，
## 所以老存档/临时物品不会因为少一张图就渲染失败。
const ICON_DIR := "res://assets/icons/"

## 运行时数据表：从 data/items.json 加载。静态变量在类首次加载时就初始化，
## 因此任何入口（游戏/自检/工具脚本）第一次摸 ITEMS 时数据都已就绪。
## JSON 缺失或损坏时回退到 LEGACY_ITEMS，游戏不会因数据文件问题崩掉。
const ITEMS_PATH := "res://data/items.json"
static var ITEMS: Dictionary = _load_items()

static func _load_items() -> Dictionary:
	var f := FileAccess.open(ITEMS_PATH, FileAccess.READ)
	if f == null:
		push_warning("ItemDB: 打不开 %s，回退旧表（%d 件）" % [ITEMS_PATH, LEGACY_ITEMS.size()])
		return LEGACY_ITEMS.duplicate(true)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY or (parsed as Dictionary).is_empty():
		push_warning("ItemDB: %s 解析失败/空表，回退旧表" % ITEMS_PATH)
		return LEGACY_ITEMS.duplicate(true)
	return parsed

static var _tex_cache := {}


static func has_item(id: String) -> bool:
	return ITEMS.has(id)


static func display_name(id: String) -> String:
	return String(ITEMS.get(id, {}).get("name", id))


static func description(id: String) -> String:
	return String(ITEMS.get(id, {}).get("desc", ""))


## 卖价（0 = 没人收）。2026-12-10「收购按商人分家」后，**这里只表示"这件东西值多少钱"**，
## 谁能收由 `ShopDB` 的白名单说了算（王婶收食材/吃食、陈婆婆收药材、老师傅收矿石）。
## 任务道具（包子、旧信、酒桶）干脆不写 sell，永远返回 0，不会被顺手卖掉。
static func sell_price(id: String) -> int:
	var d: Dictionary = ITEMS.get(id, {})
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
	# 配方道具按第三级细类共用一张「通用配方图标」（2026-12-24 用户口径）：
	# 凡细类是「剑」的配方（木剑配方、日后的石剑/铁剑配方……）在行囊/商店里
	# 都露同一张剑配方图 sword_recipe.png；不必给每把剑的配方单独出图。
	# 锻造/烹饪/炼丹小游戏的配方列表不经过这里，仍用产出物自身图标。
	if ItemMeta.sub_of(id) == "recipe":
		var shared: String = String(ItemMeta.RECIPE_ICON_OF_TAG.get(ItemMeta.tag_of(id), ""))
		if shared != "" and shared != id:
			var shared_path := ICON_DIR + shared + ".png"
			if ResourceLoader.exists(shared_path):
				var shared_tex := load(shared_path) as Texture2D
				if shared_tex != null:
					_tex_cache[id] = shared_tex
					return shared_tex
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

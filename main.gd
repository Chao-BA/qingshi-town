extends Node2D
## 青石镇 · 等距原型（Godot 版）
## 2:1 菱形瓦片 / 深度排序遮挡 / 格子碰撞 / WASD 四向走格 / 点击 BFS 寻路
## 素材：AI 生成的像素风建筑，作为深度实体（房屋）或地面贴片（广场、桥）贴入

# ---------------- 网格与尺寸 ----------------
const TW := 64
const TH := 32
const HW := 32.0
const HH := 16.0
var MAPW := 24
var MAPH := 24
const STEP := 0.20          # 每走一格耗时（秒）

# 主角贴图：武侠修仙免费包第 5 号角色（384×832 = 6 列 × 13 行，单帧 64×64）
# 0 基第 7/8/9 行 = 正面 / 侧面 / 背面的 6 帧行走循环；
# 0 基第 10/11/12 行 = 同三向的原地待机（6 帧呼吸微动，质心不漂移，不是第二套行走）。
# 侧面那一行画的是「朝左」（马尾甩向右、脸与脚尖朝左），向右走才靠 flip_h 镜像。
const PLAYER_SHEET := "res://assets/player_wuxia05.png"
const PLAYER_FRAME := 64                              # 单帧边长（px）
const PLAYER_ROWS := {"down": 7, "left": 8, "up": 9}  # 0 基行号：行走
const PLAYER_IDLE_ROWS := {"down": 10, "left": 11, "up": 12}  # 0 基行号：待机
const PLAYER_FRAMES := 6                              # 每行 6 帧
const IDLE_FRAME_TIME := 0.16                         # 待机一帧秒数（6 帧≈1 秒，比行走慢）
const PLAYER_SCALE := 2.0                             # 帧里小人约 24×38px，×2 后身高 ~76px（≈旧版 25px×3）
const PLAYER_FEET_Y := 63.0                           # 帧内脚底线的下沿（正面/背面最底不透明像素在 y=62，占 62..63）


# 地图：g草地 p土路 m石板 v菜畦 t树 r石
var ROWS := [
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"pppppppppppppppppppppppp",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg",
	"gggggggggggggggggggggggg"
]

# AI 像素素材地块（已清空：平台回归干净地表，等待新素材逐个加入）
#   depth  = 深度实体（房屋），footprint 全不可走，按地台南格做深度排序
#   ground = 地面贴片（广场 / 桥），画在地表之上，blocked 子矩形不可走（相对格）
var SCENES := []

# 独立物件：贴图底边对齐基准线，可挂碰撞
#   W = 显示宽度（逻辑像素），alignX = 底部顶点在图中的水平比例（抠图 tipX 输出）
#   fw/fh = footprint 占格（默认 1x1），锚点格 (x,y) 为 footprint 最南格
#   block = true 时 footprint 全部不可走；多格物件按建筑方式对齐（底边落在 footprint 南顶点）
#   fade / fadeAlpha = 是否参与“角色遮挡渐隐”，以及被遮挡时的透明度
var PROPS := [
	# 茅草民居（2×6，参考《大侠立志传》比例）：石基极矮、门贴地，墙高≈2.4 倍角色高
	#   锚点 (13,6)，footprint 覆盖 (8..13, 5..6)，长边与黄土路平行，位于路北侧
	#   解析映射：模板约束生图 + 实测——地面菱形宽 657px ↔ footprint 256px → msx=0.38965
	#   S 角(512,526) 对准 footprint 南顶点；墙顶前角 (512,193) → 墙高 333px*0.39 ≈ 130 逻辑px
	{"name": "民居墙体", "src": "res://assets/house6_base.png", "x": 13, "y": 6,
		"msx": 0.38965, "mox": 496.0, "moy": 550.0,
		"fw": 6, "fh": 2, "block": true, "solid": true,
		"hole": true, "fade": true, "fadeAlpha": 0.3},
	# 屋顶：由"墙体+屋顶"合成图剥离（gen_house6_roof.js），与墙体同画布同比例，
	#   底边轮廓=墙顶线 → msx 同墙体；檐口前角锚定墙顶前角 (961,566)canvas → (559,354)trim
	#   merged=true：预制体模式下屋顶已并入墙体预制体（scenes/props/house_6x2.tscn），
	#   本行只为数据驱动模式保留，不再单独实例化
	{"name": "民居屋顶", "src": "res://assets/house6_roof.png", "x": 13, "y": 6,
		"msx": 0.38965, "mox": 559.0, "moy": 354.0, "yOff": -129.0,
		"fw": 6, "fh": 2, "block": false, "fade": true, "fadeAlpha": 0.3,
		"hole": true, "merged": true},
	# 2×2 巨石（民居西侧，隔 1 格不重叠）：锚点 (5,7)，footprint (4..5, 6..7)
	#   红菱形模板约束生图，实测菱形宽 559px（AI 放大 1.75×，2:1 比例正确）→ msx=0.22898
	#   S 角(766,903) 对准 footprint 南顶点；石头本体比菱形略靠北（底部阴影落在菱形内）
	{"name": "巨石", "src": "res://assets/rock2.png", "x": 5, "y": 7,
		"msx": 0.22898, "msy": 0.22857, "mox": 278.0, "moy": 640.0,
		"fw": 2, "fh": 2, "block": true, "solid": true,
		"hole": true, "fade": true, "fadeAlpha": 0.3, "holeRadius": 34.0,
		"fadeGap": 1.0},
	# 古树（地图左下角）：锚点 (1,14)，1×1 占格
	#   树干底尖 (81.5,215) 对准锚点格中心；显示宽 104 逻辑px（1.6 格，树冠越界正常）
	#   fadeGap 1.0：1×1 深度跨度只有 1 格，默认 1.5 会导致树后贴格不触发渐隐
	{"name": "古树", "src": "res://assets/tree.png", "x": 1, "y": 14,
		"msx": 0.65, "msy": 0.65, "mox": 81.5, "moy": 215.0,
		"fw": 1, "fh": 1, "block": true,
		"hole": true, "fade": true, "fadeAlpha": 0.3, "holeRadius": 36.0,
		"fadeGap": 1.0},
	# 圆冠树（2026-11-29 用户参考图提取，不替换原古树）：1×1 占格，和古树同显示宽 104px
	#   素材 160×216，底尖 (72,213) 只有 3px 是根须尖；根须主体中轴 x≈85。
	#   2026-11-29 用户定：按「根须团重心」对齐格心而非 3px 尖端，锚点取 (81,206)。
	#   msx=0.65 → 精灵偏移 (-52.65,-133.9)，根须团重心正落在格心；
	#   2026-11-29 修正：旧值 (-46.8,-138.45) 按 3px 尖端定位，编辑器 snap 后被歪一格；
	#   再按尖端修仍偏右（根须右展）。现按根须主体中轴改锚点，游戏/编辑器/导出三处一致。
	#   2026-11-29 用户定：这类资源实体（树/石头/草药）不在地图显示名字和按 F 提示，
	#   只用轮廓描白表示可交互；label/prompt 字段刻意不写（写了 IsoProp 就会建标签）。
	{"name": "圆冠树", "src": "res://assets/tree_round.png", "x": 13, "y": 16,
		"msx": 0.65, "msy": 0.65, "mox": 81.0, "moy": 206.0,
		"fw": 1, "fh": 1, "block": true,
		"hole": true, "fade": true, "fadeAlpha": 0.3, "holeRadius": 36.0,
		"fadeGap": 1.0,
		"glow": true, "interact": "chop"},
	# 3×3 池塘（地图右下角，参考用户提供的等距池塘图）：锚点 (15,12)，footprint (13..15, 10..12)
	#   素材管线：参考图(JPEG) → Godot 转 PNG → gen_pond3.js（泛洪抠白底+最大连通域去水印+清晕
	#   + 陡菱形0.74纵向压缩到标准2:1 1886×943 + 裁剪）
	#   S 顶点 (947,942) 对准 footprint 南顶点；msx = 192/1886 = 0.10180
	#   地面贴片：block 不可走（角色无法踏入），参与动态分层（南侧站位不被盖），无遮挡渐隐
	{"name": "池塘", "src": "res://assets/pond3.png", "x": 15, "y": 12,
		"msx": 0.10180, "msy": 0.10180, "mox": 947.0, "moy": 942.0,
		"fw": 3, "fh": 3, "block": true},
	# 桌子（角色旁空地 (9,10)，1×1 精灵体）：桌面平整可摆放物品，占 1 格不可走
	#   素材：AI 生成国风等距像素桌 → gen_table.js（抠白底+降采样到显示宽 52px）
	#   锚点取底边中点（mox=26, moy=34.8）。关键：单格物件默认锚点落格心，但桌子是
	#   铺满一格的立体家具，桌腿必须落到格子南顶点（格心+HH=16px）才不浮空 → yOff=+16。
	#   solid 碰撞/红色占格线也以南顶点为底，与桌腿对齐。
	{"name": "桌子", "src": "res://assets/table.png", "x": 9, "y": 10,
		"msx": 1.0, "msy": 1.0, "mox": 26.0, "moy": 34.8, "yOff": 16.0,
		"fw": 1, "fh": 1, "block": true, "solid": true},
	# 可拾取物·包子（放在桌子上）：与桌子同格 (9,10)，yOff 把包子抬到桌面中心
	#   显示宽 16 逻辑px ≈ 1/4 格；锚点精灵中心（mox=8, moy=7）
	#   桌面顶面菱形中心（截图实测）在格心上方约 4.5px → yOff=-4.5。
	#   gen_table.js 的 yOffForTopItem 按满宽带算会偏低，只作参考；以截图量顶面中心为准。
	#   block=false：地面占格由桌子承担，包子只做桌面上的可拾取摆件
	#   label/prompt 由 IsoProp 生成白色小字；glow=true 靠近泛白光
	#   interact/item：F 拾取后物品入背包、从场景移除、红线刷新（桌子仍留原地）
	{"name": "包子", "src": "res://assets/baozi.png", "x": 9, "y": 10,
		"msx": 1.0, "msy": 1.0, "mox": 8.0, "moy": 7.0, "yOff": -4.5,
		"fw": 1, "fh": 1, "block": false,
		"label": "包子", "prompt": "按 F 拾取", "glow": true,
		"labelScale": 0.6, "labelLift": -10.0,
		"interact": "pickup", "item": "baozi"},
	# ★简约民居（用户手绘素材 20 色）：3×4 footprint，放 (5,9)（用户编辑器里拖到的位置）
	#   2026-11-22 A+放大：msx=1.3474 让东南边(95px)精确贴4格，msy/msx=1.0826
	#   把两条地基边的斜率从图本身的0.46拉到标准0.50（仍只改参数、不重画素材）。
	#   墙高变角色1.85倍；西南边102px≈3.2格取3格。solid/block/hole/fade 同前。
	{"name": "新民居", "src": "res://assets/house_candidate_game.png", "x": 5, "y": 9,
		"msx": 1.3474, "msy": 1.4587, "mox": 95.0, "moy": 155.0,
		"fw": 3, "fh": 4, "block": true, "solid": true,
		"hole": true, "fade": true, "fadeAlpha": 0.3},
	# 棚屋 B 型（用户 2026-12-01 提供的 260×226 等距图：木板墙 + 长条茅草顶 + 大悬挑檐）
	#   素材本身质量好：**80 色、alpha 仅 0/255**（真硬边像素、零抗锯齿），
	#   比项目原有的 cottage2 更"像素"（后者 2 万色 + 1022 个柔边像素）。
	#   视角实测：两条地基边斜率 0.487 / -0.522，就是标准 2:1，不需要拉伸纠正。
	#   调色（不是整体乘系数，是**按明度分位压高光**）：对比 cottage2 发现——
	#     饱和度中位几乎相同（0.36 vs 0.34）、色相 27~37 本就同色系、暗部亮度也一致（0.13 vs 0.12），
	#     唯一超标的是**高位**：p90 0.64 vs 0.52。所以只压 L>0.32 的那段（K=0.72），
	#     暗部与饱和度一律不动，避免发灰发脏。调后 p90=0.55，屋顶不再"自己发光"。
	#   缩放：裁透明边 260×226 → 128×111，再**改素材**加高墙身 → `shed_long_tall.png` 128×123。
	#     msx=msy=**1.75**（显示 224×215.25＝7 格菱形宽，正好等于 4×3 footprint 的 (4+3)×32）。
	#     ★ 2026-12-02 踩过的坑：先试过 `msx=1.75 / msy=1.95` 让竖向多拉 11%，结果**底边不贴网格线**——
	#       等距地基菱形是 2:1，纵向放大 k 倍就把底边斜率从 0.5 变成 0.5k，4 格长的边累积 7px 偏差。
	#       **等距房子的"加高"只能改素材，不能改 msy。**
	#     ★ 现做法（`tools/taller_walls.py`，可复现）：以地面线为基准，只把墙身竖向拉高 12 art px
	#       （墙 45→57px，+26%），屋顶整体平移 12px 不拉伸，地基一行不动 → 底边仍是 0.5 斜率。
	#       好处：草顶是这栋最细的纹理，完全没被动；墙是竖木板，拉长几乎看不出。
	#       效果：檐下墙高 1.09 → **1.39 倍人高**；总高 215px ≈ 之前那版 216px，但底边归位。
	#     ⚠️ 别把 delta 再加大到 20+：墙上的横向压条/窗台会出现重复横纹。
	#     锚点取贴图内最低点 (81.5,**122**)（新图比原图高 12px，南顶点从 110 下移到 122），
	#     `position=(-mox*msx, HH-moy*msy)` 自动跟随。footprint 4×3 来自地基 2.3×1.4 格 × 1.75
	#     = 4.03×2.45 格，长边给 fw（长墙朝东南＝fw 方向）。
	#     ⚠️ 写成 fw=3/fh=4 会让 4.03 格的地基越过 fw 边 1 格（东南墙悬空、露假空）。
	#   位置 (9,9) 是**南顶点格**（iso_prop 里 anchor 是最南格，向西北扩 fw×fh），
	#     即覆盖 x6..9 / y7..9。不用原来的 (8,9)：4 宽会吃掉 x5，和手工新民居(x3..5)
	#     抢同一列 → 两栋墙叠在一起、z 排序打架。东移 1 格后：
	#     西离新民居 1 格、北离民居高墙(x8..13,y5..6)1 行、树下老者(10,7)与王婶(12,8)、
	#     桌子/包子(9,10) 全在框外（桌子在 y10，正压在棚屋南檐的影子里，不挡）。
	{"name": "棚屋", "src": "res://assets/shed_long_tall.png", "x": 9, "y": 9,
		"msx": 1.75, "msy": 1.75, "mox": 81.5, "moy": 122.0,
		"fw": 4, "fh": 3, "block": true, "solid": true,
		"hole": true, "fade": true, "fadeAlpha": 0.3},
	# 工坊民居（Topdown 建筑工坊 v1.2 出图，落地 6×4 米 → 占 6×4 格）
	#   出图口径：正交 / 俯角 30° / yaw 45° / ppm 45.25 / 关抗锯齿 / 透明底
	#   这套参数下 1 米 = 1 格（菱形水平分量 32px），所以 width/depth 填几米就是几格
	#   ★ 2026-11-20 二次改：2D 里人物不该"走上台阶"，台基和踏跺都去掉了。
	#     工坊加参数 plinth=0（墙直接落地、base=0）与 porchDepth（廊深，米）。
	#     取 porchDepth=0.85：廊前沿 = d/2 + 0.85 + 0.15 = 2.5 = 正好落在外墙 1.5 外
	#     第 1 格的南边上，占地正好 6×4 米整数，不需要向上取整。
	#   锚点 (mox,moy)=(246,368.49) 是占地矩形南顶点，由 --godot-prefab 的
	#   CollisionPolygon2D 读出：(16,87.99) + origin(230,280.5)
	#   ⚠️ 这点上没有像素（两根廊柱之间是空的），别再拿"最底部像素"去校准
	#   ★ openCells：廊下的地面格（j=3 一整排，i=1..4），人可走进廊子、贴到门前。
	#     坐标是相对 footprint 西北角 (i,j)：i 从西往东 0..fw-1，j 从北往南 0..fh-1。
	#     两端 i=0 / i=5 是两根廊柱的柱脚格，不在 openCells 里，照旧挡。
	#     这些格还会从"遮挡/前后层级"判定里剔除（见 iso_prop.gd 的 open_set）：
	#     否则站进廊子会被判成"在房子后面"，人会沉到墙面贴图底下去。
	#   ★ blockCells：同样是廊下地面、但地面上有家具的格，要挡。
	#     i=4 那格压着出图自带的木货架（贴图右侧那排带红橙色陶罐的架子），
	#     人走上去会被整块架子盖住、只露出一截鞋尖。
	#     ⚠️ 别为了挡人就把 i=4 从 openCells 里删掉：openCells 决定"人算不算在房子前面"，
	#       删了之后站在旁边 i=3 会被判成在房子后面，整个人沉进墙里（实测过）。
	#       能不能走 → blockCells 管；算不算房子前面 → openCells 管，两件事分开。
	{"name": "工坊民居", "src": "res://assets/tb_house_6x4.png", "x": 18, "y": 15,
		"msx": 1.0, "msy": 1.0, "mox": 246.0, "moy": 368.49,
		"fw": 6, "fh": 4, "block": true, "solid": true,
		"openCells": [[1, 3], [2, 3], [3, 3], [4, 3]],
		"blockCells": [[4, 3]],
		"hole": true, "fade": true, "fadeAlpha": 0.3},
]

# 预制体映射：物件名 → 场景（默认启用；--no-prefab 回退到运行时构建）
#   场景里已经摆好 Sprite2D（贴图/缩放/锚点）与 StaticBody2D 菱形碰撞，
#   数据表只负责"放在哪个格"；未登记的物件仍走原来的运行时构建路径
#   民居：墙体与屋顶合为一个预制体（两个 Sprite2D 子节点），占格与锚点不变
const PREFABS := {
	"民居墙体": preload("res://scenes/props/house_6x2.tscn"),
	"包子": preload("res://scenes/props/baozi.tscn"),
}
var use_prefabs := true

# 行囊界面（B 键开关）：独立场景，挂在 CanvasLayer 上
const INV_UI_SCENE := preload("res://scenes/ui/inventory_ui.tscn")
const BAG_BUTTON_SCRIPT := preload("res://scripts/bag_button.gd")
const ITEM_STATS := preload("res://scripts/item_stats.gd")
## 商店界面：独立面板显示图标+价格，取代塞进对话选项的商品列表
const SHOP_UI_SCRIPT := preload("res://scripts/shop_ui.gd")
## 任务记事（J 键开关）：左侧任务列表 + 右侧详情，风格同行囊
const QUEST_UI_SCRIPT := preload("res://scripts/quest_ui.gd")
## 伐木界面（靠近圆冠树按 F）：本期只做空壳，不接玩法
const CHOP_UI_SCRIPT := preload("res://scripts/chop_ui.gd")
## 左上角状态牌：体力/心情数值条 + 铜钱/灵石数字 + 声望成语
const STATUS_HUD_SCRIPT := preload("res://scripts/status_hud.gd")
## 人物好感度（关系页）：好感全局唯一，−100~+100 六档；发现制隐藏未结识的人
const RELATIONSHIP_SCRIPT := preload("res://scripts/relationship.gd")

## 江湖事数据层（任务/见闻/线索 + 追踪上限 3）：界面与存档都读这一份。
const JOURNAL_SCRIPT := preload("res://scripts/journal.gd")
## 图鉴（T 键开关）：按分类收曾经拥有过的物品，未发现的只显示问号
const CODEX_UI_SCRIPT := preload("res://scripts/codex_ui.gd")
## 六维属性（角色页加点）：本期只做展示+加点+存档，不接玩法效果
const ATTRIBUTES_SCRIPT := preload("res://scripts/attributes.gd")
## 二级属性（20 项）：按战斗数值文档 §3 从六维派生，只做展示不接战斗
const DERIVED_SCRIPT := preload("res://scripts/derived_stats.gd")
## 主角等级/经验/每级自动成长（文档 §10）：升级给加点，气血/真气/攻/防自动涨
const LEVEL_SCRIPT := preload("res://scripts/level.gd")
## 角色页右栏的文案（人物介绍 / 天赋）：自检直接比对这份数据，界面改了字没同步会 FAIL。
const PROFILE_SCRIPT := preload("res://scripts/profile.gd")
## 装备栏（真穿脱）：14 槽独立状态，穿上的物品从背包移出；草鞋/背篓按槽位判定效果
const EQUIPMENT_SCRIPT := preload("res://scripts/equipment.gd")
## 武学（已习得四门 + 技能槽装配）：数据由 main 持有，界面只显示/装配
const MARTIAL_SCRIPT := preload("res://scripts/martial.gd")
const WUDAO_SCRIPT := preload("res://scripts/wudao.gd")
## 兵器熟练度（8 类，0~100）：并进二级属性表展示 + 存档，暂不接战斗
const MASTERY_SCRIPT := preload("res://scripts/weapon_mastery.gd")
## 生活技能（9 项）：能力页展示 + 技能点升级 + 存档，不接产出/战斗效果
const LIFE_SKILLS_SCRIPT := preload("res://scripts/life_skills.gd")
## 心情（0~100，三档效率）：行囊底栏展示 + 存档，只算效率不接战斗
const MOOD_SCRIPT := preload("res://scripts/mood.gd")
## 敌人的数值层 + 招式层（《敌人AI设计.md》§1/§2）：纯数据，不接界面、不接战斗循环
const ENEMY_DB_SCRIPT := preload("res://scripts/enemy_db.gd")
## 状态效果 8 种（主文档 §9）：纯规则，不接 UI
const STATUS_SCRIPT := preload("res://scripts/status_effects.gd")
## 敌人 AI 四档（《敌人AI设计.md》§3/§4）：纯函数，输入战场快照、输出决策
const ENEMY_AI_SCRIPT := preload("res://scripts/enemy_ai.gd")

# ---------------- 镇上的 NPC ----------------
# 素材：武侠修仙免费包（384×832 动作表，与主角同规格），只用第 0 帧站姿。
# 位置是"锚点格"= 脚下那一格（和物件不同，NPC 只占 1 格，不需要 fw/fh）。
#   王婶   —— 包子铺掌柜，站在包子桌西侧 (12,8)；任务发起人
#             ⚠️ 站位试错记录：放桌子东南/正南会把她自己的身子挡在包子上（包子看不见），
#                放到 (14,8) 则被工坊民居西廊柱压住右肩 —— 只有桌子正西这一格是干净的
#   陈婆婆 —— 镇西头 (5,13)，腿脚不便；任务交付人
#   树下老者 —— 古树西南 (10,7)，纯闲聊，给镇子一点人味
#             ⚠️ 原本放 (12,6)：名字标签正好飘到工坊民居的屋顶上，读着像屋顶写字
## kind 只影响名字颜色，不影响逻辑：
##   "npc" = 绿（镇民/有身份的人，目前三个里两个是这条线）
##   "passerby" = 白（纯路人，只是给镇子添人味的）
##   "enemy" = 红（还没有敌人，先留好口子）
const NPCS := [
	{"id": "wangshe", "name": "王婶", "kind": "npc", "sheet": "res://assets/npc_wangshe.png",
		"x": 12, "y": 8, "facing": "down", "prompt": "按 F 交谈"},
	{"id": "chenpopo", "name": "陈婆婆", "kind": "npc", "sheet": "res://assets/npc_chenpopo.png",
		"x": 5, "y": 13, "facing": "down", "prompt": "按 F 交谈"},
	{"id": "laozhe", "name": "树下老者", "kind": "passerby", "sheet": "res://assets/npc_laozhe.png",
		"x": 10, "y": 7, "facing": "down", "prompt": "按 F 交谈"},
]

# ---------------- 地上的采集物 ----------------
## 历史：这里曾经沿主路撒了野菜/柴火/山菇/止血草，第四批又加了七件珍稀件，
## 撑起「采 → 卖 → 买 → 走更远」这条小环。
##
## 【2026-11-26 整表清空】用户反馈：东西直接躺在空地上很突兀，"歇一晚就长回来"也别扭。
## 现在地上一件不留，新物品一律开局进背包（见 STARTER_BATCH4）。
##
## 数组和 _build_pickups() / _regrow_pickups() 的骨架都留着 —— 存档是按 "Pickup_<id>" 记
## "这株捡过没"的，将来做"可交互采集点 + 采集小游戏"时，把节点数据填回这里就能复用整套逻辑。
## 填回来时仍然要守选位原则：离建筑/树/NPC ≥ 2 格，否则 24px 的小图会被整块盖住
## （踩过的坑：蘑菇放"古树根下"11,7，那个点正对王婶的腰，截图里根本看不见）。
const PICKUPS := []

# ---------------- 王婶的铺子 ----------------
## 卖山货 + 买行头，共用一个对话点：镇上没必要为这点交易再塞一个 NPC。
## 只卖两样，但都是"让走路变舒服"的东西 —— 钱花在这上面，下一趟就能走更远。
const SHOP_STOCK := [
	"straw_shoes", "basket", "manual", "map", "bundle", "firestarter", "bowl",
	# 第二批手抠图标（16 件）
	"wooden_sword", "wooden_gloves", "dagger", "jade",
	"external_manual", "internal_manual",
	"purple_yam", "carrot", "potato", "water_flask",
	"rope", "dead_branch", "poison_mushroom",
	"gold_ingot", "silver", "windmill",
	# 粗布衣裤
	"cloth_shirt", "cloth_pants",
	# 第三批手抠图标
	"wine",
	# 第四批（16 件）里的日常杂物：铺子该摆的针头线脑、量米装酒的家伙。
	# 同批的稀罕件（铜镜/玉扣/折扇/香炉/秘籍/佳酿/马灯）铺子不卖，但也不扔地上了 ——
	# 开局直接进背包各一件，见 STARTER_BATCH4。
	"gourd", "writing_brush", "stone_mortar", "bronze_lock", "bamboo_basket",
	"coin_pouch", "coin_string", "cloth_gloves", "dried_flower",
]
## 第四批 16 件的"开局直发"名单（每样一个）。
## 用户口径：新东西别出现在地上，直接放进背包让我翻得到。
## 这 16 件里 9 件铺子也卖（补给用），7 件纯收藏/摆设，只在背包里出现。
const STARTER_BATCH4 := ["fine_wine", "gourd", "bronze_mirror", "coin_pouch",
	"jade_pendant", "writing_brush", "bronze_censer", "coin_string",
	"cloth_gloves", "yellow_scroll", "bamboo_basket", "stone_mortar",
	"oil_lamp", "dried_flower", "bronze_lock", "folding_fan"]
## 开局补漏名单（2026-11-26 用户问"是不是还有东西没进背包"时查出来的 18 件）。
## 成因：`PICKUPS` 整表清空后，这批东西既不在 `SHOP_STOCK` 里、也没有任务会给，
## 等于**永远拿不到** —— 全库 67 件里有 18 件是孤儿。先每样发一件进背包，让玩家翻得到。
##   · 九件山货（野菜/柴火/山菇/灵芝/老山参/兽皮/蜂巢/山栗/鸟蛋）将来是采集玩法的产出；
##   · 斗笠(head) / 蓑衣(outer) / 柴刀·油纸伞(weapon) 能穿，顺手把一直空着的
##     head、outer 两个槽填上；
##   · 竹筒/回气丹/药酒/药方/铁钥匙是东西还在、用途没接的物件（回气丹连 PNG 图标都没有）。
## 采集交互上线后，把这批从名单里删掉，改回"自己去采"。
const STARTER_LEFTOVERS := [
	"wild_veg", "firewood", "mushroom", "lingzhi", "ginseng",
	"animal_hide", "honeycomb", "chestnut", "bird_egg",
	"bamboo_tube", "bamboo_hat", "straw_cape",
	"woodcutter_knife", "oil_paper_umbrella",
	"qi_pill", "medicinal_wine", "prescription", "iron_key",
]
## 2026-11-26 三槽补齐时新增的两件（青布软甲 inner、安绳佩链 necklace），
## 同样开局各发一件；图标先用字符画占位，真 PNG 放进 assets/icons/ 会自动替换。
const STARTER_GEAR_UPGRADE := ["blue_soft_armor", "cord_pendant"]
## 2026-11-27 第五批：劣质储物袋（用户定，名字叫"劣质"、品质良品·中，占背包槽 +12 格/分类）。
## 单独一批是为了让"版本 2 只补这一件"，不至于把前三批名单重扫一遍。
const STARTER_BATCH5 := ["pouch_space"]
## 老档补齐版本：上面几批"开局直发"名单是后加的，早于名单的存档读回来会缺件
## （启动时先按新档发一遍，再读档覆盖背包）。补一次后把这个版本写进存档，
## 之后卖掉/用掉的不再复活。
## 版本 2（2026-11-27）：只新增了劣质储物袋，所以 0→2 全量补、1→2 只补第五批。
const STARTER_GRANT_VERSION := 2
## 卖货菜单的固定顺序：不按字典遍历（Dictionary 顺序不稳，菜单会自己跳行）
## 末尾七条是第四批的珍稀件 —— 不再从地上捡，开局就在背包里，随时能出手换钱。
const HARVEST_ORDER := ["wild_veg", "firewood", "mushroom", "rope", "dead_branch",
	"folding_fan", "bronze_mirror", "oil_lamp", "bronze_censer",
	"jade_pendant", "yellow_scroll", "fine_wine"]
## 初始 60 格（5 列 × 12 行）。格子区套了 ScrollContainer，行数不再受面板高度限制，
## 所以能放开给"大背包"；界面固定 5 列，多出来的行靠上下滚。
const INVENTORY_BASE := 18   # 每分类 18 格（6 类共 108 格，穿背篓 144）
## 背篓 +5 格。滚动容器之前 +6 会把面板撑出 640×400 视口（截图实测），
## 现在能滚了不再有这个限制，但 +5 的数值不变——它是玩法平衡，不是布局上限。
## 草鞋走路倍率、背篓容量加成已迁进 `scripts/item_stats.gd`（walk_speed / bag），
## 2026-11-26 用户定：装备效果数据化，代码里不再写死某件物品等于某效果。

# ---------------- 日循环 ----------------
## 时钟随"走格"推进：走一格 = 10 分钟游戏内时间，一天 144 格。
## 只用代码叠色做天色，不吃任何美术素材（等用户的图到位再换也来得及）。
const MIN_PER_STEP := 10.0
const DAY_MINUTES := 1440.0
const REST_HOUR := 7.0                  # 歇一晚后醒来的时刻（辰时）
## 天色关键帧：[小时, 叠加色(含 alpha)]，相邻两帧线性插值。
## 白天 alpha=0 完全不盖，黄昏偏橙、夜里偏深蓝——用暗色压画面而不是换贴图。
const SKY_KEYS := [
	[0.0,  Color(0.04, 0.06, 0.14, 0.62)],
	[4.0,  Color(0.06, 0.08, 0.18, 0.52)],
	[6.0,  Color(0.30, 0.22, 0.28, 0.34)],
	[7.5,  Color(0.95, 0.72, 0.42, 0.16)],
	[9.0,  Color(1.00, 1.00, 1.00, 0.00)],
	[16.5, Color(1.00, 1.00, 1.00, 0.00)],
	[18.0, Color(0.85, 0.45, 0.25, 0.22)],
	[19.5, Color(0.20, 0.16, 0.30, 0.46)],
	[21.0, Color(0.04, 0.06, 0.14, 0.62)],
	[24.0, Color(0.04, 0.06, 0.14, 0.62)],
]

# ---------------- 任务 ----------------
## 只有一条主线任务，做成"数据 + 状态机"而不是脚本硬编码：
##   state 0 未接 → 1 进行中 → 2 已交付
## 交互分支全部由 _npc_pages() 按 state + 背包里有没有包子决定，
## 所以"先拿包子再找王婶"和"先接任务再拿包子"两条路都走得通。
const QUEST_BAOZI := "baozi_delivery"
const QUEST_HERB := "herb_gather"
const QUEST_REWARD_COIN := 8
const Q0 := 0    # 未接
const Q1 := 1    # 进行中
const Q2 := 2    # 已完成

# 旧版主角用的是程序化 20×25 ASCII 小人（SPRITE_PAL / FRAME_A..D），已停用。
# 现在换成 assets/player_wuxia05.png 的 64×64 动作表，规格见文件顶部 PLAYER_* 常量。
# 要回退旧小人：git revert 这次提交即可，ASCII 美术在历史里。


# ---------------- 通用绘制层 ----------------
class Layer extends Node2D:
	var host: Node
	var method: String = ""
	func _draw() -> void:
		host.call(method, self)


# ---------------- 状态 ----------------
var blocked: Array = []          # blocked[y][x] -> bool
var ground_layer: TileMapLayer
var plateau_layer: Layer
var entity_layer: Node2D
var props: Array = []            # 所有 IsoProp 节点（供遮挡渐隐遍历）
# layout.json 里实际出现过的物件名。一旦加载成功，PROPS 就只当"参数模板库"用：
# 名字没在布局里出现的项一律不实例化 —— 否则在编辑器里删掉的物件会在游戏里复活。
var layout_prop_names := {}
var layout_props_active := false


## 内置 PROPS 表里的这条物件"在本局地图里到底存不存在"。
## 加载过布局后，名字没出现在 layout 里的模板一律视为不存在：
## 既不实例化、不画红框、也**不许挡路**。三处必须共用这一条判断。
func _prop_exists(p: Dictionary) -> bool:
	if not layout_props_active:
		return true
	return layout_prop_names.has(str(p.get("name", "")))
var player: Node2D
var player_sprite: Sprite2D
var player_frames := {}       # {"down"/"left"/"up": [AtlasTexture ×6]}，行走，来自 64×64 动作表
var player_idle_frames := {}  # 同结构的待机帧（行 10/11/12）
var player_facing := "down"   # 当前朝向；等距 8 向只落三套：正面 / 侧面（左右靠 flip）/ 背面
var player_flip := false      # 侧面向右走时要镜像（素材侧面画的是朝左）
var idle_t := 0.0             # 静止时累计的时间，驱动待机帧循环
var cam: Camera2D
var play_zoom := CAM_ZOOM   # 跟随视角当前缩放（滚轮调整；Tab 全景退出后恢复成这个值）
var overview := false     # false=启动即跟随角色（1:1 原始视角）；Tab 切「整张地图」全景
var show_footprints := false   # 调试：是否画物件的红色占格框（游戏里默认关闭）
var show_blocked := false      # 调试：是否把"不可走"的格子染红（--blocked，排查走不动）
var blocked_src := {}          # {Vector2i: String} 每格是被谁挡住的（地表字符 / 物件名）
var show_grid := true          # 白色等距格线（--nogrid 可临时关掉，用来出对比图）
var toast: Label                  # 屏幕中上的短提示（切全屏时告诉你"现在几倍"）
var toast_tw: Tween               # 上一条提示的淡出动画，连按时先杀掉再重播
var debug_grid: Node2D            # 常驻网格层（白色瓦片格线，z=-10，被房子/角色遮住）
var footprint_grid: Node2D        # 红色占格框层（调试用，z=1000 盖在最上面）
var inventory: Inventory
var inv_ui                      # inventory_ui 场景实例（CanvasLayer，动态调用）
var bag_btn                     # 屏幕右侧的"物品"入口（CanvasLayer，点开行囊）
var shop_ui                     # 商店界面（CanvasLayer，王婶铺子：图标+价格）
var quest_ui                    # 任务记事（CanvasLayer，J 打开）
var quest_btn                   # 屏幕右侧的"任务"入口（木牌，卷轴图标）
var codex_ui                    # 图鉴（CanvasLayer，T 打开）
var chop_ui                     # 伐木界面（CanvasLayer，靠近圆冠树按 F 打开；本期空壳）
var status_hud                  # 左上角状态牌（CanvasLayer：体力/心情条 + 铜钱/灵石 + 声望成语）
var codex_btn                   # 屏幕右侧的"图鉴"入口（木牌，书册图标）
var attributes                  # 六维属性（角色页加点：展示+存档，不接玩法效果）
var level                       # 主角等级（经验/每级自动成长/升级给 1 点）；敌人"同级"基准靠它
var equipment                   # 装备栏（真穿脱）：14 槽，穿上物品不在背包里
var martial                     # 武学（已习得四门 + 技能槽装配）：展示+存档，不接战斗效果
var wudao                       # 武道路线 + 风派节点加点（山火林雷阴暂占位）：展示/加点/存档
var mastery                     # 兵器熟练度（8 类）：并进二级属性表展示 + 存档，暂不接战斗
var life_skills                 # 生活技能（9 项）：能力页展示 + 技能点升级 + 存档
var mood                        # 心情（0~100，三档）：行囊底栏展示 + 存档，不接战斗
var relationship                # 人物好感度（好感全局唯一，发现制）：关系页 + 存档，玩法接口先留
var journal                     # 江湖事（任务/见闻/线索 + 追踪）：记事页 + 主界面追踪 HUD + 存档
var tracked_hud: Label          # 右上角追踪条目（最多 3 条），位置在时辰条下面
var _rel_debug_sel := ""        # 截图参数 --rel-sel=id 预设选中的人物（build_inventory 后应用）
var stamina := 150              # 当前体力：伐木消耗20/打坐每时辰+5/歇一晚回满；上限随体质公式，封顶300
var reputation := 0             # 声望：开局 0，只显示 + 存档，增减规则后续定
var spirit_stones := 0          # 灵石：开局 0，只显示 + 存档，不与铜银金通兑
var discovered := {}            # {物品id: true} 曾经拥有过，图鉴只记"见过"，卖掉也不撤销
var _loading_save := false      # 读档时逐件 add 会触发发现回调，这期间不弹提示
var npcs: Array = []            # 镇上的 NPC（Npc 节点，和 props 一起参与交互目标筛选）
var pickups: Array = []         # 地上的采集物（PickupItem，同样进"最近目标"竞争）
var dialogue: DialogueUI = null # 对话条（CanvasLayer）
var step_time := STEP           # 每走一格耗时；穿草鞋后变短（别再用 const STEP 直接算）
var quests := {}                # {任务id: 0/1/2}
var picked_names := {}          # {物件实例名: true} 已拾取，存档要记住
var game_day := 1               # 第几天（日循环）
var clock_min := 8 * 60.0       # 距离当天 0 点的分钟数；8:00 开局
var day_tint: ColorRect         # 全屏天色叠加层（代码叠色，layer 5：世界之上、HUD 之下）
var hour_hud: Label             # 右上角时辰条（"第 33 天 · 酉时·黄昏 · 18:50"）
# 右上角旧任务条已移除：任务/见闻/线索一律走「江湖事 → 追踪」，只留追踪 HUD 一处显示。
var save_enabled := true        # 截图/自检跑起来时不读不写存档，避免污染真档
var starter_grant := 0          # 老档补齐版本：>= STARTER_GRANT_VERSION 就不再补发
var interact_target: Node2D = null   # 当前可交互目标（最近的 interact 物件 / NPC）
const INTERACT_RANGE := 46.0         # 交互触发距离（约 1.4 格）
const NAME_REVEAL_TILES := 3         # 物件名显示范围（格）：角色走到 3 格内才显示
const ABSORB_TIME := 0.26            # 拾取动画：飞向角色的时长（秒）
const ABSORB_FADE := 0.12            # 拾取动画：到达后淡出的时长（秒）
const CAM_ZOOM := 1.0                # 跟随视角的默认缩放（1.0=原始手感；Tab 全景另算）
# 跟随视角可调的缩放档位（滚轮 / - = [ ]）。1.0 是原始手感；小于 1 是"多看点地图"，
# 大于 1 是"凑近看细节"。不用连续值，是为了让每档都稳定、不会晃。
const ZOOM_STEPS := [0.35, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0]

## 可切换的地图（--map=v1 / --map=v2）。新镇是默认，保证「编辑器里搭的」= 「F5 跑出来的」。
## v1 旧镇已于 2026-11-20 冻结：layout.json 只读，不再加内容，仅作老版本对照。
const MAPS := {
	"v1": {"layout": "res://assets/layout.json", "name": "青石镇·旧镇"},
	"v2": {"layout": "res://assets/layout_v2.json", "name": "青石镇·新镇"},
}
var map_name := ""                   # 当前地图名（显示在 HUD 左上，防止"跑错地图"）
var px: int = 9
var py: int = 8
var from_tile := Vector2i(9, 8)
var to_tile := Vector2i(9, 8)
var spawn_from_cli := false
var moving := false
var mt := 0.0
var path: Array = []


## 加载关卡搭图工具（scenes/editor/level_editor.tscn）导出的布局。
## 文件不存在 → 保持内置 ROWS/PROPS，行为与改造前完全一致（零回归）。
## 存在 → 用 rows 覆盖地表，用 props 覆盖对应物件的 x/y/xOff/yOff。
## 预制体模式的 yOff 烘在 .tscn 里不生效 → 存成 layoutDX/layoutDY 增量，
##   由 IsoProp.setup 在预制体实例化后叠加，保证两种渲染模式位置一致。
func _load_layout() -> void:
	# 地图有两套，各有自己的 layout 文件：
	#   v1 = 旧镇（47×36，茅草民居那一批老资产）  assets/layout.json
	#   v2 = 新镇（26×20，工坊资产，青石冷调配色）  assets/layout_v2.json  ← 默认
	# 默认跑 v2：这样在编辑器里搭的是哪张图，按 F5 进游戏看到的就是哪张（所见即所得）。
	# 想看旧镇：-- --map=v1；也可以用 --layout=xxx.json 直接指定任意布局文件。
	var path: String = MAPS["v2"]["layout"]
	map_name = String(MAPS["v2"]["name"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			var mk := a.substr(6).strip_edges()
			if MAPS.has(mk):
				path = String(MAPS[mk]["layout"])
				map_name = String(MAPS[mk]["name"])
			else:
				print("[布局] 未知地图 --map=", mk, "（可选 v1 / v2），仍用 ", map_name)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--layout="):
			var v := a.substr(9).lstrip("/")
			# 容忍 --layout=res://assets/xxx.json 这种写法（多敲一层 res:// 会静默退回内置数据）
			if v.begins_with("res://"):
				v = v.substr(6)
			path = "res://" + v
			map_name = path.get_file().get_basename()
	if OS.get_cmdline_user_args().has("--no-layout"):
		map_name = "内置数据"
		return
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var data: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if data == null or not data is Dictionary:
		return
	var d: Dictionary = data
	# 地表字符行：地图尺寸完全跟着布局走——你搭多大，游戏场景就多大
	if d.has("rows") and d["rows"] is Array:
		var rows: Array = d["rows"]
		if rows.size() >= 2:
			var w := 0
			for r in rows:
				w = maxi(w, String(r).length())
			if w >= 2:
				var rebuilt: Array = []
				for i in rows.size():
					rebuilt.append(String(rows[i]).rpad(w, "g"))
				ROWS = rebuilt
				MAPH = rebuilt.size()
				MAPW = w
				print("[布局] 地图尺寸 ", MAPW, "x", MAPH, "（来自 ", path.get_file(), "）")
	# 物件位置。同名条目可出现多次：第一条改原模板，第二条起克隆一份新实例追加到 PROPS。
	# 这样在搭图场景里 Ctrl+D 复制的物件（导出为同名多条）会在游戏里生成多个。
	if d.has("props") and d["props"] is Array:
		# 先记下布局里出现过哪些名字：下面 PROPS 只实例化这些名字。
		# 这一步是"删掉的物件不再复活"的关键——内置 PROPS 表从此只提供参数，不提供存在性。
		layout_prop_names.clear()
		for item in d["props"]:
			if item is Dictionary:
				layout_prop_names[String(item.get("name", ""))] = true
		layout_props_active = true
		# 先按名字记录每个模板的原始 xOff/yOff（克隆源要保留原值，不能被第一条的覆盖污染）
		var templates: Dictionary = {}
		for tpl in PROPS:
			var tname := String(tpl.get("name", ""))
			if not templates.has(tname):
				templates[tname] = tpl.duplicate(true)
		# 每种名字已处理条数：0=改原项，>=1=克隆追加
		var used: Dictionary = {}
		for item in d["props"]:
			if not item is Dictionary:
				continue
			var name := String(item.get("name", ""))
			if not templates.has(name):
				continue
			var n: int = int(used.get(name, 0))
			used[name] = n + 1
			var p: Dictionary
			var base: Dictionary = templates[name]
			var found := false
			if n == 0:
				# 第一条：直接改内置 PROPS 里的同名项
				for tpl in PROPS:
					if String(tpl.get("name", "")) == name:
						p = tpl
						found = true
						break
			else:
				# 第二条起：克隆原始模板并追加（占位用原型名，_spawn_prop 会加坐标后缀）
				p = base.duplicate(true)
				PROPS.append(p)
				found = true
			if not found:
				continue
			var nx := int(item.get("x", int(base.get("x", 0))))
			var ny := int(item.get("y", int(base.get("y", 0))))
			var nxoff := float(item.get("xOff", 0.0))
			var nyoff := float(item.get("yOff", 0.0))
			# 精灵快照：布局里带了编辑器精灵的真实位置/缩放，就原样照搬，
			# 不再用 mox/msy 重推（重推会抹掉编辑器里的像素级微调，
			# 例如某棵树在节点内偏了 1.5 格 —— 那棵树在游戏里就会被拉回标准位）。
			if item.has("sx") and item.has("sy"):
				p["sprite_x"] = float(item["sx"]) + nxoff
				p["sprite_y"] = float(item["sy"]) + float(item.get("ndy", 0.0))
				if item.has("msx"):
					p["sprite_msx"] = float(item["msx"])
					p["sprite_msy"] = float(item.get("msy", item["msx"]))
			if use_prefabs:
				# 预制体精灵已烘入原 xOff/yOff；只叠加"新值 - 模板原值"的增量
				p["layoutDX"] = nxoff - float(base.get("xOff", 0.0))
				p["layoutDY"] = nyoff - float(base.get("yOff", 0.0))
			else:
				p["xOff"] = nxoff
				p["yOff"] = nyoff
			p["x"] = nx
			p["y"] = ny
	# 出生点：编辑器导出时给的（房子南侧两格）。地图归一化后原点是搬过的，
	# 写死 9,8 会站到地图角落，所以以布局里这份为准；--at=x,y 优先级最高。
	if not spawn_from_cli and d.has("spawn") and d["spawn"] is Dictionary:
		var sp: Dictionary = d["spawn"]
		px = int(sp.get("x", px))
		py = int(sp.get("y", py))
		from_tile = Vector2i(px, py)
		to_tile = from_tile
		print("[布局] 出生点 ", from_tile)
	print("[布局] 已加载 ", path, "（", map_name, " ", MAPW, "x", MAPH, "）")


func _ready() -> void:
	# --fullscreen：启动即全屏（进游戏后也可以随时按 F11 切换）
	if "--fullscreen" in OS.get_cmdline_user_args():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	# 存档开关：截图/自检/导出这些"跑一次就退"的场合一律不读不写，
	#   否则测试跑一遍就把玩家的进度覆盖成测试状态了
	save_enabled = _save_allowed_by_cli()
	# --newgame：清档重来（和截图/自检的"不读不写"是两件事，可以同时用）
	if OS.get_cmdline_user_args().has("--newgame"):
		SaveGame.erase()
	# 调试参数：--at=x,y 指定出生格（用于验证遮挡渐隐）
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--at="):
			var v := a.substr(5).split(",")
			if v.size() == 2:
				px = int(v[0])
				py = int(v[1])
				from_tile = Vector2i(px, py)
				to_tile = from_tile
				spawn_from_cli = true
		if a == "--prefab":
			use_prefabs = true
		if a == "--no-prefab":
			use_prefabs = false
	_load_layout()   # 关卡搭图工具导出的布局（assets/layout.json）；不存在则沿用内置数据
	for s in SCENES:
		s["tex"] = load(s["src"])
	for p in PROPS:
		p["tex"] = load(p["src"])
	_build_blocked()
	_build_ground()
	_build_entities()
	_build_npcs()       # NPC 要在 blocked 建好之后：它们各占一格
	_build_pickups()    # 地上的采集物（不挡格，只是"能捡"）
	_build_player()
	_load_view_pref()   # 上次是"跟随"还是"整张地图"、缩放多少（存 user://view.cfg）
	_build_camera()
	_build_day_tint()   # 天色叠加层（layer 5，世界之上 HUD 之下）
	_build_hud()
	_build_inventory()
	_build_shop()       # 商店界面（放在行囊之后、对话之前；layer 更高，开时盖住行囊）
	_build_quest_book() # 任务记事（同行囊一层；和行囊/商店互斥，不会同时开）
	_build_codex()      # 图鉴（T；和行囊/任务/商店互斥）
	_build_chop_ui()    # 伐木空界面（靠近圆冠树按 F；和上面几个互斥）
	_build_dialogue()
	_load_save()        # 背包/NPC/任务条都就位后才读档（读档会改 px/py、背包、任务）
	_apply_wear()       # 读档后按背包里的草鞋/容器重算移速与容量（新档走默认值）
	print("[背包] 每类 ", inventory.cat_cap, " 格 · 共 ", inventory.capacity, " 格")
	_grant_missing_starters()   # 老档补齐后加的开局物品（要在容量重算之后，否则可能放不下）
	_refresh_day()      # 时辰条/天色按（可能是读回来的）天数时刻刷一次
	# --grant-starters：把老档补齐跑一遍、写回存档后直接退出（一次性迁移用）
	if OS.get_cmdline_user_args().has("--grant-starters"):
		print("[补齐] starter_grant=", starter_grant, " 背包件数=", inventory.used_slots())
		get_tree().quit(0)
		return

	# --shop-ui 要等 shop_ui 建好（_build_shop 在 _build_inventory 之后），所以放在这里。
	# 用它截图看商店货架时不必先跟王婶对话再点"看看铺子"。
	if OS.get_cmdline_user_args().has("--shop-ui"):
		_open_shop_ui()

	# ---- 截图/验状态用的调试开关（不影响正常游玩）----
	# --quest=1        直接把任务设成 0/1/2
	# --give=baozi,1   直接塞物品（验"手里有包子"的分支）
	# --talk=wangshe   开局就跟这个 NPC 说话（不给 --shot 时也能手动看）
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quest="):
			quests[QUEST_BAOZI] = int(a.substr(8))
			_sync_quest_views()
		elif a.begins_with("--clock="):
			# --clock=20:30 直接把时辰拨到指定时刻（出昼夜对照图用），不改存档
			var parts := a.substr(8).split(":")
			if parts.size() == 2:
				clock_min = int(parts[0]) * 60.0 + float(parts[1])
				_refresh_day()
		elif a.begins_with("--day="):
			game_day = maxi(1, int(a.substr(6)))
			_refresh_day()
		elif a.begins_with("--give="):
			var kv := a.substr(7).split(",")
			if kv.size() > 0 and kv[0] != "":
				inventory.add(kv[0], int(kv[1]) if kv.size() > 1 else 1)
				_sync_quest_views()
		elif a.begins_with("--coin="):
			inventory.remove("copper_coin", inventory.count_of("copper_coin"))
			inventory.add("copper_coin", maxi(0, int(a.substr(7))))
		elif a.begins_with("--mood="):
			mood.value = clampi(int(a.substr(7)), 0, 100)
		elif a.begins_with("--reputation="):
			reputation = maxi(0, int(a.substr(13)))
		elif a.begins_with("--spirit="):
			spirit_stones = maxi(0, int(a.substr(9)))
		elif a.begins_with("--stamina="):
			stamina = clampi(int(a.substr(10)), 0, 300)
		elif a == "--rel-all":     # 发现全部 NPC（关系页截图/自检用），再配 --rel=id:v 设好感
			for rid in relationship.ORDER:
				relationship.discover(rid)
		elif a.begins_with("--rel="):   # --rel=wangshe:72 直接设某人好感（自动标记已发现）
			var kv := a.substr(6).split(":")
			if kv.size() == 2 and relationship.has_person(kv[0]):
				relationship.discover(kv[0])
				relationship.add(kv[0], int(kv[1]) - relationship.value_of(kv[0]), true)
		elif a.begins_with("--rel-sel="):   # 关系页截图：预设选中某人（build_inventory 后生效）
			var rid := a.substr(10)
			if relationship.has_person(rid):
				relationship.discover(rid)
				_rel_debug_sel = rid
		elif a == "--rel-tree-all":   # 关系页截图：展开整棵树（州→镇→居民），默认全折叠
			if inv_ui != null and inv_ui._relation_page != null:
				inv_ui._relation_page.call("debug_expand_tree", true)
		elif a == "--rel-tree-state":   # 关系页截图：只展开州、不展开镇（验证列表/详情仍空白）
			if inv_ui != null and inv_ui._relation_page != null:
				inv_ui._relation_page.call("debug_set_town_open", false)
		elif a.begins_with("--track="): # 江湖事追踪截图：不开行囊，直接显示右上角追踪 HUD
			var tid := a.substr("--track=".length())
			if journal != null and journal.has_entry(tid):
				journal.toggle_track(tid)
	# 这些调试值直接改字段、不发信号，截图前手动刷一次底栏
	_on_state_changed()
	# --rel-sel=id 在这一段才解析（晚于 _build_inventory），此时再预设选中
	if not _rel_debug_sel.is_empty() and inv_ui != null and inv_ui._relation_page != null:
		inv_ui._relation_page.call("debug_select", _rel_debug_sel)
	# --wear=wooden_sword,dagger：把背包里的这些装备直接穿到对应槽（截图/手测用，不写存档）。
	# 走的不是 _on_wear_requested —— 那个会 _save_game，调试开关不该动存档。
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wear="):
			for id in a.substr(7).split(","):
				var eid := String(id).strip_edges()
				if eid == "" or inventory.count_of(eid) <= 0:
					continue
				var slot_id: String = equipment.slot_of(eid)
				# 槽已占就跳过：equipment.equip() 是直接覆盖、不退货，
				# 同槽写两件会把前一件凭空吃掉（调试时容易看半天不明白）。
				if slot_id.is_empty() or not equipment.item_at(slot_id).is_empty():
					continue
				inventory.remove(eid, 1)
				equipment.equip(eid)
	# --give 可能塞了草鞋/背篓，效果要当场生效（否则截图里是"给了但没穿上"）
	_apply_wear()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--talk="):
			var who := _npc_by_id(a.substr(7))
			if who != null:
				_talk_to(who)
	# --shop / --shop=buy / --shop=sell：直接掀开某一层菜单（截图/手测用）
	for a in OS.get_cmdline_user_args():
		if a == "--shop" or a.begins_with("--shop="):
			var w2 := _npc_by_id("wangshe")
			if a == "--shop=buy":
				_open_buy_menu(w2)
			elif a == "--shop=sell":
				_open_sell_menu(w2)
			else:
				_open_shop(w2)
	# 截图辅助：--shot-pick 先拾取最近的可交互物再截图（验证消失后红线也消失）
	if "--shot-pick" in OS.get_cmdline_user_args():
		for p in props.duplicate():
			if String(p.data.get("interact", "")) == "pickup":
				_pick_up(p)
				break
	for a in OS.get_cmdline_user_args():
		if a == "--shot" or a.begins_with("--shot="):
			# 带 --attr-scroll 时由异步跳页函数等布局完成后自己截图，避免这里拍到旧位置
			var has_attr_scroll := false
			for aa in OS.get_cmdline_user_args():
				if aa.begins_with("--attr-scroll="):
					has_attr_scroll = true
			if not has_attr_scroll:
				_capture()
	if "--shot-absorb" in OS.get_cmdline_user_args():
		_capture_absorb()
	if "--test" in OS.get_cmdline_user_args():
		_self_test()
	if "--quest-test" in OS.get_cmdline_user_args():
		_quest_test()
	if "--save-test" in OS.get_cmdline_user_args():
		_save_test()
	if "--shop-test" in OS.get_cmdline_user_args():
		_shop_test()
	if "--day-test" in OS.get_cmdline_user_args():
		_day_test()
	if "--codex-test" in OS.get_cmdline_user_args():
		_codex_test()
	if "--martial-test" in OS.get_cmdline_user_args():
		_martial_test()
	if "--wudao-test" in OS.get_cmdline_user_args():
		_wudao_test()
	if "--derived-test" in OS.get_cmdline_user_args():
		_derived_test()
	if "--skill-test" in OS.get_cmdline_user_args():
		_skill_test()
	if "--economy-test" in OS.get_cmdline_user_args():
		_economy_test()
	if "--chop-test" in OS.get_cmdline_user_args():
		_chop_test()
	if "--relationship-test" in OS.get_cmdline_user_args():
		_relationship_test()
	if "--journal-test" in OS.get_cmdline_user_args():
		_journal_test()
	if "--use-test" in OS.get_cmdline_user_args():
		_use_test()
	if "--level-test" in OS.get_cmdline_user_args():
		_level_test()
	if "--encounter-test" in OS.get_cmdline_user_args():
		_encounter_test()
	if "--ai-test" in OS.get_cmdline_user_args():
		_ai_test()
	if "--ai-demo" in OS.get_cmdline_user_args():
		_ai_demo()
	if "--encounter-demo" in OS.get_cmdline_user_args():
		_encounter_demo()
	if "--who" in OS.get_cmdline_user_args():
		_who_debug()
	# 单点可达性：--canwalk=x,y 打印从出生点能否走到该格（附路径长度），排查"走不动"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--canwalk="):
			var v := a.substr(10).split(",")
			if v.size() == 2:
				_check_canwalk(Vector2i(int(v[0]), int(v[1])))
	# 坐标对账：打印每个物件精灵的世界坐标，供 tools/_check_align.js 与编辑器侧逐项比对
	if "--dump-props" in OS.get_cmdline_user_args():
		call_deferred("_dump_props")
	if "--fade-test" in OS.get_cmdline_user_args():
		_fade_test()
	if "--pick-test" in OS.get_cmdline_user_args():
		_pick_test()
	# 网格线常驻显示：白色瓦片格线 + 房子占格红线（用户要求）
	if "--nogrid" in OS.get_cmdline_user_args():
		show_grid = false
	# --footprints：叠加每个物件的红色占格框（排查"房子压到格子外"用）
	if "--footprints" in OS.get_cmdline_user_args():
		show_footprints = true
	# --blocked：把"不可走"的格子染红并打印来源（排查"某些地块走不动"用）
	if "--blocked" in OS.get_cmdline_user_args():
		show_blocked = true
		show_footprints = true
	_build_debug_grid()
	if "--dump-blocked" in OS.get_cmdline_user_args():
		_dump_blocked()
	if "--manifest" in OS.get_cmdline_user_args():
		_export_manifest()


# ---------------- 网格线（常驻） ----------------
## 白色瓦片格线：画在地表之上、物件之下（z=-10），看起来才像"地面上的格线"，
## 而不是浮在屋顶和角色身上的白线。红色占格框另起一层（z=1000）盖在最上面做调试。
func _build_debug_grid() -> void:
	if not show_grid and not show_blocked:
		return
	if show_grid:
		var g := Layer.new()
		g.name = "DebugGrid"
		g.host = self
		g.method = "_draw_tile_grid"
		g.z_index = -10
		add_child(g)
		debug_grid = g
		var f := Layer.new()
		f.name = "DebugFootprints"
		f.host = self
		f.method = "_draw_footprint_quads"
		f.z_index = 1000
		add_child(f)
		footprint_grid = f
	if show_blocked:
		var b := Layer.new()
		b.name = "DebugBlocked"
		b.host = self
		b.method = "_draw_blocked_cells"
		b.z_index = -8
		add_child(b)


## 物件增删后重绘网格（否则拾取物消失后它的红线会留在画面上）
func _refresh_grid() -> void:
	if footprint_grid != null and is_instance_valid(footprint_grid):
		footprint_grid.queue_redraw()


## G 键：运行时切换网格线开关。白色瓦片格线层(DebugGrid) + 红色占格框层(DebugFootprints)
## 一起显隐（占格框本就随网格层一起建）。若启动时用了 --nogrid（层没建），第一次按 G 补建。
func _toggle_grid() -> void:
	show_grid = not show_grid
	if debug_grid == null or not is_instance_valid(debug_grid):
		# --nogrid 启动时没建层：只补建网格两层，不碰 blocked 层（避免 --blocked 时重复建）
		var g := Layer.new()
		g.name = "DebugGrid"
		g.host = self
		g.method = "_draw_tile_grid"
		g.z_index = -10
		add_child(g)
		debug_grid = g
		var f := Layer.new()
		f.name = "DebugFootprints"
		f.host = self
		f.method = "_draw_footprint_quads"
		f.z_index = 1000
		add_child(f)
		footprint_grid = f
	else:
		debug_grid.visible = show_grid
		if footprint_grid != null and is_instance_valid(footprint_grid):
			footprint_grid.visible = show_grid
	_show_toast("网格线：%s（G 切换）" % ("开" if show_grid else "关"))


func _draw_tile_grid(ci: CanvasItem) -> void:
	# 所有瓦片的菱形轮廓
	for y in MAPH:
		for x in MAPW:
			var c := tile_center(x, y)
			var pts := PackedVector2Array([
				c + Vector2(0, -HH), c + Vector2(HW, 0), c + Vector2(0, HH), c + Vector2(-HW, 0),
				c + Vector2(0, -HH)
			])
			ci.draw_polyline(pts, Color(1, 1, 1, 0.16), 1.0)


func _draw_footprint_quads(ci: CanvasItem) -> void:
	# 每个物件的 footprint 轮廓（红）——仅调试时显示，正常游玩画面里不出现
	if not show_footprints:
		return
	for p in props:
		var d: Dictionary = p.data
		var fw := int(d.get("fw", 1))
		var fh := int(d.get("fh", 1))
		var ax := int(d["x"])
		var ay := int(d["y"])
		var n := tile_center(ax - fw + 1, ay - fh + 1) + Vector2(0, -HH)
		var e := tile_center(ax, ay - fh + 1) + Vector2(HW, 0)
		var s := tile_center(ax, ay) + Vector2(0, HH)
		var w := tile_center(ax - fw + 1, ay) + Vector2(-HW, 0)
		ci.draw_polyline(PackedVector2Array([n, e, s, w, n]), Color(1, 0.3, 0.25, 0.95), 2.0)


## 把不可走的格子整套染红（半透明填充 + 描边），用来肉眼核对"走不动"的位置到底在哪。
func _draw_blocked_cells(ci: CanvasItem) -> void:
	for y in MAPH:
		for x in MAPW:
			if not blocked[y][x]:
				continue
			var c := tile_center(x, y)
			var pts := PackedVector2Array([
				c + Vector2(0, -HH + 1), c + Vector2(HW - 1, 0),
				c + Vector2(0, HH - 1), c + Vector2(-HW + 1, 0),
			])
			ci.draw_colored_polygon(pts, Color(1, 0.15, 0.1, 0.28))
			ci.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]),
				Color(1, 0.25, 0.15, 0.75), 1.0)


## --dump-blocked：把 blocked 网格打成 ASCII（#=不可走，.=可走），并列出每格的来源。
func _dump_blocked() -> void:
	print("[blocked] 地图 ", MAPW, "x", MAPH)
	var header := "     "
	for x in MAPW:
		header += str(x % 10)
	print(header)
	for y in MAPH:
		var line := "%3d  " % y
		for x in MAPW:
			line += "#" if blocked[y][x] else "."
		print(line)
	# 按来源分组：一眼看出哪些格子是被哪个物件/地表挡的
	var by_src := {}
	for v in blocked_src.values():
		var k := String(v)
		by_src[k] = int(by_src.get(k, 0)) + 1
	var keys := by_src.keys()
	keys.sort()
	print("[blocked] 来源统计：")
	for k in keys:
		print("    ", k, " → ", by_src[k], " 格")
	# 每个物件的实际阻挡矩形（排查"挡住的范围比贴图大"）
	for p in PROPS:
		if not p.get("block", true):
			continue
		var fw: int = int(p.get("fw", 1))
		var fh: int = int(p.get("fh", 1))
		var ax := int(p["x"])
		var ay := int(p["y"])
		var tag := "" if _prop_exists(p) else "  ← 本图不存在（不挡路）"
		print("[blocked] ", p.get("name", "?"), " 锚点(", ax, ",", ay, ") 占 ",
			fw, "x", fh, " → x[", ax - fw + 1, "..", ax, "] y[", ay - fh + 1, "..", ay, "]", tag)


# ---------------- 素材清单导出 ----------------
## 把 PROPS 全部参数导成与引擎无关的 JSON（换引擎/重建工程时按此表重新接入）
## 通用公式（任何平台）：显示宽 = 图片px宽 × (fw+fh) × 半格宽 ÷ 图内地基菱形px宽
##   单格物件（fw=fh=1）直接用 display_w / tile_w 的比例换算
func _export_manifest() -> void:
	var items: Array = []
	for p in PROPS:
		var tex: Texture2D = p["tex"]
		var pw := tex.get_width()
		var ph := tex.get_height()
		var fw: int = int(p.get("fw", 1))
		var fh: int = int(p.get("fh", 1))
		var d := {}
		d["file"] = String(p["src"]).replace("res://", "")
		d["px"] = [pw, ph]
		d["name"] = p.get("name", "")
		d["footprint"] = [fw, fh]
		d["anchor_tile"] = [int(p["x"]), int(p["y"])]
		d["anchor_note"] = "footprint 最南角格；footprint 向西北 (x-fw+1, y-fh+1) 展开"
		if p.has("msx"):
			# 解析映射模式（推荐）：贴图点 (mox,moy) 对准 footprint 南顶点，轴缩放 msx/msy
			d["mode"] = "mapped"
			d["msx"] = float(p["msx"])
			d["msy"] = float(p.get("msy", p["msx"]))
			d["anchor_px"] = [float(p.get("mox", 0.0)), float(p.get("moy", 0.0))]
			d["display_w"] = snappedf(pw * float(p["msx"]), 0.1)
			d["display_h"] = snappedf(ph * float(d["msy"]), 0.1)
		else:
			# 传统模式：等比缩放 + 底尖水平比例
			d["mode"] = "legacy"
			var dw_legacy: float = float(p["W"])
			d["align_bottom_x_ratio"] = float(p.get("alignX", 0.5))
			d["display_w"] = dw_legacy
			d["display_w_in_tiles"] = snappedf(dw_legacy / (float(HW) * 2.0), 0.001)
			d["display_h"] = snappedf(dw_legacy * float(ph) / float(pw), 0.1)
		d["y_offset"] = float(p.get("yOff", 0.0))
		d["x_offset"] = float(p.get("xOff", 0.0))
		d["blocks_walk"] = bool(p.get("block", false))
		d["has_physics_body"] = bool(p.get("solid", false))
		d["fades_when_occluded"] = bool(p.get("fade", false))
		d["fade_alpha"] = float(p.get("fadeAlpha", 0.42))
		items.append(d)
	var manifest := {}
	manifest["generated_by"] = "godot-game/main.gd -- --manifest"
	manifest["engine"] = "Godot 4.7.2"
	manifest["tile"] = {"w": HW * 2, "h": HH * 2, "half_w": HW, "half_h": HH}
	manifest["coordinate_system"] = "2:1 等轴菱形瓦片；屏幕 x 向右、y 向下；深度按 gx+gy 排序"
	manifest["notes"] = [
		"align_bottom_x_ratio = 贴图底边顶点在图片宽度上的水平比例（抠图工具 tipX 输出）",
		"display_w = 当 tile.w=64 时的显示宽度（逻辑像素）；换平台按 display_w_in_tiles * 你的 tile.w 换算",
		"双层建筑：基座与屋顶 anchor_tile 相同，屋顶靠 y_offset 抬到屋檐高度，屋顶不参与阻挡",
		"所有 PNG 已带 alpha 通道，白底与水印已清除"
	]
	manifest["items"] = items
	var f := FileAccess.open("res://assets/manifest.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(manifest, "  "))
		f.close()
		print("MANIFEST saved assets/manifest.json items=", items.size())
	else:
		print("MANIFEST FAILED")
	get_tree().quit(0)


# ---------------- 遮挡渐隐判定测试 ----------------
## 断言：站在建筑正面不渐隐，站在建筑背面才渐隐，离远了不渐隐
func _fade_test() -> void:
	var fails := 0
	for p in props:
		if not p.data.get("fade", false):
			continue
		var fw := int(p.data.get("fw", 1))
		var fh := int(p.data.get("fh", 1))
		if fw * fh <= 1:
			continue   # 只看建筑
		var ax := int(p.data["x"])
		var ay := int(p.data["y"])
		var front := tile_center(ax, ay + 1)               # 正前方一格
		var back := tile_center(ax - fw + 1, ay - fh)      # 背面一格
		var far := tile_center(0, 15)

		var b_front: bool = p.is_blocking_view(front)
		var b_back: bool = p.is_blocking_view(back)
		var b_far: bool = p.is_blocking_view(far)

		if b_front:
			print("FAIL 正面误判渐隐 ", p.name, " @", ax, ",", ay)
			fails += 1
		if not b_back:
			print("FAIL 背面未渐隐 ", p.name, " @", ax, ",", ay)
			fails += 1
		if b_far:
			print("FAIL 远处误判渐隐 ", p.name)
			fails += 1
		print("  ", p.name, " 正面=", b_front, " 背面=", b_back, " 远处=", b_far)
	print("FADETEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


# ---------------- 自检 ----------------
## --dump-props：把每个物件的节点/精灵世界坐标打成一行，供对账脚本消费
func _dump_props() -> void:
	var out: Array = []
	for p in props:
		var sp: Sprite2D = p.get_node_or_null("Sprite")
		if sp == null:
			continue
		out.append({
			"name": String(p.data.get("name", "")),
			"grid": [int(p.data.get("x", 0)), int(p.data.get("y", 0))],
			"node": [p.position.x, p.position.y],
			"sprite": [sp.global_position.x, sp.global_position.y],
			"scale": [sp.scale.x, sp.scale.y],
		})
	print("[GAME] ", JSON.stringify(out))
	get_tree().quit()


## --canwalk=x,y：从出生点找一条路，打印是否可达 + 步数 + 路上穿过的阻挡来源。
func _check_canwalk(t: Vector2i) -> void:
	var start := Vector2i(px, py)
	var ok := walkable(t.x, t.y)
	var p := _find_path(start, t)
	var src := String(blocked_src.get(t, "可走"))
	print("[canwalk] ", start, " → ", t, " 该格", "可走" if ok else "不可走(" + src + ")",
		"；路径 ", p.size(), " 步", "" if not p.is_empty() else "（不可达）")
	get_tree().quit(0 if (ok and not p.is_empty()) else 1)


func _self_test() -> void:
	var fails := 0
	# 0) 每个不可走格都必须有明确来源（地表/场景/本局存在的物件）。
	#    这条专治"看不见的墙"：布局里没有的物件若混进 blocked，就会在空地上挡路，
	#    而且玩家完全看不出为什么走不过去（v2 里旧镇的老民居/池塘曾挡掉 20 格）。
	for y in MAPH:
		for x in MAPW:
			if blocked[y][x] and not blocked_src.has(Vector2i(x, y)):
				print("FAIL 不可走格无来源（疑似幽灵阻挡） ", x, ",", y)
				fails += 1
	# 1) 房屋 footprint 全部不可走
	for s in SCENES:
		if s["kind"] != "depth":
			continue
		for yy in s["h"]:
			for xx in s["w"]:
				if walkable(int(s["x"]) + xx, int(s["y"]) + yy):
					print("FAIL 房屋内可走 ", int(s["x"]) + xx, ",", int(s["y"]) + yy)
					fails += 1
	# 2) 本局存在的物件 footprint 全部不可走；openCells（廊下这类能站人的格）反过来必须可走，
	#    但 blockCells（廊下地面上的货架/柜台）是例外：它虽然在 openCells 里，仍必须挡
	for p in PROPS:
		if not p.get("block", true) or not _prop_exists(p):
			continue
		var fw: int = p.get("fw", 1)
		var fh: int = p.get("fh", 1)
		var open: Dictionary = _open_cells_set(p)
		var solid: Dictionary = _cell_set(p, "blockCells")
		for yy in fh:
			for xx in fw:
				var rel := Vector2i(xx, yy)
				var tx: int = int(p["x"]) - fw + 1 + xx
				var ty: int = int(p["y"]) - fh + 1 + yy
				var should_block: bool = solid.has(rel) or not open.has(rel)
				if should_block == walkable(tx, ty):
					print("FAIL 占格不符 rel", rel, " @ ", tx, ",", ty,
						" 应挡=", should_block, " 实际可走=", walkable(tx, ty),
						" 物件", p.get("name", "?"))
					fails += 1
	# 3) 出生点可达若干目标，且路径不穿障碍
	var targets := [Vector2i(1, 1), Vector2i(15, 1), Vector2i(2, 14), Vector2i(14, 14), Vector2i(9, 12)]
	for t in targets:
		var p := _find_path(Vector2i(px, py), t)
		if p.is_empty():
			print("FAIL 不可达 ", t)
			fails += 1
			continue
		var c := Vector2i(px, py)
		for step in p:
			if not walkable(step.x, step.y):
				print("FAIL 路径穿障碍 ", c, " -> ", step)
				fails += 1
			c = step
	# 4) 障碍格寻路必须失败（从数据表动态取点，场景怎么改都自动适配）
	for p in PROPS:
		if not p.get("block", false) or not _prop_exists(p):
			continue
		var t := Vector2i(int(p["x"]), int(p["y"]))
		if not _find_path(Vector2i(px, py), t).is_empty():
			print("FAIL 竟可进入障碍 ", t)
			fails += 1
	# 5) 物品表自洽：每个物品都得有分类和说明。
	#    加物品时最容易漏的是 inventory_ui 的 CATEGORY_OF —— 漏了就静默掉进"其他"，
	#    行囊里翻不到，也不会报错。第三批 15 件就是靠这条兜住的。
	var cats: Dictionary = inv_ui.CATEGORY_OF
	for iid in ItemDB.ITEMS.keys():
		if not cats.has(iid):
			print("FAIL 物品没归类 ", iid)
			fails += 1
		if ItemDB.display_name(iid) == iid or ItemDB.description(iid) == "":
			print("FAIL 物品缺名字或说明 ", iid)
			fails += 1
	# 6) 角色页装备栏：14 格按用户顺序、进出子视图、持有点亮/空槽、外框不变。
	if inv_ui == null:
		fails += 1
		print("FAIL 行囊界面没建出来（装备栏检查）")
	else:
		var want_slots := ["头冠", "项链", "内甲", "外甲", "腰间配饰", "裤子",
			"鞋子", "武器", "副手", "护手", "配饰", "配饰", "背包", "秘宝"]
		var got_slots: Array = []
		for c in inv_ui._equip_cells:
			got_slots.append(String(c["label"]))
		if got_slots != want_slots:
			fails += 1
			print("FAIL 装备栏槽位顺序不对 ", got_slots)
		# 14 个槽位的品类占位图必须齐全：少一张，空槽就退回黑框，而框外文字已经删了，
		# 玩家只能靠悬停猜。改槽位 id / 换槽位时这条会立刻炸出来。
		var missing_icons: Array = []
		for sid in equipment.SLOT_IDS:
			if not ResourceLoader.exists("res://assets/icons_slots/%s.png" % sid):
				missing_icons.append(String(sid))
		if not missing_icons.is_empty():
			fails += 1
			print("FAIL 槽位占位图缺失 ", missing_icons)
		# 槽位语义（用户订正）：粗布上衣属外甲、匕首属武器、副手放火折子/马灯这类照明杂件。
		if equipment.slot_of("cloth_shirt") != "outer":
			fails += 1
			print("FAIL 粗布上衣没归到外甲 ", equipment.slot_of("cloth_shirt"))
		if equipment.slot_of("dagger") != "weapon":
			fails += 1
			print("FAIL 匕首没归到武器 ", equipment.slot_of("dagger"))
		if equipment.slot_of("firestarter") != "offhand" or equipment.slot_of("oil_lamp") != "offhand":
			fails += 1
			print("FAIL 火折子/马灯没归到副手")
		# 老档迁移：槽位语义改过之后，放错槽的件要能自己归位（粗布上衣 内甲→外甲、
		# 匕首 副手→武器）；挪不过去（新槽已占）的要退回去交给 main 放回背包，不能读档丢件。
		var legacy := {"inner": "cloth_shirt", "offhand": "dagger"}
		var lost: Array = equipment.from_dict(legacy)
		if equipment.item_at("outer") != "cloth_shirt" or equipment.item_at("weapon") != "dagger":
			fails += 1
			print("FAIL 老档里放错槽的装备没有自动归位 ", equipment.slots)
		if not lost.is_empty():
			fails += 1
			print("FAIL 能归位的老档装备被退回了 ", lost)
		var conflict := {"weapon": "woodcutter_knife", "offhand": "dagger"}
		var lost2: Array = equipment.from_dict(conflict)
		if not lost2.has("dagger"):
			fails += 1
			print("FAIL 新槽已占时老档里的匕首没退回背包 ", lost2)
		equipment.reset()
		inv_ui._refresh_equip()
		if inv_ui._char_equip == null or inv_ui._char_stats == null:
			fails += 1
			print("FAIL 角色页两个子视图没建出来")
		else:
			# 顶部栏常驻：两个分类按钮在模块顶部、两个子视图之外；点装备栏切下方内容但栏本身不消失
			var eq_btn := inv_ui.find_child("EquipOpen", true, false) as Button
			var attr_btn := inv_ui.find_child("CharTabAttr", true, false) as Button
			var top_bar := inv_ui.find_child("CharModuleTabs", true, false) as Control
			if eq_btn == null or attr_btn == null or top_bar == null:
				fails += 1
				print("FAIL 模块顶部常驻分类栏没建出来")
			elif _is_descendant_of(eq_btn, inv_ui._char_stats) or _is_descendant_of(attr_btn, inv_ui._char_stats):
				fails += 1
				print("FAIL 分类按钮被塞进属性卡里了，应该常驻在子视图外")
			# 属性视图可下滑：AttrScroll 直接挂 AttrSections（基础属性行 + 其他属性预留卡），
			# 内容高于视口才滚得动；不能垫展开的普通 Control，否则滚动范围为 0。
			var attr_scroll := inv_ui.find_child("AttrScroll", true, false) as ScrollContainer
			var attr_sections := inv_ui.find_child("AttrSections", true, false) as Control
			var other_card := inv_ui.find_child("OtherAttrsCard", true, false) as Control
			if attr_scroll == null or attr_sections == null or other_card == null:
				fails += 1
				print("FAIL 属性视图滚动结构没建出来（AttrScroll/AttrSections/OtherAttrsCard）")
			elif attr_sections.get_parent() != attr_scroll:
				fails += 1
				print("FAIL AttrSections 没直接挂在 AttrScroll 下（垫层会让滚动失效）")
			elif attr_scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_SHOW_NEVER:
				fails += 1
				print("FAIL 属性视图侧边滚动条没隐藏")
			# 整屏翻页：Attribute 滚动容器必须是 PageScroll（有 flip/page_target），
			# 一次滚轮翻一整屏，而不是逐像素小步滚。纯计算目标：第0屏→下一屏应落在滚动范围末端。
			if attr_scroll != null and (not attr_scroll.has_method("flip") or not attr_scroll.has_method("page_target")):
				fails += 1
				print("FAIL 属性视图不是整屏翻页容器（缺 flip/page_target）")
			elif attr_scroll != null and attr_scroll.size.y > 0.0:
				var next_y: float = attr_scroll.call("page_target", 1, 0)
				var vbar: VScrollBar = attr_scroll.get_v_scroll_bar()
				var smax: float = 0.0 if vbar == null else float(vbar.max_value)
				if next_y <= 0.0 or next_y > smax + 0.5:
					fails += 1
					print("FAIL 翻页目标不在有效滚动范围内 ", next_y, " / ", smax)
			# 右栏换成了「人物介绍 + 天赋」，原来那块「江湖履历 / 行头」必须一点都不剩：
			# 履历里的铜钱/行囊/任务/图鉴在各自页面都有，行头只是把已穿的装备名再抄一遍。
			var intro_card := inv_ui.find_child("ProfileCard", true, false) as Control
			var talent_card := inv_ui.find_child("TalentCard", true, false) as Control
			if intro_card == null or talent_card == null:
				fails += 1
				print("FAIL 角色页右栏没建出人物介绍 / 天赋卡")
			else:
				var bio_text := inv_ui.find_child("ProfileBioText", true, false) as Label
				if bio_text == null or bio_text.text != PROFILE_SCRIPT.BIO:
					fails += 1
					print("FAIL 人物介绍里的小传没写上")
				elif bio_text.autowrap_mode == TextServer.AUTOWRAP_OFF:
					# 不折行的小传会把卡片 minimum 撑成整段文字宽，六维雷达会被挤窄
					fails += 1
					print("FAIL 小传没开自动折行")
				var fields := inv_ui.find_child("ProfileFields", true, false) as GridContainer
				if fields == null or fields.get_child_count() != PROFILE_SCRIPT.FIELDS.size() * 2:
					fails += 1
					print("FAIL 人物介绍的字段数不对 ", fields.get_child_count() if fields else -1)
				var talent_names: Array = []
				for lb in talent_card.find_children("*", "Label", true, false):
					talent_names.append((lb as Label).text)
				for t in PROFILE_SCRIPT.TALENTS:
					if not talent_names.has(String(t["name"])):
						fails += 1
						print("FAIL 天赋卡里缺 ", t["name"])
				var stale: Array = []
				for lb in inv_ui.find_children("*", "Label", true, false):
					var tx := (lb as Label).text
					if tx == "江湖履历" or tx == "行头":
						stale.append(tx)
				if not stale.is_empty():
					fails += 1
					print("FAIL 江湖履历 / 行头还有残留标签 ", stale)
			var panel_before: Vector2 = (inv_ui.find_child("Module", true, false) as Control).get_combined_minimum_size()
			if eq_btn != null:
				eq_btn.emit_signal("pressed")
			if not inv_ui._char_equip.visible or inv_ui._char_stats.visible:
				fails += 1
				print("FAIL 点装备栏没切到装备子视图")
			if top_bar != null and not top_bar.visible:
				fails += 1
				print("FAIL 切到装备栏后顶部分类栏消失了")
			var panel_after: Vector2 = (inv_ui.find_child("Module", true, false) as Control).get_combined_minimum_size()
			if panel_before != panel_after:
				fails += 1
				print("FAIL 切装备栏撑大了外框 ", panel_before, " -> ", panel_after)
			# 真穿脱：木剑进包→穿上（背包-1/槽位亮）→卸下（背包+1/槽位空）；配饰两格永远空
			inventory.add("wooden_sword", 1)
			inv_ui._refresh_equip()
			var weapon_cell: Dictionary = inv_ui._equip_cells[7]
			var acc_cell: Dictionary = inv_ui._equip_cells[10]
			var bag_before: int = inventory.count_of("wooden_sword")
			_on_wear_requested("equip", "wooden_sword")
			inv_ui._refresh_equip()
			if inventory.count_of("wooden_sword") != bag_before - 1 or equipment.item_at("weapon") != "wooden_sword":
				fails += 1
				print("FAIL 穿上木剑没从背包移到武器槽 ", equipment.item_at("weapon"))
			# 空槽现在填品类占位图（assets/icons_slots/*），所以"有没有纹理"不再能判断
			# 空/满 —— 要么没有纹理、要么是占位图才算空，真物品图标才叫穿上了。
			var weapon_tex: Texture2D = (weapon_cell["icon"] as TextureRect).texture
			if weapon_tex == null or _is_slot_placeholder(weapon_tex):
				fails += 1
				print("FAIL 武器槽穿上后没显示真实物品图标")
			# 空槽标识（先给头冠做）：头冠槽空着时显示品类图 + 悬停提示写槽位名；
			# 框外不再有文字标签，位置名只走 tooltip。
			var head_cell: Dictionary = inv_ui._equip_cells[0]
			var head_tex: Texture2D = (head_cell["icon"] as TextureRect).texture
			if head_tex == null or not _is_slot_placeholder(head_tex):
				fails += 1
				print("FAIL 头冠空槽没显示品类标识")
			var head_box := head_cell["panel"] as Button
			if head_box == null or head_box.tooltip_text != "头冠":
				fails += 1
				print("FAIL 头冠槽的悬停提示不对 ", head_box.tooltip_text if head_box else "<null>")
			if head_box != null and head_box.get_parent().get_child_count() != 1:
				fails += 1
				print("FAIL 槽位那一行里除了方框还有别的控件（位置文字没删干净）")
			# 装备栏顶部不再有穿戴反馈条（用户要求删掉），所以这里只校验真实状态：
			# 背包里那件已消失、槽位点亮。穿脱提示走面板外的全局 toast。
			var wear_ids: Array = []
			for wid in inv_ui._wearable_in_bag():
				wear_ids.append(String(wid))
			if wear_ids.has("wooden_sword"):
				fails += 1
				print("FAIL 穿上后木剑还留在行囊装备列表里")
			# 背包里同款多件（买多了/掉落）必须照样列出来：槽位只存 id，"穿着同 id"
			# 不能推成"背包里这件已经穿在身上"。旧实现用 has_equipped 排除，结果物品页
			# 有木剑×2、装备栏行囊却是空的（用户实测踩到）。
			inventory.add("wooden_sword", 2)
			inv_ui._refresh_equip()
			var extra_ids: Array = []
			for wid in inv_ui._wearable_in_bag():
				extra_ids.append(String(wid))
			if not extra_ids.has("wooden_sword"):
				fails += 1
				print("FAIL 背包里多出的木剑没列进行囊装备")
			# 装备槽：空槽照旧留引擎小气泡写槽位名（没别的东西可介绍）；穿着东西的槽
			# 改弹和行囊装备同一张介绍卡（用户 2026-11-27 定），所以 tooltip_text 要清空，
			# 两个鼠标信号都得接着，否则玩家悬停上去什么也看不到。
			var worn_btn := inv_ui._equip_cells[7]["panel"] as Button
			if worn_btn == null or not worn_btn.tooltip_text.is_empty():
				fails += 1
				print("FAIL 穿着的武器槽还挂着引擎悬停提示 ",
					worn_btn.tooltip_text if worn_btn else "<null>")
			if worn_btn != null and (worn_btn.mouse_entered.get_connections().is_empty()
					or worn_btn.mouse_exited.get_connections().is_empty()):
				fails += 1
				print("FAIL 装备槽没接悬停介绍")
			# 行囊装备格不挂引擎 tooltip_text（黑气泡和画风不搭），悬停改弹自绘介绍卡
			# （用户 2026-11-27 要求"行囊装备也加介绍"）：这里校验没退回引擎气泡、
			# 且每格都真的接上了 mouse_entered / mouse_exited，不然玩家悬停什么都看不到。
			for ch in inv_ui._wear_grid.get_children():
				if not (ch is Button):
					continue
				var wbtn := ch as Button
				if not wbtn.tooltip_text.is_empty():
					fails += 1
					print("FAIL 行囊装备格还挂着引擎悬停提示 ", wbtn.tooltip_text)
					break
				if wbtn.mouse_entered.get_connections().is_empty() \
					or wbtn.mouse_exited.get_connections().is_empty():
					fails += 1
					print("FAIL 行囊装备格没接悬停介绍 ", wbtn.name)
					break
			# 介绍卡文案：名字+品质+分类去向+主要数值+介绍正文，缺一项玩家就得点进确认层去猜
			var armor_tip: String = inv_ui._item_tip_text("blue_soft_armor")
			for must in ["青布软甲", "良品·上", "装备 · 衣甲", "→ 内甲", "气血上限 +45", "靛青"]:
				if not armor_tip.contains(String(must)):
					fails += 1
					print("FAIL 青布软甲悬停介绍缺 ", must, " → ", armor_tip)
			var pouch_tip: String = inv_ui._item_tip_text("pouch_space")
			for must in ["劣质储物袋", "良品·中", "→ 背包", "每类 +12 格"]:
				if not pouch_tip.contains(String(must)):
					fails += 1
					print("FAIL 储物袋悬停介绍缺 ", must, " → ", pouch_tip)
			# 介绍卡只该在鼠标停上去时出现：默认必须收着，且不吞鼠标（否则格子点不动）
			var htip := inv_ui.find_child("HoverTip", true, false) as Panel
			if htip == null:
				fails += 1
				print("FAIL 没建出悬停介绍卡 HoverTip")
			else:
				if htip.visible:
					fails += 1
					print("FAIL 悬停介绍卡默认就是可见的")
				if htip.mouse_filter != Control.MOUSE_FILTER_IGNORE:
					fails += 1
					print("FAIL 悬停介绍卡会吞鼠标 ", htip.mouse_filter)
			# 再穿一次同款：旧物先退回背包、再扣掉新物，背包数量应稳住不丢件
			var bag_extra: int = inventory.count_of("wooden_sword")
			_on_wear_requested("equip", "wooden_sword")
			inv_ui._refresh_equip()
			if inventory.count_of("wooden_sword") != bag_extra or equipment.item_at("weapon") != "wooden_sword":
				fails += 1
				print("FAIL 重复穿同款时数量没守恒 ", bag_extra, " -> ", inventory.count_of("wooden_sword"))
			inventory.remove("wooden_sword", bag_extra)
			_on_wear_requested("unequip", "weapon")
			inv_ui._refresh_equip()
			if inventory.count_of("wooden_sword") != bag_before or not equipment.item_at("weapon").is_empty():
				fails += 1
				print("FAIL 卸下木剑没退回背包")
			# 穿戴/卸下确认层：点行囊装备格只弹"是否穿戴「木剑」？"，取消后状态不变，
			# 点确认才真正穿上；点已穿槽位弹"是否卸下「木剑」？"。面板内不再有常驻提示，
			# 这个确认框就是玩家唯一能看到的穿戴提示，必须自己兜住。
			var confirm_layer := inv_ui.find_child("WearConfirm", true, false) as Control
			var confirm_text := inv_ui.find_child("WearConfirmText", true, false) as Label
			var confirm_yes := inv_ui.find_child("WearConfirmYes", true, false) as Button
			var confirm_no := inv_ui.find_child("WearConfirmNo", true, false) as Button
			if confirm_layer == null or confirm_text == null or confirm_yes == null or confirm_no == null:
				fails += 1
				print("FAIL 穿戴确认层没建出来（WearConfirm/Text/Yes/No）")
			else:
				if confirm_layer.visible:
					fails += 1
					print("FAIL 穿戴确认层默认就是可见的")
				var bag_btn := inv_ui.find_child("WearItem_wooden_sword", true, false) as Button
				if bag_btn == null:
					fails += 1
					print("FAIL 行囊装备列表里找不到木剑格（没法测确认层）")
				else:
					bag_btn.pressed.emit()
					if not confirm_layer.visible:
						fails += 1
						print("FAIL 点行囊装备没弹穿戴确认")
					elif not confirm_text.text.contains("是否穿戴「木剑」"):
						fails += 1
						print("FAIL 穿戴确认文案不对 ", confirm_text.text)
					if not equipment.item_at("weapon").is_empty():
						fails += 1
						print("FAIL 还没确认就直接穿上了")
					confirm_no.pressed.emit()
					if confirm_layer.visible or not equipment.item_at("weapon").is_empty():
						fails += 1
						print("FAIL 点取消后确认层没关或者仍然穿上了")
					# 第二次：这次点确认，必须真的穿上
					if is_instance_valid(bag_btn):
						bag_btn.pressed.emit()
					if confirm_layer.visible and equipment.item_at("weapon").is_empty():
						confirm_yes.pressed.emit()
					if equipment.item_at("weapon") != "wooden_sword":
						fails += 1
						print("FAIL 确认穿戴后没有真的穿上")
					# 卸下同样要先问一句
					(weapon_cell["panel"] as Button).pressed.emit()
					if not confirm_layer.visible or not confirm_text.text.contains("是否卸下「木剑」"):
						fails += 1
						print("FAIL 点已穿槽位没弹卸下确认 ", confirm_text.text)
					confirm_yes.pressed.emit()
					if not equipment.item_at("weapon").is_empty():
						fails += 1
						print("FAIL 确认卸下后槽位还穿着")
			# 配饰两格没有可穿道具（现成的挂件还都归项链/腰饰），空着就是空着，不能凭空出图标。
			var acc_tex: Texture2D = (acc_cell["icon"] as TextureRect).texture
			if acc_tex != null and not _is_slot_placeholder(acc_tex):
				fails += 1
				print("FAIL 配饰方框凭空出现了图标")
			# 框外文字删掉后，悬停提示是唯一能问出"这格是什么"的入口：戒指改名配饰后必须跟着变。
			var acc_box := acc_cell["panel"] as Button
			if acc_box == null or acc_box.tooltip_text != "配饰":
				fails += 1
				print("FAIL 配饰槽的悬停提示不是“配饰” ", acc_box.tooltip_text if acc_box else "<null>")
			# 秘宝槽：古铜镜 2026-11-27 用户定直接做成秘宝（良品·中不变），
			# 应能穿进 relic 槽，属性为免伤 3% / 状态抗性 5%；空槽不该有图标。
			var relic_cell: Dictionary = inv_ui._equip_cells[13]
			var relic_tex: Texture2D = (relic_cell["icon"] as TextureRect).texture
			if relic_tex != null and not _is_slot_placeholder(relic_tex):
				fails += 1
				print("FAIL 秘宝空槽凭空出现了物品图标")
			inventory.add("bronze_mirror", 1)
			_on_wear_requested("equip", "bronze_mirror")
			inv_ui._refresh_equip()
			if equipment.item_at("relic") != "bronze_mirror":
				fails += 1
				print("FAIL 古铜镜穿不进秘宝槽 ", equipment.item_at("relic"))
			if ItemMeta.category_of("bronze_mirror") != "equip" or ItemMeta.sub_of("bronze_mirror") != "relic":
				fails += 1
				print("FAIL 古铜镜没归到装备→秘宝 ",
					ItemMeta.category_of("bronze_mirror"), " / ", ItemMeta.sub_of("bronze_mirror"))
			var mirror_def: Dictionary = ItemDB.ITEMS.get("bronze_mirror", {})
			if mirror_def.has("identify_to"):
				fails += 1
				print("FAIL 古铜镜还留着待鉴定字段")
			if not ITEM_STATS.value("bronze_mirror", "identify_stats", {}).is_empty():
				fails += 1
				print("FAIL 古铜镜还留着待鉴定数值")
			if ITEM_STATS.value("bronze_mirror", "reduce", 0) != 3 \
				or ITEM_STATS.value("bronze_mirror", "resist", 0) != 5:
				fails += 1
				print("FAIL 古铜镜护身属性不对 ", ITEM_STATS.of("bronze_mirror"))
			var mrows: Array = ITEM_STATS.display_rows("bronze_mirror")
			if mrows.size() != 2 or String(mrows[0]["value"]) != "+3%" \
				or String(mrows[1]["value"]) != "+5%":
				fails += 1
				print("FAIL 古铜镜详情卡属性行不对 ", mrows)
			_on_wear_requested("unequip", "relic")
			inv_ui._refresh_equip()
			if not equipment.item_at("relic").is_empty() or inventory.count_of("bronze_mirror") < 1:
				fails += 1
				print("FAIL 卸下秘宝没退回背包")
			inventory.remove("bronze_mirror", inventory.count_of("bronze_mirror"))
			# 品质边框：穿上的装备按物品品质上色（不再一律描金），行囊里的可穿装备同样按品质上色。
			# 凡品不染品质色，用"比空槽亮一档的棕"区分空/满 —— 三条规则各断言一次。
			# 2026-11-26 用户把木剑降成凡品，所以"槽位按品质上色"改用柴刀（良品·下）验；
			# 木剑自己由下面那条草鞋断言代表"凡品穿着不染色"的规则。
			var prev_weapon: String = equipment.item_at("weapon")
			if not prev_weapon.is_empty():
				equipment.unequip("weapon")
				inventory.add(prev_weapon, 1)
			inventory.add("woodcutter_knife", 1)
			inventory.remove("woodcutter_knife", 1)
			equipment.equip("woodcutter_knife")
			var had_dagger := inventory.count_of("dagger")
			if had_dagger == 0:
				inventory.add("dagger", 1)
			inv_ui._refresh_equip()
			var wsb := (weapon_cell["panel"] as Button).get_theme_stylebox("normal") as StyleBoxFlat
			if wsb == null or wsb.border_color != QualityDB.color_of("woodcutter_knife"):
				fails += 1
				print("FAIL 武器槽没按品质上边框色 ", wsb.border_color if wsb else "<null>")
			var dagger_btn := inv_ui.find_child("WearItem_dagger", true, false) as Button
			if dagger_btn == null:
				fails += 1
				print("FAIL 行囊里找不到匕首格，品质边框无从验证")
			else:
				var dsb := dagger_btn.get_theme_stylebox("normal") as StyleBoxFlat
				if dsb == null or dsb.border_color != QualityDB.color_of("dagger"):
					fails += 1
					print("FAIL 行囊装备格没按品质上边框色 ", dsb.border_color if dsb else "<null>")
			# 凡品（草鞋）：穿着时用 WORN_PLAIN_BORDER，和空槽的暗棕区分开，又不冒充品质色。
			var prev_shoes: String = equipment.item_at("shoes")
			if not prev_shoes.is_empty():
				equipment.unequip("shoes")
				inventory.add(prev_shoes, 1)
			inventory.add("straw_shoes", 1)
			inventory.remove("straw_shoes", 1)
			equipment.equip("straw_shoes")
			inv_ui._refresh_equip()
			var ssb := (inv_ui._equip_cells[6]["panel"] as Button).get_theme_stylebox("normal") as StyleBoxFlat
			if ssb == null or ssb.border_color != inv_ui.WORN_PLAIN_BORDER:
				fails += 1
				print("FAIL 凡品装备穿着时没用浅棕边框 ", ssb.border_color if ssb else "<null>")
			# 还原，别影响后面的展示/存档自检
			equipment.unequip("shoes")
			inventory.add("straw_shoes", 1)
			if not prev_shoes.is_empty():
				inventory.remove(prev_shoes, 1)
				equipment.equip(prev_shoes)
			equipment.unequip("weapon")
			inventory.add("woodcutter_knife", 1)
			if not prev_weapon.is_empty():
				inventory.remove(prev_weapon, 1)
				equipment.equip(prev_weapon)
			if had_dagger == 0:
				inventory.remove("dagger", 1)
			inv_ui._refresh_equip()
			var wb: Control = weapon_cell["panel"] as Control
			if wb == null or not (wb is Button) or wb.custom_minimum_size.x != wb.custom_minimum_size.y:
				fails += 1
				print("FAIL 装备格不是方形按钮")
			# 角色页立绘：必须是独立半身像（BustPic），不能再用行走表那一帧凑。
			# 素材缺失时 _bust_texture 会退回对话头像，所以这里只断言"有图且不是行走表"。
			var bust: TextureRect = inv_ui.find_child("BustPic", true, false) as TextureRect
			if bust == null or bust.texture == null:
				fails += 1
				print("FAIL 角色页立绘没接上（BustPic 缺失或纹理为空）")
			elif bust.texture.get_width() == bust.texture.get_height():
				# 行走帧是 64×64 正方形，立绘不该是正方形
				fails += 1
				print("FAIL 角色页立绘还在用行走帧（正方形贴图）")
			# 过滤方式必须跟素材类型对上：绘制图走 LINEAR（平滑缩小），像素图走 NEAREST。
			# 以后把 768×1024 的厚涂立绘丢进 assets/portraits/hero_bust.png，
			# 如果忘了切过滤，缩到 156px 宽会满屏锯齿 —— 这条会直接报出来。
			elif inv_ui._is_painted_bust(bust.texture) and \
				bust.texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR:
				fails += 1
				print("FAIL 绘制素材立绘没用平滑过滤（锯齿）")
			# 姓名便签挂在方框**外侧右上方**（2026-11-26 用户第二次校准）。
			# 注意 headless 下容器不走布局（box/card 的 global 都是容器原点、尺寸是最小值），
			# 所以只能验"规则"：① 整张纸片在立绘盒右侧之外；② 在上半区（贴着框顶，不许掉到下面）。
			# 至于"紧靠边框线 2px、不高出框顶"，靠 render/角色页_便签右上方.png 目检。
			# 也不能变回"立绘下面单独一行"—— 那一行会吃掉约 20px，立绘又得缩小。
			var nm_tag := inv_ui.find_child("NameTag", true, false) as Control
			var bust_box := inv_ui.find_child("BustBox", true, false) as Control
			if nm_tag == null or bust_box == null:
				fails += 1
				print("FAIL 立绘方框外的姓名便签没建出来")
			else:
				# 左沿必须在立绘盒右沿之外（在框里就会压住人物肩膀）
				if nm_tag.position.x < bust_box.size.x - 0.5:
					fails += 1
					print("FAIL 姓名便签没挪到方框右侧外 tag=", nm_tag.position, " size=", nm_tag.size,
						" box=", bust_box.size)
				# 必须靠上（贴框顶），不能掉到下半区
				if nm_tag.position.y > bust_box.size.y * 0.5:
					fails += 1
					print("FAIL 姓名便签没贴方框上沿 tag=", nm_tag.position, " box=", bust_box.size)
				# 便签是"立绘 / 像素小人"的开关：鼠标必须能命中它（IGNORE 就点不到）
				if nm_tag.mouse_filter != Control.MOUSE_FILTER_STOP:
					fails += 1
					print("FAIL 姓名便签点不到，切立绘的交互就没了")
				# 切一次 → 换成行走图裁出来的像素小人（AtlasTexture、短边远小于 256、必须 NEAREST）
				# 再切一次 → 必须切回厚涂立绘，否则这个开关就是单向的
				var pic_probe := inv_ui.find_child("BustPic", true, false) as TextureRect
				if pic_probe == null or pic_probe.texture == null:
					fails += 1
					print("FAIL 立绘 TextureRect 没建出来")
				else:
					var thick_w := pic_probe.texture.get_width()
					inv_ui._toggle_bust()
					var px_tex := pic_probe.texture
					if px_tex == null or mini(px_tex.get_width(), px_tex.get_height()) >= 256:
						fails += 1
						print("FAIL 点便签后没切到像素小人")
					else:
						if not (px_tex is AtlasTexture):
							fails += 1
							print("FAIL 像素小人不是从行走图裁出来的")
						if pic_probe.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
							fails += 1
							print("FAIL 像素小人没用 NEAREST（整数倍放大后色块会糊）")
					# 地台（PixelStage）：**默认台高 0 = 不加台子**（用户 2026-11-26 看完
					# 四版对比后定的），所以小人模式下它也必须藏起来；`--bust-h=26` 开了才显示。
					# 这里守的是"跟台高联动"，不是"必须可见" —— 两种状态都要自洽。
					# 唯一硬要求：不吃鼠标。它铺满整个立绘盒，设成 STOP 会把便签点击挡掉。
					var stage_probe := inv_ui.find_child("PixelStage", true, false) as Control
					if stage_probe == null:
						fails += 1
						print("FAIL 地台节点没建出来（以后想开台子还得用它）")
					else:
						if stage_probe.mouse_filter != Control.MOUSE_FILTER_IGNORE:
							fails += 1
							print("FAIL 地台会挡鼠标，便签就点不到了")
						if inv_ui._stage_h <= 0.5 and stage_probe.visible:
							fails += 1
							print("FAIL 台高 0（不加台子）时地台还在显示")
						if inv_ui._stage_h > 0.5 and not stage_probe.visible:
							fails += 1
							print("FAIL 开了台高之后地台没显示")
					inv_ui._toggle_bust()
					if pic_probe.texture == null or pic_probe.texture.get_width() != thick_w:
						fails += 1
						print("FAIL 再点一次没切回厚涂立绘（开关变单向就废了）")
					# 切回厚涂后地台必须收起来 —— 厚涂立绘本身塞满整框，底下再来个台子很怪
					if stage_probe != null and stage_probe.visible:
						fails += 1
						print("FAIL 切回厚涂立绘后地台还留着")
			if inv_ui._attr_rows.is_empty() or not (inv_ui._attr_rows[0]["add"] is Button):
				fails += 1
				print("FAIL 六维属性雷达图标签不是按钮")
			# 雷达图加点链路：点第一个标签按钮 → 属性 +1、标签数值同步、雷达存在
			var radar_probe: Control = inv_ui.find_child("StatRadar", true, false) as Control
			if radar_probe == null:
				fails += 1
				print("FAIL 六维雷达图没建出来")
			else:
				var first_id := String(inv_ui._attr_rows[0]["id"])
				var before_val: int = attributes.value(first_id)
				var before_pts: int = attributes.points
				var first_btn: Button = inv_ui._attr_rows[0]["add"] as Button
				first_btn.pressed.emit()
				if attributes.value(first_id) != before_val + 1 or attributes.points != before_pts - 1:
					fails += 1
					print("FAIL 点雷达标签没加上点")
				elif String(inv_ui._attr_rows[0]["value"].text) != str(before_val + 1):
					fails += 1
					print("FAIL 雷达标签数值没跟着刷新")
				# 还原，别影响后面的存档/展示自检
				attributes.values[first_id] = before_val
				attributes.points = before_pts
				attributes.changed.emit()
				# 点数花光后「+」必须消失（用户截图：明明"可分配 0 点"旁边还挂着六个加号）。
				# 只把按钮 disabled 是不够的，加号是独立 Label，得跟着藏。
				attributes.points = 0
				attributes.changed.emit()
				var plus_left := 0
				for e2 in inv_ui._attr_rows:
					var pl = e2.get("plus")
					if pl == null or bool(pl.get("visible")):
						plus_left += 1
				if plus_left != 0:
					fails += 1
					print("FAIL 点数用完后加号没消失 x%d" % plus_left)
				for e2 in inv_ui._attr_rows:
					if not (e2["add"] as Button).disabled:
						fails += 1
						print("FAIL 点数用完后加点按钮没禁用")
						break
				# 单维到上限但还有点：只该藏这一维的加号，别把别的维一起藏了
				attributes.points = 2
				attributes.values[first_id] = ATTRIBUTES_SCRIPT.MAX_VALUE
				attributes.changed.emit()
				var p_first: Label = inv_ui._attr_rows[0]["plus"] as Label
				if p_first.visible:
					fails += 1
					print("FAIL 单维到上限后该维加号没消失")
				attributes.values[first_id] = before_val
				attributes.points = before_pts
				attributes.changed.emit()
			# 草鞋：穿上才加速、卸下恢复（真穿脱的核心效果判定）
			inventory.add("straw_shoes", 1)
			var step_base: float = STEP
			_on_wear_requested("equip", "straw_shoes")
			if not is_equal_approx(step_time, STEP * _walk_speed_mult()):
				fails += 1
				print("FAIL 穿上草鞋没加速 ", step_time)
			_on_wear_requested("unequip", "shoes")
			if not is_equal_approx(step_time, step_base):
				fails += 1
				print("FAIL 卸下草鞋没恢复步速 ", step_time)
			inventory.remove("straw_shoes", 1)
			inv_ui._on_equip_back()
			if inv_ui._char_equip.visible or not inv_ui._char_stats.visible:
				fails += 1
				print("FAIL 返回按钮没回到属性视图")
			inventory.remove("wooden_sword", 1)
			# 自动整理：卖掉中间那件，后面的物品要往前压实（用户："物品的排放要自动整理好"）
			var inv_backup: Array = inventory.slots.duplicate(true)
			inventory.clear()
			inventory.add("stone_piece", 3)
			inventory.add("herb", 2)
			inventory.add("dry_ration", 1)
			inventory.remove("herb", 2)     # 第 1 格空出，第 2 格应补上来
			# 背包按分类分区：石头在材料区首格、干粮在消耗品区首格，
			# 各自区间内压实，不跨分类搬动（2026-11-26 分类格子改造）。
			var consum0 := inventory.cat_range("consum").x
			var material0 := inventory.cat_range("material").x
			var packed_ok := inventory.used_slots() == 2
			if inventory.slots[consum0].is_empty() or String(inventory.slots[consum0]["id"]) != "dry_ration":
				packed_ok = false
			if inventory.slots[material0].is_empty() or String(inventory.slots[material0]["id"]) != "stone_piece":
				packed_ok = false
			if not inventory.slots[consum0 + 1].is_empty() or not inventory.slots[material0 + 1].is_empty():
				packed_ok = false
			if not packed_ok:
				fails += 1
				print("FAIL 卖掉中间物品后背包没自动压实 ", inventory.slots.slice(consum0, consum0 + 3))
			# 压实后选中项按 id 跟着物品走：故意让它记着整理前的旧下标，
			# 刷新时应该自己找回本分类首格，而不是把详情停在空格或别的物品上
			inv_ui._selected = consum0 + 1
			inv_ui._selected_id = "dry_ration"
			inv_ui._refresh()
			if inv_ui._selected != consum0 or String(inv_ui._d_name.text) != ItemDB.display_name("dry_ration"):
				fails += 1
				print("FAIL 自动整理后选中项没跟着物品走 sel=", inv_ui._selected, " 名=", inv_ui._d_name.text)
			inv_ui._selected = -1
			inv_ui._selected_id = ""
			inventory.slots = inv_backup
			inventory.changed.emit()
	print("SELFTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


# ---------------- 坐标换算 ----------------
func iso_x(gx: float, gy: float) -> float:
	return (gx - gy) * HW


func iso_y(gx: float, gy: float) -> float:
	return (gx + gy) * HH


func tile_center(tx: int, ty: int) -> Vector2:
	return Vector2(iso_x(tx, ty), iso_y(tx, ty))


func screen_to_tile(p: Vector2) -> Vector2i:
	var gx := (p.x / HW + p.y / HH) / 2.0
	var gy := (p.y / HH - p.x / HW) / 2.0
	return Vector2i(int(floor(gx)), int(floor(gy)))


# ---------------- 碰撞 ----------------
## 不可走格 = 地表字符(t/r/v) ∪ 场景 SCENES ∪ 物件 footprint。
## 同时把"这格被谁挡住"记进 blocked_src（--dump-blocked / --blocked 用）。
func _build_blocked() -> void:
	blocked.clear()
	blocked_src.clear()
	for y in MAPH:
		var row: Array = []
		var line: String = ROWS[y]
		for x in MAPW:
			var ch := line.substr(x, 1)
			var solid := "trv".contains(ch)
			row.append(solid)
			if solid:
				blocked_src[Vector2i(x, y)] = "地表'" + ch + "'"
		blocked.append(row)
	for s in SCENES:
		var sx: int = s["x"]
		var sy: int = s["y"]
		if s["kind"] == "depth":
			for yy in s["h"]:
				for xx in s["w"]:
					blocked[sy + yy][sx + xx] = true
					blocked_src[Vector2i(sx + xx, sy + yy)] = "场景depth"
		else:
			var spec: String = s["blocked"]
			if spec == "":
				continue
			for part in spec.split(";", false):
				var n: PackedStringArray = part.split(",")
				if n.size() < 4:
					continue
				var bx := int(n[0])
				var by := int(n[1])
				var bw := int(n[2])
				var bh := int(n[3])
				for yy2 in bh:
					for xx2 in bw:
						var tx := sx + bx + xx2
						var ty := sy + by + yy2
						if tx >= 0 and ty >= 0 and tx < MAPW and ty < MAPH:
							blocked[ty][tx] = true
							blocked_src[Vector2i(tx, ty)] = "场景" + str(s.get("name", s["kind"]))
	# 独立物件占格（footprint = 锚点格向北/西扩展 fw×fh）
	for p in PROPS:
		if not p.get("block", true):
			continue
		# ★ 与 _build_entities 用同一条"存在性"规则：布局里没出现的名字 = 不存在，
		#   既不画出来，也不能挡路。否则会留下一堆"看不见的墙"（v2 里旧镇的老民居/池塘
		#   就是这样在空地上挡出了 9~11 格不可走）。
		if not _prop_exists(p):
			continue
		var fw: int = p.get("fw", 1)
		var fh: int = p.get("fh", 1)
		# openCells（footprint 相对坐标）里的格子不挡路：廊下、门洞这类"能站人"的地方；
		# blockCells 是例外——同样是廊下地面，但地面上摆着货架/柜台，仍然要挡
		var open: Dictionary = _open_cells_set(p)
		var solid: Dictionary = _cell_set(p, "blockCells")
		for yy in fh:
			for xx in fw:
				var rel := Vector2i(xx, yy)
				if open.has(rel) and not solid.has(rel):
					continue
				var ptx: int = int(p["x"]) - fw + 1 + xx
				var pty: int = int(p["y"]) - fh + 1 + yy
				if ptx >= 0 and pty >= 0 and ptx < MAPW and pty < MAPH:
					blocked[pty][ptx] = true
					blocked_src[Vector2i(ptx, pty)] = "物件" + str(p.get("name", "?")) \
						+ ("（家具）" if solid.has(rel) else "")


## 物件上形如 [[i,j], ...] 的相对格数组 → {Vector2i(i,j): true}。
## i 从 footprint 西北角往东、j 往南，和 iso_prop.gd 的换算是同一套。
func _cell_set(p: Dictionary, key: String) -> Dictionary:
	var out := {}
	for c in p.get(key, []):
		out[Vector2i(int(c[0]), int(c[1]))] = true
	return out


## openCells → 廊下这类"能站人/不算挡视线"的地面格
func _open_cells_set(p: Dictionary) -> Dictionary:
	return _cell_set(p, "openCells")


## 离某格最近的可走格：从中心一圈圈向外找（读档纠偏、防止和 NPC 叠在同一格）
func _nearest_walkable(c: Vector2i, max_r: int = 4) -> Vector2i:
	if walkable(c.x, c.y):
		return c
	for r in range(1, max_r + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue          # 只看这一圈的边框
				var t := c + Vector2i(dx, dy)
				if walkable(t.x, t.y):
					return t
	return c


func walkable(tx: int, ty: int) -> bool:
	if tx < 0 or ty < 0 or tx >= MAPW or ty >= MAPH:
		return false
	return not blocked[ty][tx]


# ---------------- 地表 ----------------
# 地面瓦片图集（assets/tiles_ground.png，由 tools/gen_tileset.js 生成，8 列 × 3 行）
#   row0 草×6 / 旧石板×2 · row1 旧土路×2 / 菜畦×2 · row2 沙土路×2 / 石板路×2
# 字符：g 草 · m 旧石板 · p 旧土路 · v 菜畦 · s 沙土路(新) · l 石板路(新)
const GRASS_TILES := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)]
const STONE_TILES := [Vector2i(6, 0), Vector2i(7, 0)]
const DIRT_TILES := [Vector2i(0, 1), Vector2i(1, 1)]
const FIELD_TILES := [Vector2i(2, 1), Vector2i(3, 1)]
# 新增（参考 AI 村落参考图）：浅米黄泥土路 / 浅灰大石板路
const SAND_TILES := [Vector2i(0, 2), Vector2i(1, 2)]
const SLAB_TILES := [Vector2i(2, 2), Vector2i(3, 2)]
# 带小草的草地：复用普通草地底色，叠加像素小草丛（稀疏/茂密两变体，位于 row1 空位）
const TUFT_TILES := [Vector2i(4, 1), Vector2i(5, 1)]
# 用户自制的草地瓦片（7 变体，row3 col0..6）——独立字符 n，不覆盖原草地
# 新布局：col0/2/4/6 纯色草(86,142,61 平涂无描边)，col1/3/5 山字草(零星深绿细线+浅色点花)。
# 7 格全是完整菱形（旧版那块凹形拼接瓦已移除），所以随机池纳入全部 7 格；
# 导出只记字符 n、变体丢失，游戏侧按 hash 随机重选，铺开就是"大片纯色 + 零星带草"的自然分布。
const NEWGRASS_TILES := [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3)]
# 黄砖路（4 变体，图集 row4 col0..1 / row5 col0..1）——独立字符 c，原青灰碎石路已被替换。
# 素材来自 render/黄砖4格_封缝_图集.png（豆包大图中间 2×2，已封缝）。
const GRAVEL_TILES := [Vector2i(0, 4), Vector2i(1, 4), Vector2i(0, 5), Vector2i(1, 5)]
# 试验：AI 米黄石砖单格（图集 row4 col4），独立字符 y，只用于看效果
const YELLOW_TEST_TILES := [Vector2i(4, 4)]


func _build_ground() -> void:
	# 台地侧面（土层、分层线、草皮垂边）保留程序化绘制，垫在瓦片下方
	plateau_layer = Layer.new()
	plateau_layer.name = "Plateau"
	plateau_layer.host = self
	plateau_layer.method = "_draw_plateau"
	plateau_layer.z_index = -30
	add_child(plateau_layer)

	# 顶面瓦片：真正的 TileMapLayer（等距 DIAMOND_DOWN 布局）
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = Vector2i(TW, TH)
	var src := TileSetAtlasSource.new()
	src.texture = load("res://assets/tiles_ground.png")
	src.texture_region_size = Vector2i(TW, TH)
	for t in GRASS_TILES + STONE_TILES + DIRT_TILES + FIELD_TILES + SAND_TILES + SLAB_TILES + TUFT_TILES + NEWGRASS_TILES + GRAVEL_TILES + YELLOW_TEST_TILES:
		src.create_tile(t)
	ts.add_source(src, 0)

	ground_layer = TileMapLayer.new()
	ground_layer.name = "GroundTiles"
	ground_layer.tile_set = ts
	# Godot 等距 tile 的 map 原点在图集中心，偏移半个瓦片使其与 iso_x/iso_y 对齐
	ground_layer.position = Vector2(-HW, -HH)
	ground_layer.z_index = -20
	# ★gentle 噪波色斑：世界坐标连续的深浅色斑，只替换草地精确底色，
	#   手绘瓦片的小草/花保留并做一点点亮度融合。路面/树/房子不受影响。
	#   可用 -- --nograssnoise 关闭（对照用）。
	if not OS.get_cmdline_user_args().has("--nograssnoise"):
		var sh := ShaderMaterial.new()
		sh.shader = load("res://grass_noise.gdshader")
		ground_layer.material = sh
	add_child(ground_layer)
	_fill_ground_tiles()


func _pick_tile(list: Array, x: int, y: int, seed: int) -> Vector2i:
	return list[int(_hash(x, y, seed) * float(list.size())) % list.size()]


func _fill_ground_tiles() -> void:
	for y in MAPH:
		for x in MAPW:
			var ch: String = ROWS[y].substr(x, 1)
			var atlas: Vector2i
			match ch:
				"m":
					atlas = _pick_tile(STONE_TILES, x, y, 3)
				"p":
					atlas = _pick_tile(DIRT_TILES, x, y, 5)
				"v":
					atlas = _pick_tile(FIELD_TILES, x, y, 9)
				"s":
					# 新增：沙土路（浅米黄泥土路）
					atlas = _pick_tile(SAND_TILES, x, y, 13)
				"l":
					# 新增：石板路（浅灰大石板）
					atlas = _pick_tile(SLAB_TILES, x, y, 17)
				"w":
					# 新增：带小草的草地
					atlas = _pick_tile(TUFT_TILES, x, y, 21)
				"n":
					# 用户提供的草地瓦片（7 变体）
					atlas = _pick_tile(NEWGRASS_TILES, x, y, 25)
				"c":
					# 黄砖路（4 变体）
					atlas = _pick_tile(GRAVEL_TILES, x, y, 29)
				"y":
					# 试验：AI 米黄石砖单格
					atlas = _pick_tile(YELLOW_TEST_TILES, x, y, 31)
				_:
					# 草地（含树 t / 石 r 的格子：树下仍是草皮）
					atlas = _pick_tile(GRASS_TILES, x, y, 7)
			ground_layer.set_cell(Vector2i(x, y), 0, atlas)


func _draw_ground(ci: CanvasItem) -> void:
	# 兼容旧调用点：现在只有台地侧面（瓦片由 TileMapLayer 负责）
	_draw_plateau(ci)


## 台地侧面（地图悬浮感）
const PLATEAU_DEEP := 86.0   # 台地土层侧面深度（取景与绘制共用）


func _draw_plateau(ci: CanvasItem) -> void:
	var deep := PLATEAU_DEEP
	# 边界取地图菱形的真实角点：西角西顶点 / 南角南底尖(+HH 才与瓦片外轮廓重合) / 东角东顶点
	var a := Vector2(iso_x(0, MAPH - 1) - HW, iso_y(0, MAPH - 1))
	var b := Vector2(iso_x(MAPW - 1, MAPH - 1), iso_y(MAPW - 1, MAPH - 1) + HH)
	var e := Vector2(iso_x(MAPW - 1, 0) + HW, iso_y(MAPW - 1, 0))
	# 左（西南）侧面：背光暗
	ci.draw_colored_polygon(PackedVector2Array([a, b, b + Vector2(0, deep), a + Vector2(0, deep)]),
		Color("4a3c28"))
	# 右（东南）侧面：受光亮
	ci.draw_colored_polygon(PackedVector2Array([b, e, e + Vector2(0, deep), b + Vector2(0, deep)]),
		Color("6b5638"))
	# 土层分层线
	for i in range(1, 5):
		var yoff := deep * float(i) / 5.0
		ci.draw_line(a + Vector2(0, yoff), b + Vector2(0, yoff), Color(0, 0, 0, 0.16), 1.0)
		ci.draw_line(b + Vector2(0, yoff), e + Vector2(0, yoff), Color(0, 0, 0, 0.12), 1.0)
	# 草皮包边：草色从顶面垂下包住侧面顶部（替代旧的深色描边线，避免边缘发黑）
	var grass := 6.0
	ci.draw_colored_polygon(PackedVector2Array([a, b, b + Vector2(0, grass), a + Vector2(0, grass)]),
		Color("4c672d"))
	ci.draw_colored_polygon(PackedVector2Array([b, e, e + Vector2(0, grass), b + Vector2(0, grass)]),
		Color("587a37"))


func _tile_color(ch: String, x: int, y: int) -> Color:
	var n := _hash(x, y, 7) * 0.06 - 0.03
	match ch:
		"m":
			return Color(0.545 + n, 0.545 + n, 0.510 + n)
		"p":
			return Color(0.545 + n, 0.445 + n, 0.310 + n)
		"v":
			return Color(0.345 + n, 0.255 + n, 0.180 + n)
		"s":
			# 沙土路：浅米黄（对应图集 #d8bf92）
			return Color(0.847 + n, 0.749 + n, 0.573 + n)
		"l":
			# 石板路：浅灰（对应图集 #b0aca0）
			return Color(0.690 + n, 0.675 + n, 0.627 + n)
		"w":
			# 带小草的草地：底色同普通草，略提亮一点表草叶（程序化回退路径用）
			return Color(0.400 + n, 0.530 + n, 0.300 + n)
		_:
			return Color(0.360 + n, 0.490 + n, 0.275 + n)


func _draw_tile(ci: CanvasItem, x: int, y: int) -> void:
	var ch: String = ROWS[y].substr(x, 1)
	var c := tile_center(x, y)
	var base := _tile_color(ch, x, y)
	var pts := PackedVector2Array([
		c + Vector2(0, -HH), c + Vector2(HW, 0), c + Vector2(0, HH), c + Vector2(-HW, 0)
	])
	ci.draw_colored_polygon(pts, base)
	if ch == "m":
		# 石板缝
		ci.draw_line(c + Vector2(-HW * 0.5, -HH * 0.5), c + Vector2(HW * 0.1, HH * 0.1),
			base.darkened(0.18), 1.0)
	elif ch == "v":
		# 菜畦：三行菜苗
		for i in range(-1, 2):
			ci.draw_rect(Rect2(c + Vector2(-10 + i * 2, i * 4 - 2), Vector2(20, 2)),
				Color("4e7a33").darkened(_hash(x, y, i + 3) * 0.25))
	elif ch == "t" or ch == "r":
		pass
	else:
		# 草地噪点
		for i in 3:
			var ox := (_hash(x, y, i) - 0.5) * (HW * 1.2)
			var oy := (_hash(x, y, i + 11) - 0.5) * (HH * 1.2)
			var p := c + Vector2(ox, oy)
			var col := base.lightened(0.10) if i % 2 == 0 else base.darkened(0.10)
			ci.draw_rect(Rect2(p, Vector2(2, 2)), col)


func _hash(x: int, y: int, s: int) -> float:
	var h := (x * 374761393 + y * 668265263 + s * 144665) & 0x7fffffff
	h = (h ^ (h >> 13)) * 1274126177 & 0x7fffffff
	return float(h % 1000) / 1000.0


# ---------------- 实体层 ----------------
func _build_entities() -> void:
	entity_layer = Node2D.new()
	entity_layer.name = "Entities"
	entity_layer.y_sort_enabled = true
	add_child(entity_layer)

	for s in SCENES:
		s["tex"] = load(s["src"])

	# 树、石（地图点景，也走深度排序）
	for y in MAPH:
		for x in MAPW:
			var ch: String = ROWS[y].substr(x, 1)
			if ch != "t" and ch != "r":
				continue
			var node := Layer.new()
			node.host = self
			node.method = "_draw_tree" if ch == "t" else "_draw_rock"
			node.position = tile_center(x, y)
			node.set_meta("seed", x * 31 + y * 17)
			entity_layer.add_child(node)

	# 房屋（SCENES.depth）：统一走 IsoProp，数据里的 w/h 归一成 fw/fh
	for s in SCENES:
		if s["kind"] != "depth":
			continue
		var d: Dictionary = s.duplicate()
		d["fw"] = int(s["w"])
		d["fh"] = int(s["h"])
		d["fade"] = true
		d["fadeAlpha"] = 0.34
		_spawn_prop(d, int(s["x"]) + int(s["w"]) - 1, int(s["y"]) + int(s["h"]) - 1)

	# 独立物件：底边对齐基准线，按锚点格（footprint 最南格）做深度排序
	for p in PROPS:
		# 已加载 layout 时，只实例化布局里出现过的名字。
		# 这样在编辑器里删掉的物件（名字从 layout 消失）不会因为内置表里还有模板而复活。
		if not _prop_exists(p):
			continue
		# 合体预制体模式下，已并入其它物件的部件（如民居屋顶）不再单独实例化
		if use_prefabs and p.get("merged", false):
			continue
		_spawn_prop(p, int(p["x"]), int(p["y"]))


## 实例化一个独立物件到实体层（数据驱动 → 节点）
func _spawn_prop(d: Dictionary, ax: int, ay: int) -> void:
	var node: IsoProp
	var pname := str(d.get("name", ""))
	if use_prefabs and PREFABS.has(pname):
		node = PREFABS[pname].instantiate()
		print("[prefab] %s → 实例化场景" % pname)
	else:
		node = IsoProp.new()
	node.name = "%s_%d_%d" % [d.get("name", "prop"), ax, ay]
	node.position = tile_center(ax, ay)
	node.setup(d, Vector2i(ax, ay))
	entity_layer.add_child(node)
	props.append(node)


func _draw_tree(ci: CanvasItem) -> void:
	var seed: int = ci.get_meta("seed", 0)
	var sway := (_hash(seed, 3, 1) - 0.5) * 3.0
	# 影子
	ci.draw_colored_polygon(_ellipse(Vector2(0, 0), 11, 5), Color(0, 0, 0, 0.18))
	# 树干
	ci.draw_rect(Rect2(Vector2(-2, -18), Vector2(4, 18)), Color("5a4227"))
	# 树冠三层
	var blobs := [
		[Vector2(0, -34), 15.0, Color("2f4a24")],
		[Vector2(-6 + sway, -40), 12.0, Color("3a5a2b")],
		[Vector2(6 + sway, -42), 12.0, Color("446830")],
		[Vector2(0 + sway, -48), 10.0, Color("527a37")]
	]
	for b in blobs:
		ci.draw_colored_polygon(_ellipse(b[0], b[1], b[1] * 0.78), b[2])


func _draw_rock(ci: CanvasItem) -> void:
	ci.draw_colored_polygon(_ellipse(Vector2(0, 0), 10, 4), Color(0, 0, 0, 0.18))
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(-9, 0), Vector2(-6, -7), Vector2(0, -10), Vector2(7, -6), Vector2(9, 0)
	]), Color("7b7b74"))
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(-6, -7), Vector2(0, -10), Vector2(7, -6), Vector2(0, -4)
	]), Color("9a9a90"))


func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 12:
		var a := TAU * float(i) / 12.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


# ---------------- 角色 ----------------
## 把 384×832 的动作表按行切成 AtlasTexture。整张表只当一张贴图加载一次，
## 每帧只是换 region，不产生新的纹理数据。
func _slice_player_frames() -> void:
	var sheet: Texture2D = load(PLAYER_SHEET)
	if sheet == null:
		push_error("主角动作表读不到：" + PLAYER_SHEET)
		return
	for dir_name in PLAYER_ROWS:
		var arr: Array = []
		var idle_arr: Array = []
		for i in PLAYER_FRAMES:
			var at := AtlasTexture.new()
			at.atlas = sheet
			at.region = Rect2(
				i * PLAYER_FRAME,
				int(PLAYER_ROWS[dir_name]) * PLAYER_FRAME,
				PLAYER_FRAME, PLAYER_FRAME
			)
			arr.append(at)
			var idle_at := AtlasTexture.new()
			idle_at.atlas = sheet
			idle_at.region = Rect2(
				i * PLAYER_FRAME,
				int(PLAYER_IDLE_ROWS[dir_name]) * PLAYER_FRAME,
				PLAYER_FRAME, PLAYER_FRAME
			)
			idle_arr.append(idle_at)
		player_frames[dir_name] = arr
		player_idle_frames[dir_name] = idle_arr


## 换帧（只改 region，不换节点）。idle=true 取待机那一行，否则行走。
func _set_player_frame(idx: int, idle: bool = false) -> void:
	var pool: Dictionary = player_idle_frames if idle else player_frames
	var arr: Array = pool.get(player_facing, [])
	if arr.is_empty():
		return
	player_sprite.texture = arr[clampi(idx, 0, arr.size() - 1)]
	player_sprite.flip_h = player_flip


## 从这一格的移动方向定朝向。素材只有三套（正面 / 侧面 / 背面），所以按「格坐标的
## y 轴当上下、x 轴当左右」来分配：W(0,-1) 看到背面、S(0,1) 看到正面、
## D(1,0) 看到右侧、A(-1,0) 看到左侧。斜向不会出现（键盘和点地寻路都只走四向），
## 万一出现就按分量大的那根轴取。
## 注意：侧面那一行素材本身是「朝左」的（f0 放大 10 倍看：脸/鼻尖/前脚尖朝左，马尾甩向右），
## 所以镜像条件是 d.x > 0（向右走才翻），写反就会变成「面朝右、往左倒退」。
func _face_from_step(d: Vector2i) -> void:
	if absi(d.x) > absi(d.y):
		player_facing = "left"          # 侧面那一行（素材画的是朝左）
		player_flip = d.x > 0           # 向右走才镜像
	elif d.y < 0:
		player_facing = "up"
		player_flip = false
	else:
		player_facing = "down"
		player_flip = false


func _build_player() -> void:
	_slice_player_frames()
	player = Node2D.new()
	player.name = "Player"
	player.position = tile_center(px, py)
	player_sprite = Sprite2D.new()
	player_sprite.centered = false
	player_sprite.scale = Vector2(PLAYER_SCALE, PLAYER_SCALE)
	# 锚点：帧内脚底 (32, 62) 落到角色原点（原点=所站格的格心），和旧小人同一套约定
	player_sprite.position = Vector2(
		-PLAYER_FRAME * 0.5 * PLAYER_SCALE,
		-PLAYER_FEET_Y * PLAYER_SCALE
	)
	player.add_child(player_sprite)
	player_facing = "down"
	player_flip = false
	_set_player_frame(0, true)   # 开局站定 = 待机第 0 帧，不是行走抬脚那一帧
	# 影子
	var shadow := Layer.new()
	shadow.host = self
	shadow.method = "_draw_shadow"
	shadow.z_index = -1
	player.add_child(shadow)
	entity_layer.add_child(player)


func _draw_shadow(ci: CanvasItem) -> void:
	ci.draw_colored_polygon(_ellipse(Vector2(0, 0), 8.0, 3.4), Color(0, 0, 0, 0.22))


# ---------------- 相机与界面 ----------------
## 视角偏好：记住上次是「跟随角色」还是「整张地图」、缩放停在几档。
## 存 user://view.cfg（不进 git，每台机器各记各的）。第一次运行没有这个文件 →
## 跟随 + 1.0×，和以前完全一样。
const VIEW_CFG := "user://view.cfg"
## 抬 z 的门槛：物件要压住角色自身像素的 15% 以上（"人确实被这堵墙挡住"），
## 只为它把玩家画到整栋楼之上。低于这个值只当擦到边，不为它抬 z。
const FRONT_LIFT_OVERLAP := 0.15


func _load_view_pref() -> void:
	var cf := ConfigFile.new()
	if cf.load(VIEW_CFG) == OK:
		play_zoom = clampf(float(cf.get_value("view", "zoom", CAM_ZOOM)),
			float(ZOOM_STEPS[0]), float(ZOOM_STEPS[-1]))
		overview = bool(cf.get_value("view", "overview", false))
	# 命令行优先：--overview 开局就是整张地图；--follow 强制跟随
	var args := OS.get_cmdline_user_args()
	if "--overview" in args:
		overview = true
	if "--follow" in args:
		overview = false
	# 截图 / 自检一律用跟随视角：这些工具都假设「相机跟着角色、画面正中是角色」
	for a in args:
		if a == "--shot" or a.begins_with("--shot=") or a.begins_with("--at=") \
				or a == "--test" or a == "--fade-test" or a == "--pick-test" \
				or a == "--ai-test" or a == "--level-test" or a == "--encounter-test" \
				or a.begins_with("--canwalk=") or a == "--blocked" or a == "--dump-blocked":
			overview = false
			break
	print("[view] 启动视角：", "全景（整张地图）" if overview else "跟随角色", "  缩放 %.2f×" % play_zoom)


func _save_view_pref() -> void:
	var cf := ConfigFile.new()
	cf.set_value("view", "zoom", play_zoom)
	cf.set_value("view", "overview", overview)
	cf.save(VIEW_CFG)


func _build_camera() -> void:
	cam = Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 9.0
	add_child(cam)
	cam.make_current()
	# --zoom=0.5：命令行直接指定跟随视角的缩放（出图 / 试手感用）
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zoom="):
			play_zoom = clampf(float(a.split("=")[1]), ZOOM_STEPS[0], ZOOM_STEPS[-1])
	cam.zoom = Vector2(play_zoom, play_zoom)
	if overview:
		_fit_overview()
	elif player != null:
		cam.position = player.position


## 全景：把整张地图（= 你搭出来的范围）铺满窗口并居中。
## 启动默认就是这个视角，所以"游戏一打开看到的"就是你编辑器里搭的那块场景。
## 全景：把"你实际搭出来的那块地图"整块框进窗口并居中——和编辑器里看到的一模一样。
## 外接框直接取地表图层真正铺过的格子（不是 MAPW/MAPH），所以导出多大就是多大。
func _fit_overview() -> void:
	var rect := _ground_world_rect()
	var vp := Vector2(get_viewport_rect().size)
	var z: float = minf(vp.x / maxf(rect.size.x, 1.0), vp.y / maxf(rect.size.y, 1.0)) * 0.96
	if z <= 0.0:
		z = 1.0
	cam.zoom = Vector2(z, z)
	cam.position_smoothing_enabled = false
	cam.position = rect.position + rect.size * 0.5


## 地表（含台地土层侧面）在世界坐标里的外接框。
## 取 TileMapLayer 的 used_rect：四个角格换算成等距坐标，再各向外扩半格。
func _ground_world_rect() -> Rect2:
	var x0 := 0
	var y0 := 0
	var x1: int = maxi(MAPW - 1, 0)
	var y1: int = maxi(MAPH - 1, 0)
	if ground_layer != null:
		var used := ground_layer.get_used_rect()
		if used.size.x > 0 and used.size.y > 0:
			x0 = used.position.x
			y0 = used.position.y
			x1 = used.position.x + used.size.x - 1
			y1 = used.position.y + used.size.y - 1
	var p0 := Vector2(iso_x(x0, y0), iso_y(x0, y0))
	var p1 := Vector2(iso_x(x1, y1), iso_y(x1, y1))
	var p2 := Vector2(iso_x(x0, y1), iso_y(x0, y1))
	var p3 := Vector2(iso_x(x1, y0), iso_y(x1, y0))
	var minx := minf(minf(p0.x, p1.x), minf(p2.x, p3.x)) - HW
	var maxx := maxf(maxf(p0.x, p1.x), maxf(p2.x, p3.x)) + HW
	var miny := minf(minf(p0.y, p1.y), minf(p2.y, p3.y)) - HH
	var maxy := maxf(maxf(p0.y, p1.y), maxf(p2.y, p3.y)) + HH
	# 台地土层侧面从南缘往下挂 PLATEAU_DEEP，算进来才不会被切掉
	maxy += PLATEAU_DEEP
	return Rect2(minx, miny, maxx - minx, maxy - miny)


## 切回跟随视角（Tab 再按一次；走动/点地**不再**自动退出——全景也能照常走路）
func _leave_overview() -> void:
	if not overview:
		return
	overview = false
	# 全景把 zoom 拉到 0.3~0.5，回来要复原成你自己调的档位，否则一直是"拉远的小图"
	cam.zoom = Vector2(play_zoom, play_zoom)
	cam.position_smoothing_enabled = true
	cam.position = player.position


## 跟随视角缩放：把 zoom 设成档位表里离目标最近的一档，并闪一行提示
func _set_play_zoom(target: float) -> void:
	var lo: float = ZOOM_STEPS[0]
	var hi: float = ZOOM_STEPS[-1]
	var z := clampf(target, lo, hi)
	var best: float = ZOOM_STEPS[0]
	for s in ZOOM_STEPS:
		if absf(float(s) - z) < absf(best - z):
			best = float(s)
	play_zoom = best
	overview = false
	if cam != null:
		cam.zoom = Vector2(best, best)
		cam.position_smoothing_enabled = true
		if player != null:
			cam.position = player.position
	print("[zoom] 跟随缩放 ", "%.2f" % best)
	_show_toast("缩放 %.2f×（滚轮 / - = 调，Tab 看整张地图）" % best)
	_save_view_pref()


## 滚轮一档：dir=-1 拉远、+1 推近；超出档位表就停在两端
func _zoom_by_step(dir: int) -> void:
	var base := play_zoom
	if overview and cam != null:
		base = cam.zoom.x      # 从全景的倍率起步，往哪边滚就往哪边走
	var idx := 0
	var bd := 1e9
	for i in ZOOM_STEPS.size():
		if absf(float(ZOOM_STEPS[i]) - base) < bd:
			bd = absf(float(ZOOM_STEPS[i]) - base)
			idx = i
	var ni: int = clampi(idx + dir, 0, ZOOM_STEPS.size() - 1)
	_set_play_zoom(float(ZOOM_STEPS[ni]))


func _build_hud() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 10
	add_child(cl)
	# 顶部操作提示行已移除（2026-11-22 按用户要求删除）。
	#   CanvasLayer 仍保留：短提示 toast 与右上角任务条都挂在它上面。

	# 短提示：按 F11 / Alt+Enter 时在屏幕中上显示"全屏 4×"，1.2 秒后淡出
	#   存在的意义是"按键有没有被接住"能立刻看出来——没提示 = 按键没进游戏窗口
	toast = Label.new()
	toast.visible = false
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.anchor_left = 0.0
	toast.anchor_right = 1.0
	toast.offset_top = 28
	toast.add_theme_font_size_override("font_size", 12)
	toast.add_theme_color_override("font_color", Color("ffe9b0"))
	toast.add_theme_color_override("font_outline_color", Color("181a12"))
	toast.add_theme_constant_override("outline_size", 4)
	cl.add_child(toast)

	# 时辰条：右上角第一行，显示"第几天 · 时辰 · 时刻"
	hour_hud = Label.new()
	hour_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hour_hud.anchor_left = 0.0
	hour_hud.anchor_right = 1.0
	hour_hud.offset_left = 0
	# 右对齐的贴边量：描边（outline_size=3）会往外扩，只留 8 时字距屏幕边缘只剩两三像素
	hour_hud.offset_right = -14
	hour_hud.offset_top = 14
	hour_hud.add_theme_font_size_override("font_size", 9)
	hour_hud.add_theme_color_override("font_color", Color("c8d4a8"))
	hour_hud.add_theme_color_override("font_outline_color", Color("181a12"))
	hour_hud.add_theme_constant_override("outline_size", 3)
	cl.add_child(hour_hud)

	# 追踪条目：江湖事里手动追踪最多 3 条，显示在右上角时辰条下方；没有追踪时整块隐藏。
	tracked_hud = Label.new()
	tracked_hud.name = "TrackedHUD"
	tracked_hud.visible = false
	tracked_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tracked_hud.anchor_left = 0.0
	tracked_hud.anchor_right = 1.0
	tracked_hud.offset_left = 0
	tracked_hud.offset_right = -14
	tracked_hud.offset_top = 30
	tracked_hud.add_theme_font_size_override("font_size", 9)
	tracked_hud.add_theme_color_override("font_color", Color("d8bb78"))
	tracked_hud.add_theme_color_override("font_outline_color", Color("181a12"))
	tracked_hud.add_theme_constant_override("outline_size", 3)
	cl.add_child(tracked_hud)

	# 左上角状态牌：独立 CanvasLayer(layer 11)，数据从 main 注入，读到的数据和底栏同源
	status_hud = STATUS_HUD_SCRIPT.new()
	status_hud.name = "StatusHUD"
	add_child(status_hud)
	status_hud.set_provider(_status_hud_data)

	# 地块名
	for s in SCENES:
		var lb := Label.new()
		lb.text = s["name"]
		lb.add_theme_font_size_override("font_size", 8)
		lb.add_theme_color_override("font_color", Color("2a2118"))
		lb.add_theme_color_override("font_outline_color", Color("efe4c4"))
		lb.add_theme_constant_override("outline_size", 3)
		var pos := tile_center(s["x"] + s["w"] / 2, s["y"])
		lb.position = pos + Vector2(-16, -6)
		lb.z_index = 100
		add_child(lb)


## 自检用：这张纹理是不是"空槽品类标识"（assets/icons_slots/<slot>.png）。
## 装备槽空着也会显示占位图，所以判断"有没有穿东西"要看是不是这张占位图，
## 不能只看 texture 是否为 null。
func _is_slot_placeholder(tex: Texture2D) -> bool:
	return tex != null and String(tex.resource_path).contains("icons_slots")


## 自检用：node 是否是 ancestor 的后代（Grid 现在包在 viewport 层里，不再是直接子节点）
func _is_descendant_of(node: Node, ancestor: Node) -> bool:
	var n := node.get_parent()
	while n != null:
		if n == ancestor:
			return true
		n = n.get_parent()
	return false


# ---------------- 输入与移动 ----------------
## 行囊：数据在 Inventory，界面是独立场景（scenes/ui/inventory_ui.tscn）
##   原型阶段的起始物品，用来验证格子布局、堆叠数字与点击说明
## 从物品数据读走路倍率：草鞋 walk_speed=0.8，别的鞋没有这字段就是 1.0。
## 2026-11-26 从硬编码 SHOES_SPEEDUP 迁来，用户要保留这条探索效果。
func _walk_speed_mult() -> float:
	var sid: String = equipment.item_at("shoes") if equipment != null else ""
	if sid.is_empty():
		return 1.0
	return float(ITEM_STATS.value(sid, "walk_speed", 1.0))


## 从物品数据读背包加成：背篓 bag=6（背包改造后是每分类 +6）。
func _bag_bonus() -> int:
	var sid: String = equipment.item_at("bag") if equipment != null else ""
	if sid.is_empty():
		return 0
	return int(ITEM_STATS.value(sid, "bag", 0))


func _build_inventory() -> void:
	inventory = Inventory.new(INVENTORY_BASE)
	inventory.add("stone_piece", 3)
	inventory.add("herb", 2)
	inventory.add("dry_ration", 1)
	inventory.add("copper_coin", 500)   # 金钱时间心情.md §1：开局 500 文（原 5 文是原型值）
	inventory.add("old_letter", 1)
	# 第四批 16 件：地上不再投放，开局直接进背包，每样一件。
	for sid in STARTER_BATCH4:
		inventory.add(sid, 1)
	# 补漏 18 件（同上，每样一件）：清空 PICKUPS 后它们没有任何获取途径
	for sid in STARTER_LEFTOVERS:
		inventory.add(sid, 1)
	# 三槽补齐的两件新装备（用户 2026-11-26 定：现在发，图标先用字符画）
	for sid in STARTER_GEAR_UPGRADE:
		inventory.add(sid, 1)
	# 第五批：劣质储物袋（2026-11-27）
	for sid in STARTER_BATCH5:
		inventory.add(sid, 1)
	# 止血草：原来靠镇西/南/北三处采集点凑齐，采集点下线后陈婆婆的采药任务
	# 就没了来源。这株补到 3 株（初始 2 + 1），任务仍然走得通。
	# 等交互式采集上线，把这行删掉，改回"自己去采"。
	inventory.add("herb", 1)
	# 图鉴的"发现"走背包变动回调：拾取/买货/任务奖励/调试 --give 全都自动覆盖，
	# 不用在每一处获得点插一行，漏掉一处就会静默少记。
	if not inventory.changed.is_connected(_scan_discovered):
		inventory.changed.connect(_scan_discovered)
	_scan_discovered()
	# 新档已按最新名单发齐，标记为当前版本，读档后不会再补一遍。
	starter_grant = STARTER_GRANT_VERSION
	inv_ui = INV_UI_SCENE.instantiate()
	inv_ui.inventory = inventory
	attributes = ATTRIBUTES_SCRIPT.new()
	inv_ui.attributes = attributes   # 六维数据由 main 持有并注入，界面只显示/加点
	level = LEVEL_SCRIPT.new()
	inv_ui.level = level             # 等级/经验由 main 持有，角色页只显示；升级加点也回 main 结算
	if not level.changed.is_connected(_on_state_changed):
		level.changed.connect(_on_state_changed)
	if not level.leveled_up.is_connected(_on_level_up):
		level.leveled_up.connect(_on_level_up)
	equipment = EQUIPMENT_SCRIPT.new()
	inv_ui.equipment = equipment     # 装备槽状态同样由 main 持有；穿脱动作发信号回来统一处理
	martial = MARTIAL_SCRIPT.new()
	inv_ui.martial = martial         # 武学装配状态由 main 持有，界面只显示/改它
	wudao = WUDAO_SCRIPT.new()
	inv_ui.wudao = wudao             # 武道路线由 main 持有，界面只显示/选它
	mastery = MASTERY_SCRIPT.new()
	inv_ui.mastery = mastery         # 兵器熟练度由 main 持有，界面只显示
	life_skills = LIFE_SKILLS_SCRIPT.new()
	inv_ui.life_skills = life_skills # 生活技能由 main 持有，界面只显示/升级
	mood = MOOD_SCRIPT.new()
	if not mood.changed.is_connected(_on_state_changed):
		mood.changed.connect(_on_state_changed)
	relationship = RELATIONSHIP_SCRIPT.new()
	inv_ui.relationship = relationship
	# 关系页送礼/交谈请求回调：扣物品与加好感都在 main，避免 UI 直接改存档数据
	inv_ui._relation_gift_callback = _on_relation_gift
	inv_ui._relation_talk_callback = _on_relation_talk
	# 江湖事：任务状态/进度由 main 现算注入，追踪变化由 main 统一刷 HUD + 存档
	journal = JOURNAL_SCRIPT.new()
	journal.status_provider = _journal_status
	journal.progress_provider = _journal_progress
	inv_ui.journal = journal
	inv_ui._journal_open_relation_callback = _on_journal_open_relation
	# 物品页「使用」：结算/扣件/存档都在 main，UI 只把选中的 id 递进来
	inv_ui._use_callback = _on_use_item
	inv_ui._journal_name_callback = _journal_npc_name
	if not journal.changed.is_connected(_on_journal_changed):
		journal.changed.connect(_on_journal_changed)
	if not inventory.changed.is_connected(_update_tracked_hud):
		inventory.changed.connect(_update_tracked_hud)
	# 底栏五数值由 main 提供（数据都在 main，界面只负责画）；原操作反馈改走地图提示
	inv_ui.status_provider = _status_segments
	inv_ui.toast_callback = _show_toast
	inv_ui.age_provider = _age
	add_child(inv_ui)
	inv_ui.wear_requested.connect(_on_wear_requested)
	# 截图参数 --rel-sel=id：预设选中某人（此时关系页已建好），只改界面不写存档
	if not _rel_debug_sel.is_empty() and inv_ui._relation_page != null:
		inv_ui._relation_page.call("debug_select", _rel_debug_sel)
	# 右侧"物品"图标：常驻，点一下开关行囊（和 B 键同一条路径）
	bag_btn = BAG_BUTTON_SCRIPT.new()
	bag_btn.name = "BagButton"
	bag_btn.inventory = inventory
	add_child(bag_btn)
	bag_btn.pressed.connect(_on_bag_button_pressed)
	# --bag：开局即打开（截图验证界面用）；--bag-sel=N 顺手选中第 N 格看详情
	if "--bag" in OS.get_cmdline_user_args():
		inv_ui.set_open(true)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bag-tab="):
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed(a.substr(10))
		if a == "--wudao-clear":
			# 截图用：清掉当前路线，回到六门页（不动已点节点，也不写盘）
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("武道")
			wudao.clear_path()
			inv_ui._refresh_wudao()
		if a.begins_with("--wudao-pick="):
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("武道")
			inv_ui._on_wudao_select(a.substr(13))   # 调试/截图用：直接选中某条路线
		if a.begins_with("--wudao-node="):
			# 截图用：选中风派某节点并点「领悟」加点（前置不满足会静默不加）。可重复传多次。
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("武道")
			if wudao.path.is_empty():
				inv_ui._on_wudao_select("风")
			var nid := a.substr("--wudao-node=".length())
			inv_ui._on_wudao_node_pressed(nid)
			if inv_ui._wudao_tree != null:
				inv_ui._wudao_tree.select_node(nid)
			inv_ui._on_wudao_allocate(nid)
		if a == "--wudao-respec":
			# 截图验证用：点一次「重修」按钮（退点 + 清当前派 + 回六门）。
			# 放在 --wudao-node= 之后传，就能验证「加了点再重修」的完整链路。
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("武道")
			inv_ui._on_wudao_respec()
		if a.begins_with("--skill-point=") or a.begins_with("--skill-raise="):
			# 能力页截图用：直接改技能点 / 指定技能升一级（不写存档）。
			# 传 --skill-raise=gather 多次可连升；配合 --bag-tab=能力 看详情。
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("能力")
			if a.begins_with("--skill-point="):
				life_skills.points = maxi(0, int(a.substr("--skill-point=".length())))
			else:
				var sid := a.substr("--skill-raise=".length())
				inv_ui._on_ability_select(sid)
				inv_ui._on_ability_raise()
			inv_ui._refresh_ability()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bag-sel="):
			inv_ui.set_open(true)
			inv_ui._selected = int(a.substr(10))
			inv_ui._refresh()
		if a.begins_with("--bag-cat="):
			inv_ui.set_open(true)
			inv_ui._cat = a.substr(10)
			# 换大分类必须把子分类打回「全部」并重建那排小标签，
			# 否则小标签还停在上一个分类的项上（切到消耗品却按"武器"过滤，格子全空）。
			inv_ui._sub = "all"
			inv_ui._selected = -1
			inv_ui._rebuild_sub_bar()
			inv_ui._refresh()
			inv_ui._select_first_item()   # 与真实点分类一致：默认选中第一个
		if a.begins_with("--bag-sub="):   # 截图验证用：直接切到某个小分类（配合 --bag-cat）
			inv_ui.set_open(true)
			inv_ui._sub = a.substr("--bag-sub=".length())
			inv_ui._selected = -1
			inv_ui._refresh()
			inv_ui._select_first_item()
		if a.begins_with("--bag-pick="):   # 截图验证用：按物品 id 选中背包里那一格
			# 比 --bag-sel=N 好用：N 是**背包真实槽位**，加了 --give 之后槽位会漂，
			# 而过滤后的可视格序号跟它又不是一回事。这里直接按 id 找。
			# **必须延迟一帧**：这一段跑在 _build_inventory 内部，而 --give 的循环在
			# _load_save 之后才执行（更晚）。当场找的话，刚 --give 进来的东西还没入包，
			# 会选中失败（2026-11-26 踩过：木剑"给"了却选不中，详情栏一直是空态）。
			inv_ui.set_open(true)
			call_deferred("_dbg_pick_item", a.substr("--bag-pick=".length()))
		if a.begins_with("--bag-page="):
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed(a.substr(11))
		# 江湖事截图/调试：先开记事页，再切分类/地点/条目/追踪。
		if a == "--journal" or a.begins_with("--journal-"):
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("记事")
			var jp = inv_ui._journal_page
			if jp == null:
				continue
			if a.begins_with("--journal-cat="):
				jp.call("debug_set_category", a.substr("--journal-cat=".length()))
			elif a.begins_with("--journal-place="):
				jp.call("debug_set_place", a.substr("--journal-place=".length()))
			elif a.begins_with("--journal-sel="):
				jp.call("debug_select", a.substr("--journal-sel=".length()))
			elif a.begins_with("--journal-track="):
				jp.call("debug_track", a.substr("--journal-track=".length()))
			elif a == "--journal-all":
				jp.call("debug_discover_all")
		if a == "--use-demo":   # 截图验证：物品页选中干粮，看「使用」按钮
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("物品")
			inv_ui._on_category("consum")
			# 新档里消耗品只有开局给的几件，这里把三种典型都塞一件：
			# 有真效果的（干粮）、要气血的（金疮药）、开钱的（钱袋）。
			inv_ui.inventory.add("dry_ration", 1)
			inv_ui.inventory.add("healing_salve", 1)
			inv_ui.inventory.add("coin_pouch", 1)
			call_deferred("_dbg_pick_item", "dry_ration")
		if a == "--learn-demo":   # 截图验证：物品页选中秘籍，看「学习武功」按钮
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("物品")
			inv_ui._on_category("book")
			inv_ui.inventory.add("manual", 1)   # 新档包里没有养元诀（铺子卖），塞一本再选
			call_deferred("_dbg_pick_item", "manual")
		if a == "--learn-flow":   # 截图验证：物品页学养元诀后跳武学页，看格子 + 属性
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("物品")
			# 新档背包里没有养元诀（它在王婶铺子里卖），调试时直接塞一本，才能验证"学习后真气+20"
			inv_ui.inventory.add("manual", 1)
			inv_ui._learn_martial("manual")
			inv_ui._on_tab_pressed("武学")
			if inv_ui._m_hint != null:
				inv_ui._m_hint.text = "读《养元诀》习得心法 · 真气上限已 +20"
		if a == "--forget-flow":   # 截图验证：学会 → 打印真气 → 遗忘 → 格子消失、真气回落
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("物品")
			inv_ui.inventory.add("manual", 1)
			inv_ui._learn_martial("manual")
			inv_ui._on_martial_forget("manual")
			inv_ui._on_tab_pressed("武学")
		if a == "--martial-demo":   # 截图验证：先读秘籍学四门，再升级青石拳、遗忘养元诀、装配青石拳
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("武学")
			for id in ["manual", "external_manual", "internal_manual", "yellow_scroll"]:
				inv_ui.inventory.add(String(id), 1)   # 新档包里只自带碎石剑法，其余三本得先塞
				inv_ui._learn_martial(String(id))
			inv_ui._on_martial_upgrade("external_manual")
			inv_ui._on_martial_forget("manual")
			inv_ui._on_martial_selected("external_manual")
			inv_ui._on_martial_slot("skill1")
		if a == "--martial-icons":  # 截图验证：四门技能图标同时就位（4 个武功格 + 4 个圆槽）
			# 技能槽只收 skill（青石拳/碎石剑法），公共槽只收 passive（养元诀/踏草步），
			# 正好 2+2 铺满，四个图标一次看全；不写档。
			# 2026-11-28 起开局不预置武学，这里得先"读秘籍"把四门学会。
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("武学")
			for id in ["manual", "external_manual", "internal_manual", "yellow_scroll"]:
				inv_ui.inventory.add(String(id), 1)
				inv_ui._learn_martial(String(id))
			for pair in [["external_manual", "skill1"], ["yellow_scroll", "skill2"],
					["manual", "common1"], ["internal_manual", "common2"]]:
				inv_ui._on_martial_selected(String(pair[0]))
				inv_ui._on_martial_slot(String(pair[1]))
			if inv_ui._m_hint != null:
				inv_ui._m_hint.text = "四门武学技能图标（圆槽已装齐）"

		if a == "--martial-tip":    # 验证悬停介绍内容生成（打印到控制台）
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("武学")
			print("MARTIAL TIP=", inv_ui._martial_tip_text("external_manual"))
			get_tree().quit()
		if a.begins_with("--martial-tip-shot"):  # 截图验证：直接弹出同画风的介绍弹窗
			# 不传 id 时默认青石拳（旧用法）；传了就弹对应武学，如 --martial-tip-shot=manual
			var tip_id := "external_manual"
			if a.contains("="):
				tip_id = a.substr(a.find("=") + 1)
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("武学")
			inv_ui.debug_show_tip(tip_id)
		if a == "--mastery-opening":    # 截图验证：熟练度回到设计稿演示开局值（不写档）
			if mastery != null:
				mastery.reset()
		if a == "--item-tip":       # 验证行囊装备悬停介绍内容生成（打印到控制台）
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("角色")
			inv_ui._on_equip_open()
			for tid in ["blue_soft_armor", "pouch_space", "wooden_sword"]:
				print("ITEM TIP[%s]=\n%s" % [tid, inv_ui._item_tip_text(tid)])
			get_tree().quit()
		if a.begins_with("--item-tip-shot"):  # 截图验证：直接弹出装备悬停介绍卡
			# 不传 id 时默认青布软甲；传了就弹对应物品，如 --item-tip-shot=pouch_space
			var itip_id := "blue_soft_armor"
			if a.contains("="):
				itip_id = a.substr(a.find("=") + 1)
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("角色")
			inv_ui._on_equip_open()
			inv_ui.debug_show_item_tip(itip_id)
		if a == "--bag-equip":      # 开局打开角色页的装备栏（截图/验证用）
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("角色")
			inv_ui._on_equip_open()
		if a == "--bust-pixel":      # 截图验证用：切到"像素小人"版立绘（等同点一次姓名便签）
			inv_ui._toggle_bust()
		if a.begins_with("--bust-stage="):  # 截图验证用：像素小人脚下的地台样式
			# 用法：--bust-stage=floor（默认，只地台 / 露出卡片底色） / =wall（额外铺冷灰背景板）
			# 两个参数可以一起传：--shot --bag-equip --bust-pixel --bust-stage=wall
			inv_ui.set_stage_wall(a.substr("--bust-stage=".length()) == "wall")
		if a.begins_with("--bust-scale="):  # 截图验证用：限制像素小人倍率（0 = 自动）
			# 用法：--bust-scale=5 看"人小一圈、头顶留白"的构图
			inv_ui.set_bust_scale_cap(int(a.substr("--bust-scale=".length())))
		if a.begins_with("--bust-h="):      # 截图验证用：地台高度（默认 0 = 不加台子）
			# 用法：--bust-h=26 把厚台开回来（小人会自动降到 5 倍、头顶留白）
			inv_ui.set_stage_h(float(a.substr("--bust-h=".length())))
		if a == "--tap-tag":        # 临时调试：真点一次姓名便签，验证切换链路
			get_tree().create_timer(0.8).timeout.connect(_dbg_tap_tag)
		if a.begins_with("--attr-points="):   # 截图验证用：把可分配点数改成 N（不写存档）
			# 用法：--attr-points=0 看"点数花光后加号是否消失"
			attributes.points = clampi(int(a.substr("--attr-points=".length())), 0, 99)
			attributes.changed.emit()
		if a.begins_with("--level="):        # 截图验证用：直接设等级（不写存档）
			# 用法：--level=5 看角色页等级行与二级属性是否一起涨
			level.from_dict({"level": int(a.substr("--level=".length())), "exp": 0})
		if a.begins_with("--exp="):          # 截图验证用：加经验（走真 add_exp，会触发升级）
			# 用法：--exp=100 看"升级提示 + 可分配点 +1"
			level.add_exp(int(a.substr("--exp=".length())))
		if a.begins_with("--bag-drop="):   # 截图验证用：丢掉某件（走真 remove，会触发自动整理）
			# 用法：--bag-drop=herb 看"中间空出来的一格有没有被后面的物品补上"
			var drop_id := a.substr("--bag-drop=".length())
			inventory.remove(drop_id, inventory.count_of(drop_id))
		if a.begins_with("--cat-demo="):  # 截图验证分类语义（不写存档）
			# 用法：--cat-demo=offhand（装备·副手：火折子/马灯） / =other（其他·其他：钱银/钥匙/风车）
			#       / =book（秘籍：四本，验"轻功"标签与丙·中 等第） / =weapon（武器：含毛笔）
			var cat := a.substr("--cat-demo=".length())
			if cat == "offhand":
				inventory.add("firestarter", 2)
				inventory.add("oil_lamp", 1)
			elif cat == "book":
				for bkid in ["manual", "external_manual", "internal_manual", "yellow_scroll"]:
					inventory.add(String(bkid), 1)
			elif cat == "weapon":
				for wid in ["wooden_sword", "dagger", "woodcutter_knife", "folding_fan",
						"oil_paper_umbrella", "writing_brush"]:
					inventory.add(String(wid), 1)
			else:
				inventory.add("copper_coin", 99)
				inventory.add("gold_ingot", 2)
				inventory.add("silver", 5)
				inventory.add("iron_key", 1)
				inventory.add("prescription", 1)
				inventory.add("windmill", 1)
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("物品")
			if cat == "offhand":
				inv_ui._on_category("equip")
				inv_ui._on_sub_category("offhand")
			elif cat == "book":
				inv_ui._on_category("book")
			elif cat == "weapon":
				inv_ui._on_category("equip")
				inv_ui._on_sub_category("weapon")
			else:
				inv_ui._on_category("other")
			inv_ui._selected = -1
			inv_ui._refresh()
		if a.begins_with("--wear-confirm-demo"):  # 截图验证"是否穿戴/是否卸下"确认层（不写存档）
			# 用法：--wear-confirm-demo=equip（点行囊格） / =unequip（点已穿槽位）
			var which := a.substr("--wear-confirm-demo=".length())
			inventory.add("straw_shoes", 1)
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("角色")
			inv_ui._on_char_tab("装备栏")
			if which == "unequip":
				_on_wear_requested("equip", "straw_shoes")
				inv_ui._refresh_equip()
				var shoes_box := inv_ui._equip_cells[6]["panel"] as Button
				if shoes_box != null:
					shoes_box.pressed.emit()
			else:
				inv_ui._refresh_equip()
				var wear_btn := inv_ui.find_child("WearItem_straw_shoes", true, false) as Button
				if wear_btn != null:
					wear_btn.pressed.emit()
		if a == "--slot-demo":      # 截图验证槽位语义：上衣→外甲、匕首→武器、火折子→副手（不写存档）
			inventory.add("cloth_shirt", 1)
			inventory.add("dagger", 1)
			inventory.add("firestarter", 1)
			inventory.add("oil_lamp", 1)
			_on_wear_requested("equip", "cloth_shirt")
			_on_wear_requested("equip", "dagger")
			_on_wear_requested("equip", "firestarter")
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("角色")
			inv_ui._on_char_tab("装备栏")
			inv_ui._refresh_equip()
		if a == "--relic-demo":     # 截图验证秘宝槽：塞一面古铜镜穿上（不写存档）
			inventory.add("bronze_mirror", 1)
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("角色")
			inv_ui._on_char_tab("装备栏")
			_on_wear_requested("equip", "bronze_mirror")
			inv_ui._refresh_equip()
		if a == "--dupe-wear-demo": # 截图验证"穿着的同款 + 背包里多余几件"（不写存档）
			# 用户实际存档的形状：脚上草鞋、手里木剑，背包里还压着多余的同类。
			# 旧实现会把它们从"行囊装备"里过滤掉，看起来像背包没东西。
			inventory.add("wooden_sword", 3)
			inventory.add("straw_shoes", 2)
			inventory.add("cloth_shirt", 2)
			_on_wear_requested("equip", "wooden_sword")
			_on_wear_requested("equip", "straw_shoes")
			_on_wear_requested("equip", "cloth_shirt")
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("角色")
			inv_ui._on_char_tab("装备栏")
			inv_ui._refresh_equip()
		if a == "--equip-stat-demo":  # 截图验证装备加成并进二级属性总和（不写存档）
			equipment.equip("wooden_sword")
			equipment.equip("cloth_shirt")
			equipment.equip("straw_shoes")
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("角色")
			inv_ui._on_char_tab("属性")
		if a.begins_with("--bag-scroll="):
			inv_ui.set_open(true)
			var sc: ScrollContainer = inv_ui.find_child("BagScroll", true, false)
			if sc != null:
				sc.scroll_vertical = int(a.substr(13))
		if a.begins_with("--attr-scroll="):
			# N 为页码（0=基础属性，1=其他属性）。等布局跑完再跳，否则卡片高度还没
			# 同步成视口高、滚动上限是旧值，跳 1 会停在错误位置露出上一屏边。
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("角色")
			_late_attr_scroll(int(a.substr(14)))
		if a.begins_with("--attr-flip="):
			# 模拟滚轮翻页：直接调分页容器的 flip，验证一次翻一整屏
			inv_ui.set_open(true)
			inv_ui._on_tab_pressed("角色")
			var fsc = inv_ui.find_child("AttrScroll", true, false)
			if fsc != null and fsc.has_method("flip"):
				fsc.call("flip", int(a.substr(12)))


## 等两帧让 UI 布局跑完，再把属性视图跳到指定页（截图验证用）。
## 不等的话卡片高度还是 PAGE_H-28 的旧值、滚动上限偏小，翻页会露上一屏的边。
func _late_attr_scroll(page: int) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var asc = inv_ui.find_child("AttrScroll", true, false) if inv_ui != null else null
	if asc != null and asc.has_method("jump_to"):
		asc.call("jump_to", page)
	# 跳页完成后再截：等一帧让滚动位置生效，然后自己拍（通用 --shot 循环已跳过此情形）
	await get_tree().process_frame
	if "--shot" in OS.get_cmdline_user_args():
		_capture()


## 图鉴发现记录：只增不减。卖掉的东西依旧算"见过"，读档时不会倒退。
## notify=false 用于读档批量回填，别把整包物品一条条弹成提示。
func _scan_discovered(notify: bool = true) -> void:
	if inventory == null:
		return
	var fresh: Array = []
	for s in inventory.slots:
		if s is Dictionary and not s.is_empty():
			var id := String(s.get("id", ""))
			if id != "" and not discovered.has(id):
				discovered[id] = true
				fresh.append(id)
	if codex_ui != null and codex_ui.is_open():
		codex_ui.refresh()
	if notify and save_enabled and not _loading_save and not fresh.is_empty():
		_show_toast("图鉴新增：%s" % ItemDB.display_name(String(fresh[0])))


## 商店界面：独立于对话条，买卖结算仍走 _do_buy/_do_sell（和对话自检共用同一条逻辑）。
func _build_shop() -> void:
	shop_ui = SHOP_UI_SCRIPT.new()
	shop_ui.name = "ShopUI"
	shop_ui.layer = 20          # 高于行囊(10)和天色(5)，开时盖在最上
	add_child(shop_ui)
	shop_ui.buy_requested.connect(_on_shop_buy)
	shop_ui.sell_requested.connect(_on_shop_sell)
	shop_ui.closed.connect(_on_shop_closed)


func _open_shop_ui() -> void:
	if shop_ui == null:
		return
	if dialogue != null and dialogue.is_open():
		dialogue.close(false)
	if inv_ui != null and inv_ui.is_open():
		inv_ui.set_open(false)
	if codex_ui != null and codex_ui.is_open():
		codex_ui.close()
	shop_ui.open(inventory, SHOP_STOCK, HARVEST_ORDER)
	path.clear()


func _on_shop_buy(id: String) -> void:
	_do_buy(id)
	shop_ui.set_status(_last_shop_msg)


func _on_shop_sell(id: String) -> void:
	_do_sell(id)
	shop_ui.set_status(_last_shop_msg)


func _on_shop_closed() -> void:
	_save_game()


## 任务记事：界面 + 右侧「任务」木牌（和「物品」同一套牌子，换个卷轴图标）。
func _build_quest_book() -> void:
	quest_ui = QUEST_UI_SCRIPT.new()
	quest_ui.name = "QuestUI"
	add_child(quest_ui)

	quest_btn = BAG_BUTTON_SCRIPT.new()
	quest_btn.name = "QuestButton"
	quest_btn.title_text = "任务"
	quest_btn.glyph = "scroll"
	quest_btn.anchor_top = 190.0     # 紧接「物品」下方（112 + 70.4 + 8）
	add_child(quest_btn)
	quest_btn.pressed.connect(_on_quest_button_pressed)

	# --book 开局即打开（验界面）；--book-sel=<任务id> 顺手选中某一条
	for a in OS.get_cmdline_user_args():
		if a == "--book":
			_open_quest_book()
		elif a.begins_with("--book-sel="):
			_open_quest_book()
			quest_ui._sel = a.substr(11)
			quest_ui._refresh()


func _open_quest_book() -> void:
	if quest_ui == null or (dialogue != null and dialogue.is_open()):
		return
	if shop_ui != null and shop_ui.is_open():
		return
	if inv_ui != null and inv_ui.is_open():
		inv_ui.set_open(false)
	if codex_ui != null and codex_ui.is_open():
		codex_ui.close()
	quest_ui.open(inventory, quests)
	path.clear()


func _toggle_quest_book() -> void:
	if quest_ui == null:
		return
	if quest_ui.is_open():
		quest_ui.close()
	else:
		_open_quest_book()


func _on_quest_button_pressed() -> void:
	_toggle_quest_book()


## 按 F 伐木：先看一眼体力（不够连界面都不用开），够就打开小游戏。
## 2026-12-01 起这里**不再预扣体力**：界面里每砍一刀扣 STAMINA_PER_CHOP，
## 进界面但不动手就不花体力（用户定的口径）。
## 注意：锻造不受体力门槛限制（用户 11-30 拍板），这里只管伐木。
func _try_chop() -> void:
	if stamina < STAMINA_PER_CHOP:
		_show_toast("体力不够，无法采集")
		return
	_open_chop_ui()


## 伐木界面：小游戏（树 + 斧 + 进度 + 体力 + 5 格收获），树仍留在原地，不移除、不存档。
func _build_chop_ui() -> void:
	chop_ui = CHOP_UI_SCRIPT.new()
	chop_ui.name = "ChopUI"
	# 数据都由 main 提供：体力读写、砍一刀、收获入包，界面只负责演出
	chop_ui.stamina_provider = _chop_stamina
	chop_ui.chop_hit_callback = _on_chop_hit
	chop_ui.chop_collect_callback = _on_chop_collect
	add_child(chop_ui)
	# --chop：开局即打开（验收界面；不写存档）
	if "--chop" in OS.get_cmdline_user_args():
		_open_chop_ui()
	# 截图/验收：--chop-run 打开即开砍；--chop-pose=0.78 定格斧头姿态；--chop-loot=N 预置 N 格收获
	for a in OS.get_cmdline_user_args():
		if a == "--chop-run":
			_open_chop_ui()
			chop_ui.debug_start()
		elif a.begins_with("--chop-pose="):
			_open_chop_ui()
			chop_ui.debug_pose(float(a.substr(12)))
		elif a.begins_with("--chop-loot="):
			_open_chop_ui()
			chop_ui.debug_loot(int(a.substr(12)))
		elif a.begins_with("--chop-shake="):
			_open_chop_ui()
			chop_ui.debug_shake(float(a.substr(13)))


func _open_chop_ui() -> void:
	if chop_ui == null or (dialogue != null and dialogue.is_open()):
		return
	if shop_ui != null and shop_ui.is_open():
		return
	if inv_ui != null and inv_ui.is_open():
		inv_ui.set_open(false)
	if quest_ui != null and quest_ui.is_open():
		quest_ui.close()
	if codex_ui != null and codex_ui.is_open():
		codex_ui.close()
	chop_ui.open()
	path.clear()


## 伐木界面读体力（和左上角状态牌同源，不另立真值）。
func _chop_stamina() -> Dictionary:
	return {"cur": stamina, "max": _stamina_max()}


## 砍一刀：体力够才扣 STAMINA_PER_CHOP，返回给界面决定"砍中还是停手"。
## 界面每 0.85 秒调一次；不够就回 ok=false，界面自己停手并给提示。
func _on_chop_hit() -> Dictionary:
	if stamina < STAMINA_PER_CHOP:
		return {"ok": false, "msg": "体力不支，先歇歇（打坐 M / 歇息 R）"}
	stamina -= STAMINA_PER_CHOP
	_on_state_changed()        # 左上角状态牌 + 行囊底栏一起降
	return {"ok": true, "cur": stamina, "max": _stamina_max()}


## 收获入包：伐木界面砍倒（或中途关界面）时把格子里的木材一次性交过来。
func _on_chop_collect(items: Array) -> void:
	if inventory == null:
		return
	var parts: Array = []
	for e in items:
		var id := String((e as Dictionary).get("id", ""))
		var n := int((e as Dictionary).get("count", 0))
		if id == "" or n <= 0:
			continue
		inventory.add(id, n)
		parts.append("%s ×%d" % [ItemDB.display_name(id), n])
	if parts.is_empty():
		return
	_show_toast("收获：" + "、".join(PackedStringArray(parts)))
	_save_game()



## 图鉴：界面 + 右侧「图鉴」木牌（书册图标）。三者互斥，不会同时开两层。
func _build_codex() -> void:
	codex_ui = CODEX_UI_SCRIPT.new()
	codex_ui.name = "CodexUI"
	add_child(codex_ui)
	codex_ui.closed.connect(_on_codex_closed)

	codex_btn = BAG_BUTTON_SCRIPT.new()
	codex_btn.name = "CodexButton"
	codex_btn.title_text = "图鉴"
	codex_btn.glyph = "book"
	codex_btn.anchor_top = 268.0     # 物品 112 / 任务 190 / 图鉴 268
	add_child(codex_btn)
	codex_btn.pressed.connect(_on_codex_button_pressed)

	for a in OS.get_cmdline_user_args():
		if a == "--codex":
			_open_codex()
		elif a.begins_with("--codex-cat="):
			_open_codex()
			codex_ui._cat = a.substr(12)
			codex_ui._sel = ""
			codex_ui.refresh()
		elif a.begins_with("--codex-sel="):
			_open_codex()
			codex_ui._sel = a.substr(12)
			codex_ui.refresh()


func _open_codex() -> void:
	if codex_ui == null or (dialogue != null and dialogue.is_open()):
		return
	if shop_ui != null and shop_ui.is_open():
		return
	if inv_ui != null and inv_ui.is_open():
		inv_ui.set_open(false)
	if quest_ui != null and quest_ui.is_open():
		quest_ui.close()
	codex_ui.open(inventory, discovered)
	path.clear()


func _toggle_codex() -> void:
	if codex_ui == null:
		return
	if codex_ui.is_open():
		codex_ui.close()
	else:
		_open_codex()


func _on_codex_button_pressed() -> void:
	_toggle_codex()


func _on_codex_closed() -> void:
	pass


func _on_bag_button_pressed() -> void:
	if inv_ui == null or (dialogue != null and dialogue.is_open()):
		return
	if shop_ui != null and shop_ui.is_open():
		return
	if quest_ui != null and quest_ui.is_open():
		return
	if codex_ui != null and codex_ui.is_open():
		codex_ui.close()
	inv_ui.toggle()
	path.clear()


## C：角色界面（行囊 → 角色页）。三种情况一条路走完：
##   行囊没开 → 打开并直接落在角色页；开着但在物品页 → 切到角色页；已在角色页 → 关闭。
## 这样 C 既是"看角色"的直达键，也是"退出"的键，不用先 B 再点页签。
func _toggle_character_page() -> void:
	if inv_ui == null or (dialogue != null and dialogue.is_open()):
		return
	if shop_ui != null and shop_ui.is_open():
		return
	if quest_ui != null and quest_ui.is_open():
		return
	if codex_ui != null and codex_ui.is_open():
		codex_ui.close()
	if inv_ui.is_open() and inv_ui._page == "角色":
		inv_ui.set_open(false)
		path.clear()
		return
	if not inv_ui.is_open():
		inv_ui.set_open(true)
	inv_ui._on_tab_pressed("角色")
	path.clear()


func _dir_from_keys() -> Vector2i:
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		return Vector2i(0, -1)
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		return Vector2i(0, 1)
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		return Vector2i(-1, 0)
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		return Vector2i(1, 0)
	return Vector2i.ZERO


func _unhandled_input(event: InputEvent) -> void:
	# 行囊开关：B 打开/关闭，Esc 关闭（界面打开时不再响应点地寻路）
	if event is InputEventKey and event.pressed and not event.echo:
		# 对话中先吃键：F/空格/回车翻页，Esc 中途退出（不结算任务），其余键一律不响应
		if dialogue != null and dialogue.is_open():
			# 选项屏：数字键直选（1..9，够用；选项最多 4 条）
			if event.keycode >= KEY_1 and event.keycode <= KEY_9:
				dialogue.choose(event.keycode - KEY_1)
			elif event.keycode == KEY_F or event.keycode == KEY_SPACE or event.keycode == KEY_ENTER:
				dialogue.advance()
			elif event.keycode == KEY_ESCAPE:
				dialogue.close(false)
			elif event.keycode >= KEY_KP_1 and event.keycode <= KEY_KP_9:
				dialogue.choose(event.keycode - KEY_KP_1)
			get_viewport().set_input_as_handled()
			return
		# 商店开着时吃键：Esc 由 shop_ui 自己关；B / T 不响应，免得行囊/图鉴盖住商店
		if shop_ui != null and shop_ui.is_open():
			if event.keycode == KEY_B or event.keycode == KEY_T:
				get_viewport().set_input_as_handled()
			return
		# 图鉴开着时吃键：T / Esc 关掉，其它键一律不响应
		# （不然图鉴开着还能按 B/J 叠一层，两个 CanvasLayer 抢鼠标）
		if codex_ui != null and codex_ui.is_open():
			if event.keycode == KEY_T or event.keycode == KEY_ESCAPE:
				codex_ui.close()
			get_viewport().set_input_as_handled()
			return
		# 伐木界面开着时吃键：Esc 关掉，F / 空格 开始或停止自动砍，其余键一律不响应
		if chop_ui != null and chop_ui.is_open():
			if event.keycode == KEY_ESCAPE:
				chop_ui.close()
			elif event.keycode == KEY_F or event.keycode == KEY_SPACE:
				chop_ui.toggle_run()
			get_viewport().set_input_as_handled()
			return
		# 任务记事开着时吃键：J 再按一次关掉、Esc 也关；其它键一律不响应
		# （不然 J 开着记事还能按 B 叠一层行囊，两层界面抢鼠标）
		if quest_ui != null and quest_ui.is_open():
			if event.keycode == KEY_J or event.keycode == KEY_ESCAPE:
				quest_ui.close()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_B:
			if inv_ui != null:
				if codex_ui != null and codex_ui.is_open():
					codex_ui.close()
				inv_ui.toggle()
				path.clear()
				get_viewport().set_input_as_handled()
			return
		# C：角色界面（行囊的角色页）。在物品页时按 = 切回角色页，已在角色页时按 = 关闭。
		if event.keycode == KEY_C:
			_toggle_character_page()
			get_viewport().set_input_as_handled()
			return
		# T：图鉴（物品录）。T = 图的拼音首字母，也和 Tab 全景、B 行囊、J 任务分开。
		if event.keycode == KEY_T:
			_toggle_codex()
			get_viewport().set_input_as_handled()
			return
		# J：任务记事（和 B 行囊同样的一条路：toggle → 关掉另一个）
		if event.keycode == KEY_J:
			_toggle_quest_book()
			get_viewport().set_input_as_handled()
			return
		# M：打坐（冥想），跳 1~4 时辰。T 已被图鉴占用，所以不用 T。
		if event.keycode == KEY_M:
			_open_meditation_menu()
			get_viewport().set_input_as_handled()
			return
		# R：原地歇到次日清晨（和陈婆婆家"歇一晚"同一个函数）。
		# 任务链会把陈婆婆的对话占满，休息入口不该被任务挤掉，所以留个随时能用的键。
		if event.keycode == KEY_R:
			_rest_until_morning()
			get_viewport().set_input_as_handled()
			return
		# F11 / Alt+Enter：全屏 / 窗口来回切（Tab 是全景，不要混）
		#   Alt+Enter 是给"笔记本 F 键要按 Fn"或 F11 被系统占用的机器留的后路
		if event.keycode == KEY_F11 or (event.keycode == KEY_ENTER and event.alt_pressed):
			_toggle_fullscreen()
			get_viewport().set_input_as_handled()
			return
		# Tab：全景（整张地图）与跟随视角切换
		# Tab：整张地图「全景」↔ 跟随角色。
		#   全景不再是一闪而过的预览：切进去以后走路、点地寻路都不会把你踢出来，
		#   相机固定在整块地图中心，人可以照常在缩小的画面里走动。
		if event.keycode == KEY_TAB:
			overview = not overview
			if overview:
				_fit_overview()
				_show_toast("全景 · 整张地图（Tab 回到跟随，滚轮调整远近）")
			else:
				cam.zoom = Vector2(play_zoom, play_zoom)
				cam.position_smoothing_enabled = true
				cam.position = player.position
				_show_toast("跟随角色 · 缩放 %.2f×" % play_zoom)
			_save_view_pref()
			get_viewport().set_input_as_handled()
			return
		# 缩放：- = 两键与滚轮等价（没有滚轮 / 触控板也能调）
		if event.keycode == KEY_MINUS or event.keycode == KEY_KP_SUBTRACT:
			_zoom_by_step(-1)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_EQUAL or event.keycode == KEY_KP_ADD:
			_zoom_by_step(1)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and inv_ui != null and inv_ui.is_open():
			inv_ui.set_open(false)
			get_viewport().set_input_as_handled()
			return
		# 全屏时 Esc 回到窗口模式
		if event.keycode == KEY_ESCAPE and _is_fullscreen():
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			get_viewport().set_input_as_handled()
			return
		# F：和当前目标交互（NPC → 说话；伐木点 → 开伐木界面；可拾取物 → 拾取）
		if event.keycode == KEY_F and interact_target != null:
			if interact_target is Npc:
				_talk_to(interact_target)
			elif interact_target is IsoProp and String(interact_target.data.get("interact", "")) == "chop":
				_try_chop()
			else:
				_pick_up(interact_target)
			get_viewport().set_input_as_handled()
			return
		# F9：手动存档（自动存档只在拾取/任务变动时触发，想停在某处再退出就按它）
		if event.keycode == KEY_F9:
			_save_game(true)
			get_viewport().set_input_as_handled()
			return
		# G：网格线开关（白色等距格线 + 物件红色占格框，一起显隐）
		if event.keycode == KEY_G:
			_toggle_grid()
			get_viewport().set_input_as_handled()
			return
	if inv_ui != null and inv_ui.is_open():
		return
	# 伐木界面开着时，滚轮/点地也不能穿透去缩放地图或寻路
	if chop_ui != null and chop_ui.is_open():
		return
	# 任务记事开着时，滚轮/点地也不能穿透去缩放地图或寻路
	if quest_ui != null and quest_ui.is_open():
		return
	# 图鉴同上
	if codex_ui != null and codex_ui.is_open():
		return
	if dialogue != null and dialogue.is_open():
		return
	# 商店开着时滚轮只由 shop_ui 的滚动容器消费，别穿透到地图缩放
	if shop_ui != null and shop_ui.is_open():
		return
	# 滚轮：拉远 / 推近（全景里滚一下就自动切回跟随，省得多按一次 Tab）
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by_step(1)
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by_step(-1)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# 全景里也可以点地寻路：相机会跟着角色在整张图上移动
		var t := screen_to_tile(get_global_mouse_position())
		path = _find_path(Vector2i(px, py), t)


func _is_fullscreen() -> bool:
	var m := DisplayServer.window_get_mode()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


## F11 / Alt+Enter：全屏 / 窗口切换。
## 拉伸用的是 project.godot 里的 stretch/mode=canvas_items + scale_mode=integer + aspect=expand。
## 关键事实：逻辑视口恒为 640×400，所以全屏**不改变构图**，只是每个美术像素放大的倍数跳一档
## （1280×800 → 2.00×；2560×1600 → 4.00×）。aspect 恰好等于 16:10 时 expand 也不会多露地图。
## 想"看见更多地图"用 Tab 全景；想"看清更大"用全屏；两者是不同的东西。
func _toggle_fullscreen() -> void:
	if _is_fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	# 等一帧让窗口尺寸真正生效，再校正全景缩放
	await get_tree().process_frame
	await get_tree().process_frame
	if overview:
		_fit_overview()
	elif cam != null and player != null:
		cam.position = player.position
	# 反馈：一个像素画项目"全屏"= 整数倍放大，这里把实际倍率报出来，
	#   免得"窗口变大了但画面没变"这种错觉分不清是按键没生效还是倍率没跳
	var vis := get_viewport().get_visible_rect().size
	var sc := get_viewport().get_final_transform().get_scale().x
	var tag := "全屏" if _is_fullscreen() else "窗口"
	print("[display] ", tag, "  放大 ", "%.2f" % sc, "×  可见区 ", int(vis.x), "×", int(vis.y))
	_show_toast("%s · 画面放大 %.2f×（可见区 %d×%d）" % [tag, sc, int(vis.x), int(vis.y)])


## 屏幕中上短提示，1.2 秒后淡出。连按同一个键就重播，不会叠一堆 Tween
func _show_toast(msg: String) -> void:
	if toast == null:
		return
	toast.text = msg
	toast.visible = true
	toast.modulate.a = 1.0
	if toast_tw != null and toast_tw.is_valid():
		toast_tw.kill()
	toast_tw = create_tween()
	toast_tw.tween_interval(1.2)
	toast_tw.tween_property(toast, "modulate:a", 0.0, 0.45)
	toast_tw.tween_callback(func() -> void: toast.visible = false)


func _find_path(from: Vector2i, to: Vector2i) -> Array:
	if not walkable(to.x, to.y):
		return []
	var seen := {from: true}
	var prev := {}
	var q: Array = [from]
	while not q.is_empty():
		var cur: Vector2i = q.pop_front()
		if cur == to:
			break
		for d in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
			var nxt: Vector2i = cur + d
			if seen.has(nxt) or not walkable(nxt.x, nxt.y):
				continue
			seen[nxt] = true
			prev[nxt] = cur
			q.append(nxt)
	if not seen.has(to):
		return []
	var out: Array = []
	var c := to
	while c != from:
		out.push_front(c)
		c = prev[c]
	return out


func _try_step(d: Vector2i) -> void:
	if d == Vector2i.ZERO:
		return
	var nx := px + d.x
	var ny := py + d.y
	if not walkable(nx, ny):
		return
	from_tile = Vector2i(px, py)
	to_tile = Vector2i(nx, ny)
	_face_from_step(d)
	moving = true
	mt = 0.0


func _process(delta: float) -> void:
	if moving:
		idle_t = 0.0   # 起步即从待机第 0 帧重新计时，停下时不会跳到半轮
		mt += delta / step_time
		if mt >= 1.0:
			mt = 0.0
			moving = false
			px = to_tile.x
			py = to_tile.y
			from_tile = to_tile
			_update_player_pos(0.0)
			_set_player_frame(0, true)   # 停稳先回待机第 0 帧，再开始计时
			_advance_clock()   # 走完一格 = 过 10 分钟；跨午夜自动进入次日
		else:
			_update_player_pos(mt)
			# 一格走完 = 一轮 6 帧行走循环，脚落地正好对上格子，不会滑步
			_set_player_frame(int(mt * float(PLAYER_FRAMES)))
	else:
		# 待机：站着不动时循环同朝向的呼吸微动（行 10/11/12），不播行走否则像原地踏步
		idle_t += delta
		_set_player_frame(int(idle_t / IDLE_FRAME_TIME) % PLAYER_FRAMES, true)
		# 行囊/商店/记事/对话打开时冻结移动输入（正在走的那一步会走完，不会卡在半格）
		# 商店也算：它是对话关掉之后才开的，早先漏了这一条 → 开着铺子还能用 WASD 走路
		if (inv_ui != null and inv_ui.is_open()) or (dialogue != null and dialogue.is_open()) \
				or (shop_ui != null and shop_ui.is_open()) or (quest_ui != null and quest_ui.is_open()) \
				or (codex_ui != null and codex_ui.is_open()):
			path.clear()
		else:
			var d := _dir_from_keys()
			if d != Vector2i.ZERO:
				path.clear()
				# 全景里照常走路，不再自动切回跟随（"全局观看着玩"就靠这条）
				_try_step(d)
			elif not path.is_empty():
				var nxt: Vector2i = path.pop_front()
				_try_step(nxt - Vector2i(px, py))
	_update_occlusion()
	_update_interact()
	_update_name_labels()
	# 全景模式下相机由 _fit_overview() 决定，这里不能再拉回角色（否则永远看不到整块地图）
	if overview:
		_fit_overview()
	elif cam != null:
		cam.position = player.position


## 交互目标：距角色最近、在触发距离内的 interact 物件 / NPC；切换时更新泛光与提示显隐
func _update_interact() -> void:
	var best: Node2D = null
	var best_d := 1e9
	for p in props:
		if not p.data.has("interact"):
			continue
		var dist: float = p.position.distance_to(player.position)
		if dist <= INTERACT_RANGE and dist < best_d:
			best_d = dist
			best = p
	# NPC 也进同一个"最近目标"竞争：站在包子旁边和站在王婶旁边只差一格时，
	#   谁近跟谁说话，不会出现两个提示同时亮的情况
	for n in npcs:
		var ndist: float = n.position.distance_to(player.position)
		if ndist <= INTERACT_RANGE and ndist < best_d:
			best_d = ndist
			best = n
	# 地上的采集物也进同一个竞争：站在王婶和野菜中间时，谁近就跟谁按 F
	for k in pickups:
		var kdist: float = k.position.distance_to(player.position)
		if kdist <= INTERACT_RANGE and kdist < best_d:
			best_d = kdist
			best = k
	if best == interact_target:
		return
	if interact_target != null and is_instance_valid(interact_target):
		interact_target.set_glow(0.0)
		interact_target.set_prompt(false)
	interact_target = best
	if interact_target != null:
		interact_target.set_glow(1.0)
		interact_target.set_prompt(true)


## 物件名显示：角色走到 3 格内才显现（切比雪夫格距，斜向也算 1 格）
func _update_name_labels() -> void:
	for p in props:
		if p.name_label == null:
			continue
		var dx: int = abs(int(p.data.get("x", 0)) - px)
		var dy: int = abs(int(p.data.get("y", 0)) - py)
		p.set_name_visible(maxi(dx, dy) <= NAME_REVEAL_TILES)


## 拾取：物品入背包，物件从场景移除。
## 参数故意不标类型：桌上包子是 IsoProp、地上野菜是 PickupItem，两者只需要都有
## data / name / set_glow / set_prompt / set_name_visible —— 鸭子类型，不为了一个
## 共同基类去改动已经稳定的 IsoProp。
func _pick_up(p) -> void:
	var item := String(p.data.get("item", ""))
	if item != "":
		inventory.add(item, 1)
		if ItemDB.sell_price(item) > 0:
			_show_toast("拾得「%s」（值 %d 文）" % [ItemDB.display_name(item), ItemDB.sell_price(item)])
		else:
			_show_toast("拾得「%s」" % ItemDB.display_name(item))
	picked_names[String(p.name)] = true      # 存档要记住"这个已经拿走了"
	var fw: int = int(p.data.get("fw", 1))
	var fh: int = int(p.data.get("fh", 1))
	var ax: int = int(p.data.get("x", -1))
	var ay: int = int(p.data.get("y", -1))
	if interact_target == p:
		interact_target = null
	props.erase(p)           # 先从列表移除，重算占格时不再计入被拾取的物件
	pickups.erase(p)
	# 重算 footprint 每格：按地表 + 剩余 block 物件判定。
	# 桌上包子与桌子同格且包子 block=false，拾取后该格仍由桌子占据（不会误解锁）
	for yy in fh:
		for xx in fw:
			var tx := ax - fw + 1 + xx
			var ty := ay - fh + 1 + yy
			if tx >= 0 and ty >= 0 and tx < MAPW and ty < MAPH:
				blocked[ty][tx] = _cell_has_blocker(tx, ty)
	_refresh_grid()          # 物件已移除：同步清掉它的红色占格线
	_play_absorb(p)          # 包子飞向角色、缩小淡出后自行消失
	_sync_quest_views()      # 拿到包子后江湖事进度要跟着变
	_save_game()


## 某格是否应阻挡：地表字符(tr/v) 或任一剩余 block 物件的 footprint 覆盖此格
func _cell_has_blocker(tx: int, ty: int) -> bool:
	if "trv".contains(ROWS[ty].substr(tx, 1)):
		return true
	# NPC 站的格子也算挡：拾取物重算占格时会走到这里，
	#   漏掉这条的话在 NPC 边上捡个东西，NPC 那格就悄悄变成可走的了
	for n in npcs:
		if n.cell() == Vector2i(tx, ty):
			return true
	for q in props:
		if not q.data.get("block", false):
			continue
		var qfw: int = int(q.data.get("fw", 1))
		var qfh: int = int(q.data.get("fh", 1))
		for yy in qfh:
			for xx in qfw:
				if int(q.data.get("x")) - qfw + 1 + xx == tx and int(q.data.get("y")) - qfh + 1 + yy == ty:
					return true
	return false


## 拾取动画：物件脱离场景列表后吸附到角色身上（位移+缩小），到达后淡出并移除
func _play_absorb(p) -> void:
	if p == null or not is_instance_valid(p):
		return
	p.set_glow(0.0)
	p.set_prompt(false)
	p.set_name_visible(false)
	# 吸附点：角色躯干位置（角色锚点在脚下，包子精灵自锚点向上绘制）
	var dst: Vector2 = player.position + Vector2(0.0, -5.0)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(p, "position", dst, ABSORB_TIME)
	tw.parallel().tween_property(p, "scale", Vector2(0.55, 0.55), ABSORB_TIME)
	tw.tween_property(p, "modulate:a", 0.0, ABSORB_FADE)
	tw.tween_callback(p.queue_free)


## 拾取流程自检：靠近包子 → 成为交互目标 + 提示显示 → 拾取 → 入包、占格解锁、
## 吸附动画结束后物件移除；名字只在 3 格内显示
## 用法: godot --headless --path . -- --pick-test
func _pick_test() -> void:
	var fails := 0
	var target: IsoProp = null
	for p in props:
		if String(p.data.get("interact", "")) == "pickup":
			target = p
	if target == null:
		fails += 1
		print("PICKTEST FAIL 找不到可拾取物")
	else:
		var bx: int = int(target.data.get("x", -1))
		var by: int = int(target.data.get("y", -1))
		# 名字距离：远处隐藏、3 格内显示
		var orig_px := px
		var orig_py := py
		px = bx + NAME_REVEAL_TILES + 1
		py = by
		_update_name_labels()
		if target.name_label != null and target.name_label.visible:
			fails += 1
			print("PICKTEST FAIL 名字超出 3 格仍显示")
		px = bx + NAME_REVEAL_TILES
		py = by
		_update_name_labels()
		if target.name_label == null or not target.name_label.visible:
			fails += 1
			print("PICKTEST FAIL 名字在 3 格内未显示")
		px = orig_px
		py = orig_py
		# 站到包子南侧相邻位（+22px，1 格=16px）
		player.position = target.position + Vector2(0, 22.0)
		_update_interact()
		if interact_target != target:
			fails += 1
			print("PICKTEST FAIL 未成为交互目标")
		if target.prompt_label == null or not target.prompt_label.visible:
			fails += 1
			print("PICKTEST FAIL 提示未显示")
		var before := inventory.count_of("baozi")
		# 拾取前先判断该格是否被"包子以外"的东西阻挡（如包子摆在桌上时由桌子占格）
		var had_other_blocker := false
		for q in props:
			if q == target or not q.data.get("block", false):
				continue
			var qfw: int = int(q.data.get("fw", 1))
			var qfh: int = int(q.data.get("fh", 1))
			for yy in qfh:
				for xx in qfw:
					if int(q.data.get("x")) - qfw + 1 + xx == bx and int(q.data.get("y")) - qfh + 1 + yy == by:
						had_other_blocker = true
		_pick_up(target)
		if inventory.count_of("baozi") != before + 1:
			fails += 1
			print("PICKTEST FAIL 物品未入包")
		# 占格按"包子以外"的阻挡动态判断：桌上有桌子挡→仍不可走；摆放后无遮挡→应解锁
		if walkable(bx, by) == had_other_blocker:
			fails += 1
			print("PICKTEST FAIL 拾取后占格状态错误（期望 other_blocker=", had_other_blocker, "）")
		var table_alive := false
		for q in props:
			if q.data.get("name", "") == "桌子":
				table_alive = true
		if not table_alive:
			fails += 1
			print("PICKTEST FAIL 拾取包子后桌子被误删")
		if interact_target != null:
			fails += 1
			print("PICKTEST FAIL 目标未清空")
		if target in props:
			fails += 1
			print("PICKTEST FAIL 物件未从场景列表移除")
		# 吸附动画期间物件仍在场上（有位移），动画结束后才移除
		var start_pos: Vector2 = target.position
		var waited := 0.0
		var moved := false
		while is_instance_valid(target) and waited < 1.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
			if is_instance_valid(target) and target.position.distance_to(start_pos) > 1.0:
				moved = true
		if not moved:
			fails += 1
			print("PICKTEST FAIL 拾取时物件没有吸附位移")
		if is_instance_valid(target):
			fails += 1
			print("PICKTEST FAIL 吸附动画结束后物件未消失")
	print("PICKTEST fails=", fails)
	get_tree().quit()


## 每帧刷新：被建筑/树木挡住时，物件自己渐隐；同时把"在谁前面"换算成玩家的 z。
func _update_occlusion() -> void:
	# ⚠️ 2026-11-21 修"站在墙根/廊下被墙吃掉半个身子"（穿模）：
	#   一栋楼是一整张贴图、按南角锚点一次性绘制 —— 站在正面的人会被整块压住，
	#   而 player_layer 当时只用来"关掉渐隐"，画在谁上面仍由 y-sort 决定，
	#   于是"判定说人在前面、画面说人在后面"，墙根只露一截鞋。
	#   → 现在 player_layer=1 既关渐隐、又真的把人抬到 z=1（画在整栋楼之上）。
	#     两件事必须同时发生：只抬 z 会边透明边踩人，只关渐隐就是这 bug。
	var front := false
	for p in props:
		# 角色明确站在物件"前面"（player_layer=1）时不渐隐：否则身前的房子会莫名变透明。
		# 其余情况只要"物件像素压住头肩"就渐隐 —— 逐格深度判定对带出檐的宽建筑太严，
		# 站在墙角斜后一格时列深度只差 1 格，会被判成没挡、人却被墙面盖住半个身子。
		var l: int = p.player_layer(player.position)
		if l == 1:
			p.set_occluded(false, player.position)
			# 只有"被它实打实压住一大片"（≥15% 的自身像素）才值得为它抬 z。
			# 抬 z 是全局的：为一块只擦到衣角 2% 的石头抬到 1，人就会浮到旁边那栋
			# 屋顶上（实测：站房子北侧，巨石判 1、重叠 2.5%，人就站到瓦片上了）。
			if p.pixel_overlap(player.position) >= FRONT_LIFT_OVERLAP:
				front = true
		else:
			p.set_occluded(p.is_blocking_view(player.position)
				or p.covers_char(player.position), player.position)
	_update_player_layering(front)


## NPC 是否站在玩家前面（y 更大 = 更靠镜头）且两人在屏幕上有交叠。
## 范围按角色实体矩形给：身宽 16 帧像素 ×2 = 32，身高 36×2 = 72，
## 所以水平 40、垂直 60 以内就算"压住了"。
func _npc_in_front_of_player(n) -> bool:
	var dx: float = absf(n.position.x - player.position.x)
	var dy: float = n.position.y - player.position.y
	return dy > 0.5 and dy < 60.0 and dx < 40.0


## 玩家的 z：只在"确实站在某个物件正面"时抬到 1，其余一律 0 交给 y-sort。
##
## 走过的弯路（别再回去）：
##   1) 有物件判 -1 就把玩家压成 z=-1 → 沉到所有 z=0 的物件下面。
##      站在石头跟前，只因为地图另一头有栋房子把判定拉成 -1，就被身后的石头盖住
##      （"石头放到一边就正常"就是这个原因）。→ 永远不压 -1。
##   2) 早期 player_layer 只看包围矩形（民居 460×561 含大片透明天空），
##      人离墙 3 格也判"在前面" → z=+1 → 浮到瓦片上。
##      现在它要过"实心像素重叠 >0.01"和"逐列深度"两道门槛，"在正面"才为 1，
##      站到楼后就是 -1（走渐隐），所以不会再出现浮到屋顶。
func _update_player_layering(front: bool) -> void:
	var z := 1 if front else 0
	player.z_index = z
	# ⚠️ NPC 必须跟玩家**同一层**，否则两边都会错，而且错法相反：
	#   · 玩家被房子抬到 z=1、NPC 留 z=0 → 玩家明明站在她身后，却整个人画在她身上
	#     （连她头顶的名字都被盖住）——用户第一次报的"人头插进老太太身体"。
	#   · 反过来把玩家压回 z=0 也不对：房子 z=0，于是墙又把人吃掉半个身子
	#     ——用户第二次报的"在房子前面走动会穿模"。
	#   所以做法是：玩家被抬，就**把站在他前面的 NPC 一起抬**，让 y-sort 判前后。
	#   站在他身后的 NPC 保持 0（否则她会浮到挡住她的房子屋顶上）。
	for n in npcs:
		n.z_index = z if _npc_in_front_of_player(n) else 0


func _update_player_pos(t: float) -> void:
	var gx := lerpf(float(from_tile.x), float(to_tile.x), t)
	var gy := lerpf(float(from_tile.y), float(to_tile.y), t)
	player.position = Vector2(iso_x(gx, gy), iso_y(gx, gy))


# ---------------- 截图 ----------------
## --bag-pick=id：在背包里按 id 找到那一格并选中（截图验证详情栏用）。
## 由 --bag-pick 参数 call_deferred 过来，确保 --give 之类"更晚执行"的参数已经生效。
func _dbg_pick_item(want: String) -> void:
	if inv_ui == null or inventory == null:
		return
	for i in inventory.slots.size():
		var s: Dictionary = inventory.slots[i]
		if not s.is_empty() and String(s.get("id", "")) == want:
			inv_ui._selected = i
			inv_ui._selected_id = want
			inv_ui._refresh()
			return
	print("PICK 包里没有 ", want)


## 调试开关 --tap-tag：布局跑完后，往姓名便签中心推一次**真实鼠标点击**。
## 为什么需要它：--test 走 headless，容器不走布局、各控件的 global rect 都停在容器原点，
## 模拟不了点击 —— 只有带 --shot 的正常运行才验得了"便签真的点得到"。
## 2026-11-26 就是靠它定位到：右侧装备列的容器排在立绘卡片之后、压在上层，
## 把探出卡片外的便签那一段点击吞了（`hovered` 命中的是那个 VBox 而不是 NameTag）。
func _dbg_tap_tag() -> void:
	var tag := inv_ui.find_child("NameTag", true, false) as Control
	if tag == null:
		print("TAP 找不到 NameTag")
		return
	var vp := get_viewport()
	# get_global_rect 是 canvas 坐标（640×400），push_input 要窗口坐标（1280×800），
	# 中间隔着 content_scale —— 不乘 final_transform，点会落到左上角去。
	var ctr_win := vp.get_final_transform() * tag.get_global_rect().get_center()
	var mv := InputEventMouseMotion.new()
	mv.position = ctr_win
	mv.global_position = ctr_win
	vp.push_input(mv)
	var hit := vp.gui_get_hovered_control()
	# 顺手验两列装备槽仍可点：列容器改成 IGNORE 之后，子按钮不能被一起放过。
	var probes := ["EquipSlot_左上0", "EquipSlot_右上0"]
	var probe_hits := []
	for pname in probes:
		var slot := inv_ui.find_child(pname, true, false) as Control
		if slot == null:
			probe_hits.append(pname + "=缺")
			continue
		var sp := vp.get_final_transform() * slot.get_global_rect().get_center()
		var mv2 := InputEventMouseMotion.new()
		mv2.position = sp
		mv2.global_position = sp
		vp.push_input(mv2)
		var h2 := vp.gui_get_hovered_control()
		probe_hits.append(pname + "=" + (h2.name if h2 != null else "<null>"))
	# 回到便签，再真正按一下
	vp.push_input(mv)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = ctr_win
		ev.global_position = ctr_win
		vp.push_input(ev)
	print("TAP 便签命中=", hit.name if hit != null else "<null>",
		" 切换后=", inv_ui._bust_pixel_mode, " 槽位命中=", probe_hits)


func _capture() -> void:
	# --shot=full：拉远相机俯瞰整张地图（验证物件落位用）；默认跟角色视角
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot=full"):
			overview = true
			_fit_overview()
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://render")
	# --shot-name=<文件名>：存档到独立文件，不覆盖 game.png（截图对比用）。
	var fname := "game.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-name="):
			fname = a.substr("--shot-name=".length())
	var err := img.save_png("res://render/" + fname)
	print("CAPTURE err=", err, " path=res://render/", fname, " size=", img.get_width(), "x", img.get_height())
	get_tree().quit()


## 抓拾取吸附动画的中间帧（验证位移效果用）
## 用法: godot --path . -- --shot-absorb [--at=x,y]
func _capture_absorb() -> void:
	for p in props.duplicate():
		if String(p.data.get("interact", "")) == "pickup":
			_pick_up(p)
			break
	await get_tree().create_timer(0.13).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://render")
	var err := img.save_png("res://render/absorb.png")
	print("ABSORB SHOT err=", err, " size=", img.get_width(), "x", img.get_height())
	get_tree().quit()


# ================= NPC / 对话 / 任务 / 存档 =================
# 这一整块是"让玩家有理由走"的最小闭环：
#   王婶发任务 → 桌上拿包子（原有拾取） → 走到镇西交给陈婆婆 → 得铜钱
# 状态只有三档（Q0 未接 / Q1 进行中 / Q2 已完成），全部对话分支都由
# quests + 背包有没有包子这两个事实推出来，不做额外的"剧情脚本"。

## 截图/自检/导出这些"跑一次就退"的场合不读不写存档
func _save_allowed_by_cli() -> bool:
	# 任何 --script 工具（截图/探针/裁图）一律不碰玩家存档。
	# 这些脚本常会 inventory.add 塞测试物品再触发穿脱，以前只查 user args 漏掉了，
	# 结果 --out=... 之类参数把测试物品真写进了 save.json。--script 在引擎参数里。
	for a in OS.get_cmdline_args():
		if a == "--script":
			return false
	var args := OS.get_cmdline_user_args()
	if args.has("--nosave"):
		return false
	for a in args:
		if a.begins_with("--shot") or a.begins_with("--dump"):
			return false
		if a.begins_with("--track="):
			return false
		if a in ["--test", "--pick-test", "--fade-test", "--quest-test", "--save-test",
				"--shop-test", "--day-test", "--codex-test", "--martial-test", "--derived-test",
				"--wudao-test", "--skill-test", "--economy-test", "--chop-test", "--relationship-test",
				"--journal-test", "--use-test", "--level-test", "--encounter-test",
				"--ai-test", "--manifest", "--bag", "--codex"]:
			return false
		# --shop 是调试入口：手动掀开菜单看效果，不该顺手改玩家真档
		if a == "--shop" or a.begins_with("--shop="):
			return false
	return true


func _build_npcs() -> void:
	for cfg in NPCS:
		var n := Npc.new()
		n.name = "Npc_" + String(cfg["id"])
		n.position = tile_center(int(cfg["x"]), int(cfg["y"]))
		n.setup(cfg)
		entity_layer.add_child(n)
		npcs.append(n)
	_apply_npc_block()


## NPC 各占一格：写进 blocked，玩家就撞不过去了
## 只挡 NPC 自己脚站的这一格。
##
## 走过的弯路（别再回去）：曾经把屏幕正上/正下那两格（格坐标 ±1,±1）也堵掉，想让玩家
## 永远站不到"和她同一条竖线"的位置 —— 结果玩家**没法从她身后走过**，等于凭空多了两堵
## 看不见的墙，比穿模更难受（用户当场否掉）。
##
## 正确做法是让遮挡关系正确，而不是禁止站位：角色实体 16×36 帧像素 → ×2 = 32×72 屏幕像素，
## 比一格菱形（64×32）高得多，所以站在她身后会被她挡住大半身子 —— 这是"人挡人"的正常表现，
## 不是穿模。穿模指的是"人在她后面，却整个人画在她身上"，那是 z 序错了，见 `_npc_in_front()`。
func _apply_npc_block() -> void:
	for n in npcs:
		var c: Vector2i = n.cell()
		if c.x < 0 or c.y < 0 or c.x >= MAPW or c.y >= MAPH:
			continue
		blocked[c.y][c.x] = true
		blocked_src[c] = "NPC " + String(n.data.get("name", ""))


## 地上的采集物。节点名固定成 "Pickup_<id>"，存档靠这个名字记"这株已经捡过了"。
## 不写 blocked：草丛是能踩过去的，不该挡人。
func _build_pickups() -> void:
	for cfg in PICKUPS:
		var id := String(cfg["id"])
		var nm := "Pickup_" + id
		var it := PickupItem.new()
		it.name = nm
		it.position = tile_center(int(cfg["x"]), int(cfg["y"]))
		it.setup(cfg)
		entity_layer.add_child(it)
		pickups.append(it)


## 效果按"穿上了"算，不再看背包里有没有 —— 穿脱后和读档后都要重算。
## 草鞋加速看鞋子槽、背篓扩容看背包槽；inventory.resize 内部有 used_slots 保底，
## 容量不会因为卸下背篓而把装不下的物品吞掉。
func _apply_wear() -> void:
	if equipment == null:
		return
	step_time = STEP * _walk_speed_mult()
	# resize() 收的是"每类格数"，不是总格数。以前这里传的是 (18+加成)*6，
	# 靠 resize 内部的 clampi(…,24) 把 144 截成 24 才没出问题；
	# 2026-11-27 上限放宽到 90 后，144 会被截成 90 —— 必须按每类传。
	var per_cat := INVENTORY_BASE + _bag_bonus()
	if inventory.cat_cap != per_cat:
		inventory.resize(per_cat)


## 界面点"穿上/卸下"走这里：背包增减和槽位状态一次改完，避免两边各记一份。
## 穿上时若该槽已有旧物，旧物先退回背包（背包格子先腾出来再放新的）。
func _on_wear_requested(action: String, id_or_slot: String) -> void:
	if equipment == null:
		return
	if action == "equip":
		var target: String = equipment.slot_of(id_or_slot)
		if target.is_empty() or inventory.count_of(id_or_slot) <= 0:
			_show_toast("这件东西穿不上")
			return
		var old: String = equipment.item_at(target)
		# 先卸旧物腾位：槽位被占时背包必须先有空位放旧物，否则 remove 新物会溢出。
		if not old.is_empty():
			if inventory.used_slots() >= inventory.capacity:
				inventory.resize(inventory.capacity + 1)
			inventory.add(old, 1)
		inventory.remove(id_or_slot, 1)
		equipment.equip(id_or_slot)
		_apply_wear()
		_show_toast("穿上 %s" % ItemDB.display_name(id_or_slot))
	elif action == "unequip":
		var id: String = equipment.unequip(id_or_slot)
		if id.is_empty():
			return
		# 卸背篓前容量还是 65，先加回去再让 _apply_wear 缩回基础容量。
		inventory.add(id, 1)
		_apply_wear()
		_show_toast("卸下 %s" % ItemDB.display_name(id))
	else:
		return
	_save_game(true)


func _build_dialogue() -> void:
	dialogue = DialogueUI.new()
	dialogue.name = "Dialogue"
	add_child(dialogue)
	dialogue.closed.connect(_on_dialogue_closed)
	dialogue.chosen.connect(_on_dialogue_chosen)


func _npc_by_id(id: String) -> Npc:
	for n in npcs:
		if String(n.data.get("id", "")) == id:
			return n
	return null


## 跟一个 NPC 说话：双方都转向对方，然后按当前任务状态挑一组台词
## 关系页送礼请求：扣 1 件物品 → relationship.gift（送对大幅/送错小幅，日常封顶80）
## → 存档 → toast。扣物品走真 remove，会触发图鉴/背包刷新，不绕过任何系统。
func _on_relation_gift(npc_id: String, item_id: String) -> void:
	if relationship == null or inventory == null:
		return
	if inventory.count_of(item_id) <= 0:
		_show_toast("背包里没有「%s」" % ItemDB.display_name(item_id))
		return
	inventory.remove(item_id, 1)
	var result: Dictionary = relationship.gift(npc_id, item_id)
	var delta := int(result.get("delta", 0))
	if delta <= 0:
		_show_toast("%s 没有收下「%s」" % [relationship.name_of(npc_id), ItemDB.display_name(item_id)])
	elif bool(result.get("liked", false)):
		_show_toast("%s 很喜欢「%s」· 好感 +%d" % [relationship.name_of(npc_id), ItemDB.display_name(item_id), delta])
	else:
		_show_toast("%s 收下了「%s」· 好感 +%d" % [relationship.name_of(npc_id), ItemDB.display_name(item_id), delta])
	if bool(result.get("capped", false)):
		_show_toast("日常相处最多到信赖满 · 再往上须靠专属剧情")
	_save_game()


## 关系页交谈/切磋/邀请请求：本期交谈能触发就触发（走现有对话），
## 切磋/邀请给明确占位提示（战斗/队伍系统尚未落地）。
func _on_relation_talk(npc_id: String, action: String) -> void:
	if action == "talk":
		for n in npcs:
			if n != null and String(n.data.get("id", "")) == npc_id:
				_talk_to(n)
				return
		_show_toast("先到镇上找到 %s 再交谈" % (relationship.name_of(npc_id) if relationship != null else npc_id))
	elif action == "spar":
		_show_toast("切磋玩法待战斗系统完成后开放")
	else:
		_show_toast("邀请入队待伙伴系统完成后开放")


## 使用消耗品 —— 物品页「使用」按钮的唯一入口。
## 数值全读 ItemStats.STATS，不在这里另写一份；规则（用户 2026-12-01 拍板）：
##   · 有真效果的（体力 / 心情 / 铜钱）→ 当场结算并扣 1 件；
##   · 要气血 / 真气 / 解状态的（金疮药、回气丹、药酒）→ 战斗系统没接，
##     玩家身上既没有掉血也没有消耗，只给提示、**不扣件**；
##   · 一点效果都没有的（药方）→ 同样只提示、不扣件。
## 满值也先不扣：体力已满再啃干粮是浪费，宁可让玩家留着。
func _on_use_item(id: String) -> Dictionary:
	if inventory == null:
		return {"ok": false, "msg": ""}
	if ItemMeta.category_of(id) != "consum":
		return {"ok": false, "msg": "这件东西不是拿来用的"}
	if inventory.count_of(id) <= 0:
		return {"ok": false, "msg": "背包里没有「%s」" % ItemDB.display_name(id)}
	var item_name := ItemDB.display_name(id)
	var stats: Dictionary = ITEM_STATS.of(id)
	var msg := ""
	if stats.has("hp_restore") or stats.has("mp_restore") or stats.has("cure"):
		msg = "身无伤病，用不上「%s」" % item_name
		_show_toast(msg)
		return {"ok": false, "msg": msg}
	if stats.is_empty():
		msg = "「%s」眼下还用不上" % item_name
		_show_toast(msg)
		return {"ok": false, "msg": msg}

	var parts: Array = []
	var stam_add := int(stats.get("stamina", 0))
	if stam_add > 0:
		var stam_before := stamina
		stamina = mini(stamina + stam_add, _stamina_max())
		var stam_real := stamina - stam_before
		if stam_real > 0:
			parts.append("体力 +%d" % stam_real)
	if stats.has("mood") and mood != null:
		var mood_before: int = mood.value
		mood.add(int(stats.get("mood", 0)), "使用" + item_name)
		var mood_real: int = mood.value - mood_before
		if mood_real > 0:
			parts.append("心情 +%d" % mood_real)
	var coin := 0
	if stats.has("money"):
		coin = int(stats.get("money", 0))
	elif stats.has("money_min"):
		var lo := int(stats.get("money_min", 0))
		coin = randi_range(lo, maxi(lo, int(stats.get("money_max", lo))))
	if coin > 0:
		inventory.add("copper_coin", coin)
		parts.append("铜钱 +%d" % coin)

	if parts.is_empty():
		msg = "眼下用不上「%s」" % item_name
		_show_toast(msg)
		return {"ok": false, "msg": msg}

	inventory.remove(id, 1)
	msg = "用了「%s」· %s" % [item_name, " · ".join(PackedStringArray(parts))]
	_show_toast(msg)
	_on_state_changed()   # 体力/心情/铜钱都动了：状态牌 + 行囊底栏一起刷
	_save_game()
	return {"ok": true, "msg": msg}



func _talk_to(n: Npc) -> void:
	if dialogue == null or dialogue.is_open():
		return
	# 发现机制：对话过即记进关系册（隐藏制，只有说过话的人才出现在关系页）
	if relationship != null:
		relationship.discover(String(n.data.get("id", "")))
	n.face_toward(Vector2i(px, py))
	var d: Vector2i = n.cell() - Vector2i(px, py)
	if d != Vector2i.ZERO:
		_face_from_step(d)
		_set_player_frame(0)
	path.clear()
	var r := _npc_pages(n)
	dialogue.open(String(n.data.get("name", "")), r.get("pages", []), String(r.get("action", "")))


## 台词表：返回 {pages: [每屏一句], action: 看完后要结算的事}
## action 为空 = 纯闲聊，不改任何状态
## 具体台词全在 scripts/quest_db.gd，这里只负责"按优先级挑该说哪一屏"：
##   ① 该 NPC 参与的、进行中的任务（giver 或 turnin 都算）
##   ② 该 NPC 能发布的新任务（前置已完成）
##   ③ 已完成任务的收尾台词（倒序：后完成的优先，不然新任务做完看不到自己的结语）
##   ④ 都没有 → 没词的默认一句
func _npc_pages(n: Npc) -> Dictionary:
	var nid := String(n.data.get("id", ""))
	var count_of := func(item: String) -> int: return inventory.count_of(item)
	var state_of := func(qid: String) -> int: return int(quests.get(qid, QuestDB.Q0))

	# ① 进行中
	for qid in QuestDB.ORDER:
		if int(quests.get(qid, QuestDB.Q0)) != QuestDB.Q1:
			continue
		var e := QuestDB.entry(qid, nid, QuestDB.Q1, count_of)
		if not e.is_empty():
			return _entry_to_pages(qid, e)
	# ② 可接
	for qid in QuestDB.ORDER:
		if int(quests.get(qid, QuestDB.Q0)) != QuestDB.Q0:
			continue
		if not QuestDB.available(qid, state_of):
			continue
		var e2 := QuestDB.entry(qid, nid, QuestDB.Q0, count_of)
		if not e2.is_empty():
			return _entry_to_pages(qid, e2)
	# ③ 已完成的收尾（倒序）
	var done: Array = QuestDB.ORDER.duplicate()
	done.reverse()
	for qid in done:
		if int(quests.get(qid, QuestDB.Q0)) != QuestDB.Q2:
			continue
		var e3 := QuestDB.entry(qid, nid, QuestDB.Q2, count_of)
		if not e3.is_empty():
			return _entry_to_pages(qid, e3)
	return {"pages": ["……"], "action": ""}


## 表里的 "accept"/"deliver" 带上任务 id 变成结算指令，其它 action 原样透传
## （open_shop / rest_offer 这类是 main 自己的特殊行为）。
func _entry_to_pages(qid: String, e: Dictionary) -> Dictionary:
	var act := String(e.get("action", ""))
	match act:
		"accept":
			act = "quest_accept:" + qid
		"deliver":
			act = "quest_deliver:" + qid
	return {"pages": e.get("pages", []), "action": act}


# ---------------- 王婶的铺子 ----------------
## 对话只留一个入口：选了就开独立商店界面（左边买/右边卖，图标+价格一目了然）。
## 早期把每件商品塞进对话选项，7 件货一列就超出对话框，还看不到图标和价钱 —— 已废弃。
## _open_sell_menu/_open_buy_menu 保留仅作兼容（自检里 buy:/sell: 老路径仍会走）。
func _open_shop(n) -> void:
	if n == null:
		return
	dialogue.open_choices(String(n.data.get("name", "")), "", [
		{"label": "看看铺子（买卖山货）", "action": "shop_buy"},
		{"label": "没事了", "action": ""},
	])


func _open_sell_menu(n) -> void:
	if n == null:
		return
	var ids := _sellable_ids()
	if ids.is_empty():
		dialogue.open_choices(String(n.data.get("name", "")), "你身上没山货呀。",
			[{"label": "回去", "action": "shop_back"}])
		return
	var choices: Array = []
	for id in ids:
		var c := inventory.count_of(id)
		choices.append({
			"label": "卖 %s ×%d（%d 文）" % [ItemDB.display_name(id), c, ItemDB.sell_price(id) * c],
			"action": "sell:" + id,
		})
	choices.append({"label": "不卖了", "action": "shop_back"})
	dialogue.open_choices(String(n.data.get("name", "")), "让我瞧瞧……", choices)


func _open_buy_menu(n) -> void:
	if n == null:
		return
	# 文档 §2：夜晚商店关门。只锁对话买货入口，shop_ui 不动，白天自检不受影响。
	if _period_of_hour(clock_min / 60.0) == "夜晚":
		dialogue.open_choices(String(n.data.get("name", "")),
			"铺子打烊了，明早再来吧。", [{"label": "回去", "action": "shop_back"}])
		return
	var coin := inventory.count_of("copper_coin")
	var choices: Array = []
	for id in SHOP_STOCK:
		if inventory.count_of(id) > 0:
			continue                     # 已经有的不再列：这东西不能丢，买第二件没意义
		var price := ItemDB.buy_price(id)
		if coin < price:
			continue                     # 买不起就不摆出来，避免"选了没反应"
		choices.append({
			"label": "买 %s（%d 文）" % [ItemDB.display_name(id), price],
			"action": "buy:" + id,
		})
	if choices.is_empty():
		dialogue.open_choices(String(n.data.get("name", "")),
			"该置办的都置办了，剩下的钱先揣着吧。",
			[{"label": "回去", "action": "shop_back"}])
		return
	choices.append({"label": "不买了", "action": "shop_back"})
	dialogue.open_choices(String(n.data.get("name", "")), "铜钱 %d 文。要点什么？" % coin, choices)


## 背包里真正能出手的东西（按 HARVEST_ORDER 排，且数量 > 0）
func _sellable_ids() -> Array:
	var out: Array = []
	for id in HARVEST_ORDER:
		if ItemDB.sell_price(id) > 0 and inventory.count_of(id) > 0:
			out.append(id)
	return out


var _last_shop_msg := ""        # 最近一次买卖的反馈，界面状态条和 toast 共用

## 卖一件山货（全部数量）。界面和对话自检共用这条结算。
func _do_sell(id: String) -> void:
	var c := inventory.count_of(id)
	var gain := ItemDB.sell_price(id) * c
	if c > 0 and gain > 0:
		inventory.remove(id, c)
		inventory.add("copper_coin", gain)
		_last_shop_msg = "卖出 %s ×%d，得 %d 文" % [ItemDB.display_name(id), c, gain]
		_show_toast(_last_shop_msg)
		_save_game()
	else:
		_last_shop_msg = "这东西铺子不收。"


## 买一件商品。界面和对话自检共用这条结算。
func _do_buy(id: String) -> void:
	var price := ItemDB.buy_price(id)
	if price > 0 and inventory.count_of("copper_coin") >= price:
		inventory.remove("copper_coin", price)
		inventory.add(id, 1)
		# 真穿脱：买回来只是进包，草鞋/背篓要在角色页装备栏穿上才生效。
		_last_shop_msg = "买下「%s」（-%d 文）· 到角色页穿上才生效" % [ItemDB.display_name(id), price]
		_show_toast(_last_shop_msg)
		_save_game()
	else:
		_last_shop_msg = "铜钱不够。"


## 选项结算。商品买卖已搬进独立商店界面，这里只留对话流程类的 action；
## 但保留 buy:/sell: 分支做兼容（自检和老存档的对话路径仍能走）。
func _on_dialogue_chosen(_index: int, action: String) -> void:
	var n := _npc_by_id("wangshe")
	if action == "rest_yes":
		_rest_until_morning()
		return
	match action:
		"shop_sell":
			_open_shop_ui()         # 改为打开独立商店界面（不再塞进对话选项）
			return
		"shop_buy":
			_open_shop_ui()
			return
		"shop_back":
			_open_shop(n)
			return
	if action.begins_with("sell:"):
		_do_sell(action.substr(5))
		if shop_ui == null or not shop_ui.is_open():
			_open_sell_menu(n)
		return
	if action.begins_with("buy:"):
		_do_buy(action.substr(4))
		if shop_ui == null or not shop_ui.is_open():
			_open_buy_menu(n)
		return
	# 空 action = "没事了"，直接收摊（对话已经关了）
	_save_game()


func _on_dialogue_closed(action: String) -> void:
	if action == "":
		return
	match action:
		"open_shop":
			_open_shop(_npc_by_id("wangshe"))
			return
		"rest_offer":
			# 陈婆婆家过夜入口：给个选择，不强制（Esc 关掉也不结算）
			dialogue.open_choices("陈婆婆", "屋里铺盖现成，要不要歇一晚？", [
				{"label": "歇一晚（明日山货再生）", "action": "rest_yes"},
				{"label": "再逛逛", "action": ""},
			])
			return
	if action.begins_with("quest_accept:"):
		_quest_accept(action.substr(13))
	elif action.begins_with("quest_deliver:"):
		_quest_deliver(action.substr(14))
	elif action.begins_with("meditate:"):
		_meditate(int(action.substr(9)))
	_sync_quest_views()
	_save_game()


## 接任务：只有"未接"才生效，重复说话不会重置进度。
func _quest_accept(qid: String) -> void:
	if int(quests.get(qid, QuestDB.Q0)) != QuestDB.Q0:
		return
	quests[qid] = QuestDB.Q1
	_show_toast(String(QuestDB.QUESTS.get(qid, {}).get("accept_toast", "接受任务")))


## 交任务：状态必须是进行中、且包里真凑齐了东西才结算（防对话和背包状态不同步）。
func _quest_deliver(qid: String) -> void:
	if int(quests.get(qid, QuestDB.Q0)) != QuestDB.Q1:
		return
	var q: Dictionary = QuestDB.QUESTS.get(qid, {})
	var need: Dictionary = q.get("need", {})
	var need_item := String(need.get("item", ""))
	var need_n := int(need.get("count", 1))
	if need_item != "" and inventory.count_of(need_item) < need_n:
		return
	if need_item != "":
		inventory.remove(need_item, need_n)
	for r in q.get("reward", []):
		inventory.add(String((r as Dictionary).get("item", "")), int((r as Dictionary).get("count", 1)))
	quests[qid] = QuestDB.Q2
	if mood != null:
		mood.add(3, "完成任务")   # 文档 §3：完成好事 +心情
	_show_toast(String(q.get("done_toast", "任务完成")))


## 任务状态变化的唯一同步口。
## 旧的右上角任务条已移除（和追踪 HUD 重复：一样是「现在该干什么」，还多占一行），
## 任务进度改成只在「江湖事 → 任务」详情里看；主界面只保留玩家手动追踪的 3 条。
## 所以这里不画任何字，只做两件副作用：江湖事解锁条件、追踪 HUD 刷新。
func _sync_quest_views() -> void:
	_sync_journal_unlocks()
	_update_tracked_hud()


# ---------------- 日循环 ----------------
## 天色层：一个全屏 ColorRect，吃掉整个视口，叠在世界之上、HUD/对话之下。
## 用 layer 5 而不是画在 Node2D 里——这样相机移动时它始终铺满屏幕，
## 而 HUD(10)/物品按钮(12)/行囊(20)/对话(30) 都盖在它上面，天色不会压暗文字。
func _build_day_tint() -> void:
	day_tint = ColorRect.new()
	day_tint.name = "DayTint"
	day_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	day_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	var cl := CanvasLayer.new()
	cl.layer = 5
	cl.add_child(day_tint)
	add_child(cl)


## 十二时辰：子丑寅卯辰巳午未申酉戌亥，两小时一换。
## 用 clock_min 落到 [0,24) 再除 2，开局 8:00 = 辰时。
const SHICHEN := ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]

## 文档里的四时段：12 时辰正好切成 4 段，清晨/白天/黄昏/夜晚。
## 边界按小时算：5-9 清晨（卯辰）／9-17 白天（巳午未申）／17-19 黄昏（酉）／其余夜晚。
func _period_of_hour(h: float) -> String:
	if h >= 5.0 and h < 9.0:
		return "清晨"
	if h >= 9.0 and h < 17.0:
		return "白天"
	if h >= 17.0 and h < 19.0:
		return "黄昏"
	return "夜晚"


func _hour_index() -> int:
	var h := fmod(clock_min / 60.0, 24.0)
	if h < 0.0:
		h += 24.0
	# 23:00-01:00 算子时：先把小时 +1 再整除 2
	return int(floor(h + 1.0)) / 2 % 12


func _clock_text() -> String:
	var h := fmod(clock_min / 60.0, 24.0)
	if h < 0.0:
		h += 24.0
	var hh := int(floor(h))
	var mm := int(round((h - float(hh)) * 60.0))
	if mm >= 60:
		mm = 0
		hh = (hh + 1) % 24
	return "%02d:%02d" % [hh, mm]


## 天色：在 SKY_KEYS 相邻两帧之间按当前时刻线性插值。
func _sky_color() -> Color:
	var h := fmod(clock_min / 60.0, 24.0)
	if h < 0.0:
		h += 24.0
	for i in range(SKY_KEYS.size() - 1):
		var a: Array = SKY_KEYS[i]
		var b: Array = SKY_KEYS[i + 1]
		var t0 := float(a[0])
		var t1 := float(b[0])
		if h >= t0 and h <= t1:
			var f := (h - t0) / (t1 - t0) if t1 > t0 else 0.0
			return (a[1] as Color).lerp(b[1] as Color, f)
	return SKY_KEYS[0][1] as Color


## 每走完一格推进时钟；跨过午夜则天数 +1、采集物再生。
func _advance_clock() -> void:
	clock_min += MIN_PER_STEP
	if clock_min >= DAY_MINUTES:
		clock_min -= DAY_MINUTES
		game_day += 1
		_regrow_pickups()
		_show_toast("天亮了 · 第 %d 天，山货重新长出来了" % game_day)
	_refresh_day()


## 时辰条 + 天色一起刷新（读档、歇息、走格后都走这里）
func _refresh_day() -> void:
	if hour_hud != null:
		hour_hud.text = "第 %d 天 · %s时·%s · %s · M 打坐 · R 歇息" % [
			game_day, SHICHEN[_hour_index()], _period_of_hour(clock_min / 60.0), _clock_text()]
	if day_tint != null:
		day_tint.color = _sky_color()


## 年龄：文档说每过一年 +1 岁。一年按 365 游戏日算，day 是真源，不另存 age。
func _age() -> int:
	return 18 + (game_day - 1) / 365


## 体力系统.md §2：采集（含伐木）每次消耗 20；§4 自然恢复每时辰 +5。
## 伐木 2026-12-01 改成小游戏后：体力按**刀**扣（每刀 5，一棵 5 刀共 25，和原来一次 20 同一量级），
## 所以 STAMINA_PER_CHOP 是唯一口径，不再有"按 F 一次扣 20"的常量。
const STAMINA_PER_CHOP := 5
const STAMINA_PER_HOUR := 5

## 体力上限：体力系统.md §1，体质 10 → 150，40 封顶 300。
func _stamina_max() -> int:
	if attributes == null:
		return 150
	return mini(100 + attributes.value("constitution") * 5, 300)


## 声望 5 档成语（用户 11-30 拍板：左上角只显示成语，不显示数字）。
## 档位：0 默默无闻 / 1-19 初露锋芒 / 20-49 声名鹊起 / 50-79 名震一方 / 80+ 威震江湖。
func _reputation_phrase(v: int) -> String:
	if v >= 80:
		return "威震江湖"
	if v >= 50:
		return "名震一方"
	if v >= 20:
		return "声名鹊起"
	if v >= 1:
		return "初露锋芒"
	return "默默无闻"


## 左上角状态牌的数据源（status_hud.provider）；和行囊底栏同源，不另立真值。
func _status_hud_data() -> Dictionary:
	var coin := inventory.count_of("copper_coin") if inventory != null else 0
	return {
		"stamina": stamina,
		"stamina_max": _stamina_max(),
		"mood_value": mood.value if mood != null else 70,
		"mood_state": mood.state() if mood != null else "平常",
		"mood_tint": mood.tint() if mood != null else Color("ece2c8"),
		"coin": coin,
		"spirit": spirit_stones,
		"reputation_phrase": _reputation_phrase(reputation),
	}


## 行囊底栏的五段数值（用户 17:53 / 17:59 指定）：铜钱 / 心情 / 体力 / 声望 / 灵石。
## 碎银、金元宝只是背包物品，不在这一行，也不参与任何换算。
func _status_segments() -> Array:
	var coin := inventory.count_of("copper_coin") if inventory != null else 0
	var mood_text := "%s %d" % [mood.state(), mood.value] if mood != null else "平常 70"
	var mood_col: Color = mood.tint() if mood != null else Color("ece2c8")
	return [
		{"text": "铜钱 %d 文" % coin, "color": Color("e8d79a")},
		{"text": "心情 %s" % mood_text, "color": mood_col},
		{"text": "体力 %d/%d" % [stamina, _stamina_max()], "color": Color("c8d4a8")},
		{"text": "声望 %d" % reputation, "color": Color("9fd18a")},
		{"text": "灵石 %d" % spirit_stones, "color": Color("9dc9d8")},
	]


## 升级结算（文档 §10）：每升 1 级 +1 点自由加点。
## 气血/真气/攻击/防御的自动成长**不在这里改数**——derived_stats.level_bonus() 按 level 现算，
## 免得升级要挨个字段补一遍、读档还要再补一次。
func _on_level_up(new_level: int) -> void:
	if attributes != null:
		attributes.points += LEVEL_SCRIPT.POINTS_PER_LEVEL
		attributes.changed.emit()
	_show_toast("升至 %d 级：气血/真气/攻击/防御自动提升，可分配点 +%d" % [
		new_level, LEVEL_SCRIPT.POINTS_PER_LEVEL])
	_save_game(true)


func _on_state_changed() -> void:
	if inv_ui != null and inv_ui.has_method("refresh_status_values"):
		inv_ui.call("refresh_status_values")
	if status_hud != null and status_hud.has_method("refresh"):
		status_hud.call("refresh")
	_sync_journal_unlocks()
	_update_tracked_hud()
	if inv_ui != null and inv_ui.has_method("_refresh_journal"):
		inv_ui.call("_refresh_journal")


# ---------------- 江湖事（记事页） ----------------
## journal 的任务状态真值仍是 main.quests：这里只把它翻译成数据层认识的状态名。
func _journal_status(qid: String) -> String:
	if qid == QUEST_BAOZI or qid == QUEST_HERB:
		var st := int(quests.get(qid, QuestDB.Q0))
		if st == QuestDB.Q2:
			return JOURNAL_SCRIPT.ST_DONE
		if st == QuestDB.Q1:
			return JOURNAL_SCRIPT.ST_ACTIVE
		return JOURNAL_SCRIPT.ST_UNACCEPTED
	return JOURNAL_SCRIPT.ST_NOTE


## 任务进度现算：不另存一份，背包数量/任务状态变了立刻反映到记事页和追踪 HUD。
func _journal_progress(qid: String) -> Dictionary:
	if qid == QUEST_BAOZI:
		var st := int(quests.get(qid, QuestDB.Q0))
		var cur := 1 if st == QuestDB.Q2 or inventory.count_of("baozi") > 0 else 0
		return {"cur": cur, "max": 1, "text": "%d/1" % cur}
	if qid == QUEST_HERB:
		var need_n := 3
		var cur_h := mini(inventory.count_of("herb"), need_n)
		if int(quests.get(qid, QuestDB.Q0)) == QuestDB.Q2:
			cur_h = need_n
		return {"cur": cur_h, "max": need_n, "text": "%d/%d" % [cur_h, need_n]}
	return {}


## 剧情解锁见闻/线索：notify=false，避免每次状态刷新都触发存档。
func _sync_journal_unlocks() -> void:
	if journal == null:
		return
	if int(quests.get(QUEST_BAOZI, QuestDB.Q0)) == QuestDB.Q2:
		journal.discover("rumor_chenpopo", false)
	if int(quests.get(QUEST_HERB, QuestDB.Q0)) == QuestDB.Q2:
		journal.discover("clue_old_man", false)


func _on_journal_changed() -> void:
	_update_tracked_hud()
	if inv_ui != null and inv_ui.has_method("_refresh_journal"):
		inv_ui.call("_refresh_journal")
	if not _loading_save and save_enabled:
		_save_game()


func _update_tracked_hud() -> void:
	if tracked_hud == null:
		return
	if journal == null or journal.tracked_count() == 0:
		tracked_hud.visible = false
		tracked_hud.text = ""
		return
	var details: Array = journal.tracked_details()
	if details.is_empty():
		tracked_hud.visible = false
		tracked_hud.text = ""
		return
	var lines: Array = []
	for d in details:
		var e: Dictionary = d
		var line := "● %s" % String(e.get("title", ""))
		var prog := String(e.get("progress", ""))
		if not prog.is_empty():
			line += " · %s" % prog
		lines.append(line)
	tracked_hud.visible = true
	tracked_hud.text = "追踪 %d/3\n%s" % [lines.size(), "\n".join(PackedStringArray(lines))]


func _journal_npc_name(npc_id: String) -> String:
	if relationship != null and relationship.has_person(npc_id):
		return relationship.name_of(npc_id)
	return npc_id


## 江湖事详情里的关联人物：已结识才跳关系页，未结识给实话提示。
func _on_journal_open_relation(npc_id: String) -> void:
	if relationship == null or not relationship.is_discovered(npc_id):
		_show_toast("还没结识「%s」" % _journal_npc_name(npc_id))
		return
	if inv_ui == null:
		return
	inv_ui.set_open(true)
	inv_ui._on_tab_pressed("关系")
	if inv_ui._relation_page != null:
		inv_ui._relation_page.call("debug_expand_tree", true)
		inv_ui._relation_page.call("debug_select", npc_id)


## 打坐：文档说跳 1~4 时辰。底层复用 _advance_clock（每格 10 分钟），
## 跨天山货再生自动走同一条路。回少量真气/体力的文案保留，数值不接。
func _open_meditation_menu() -> void:
	var choices: Array = []
	for n in [1, 2, 3, 4]:
		choices.append({"label": "打坐 %d 时辰" % n, "action": "meditate:%d" % n})
	choices.append({"label": "不起身", "action": "meditate_cancel"})
	dialogue.open_choices("打坐调息", "要打坐多久？", choices)


func _meditate(hours: int) -> void:
	var n := clampi(hours, 1, 4)
	for i in range(n * 12):
		_advance_clock()
	# 体力系统.md §4 自然恢复：每时辰 +5（打坐整段跳时辰，按 n 时辰一并回）。
	var before := stamina
	stamina = mini(stamina + n * STAMINA_PER_HOUR, _stamina_max())
	_on_state_changed()
	var gain := stamina - before
	_show_toast("打坐 %d 时辰 · 第 %d 天 %s · 体力 +%d" % [n, game_day, _clock_text(), gain])


## 第二天的采集物重生：只放"标记过已采"的那些，桌上的包子（任务道具）不重生。
## 做法：把 picked_names 里 Pickup_ 开头的名字清掉，再重新 _build_pickups()。
func _regrow_pickups() -> void:
	for k in picked_names.keys():
		if String(k).begins_with("Pickup_"):
			picked_names.erase(k)
	# 场上现有的采集物节点先清掉，避免新旧两套叠在一起
	for k in pickups.duplicate():
		if k == interact_target:
			interact_target = null
		pickups.erase(k)
		k.queue_free()
	_build_pickups()


## 歇一晚：直接跳到第二天清晨（辰时），并让山货再生。
## 挂在陈婆婆家："腿脚不便的老人在家歇着"是最自然的过夜入口，不用新造旅店 NPC/美术。
func _rest_until_morning() -> void:
	game_day += 1
	clock_min = REST_HOUR * 60.0
	_regrow_pickups()
	if mood != null:
		mood.add(8, "睡一晚")   # 文档 §3：客栈休息 +心情
	stamina = _stamina_max()   # 体力系统.md §4：睡觉全额恢复
	_on_state_changed()
	_refresh_day()
	_show_toast("在陈婆婆家歇了一晚 · 第 %d 天 %s · 心情 +8 · 体力回满" % [game_day, _clock_text()])
	_save_game()


# ---------------- 存档 ----------------
func _build_save_dict() -> Dictionary:
	var inv: Array = []
	for s in inventory.slots:
		if s is Dictionary and not s.is_empty():
			inv.append({"id": String(s["id"]), "count": int(s["count"])})
	var picked: Array = []
	for k in picked_names:
		picked.append(String(k))
	return {
		"version": SaveGame.VERSION,
		"map": map_name,
		"player": {"x": px, "y": py},
		"inventory": inv,
		"inv_cap": inventory.cat_cap,   # 2026-11-26 起存"每类格数"（老档存的是总数，读档时迁移）   # 背篓扩容过就要存，否则读回来大背包的物品塞不进基础容量
		"inv_per_cat": inventory.cat_cap,   # 2026-11-27 起用这个明确的键（上面那个老键名历史上存过总数，容易误读）
		"picked": picked,
		"discovered": discovered.keys(),   # 图鉴：曾经拥有过的物品（卖掉也不撤销）
		"quests": quests.duplicate(),
		"attributes": attributes.to_dict() if attributes != null else {},  # 六维加点：只存数值，不接玩法效果
		"level": level.to_dict() if level != null else {},                # 等级 + 当前经验（自动成长按等级现算，不另存）
		"equipment": equipment.to_dict() if equipment != null else {},    # 穿在身上的物品（不在背包数组里）
		"martial": martial.to_dict() if martial != null else {},          # 武学装配：已习得 + 6 槽位
		"wudao": wudao.to_dict() if wudao != null else {},                # 武道路线：本期只存选了哪条
		"mastery": mastery.to_dict() if mastery != null else {},          # 兵器熟练度：8 类 0~100
		"life_skills": life_skills.to_dict() if life_skills != null else {},  # 生活技能：9 项等级 + 技能点
		"relationship": relationship.to_dict() if relationship != null else {},  # 人物好感+发现制（全局唯一）
		"journal": journal.to_dict() if journal != null else {},                # 江湖事：见闻/线索发现 + 追踪 3 条
		"mood": mood.to_dict() if mood != null else {},              # 心情：0~100，只显示+效率接口
		"stamina": stamina,               # 当前体力（伐木消耗/打坐睡觉恢复，上限随体质）
		"reputation": reputation,         # 声望，开局 0
		"spirit_stones": spirit_stones,   # 灵石，开局 0，不与铜银金通兑
		"day": game_day,                 # 日循环：第几天 + 当天时刻
		"clock": clock_min,
		"starter_grant": starter_grant,  # 开局直发名单已补到第几版（老档迁移用）
	}


func _save_game(quiet: bool = false) -> void:
	if not save_enabled:
		return
	if SaveGame.write_data(_build_save_dict()) and quiet:
		_show_toast("已保存")


## 老存档补齐：早期存档是在三批"开局直发"名单加进来之前建的，读档会把新档
## 发的那一份覆盖掉，导致这几十件东西永远拿不到。只在 starter_grant 落后时补一次，
## 补完写回存档；已有（背包里或身上穿着）的不动，卖掉/用掉的以后也不会复活。
func _grant_missing_starters() -> void:
	if not save_enabled or starter_grant >= STARTER_GRANT_VERSION:
		return
	# 版本 1 → 2 只多了劣质储物袋：别把前三批再扫一遍，
	# 否则玩家已经卖掉/用掉的会"复活"一件。
	var added: Array = []
	if starter_grant >= 1:
		added = _top_up_ids(STARTER_BATCH5, inventory, equipment)
	else:
		added = _top_up_starters(inventory, equipment)
	starter_grant = STARTER_GRANT_VERSION
	_save_game(false)
	if added.is_empty():
		return
	print("[存档] 老档补齐开局物品 ", added.size(), " 件：", added)
	if inv_ui != null:
		inv_ui._refresh()


## 纯补件逻辑（自检直接调）：三批开局名单里，背包没有、身上也没穿的各补 1 件。
## 返回实际补进去的 id 列表；分类格满了就扩一格，宁可背包大点也不静默丢件。
static func _top_up_starters(inv, eq) -> Array:
	var ids: Array = []
	for lst in [STARTER_BATCH4, STARTER_LEFTOVERS, STARTER_GEAR_UPGRADE, STARTER_BATCH5]:
		for sid in lst:
			var key := String(sid)
			if not ids.has(key):
				ids.append(key)
	return _top_up_ids(ids, inv, eq)


## 按给定名单补件：背包里有（count>0）或正穿在该槽的都算"已有"，只补真缺的。
static func _top_up_ids(ids: Array, inv, eq) -> Array:
	var added: Array = []
	for sid in ids:
		if inv.count_of(sid) > 0:
			continue
		if eq != null:
			# 注意 slot_of() 只是"能穿到哪个槽"的映射，不代表正穿着；
			# 要再确认该槽里现在就是这件，才算"已有"。
			var slot_id: String = String(eq.slot_of(sid))
			if not slot_id.is_empty() and String(eq.item_at(slot_id)) == sid:
				continue
		var left: int = inv.add(sid, 1)
		if left > 0:
			inv.resize(mini(inv.cat_cap + left, Inventory.MAX_PER_CAT))
			left = inv.add(sid, left)
		if left == 0:
			added.append(sid)
	return added


func _load_save() -> void:
	if not save_enabled:
		# 截图/自检不读档，但任务条仍要刷一次：Q0 现在会显示"该去找谁"，
		# 不刷的话开局右边是空的（以前 Q0 是隐藏的，这个疏漏就露不出来）
		_sync_quest_views()
		return
	var d := SaveGame.load_data()
	# 地图对不上就当没存档：坐标和物件名都是按这张图存的
	if d.is_empty() or String(d.get("map", "")) != map_name:
		_sync_quest_views()
		return
	# 老档没有这个字段 → 0，会在 _apply_wear() 之后补一次开局物品（见 _grant_missing_starters）。
	starter_grant = int(d.get("starter_grant", 0))
	for nm in d.get("picked", []):
		for p in props.duplicate():
			if String(p.name) == String(nm):
				props.erase(p)
				if p == interact_target:
					interact_target = null
				p.queue_free()
		# 地上采集物：捡过的直接不出现（和包子同一套"按名字记"）
		for k in pickups.duplicate():
			if String(k.name) == String(nm):
				pickups.erase(k)
				if k == interact_target:
					interact_target = null
				k.queue_free()
		picked_names[String(nm)] = true
	_loading_save = true
	inventory.clear()
	# 先按存档把格数扩回去，再逐件 add —— 顺序反了会静默丢物（add 放不下就返回剩余数量）
	# 老存档 inv_cap 可能是 20/25（滚动行囊之前的小背包），读回时保底扩到新基准，
	# 否则玩家升了版本背包反而缩水；容器加过的更大容量用 max 保留。
	var saved_cap := INVENTORY_BASE
	if d.has("inv_per_cat"):
		# 新格式：明确就是"每类格数"，直接信它。
		saved_cap = int(d["inv_per_cat"])
	else:
		# 老格式：inv_cap 早期存的是总格数（60/65/108/144）。当时每类上限是 24，
		# 所以 >24 一定是老格式 → 归到 18 起，容器加成后面由 _apply_wear() 按装备重算。
		# 这个 24 是历史闸门，不能跟着 MAX_PER_CAT 一起放大，否则老档会被当成"每类 60 格"。
		saved_cap = int(d.get("inv_cap", INVENTORY_BASE))
		if saved_cap > 24:
			saved_cap = INVENTORY_BASE
	# 容器加成也先算进来：存档里的格数万一没跟上（换了更大的容器还没存过档），
	# 按 bag 槽反推一个下限，否则 add() 会在小容量里放不下、静默丢物。
	var eq0 = d.get("equipment", {})
	if eq0 is Dictionary:
		var bag0 := String((eq0 as Dictionary).get("bag", ""))
		if not bag0.is_empty():
			saved_cap = maxi(saved_cap, INVENTORY_BASE + int(ITEM_STATS.value(bag0, "bag", 0)))
	inventory.resize(maxi(saved_cap, INVENTORY_BASE))
	for it in d.get("inventory", []):
		if it is Dictionary and it.has("id"):
			inventory.add(String(it["id"]), int(it.get("count", 1)))
	quests.clear()
	var q: Dictionary = d.get("quests", {})
	for k in q:
		quests[String(k)] = int(q[k])
	# 六维：老存档没有 attributes 字段就保持默认（5 点 + 6 可分配），不强行归零
	if attributes != null and d.has("attributes"):
		attributes.from_dict(d["attributes"])
	# 等级：老存档没有 level 字段就按 L1 / 0 经验（缺省可跑，不补偿、不报错）
	if level != null and d.has("level"):
		level.from_dict(d["level"])
	# 装备：新存档按槽位还原（穿上的物品不在背包数组里，不能重复 add）；
	# 老存档没有 equipment 字段时按旧规则迁移——背包里有的草鞋/背篓自动穿上，
	# 免得老玩家一读档就莫名变慢、背包缩水。
	if equipment != null:
		if d.has("equipment"):
			# from_dict 会返回"槽位语义改过、挪不到新槽"的件（如老档里放副手的匕首），
			# 直接退回背包，不能让老玩家读档后凭空丢东西。
			var returned: Array = equipment.from_dict(d["equipment"])
			for rid in returned:
				if inventory.used_slots() >= inventory.capacity:
					inventory.resize(inventory.capacity + 1)
				inventory.add(String(rid), 1)
		elif d.has("inventory"):
			for id in ["straw_shoes", "basket"]:
				if inventory.count_of(String(id)) > 0:
					inventory.remove(String(id), 1)
					equipment.equip(String(id))
	# 武学：老存档没有 martial 字段就保持默认（四门已习得、槽位空），不强行清空
	if martial != null and d.has("martial"):
		martial.from_dict(d["martial"])
	# 武道：老存档没有 wudao 字段就保持未选，不替玩家挑流派
	if wudao != null and d.has("wudao"):
		wudao.from_dict(d["wudao"])
	# 兵器熟练度：老存档没有 mastery 字段就用设计稿演示开局值
	if mastery != null and d.has("mastery"):
		mastery.from_dict(d["mastery"])
	# 生活技能：老存档没有 life_skills 字段就保持开局值（9 项 Lv1 + 12 点）
	if life_skills != null and d.has("life_skills"):
		life_skills.from_dict(d["life_skills"])
	# 人物好感+发现制：老档没有 relationship 字段就保持开局（全员未发现、好感 0）
	if relationship != null and d.has("relationship"):
		relationship.from_dict(d["relationship"])
	# 江湖事：老档没有 journal 字段就保持开局（默认记下镇名来历，追踪空白）
	if journal != null and d.has("journal"):
		journal.from_dict(d["journal"])
	# 心情/体力/声望/灵石：老档缺字段保持开局值（70 / 150 / 0 / 0）
	if mood != null and d.has("mood"):
		mood.from_dict(d["mood"])
	stamina = clampi(int(d.get("stamina", _stamina_max())), 0, 300)
	reputation = maxi(0, int(d.get("reputation", 0)))
	spirit_stones = maxi(0, int(d.get("spirit_stones", 0)))
	# 图鉴：老存档没有这个字段就只回填当前背包里的，不会把旧进度抹掉
	for id in d.get("discovered", []):
		if ItemDB.has_item(String(id)):
			discovered[String(id)] = true
	_scan_discovered(false)
	_loading_save = false
	# 日循环：老存档没有 day/clock 就保持默认（第1天辰时），不强行归零
	if d.has("day"):
		game_day = maxi(1, int(d["day"]))
	if d.has("clock"):
		var cm := float(d["clock"])
		clock_min = clampf(cm, 0.0, DAY_MINUTES - 0.001)
	_refresh_day()
	_on_state_changed()   # 读档后同步左上角状态牌（体力/心情/铜钱/灵石/声望）
	var sp: Dictionary = d.get("player", {})
	if not spawn_from_cli and sp.has("x") and sp.has("y"):
		px = int(sp["x"])
		py = int(sp["y"])
		from_tile = Vector2i(px, py)
		to_tile = from_tile
		if player != null:
			player.position = tile_center(px, py)
	# 物件少了几件 → 占格整张重算；NPC 的格子重建后要补回去
	_build_blocked()
	_apply_npc_block()
	_refresh_grid()
	# 老存档可能把玩家存在"后来才被 NPC / 物件占住的格子"上（比如陈婆婆就站在
	# 玩家以前存过档的位置），一读档就和 NPC 叠在一起。这里把脚挪到最近的可走格。
	var safe := _nearest_walkable(Vector2i(px, py))
	if safe != Vector2i(px, py):
		print("[存档] 存档位置 ", Vector2i(px, py), " 已被占用，挪到 ", safe)
		px = safe.x
		py = safe.y
		from_tile = safe
		to_tile = safe
		if player != null:
			player.position = tile_center(px, py)
	print("[存档] 已读取 ", SaveGame.path(), "（任务 ", quests, "）")
	_sync_quest_views()


# ---------------- 任务链路自检 ----------------
## 自检用：整棵界面树里找含某段文字的 Label，返回它的 text（找不到返回空串）。
## 旧右上角任务条移除后，用它确认屏幕上不再冒出重复的任务文案。
func _find_label_text(node: Node, needle: String) -> String:
	if node is Label and String((node as Label).text).contains(needle):
		return String((node as Label).text)
	for c in node.get_children():
		var hit := _find_label_text(c, needle)
		if not hit.is_empty():
			return hit
	return ""


## 用法: godot --headless --path . -- --quest-test
## 走一遍"接任务 → 拿包子 → 交付 → 奖励"，顺带验证 NPC 占格与存档序列化
func _quest_test() -> void:
	var fails := 0
	if npcs.size() != NPCS.size():
		fails += 1
		print("QUESTTEST FAIL NPC 数量 ", npcs.size(), " != ", NPCS.size())
	for n in npcs:
		var c: Vector2i = n.cell()
		if not blocked[c.y][c.x]:
			fails += 1
			print("QUESTTEST FAIL NPC 所在格没挡住 ", c)
	# 名字标签：颜色必须跟 kind 对上（路人白 / NPC 绿 / 敌人红），
	# 且标签底边要落在真实头顶**之上**——这里量的是帧内像素坐标换算后的头顶，
	# 曾经因为漏了 -FEET_Y*SCALE 这一项，名字一直压在发髻上。
	for n in npcs:
		var k := String(n.data.get("kind", "npc"))
		var want: Color = Npc.KIND_COLORS.get(k, Npc.KIND_COLORS["npc"])
		var got: Color = n.name_label.get_theme_color("font_color")
		if not got.is_equal_approx(want):
			fails += 1
			print("QUESTTEST FAIL 名字颜色不对 ", n.data.get("id"), " kind=", k, " got=", got)
		var head_y: float = (-Npc.FEET_Y + n._measure_head_top(load(String(n.data["sheet"])))) * Npc.SCALE
		# 用字体度量算字底，不能用 Label.size —— 那个高度被主题行距撑着，比字本身高 9px
		var bottom: float = n.name_label.position.y + n._text_h(n.name_label)
		if bottom > head_y - Npc.NAME_GAP + 0.5:
			fails += 1
			print("QUESTTEST FAIL 名字压到人物 ", n.data.get("id"), " bottom=", bottom, " head=", head_y)
	if not (Npc.KIND_COLORS.has("enemy") and Npc.KIND_COLORS["enemy"].r > 0.8 and Npc.KIND_COLORS["enemy"].g < 0.5):
		fails += 1
		print("QUESTTEST FAIL 敌人（红）这一档没配好 ", Npc.KIND_COLORS)
	var w := _npc_by_id("wangshe")
	var chen := _npc_by_id("chenpopo")
	if w == null or chen == null:
		fails += 1
		print("QUESTTEST FAIL 找不到王婶/陈婆婆")
		print("QUESTTEST fails=", fails)
		get_tree().quit(1)
		return
	# 只许挡 NPC 自己那一格：屏幕正上/正下那两格必须能走，否则玩家绕不到她身后
	# （曾经堵过，用户当场否掉："我不能从他们身后经过"）
	for n in npcs:
		for d in [Vector2i(1, 1), Vector2i(-1, -1)]:
			var t: Vector2i = n.cell() + d
			if t.x < 0 or t.y < 0 or t.x >= MAPW or t.y >= MAPH:
				continue
			if not walkable(t.x, t.y):
				fails += 1
				print("QUESTTEST FAIL NPC 身后那格被堵住了 ", n.data.get("id"), " ", t)
	# 堵完不能把镇子切断：从出生点 BFS，每个 NPC 至少要留下可站的邻格
	var seen := {}
	var queue: Array = [Vector2i(px, py)]
	seen[Vector2i(px, py)] = true
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var t2: Vector2i = cur + d
			if t2.x < 0 or t2.y < 0 or t2.x >= MAPW or t2.y >= MAPH:
				continue
			if seen.has(t2) or not walkable(t2.x, t2.y):
				continue
			seen[t2] = true
			queue.append(t2)
	for n in npcs:
		var c: Vector2i = n.cell()
		var reach := 0
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			if seen.has(c + d):
				reach += 1
		if reach < 3:
			fails += 1
			print("QUESTTEST FAIL NPC 周围能站的地方太少 ", n.data.get("id"), " reachable=", reach)
	# z 序一致性（防"穿模"的根本检查）：把玩家依次放到每个可走格，验证
	#   "画面上谁压谁"是否等于"谁的脚更靠下"。
	# 这条同时防两个方向的错：
	#   · 玩家被房子抬到 z=1、NPC 留 z=0 → 人明明在她后面却画在她身上，还切断她的名字；
	#   · 反过来把玩家压回 z=0 → 房子又把站在墙前的人吃掉半个身子。
	var bad_z := 0
	var keep := Vector2i(px, py)
	for y in MAPH:
		for x in MAPW:
			if not walkable(x, y):
				continue
			px = x
			py = y
			player.position = tile_center(x, y)
			_update_occlusion()
			for n in npcs:
				var dx: float = absf(n.position.x - player.position.x)
				var dy: float = n.position.y - player.position.y
				if dx >= 32.0 or absf(dy) >= 60.0:
					continue          # 两人精灵不重叠，谁先画都看不出来
				# 画面上后画的（=压在前面的）：z 大者后画；z 相同则由 y 决定
				var npc_last: bool = n.z_index > player.z_index \
					or (n.z_index == player.z_index and dy > 0.0)
				if npc_last != (dy > 0.0):
					bad_z += 1
					if bad_z <= 3:
						print("QUESTTEST FAIL z 序错 ", Vector2i(x, y), " npc=", n.data.get("id"),
							" dy=", dy, " player_z=", player.z_index, " npc_z=", n.z_index)
	if bad_z > 0:
		fails += 1
		print("QUESTTEST FAIL z 序不一致 ", bad_z, " 处")
	px = keep.x
	py = keep.y
	player.position = tile_center(px, py)
	_update_occlusion()
	# 读档纠偏：NPC 站的格不能让玩家落进去，要能推到相邻可走格
	var safe := _nearest_walkable(chen.cell())
	if safe == chen.cell() or not walkable(safe.x, safe.y):
		fails += 1
		print("QUESTTEST FAIL 读档纠偏失败，NPC 格找不到落脚点 ", chen.cell(), " -> ", safe)
	# 开局应当是"未接"，且陈婆婆此时不结算
	quests.clear()
	_sync_quest_views()
	if String(_npc_pages(w).get("action", "")) != "quest_accept:baozi_delivery":
		fails += 1
		print("QUESTTEST FAIL 王婶开局没给接任务分支")
	if String(_npc_pages(chen).get("action", "")) != "":
		fails += 1
		print("QUESTTEST FAIL 未接任务时陈婆婆就结算了")
	_on_dialogue_closed("quest_accept:baozi_delivery")
	if int(quests.get(QUEST_BAOZI, Q0)) != Q1:
		fails += 1
		print("QUESTTEST FAIL 接任务后状态 ", quests)
	if String(_npc_pages(chen).get("action", "")) != "":
		fails += 1
		print("QUESTTEST FAIL 手里没包子，陈婆婆却肯收")
	# 桌上拿包子
	var bao: IsoProp = null
	for p in props:
		if String(p.data.get("interact", "")) == "pickup" and String(p.data.get("item", "")) == "baozi":
			bao = p
	if bao == null:
		fails += 1
		print("QUESTTEST FAIL 场景里找不到包子")
	else:
		var before_coin := inventory.count_of("copper_coin")
		_pick_up(bao)
		if inventory.count_of("baozi") != 1:
			fails += 1
			print("QUESTTEST FAIL 拾取后包子数量 ", inventory.count_of("baozi"))
		if not picked_names.has(String(bao.name)):
			fails += 1
			print("QUESTTEST FAIL 拾取没记进 picked_names")
		if String(_npc_pages(chen).get("action", "")) != "quest_deliver:baozi_delivery":
			fails += 1
			print("QUESTTEST FAIL 拿着包子陈婆婆仍不结算")
		_on_dialogue_closed("quest_deliver:baozi_delivery")
		if int(quests.get(QUEST_BAOZI, Q0)) != Q2:
			fails += 1
			print("QUESTTEST FAIL 交付后状态 ", quests)
		if inventory.count_of("baozi") != 0:
			fails += 1
			print("QUESTTEST FAIL 交付后包子没扣掉")
		if inventory.count_of("copper_coin") != before_coin + QUEST_REWARD_COIN:
			fails += 1
			print("QUESTTEST FAIL 奖励铜钱不对 ", inventory.count_of("copper_coin"))
	# 完成后再说话不该再给奖励、也不该重置状态
	_on_dialogue_closed("quest_deliver:baozi_delivery")
	if int(quests.get(QUEST_BAOZI, Q0)) != Q2:
		fails += 1
		print("QUESTTEST FAIL 重复交付改了状态")
	# 输入链路：站在王婶面前按 F → 开对话 → 翻完页 → 任务接到手
	quests.clear()
	px = 12
	py = 9
	player.position = tile_center(px, py)
	_update_interact()
	if interact_target != w:
		fails += 1
		print("QUESTTEST FAIL 站在王婶面前没锁定她，target=", interact_target)
	var ev := InputEventKey.new()
	ev.keycode = KEY_F
	ev.pressed = true
	_unhandled_input(ev)
	if dialogue == null or not dialogue.is_open():
		fails += 1
		print("QUESTTEST FAIL 按 F 没打开对话")
	else:
		for i in 10:
			dialogue.advance()
		if int(quests.get(QUEST_BAOZI, Q0)) != Q1:
			fails += 1
			print("QUESTTEST FAIL 翻完页没接上任务 ", quests)
	# ---- 草药任务链（第二环）：采集点 → 接任务 → 凑不够不收 → 交付奖励 → 老者讲方子 ----
	quests.clear()
	quests[QUEST_BAOZI] = Q2          # 前置：包子已送到
	inventory.clear()
	# 采集点整体下线后，止血草不再靠地上捡 —— 开局随身 3 株，任务仍然走得通。
	# 有采集点数据时才校验"正好 3 处且都在可走格"，将来接回采集小游戏这段自动恢复。
	var herb_n := 0
	for k in pickups:
		if String(k.data.get("item", "")) == "herb":
			herb_n += 1
			var hc: Vector2i = k.cell()
			if not walkable(hc.x, hc.y):
				fails += 1
				print("QUESTTEST FAIL 草药点站在不可走格 ", k.name, "@", hc)
	if not PICKUPS.is_empty() and herb_n != 3:
		fails += 1
		print("QUESTTEST FAIL 草药采集点不是 3 处 ", herb_n)
	# 前置没做完时不该冒出来
	quests.erase(QUEST_BAOZI)
	if String(_npc_pages(chen).get("action", "")).begins_with("quest_accept:"):
		fails += 1
		print("QUESTTEST FAIL 包子没送完陈婆婆就给了草药任务")
	quests[QUEST_BAOZI] = Q2
	if String(_npc_pages(chen).get("action", "")) != "quest_accept:" + QUEST_HERB:
		fails += 1
		print("QUESTTEST FAIL 陈婆婆没给草药任务 ", _npc_pages(chen).get("action", ""))
	_on_dialogue_closed("quest_accept:" + QUEST_HERB)
	if int(quests.get(QUEST_HERB, Q0)) != Q1:
		fails += 1
		print("QUESTTEST FAIL 接草药任务后状态 ", quests)
	# 只有 2 株：不该收
	inventory.add("herb", 2)
	if String(_npc_pages(chen).get("action", "")) != "":
		fails += 1
		print("QUESTTEST FAIL 草药不够 3 株陈婆婆却肯收")
	# 凑到 3 株：可以交付
	inventory.add("herb", 1)
	if String(_npc_pages(chen).get("action", "")) != "quest_deliver:" + QUEST_HERB:
		fails += 1
		print("QUESTTEST FAIL 凑齐 3 株陈婆婆仍不收")
	var coin_before := inventory.count_of("copper_coin")
	_on_dialogue_closed("quest_deliver:" + QUEST_HERB)
	if int(quests.get(QUEST_HERB, Q0)) != Q2:
		fails += 1
		print("QUESTTEST FAIL 交草药后状态 ", quests)
	if inventory.count_of("herb") != 0:
		fails += 1
		print("QUESTTEST FAIL 交完草药没扣掉 ", inventory.count_of("herb"))
	if inventory.count_of("healing_salve") != 1:
		fails += 1
		print("QUESTTEST FAIL 没拿到金疮药 ", inventory.count_of("healing_salve"))
	if inventory.count_of("copper_coin") != coin_before + 10:
		fails += 1
		print("QUESTTEST FAIL 草药奖励铜钱不对 ", inventory.count_of("copper_coin"))
	# 第二环：交完药，老者该把方子来历讲出来
	var lz := _npc_by_id("laozhe")
	var old_txt := ""
	if lz != null:
		for s in _npc_pages(lz).get("pages", []):
			old_txt += String(s)
	if not old_txt.contains("金疮药"):
		fails += 1
		print("QUESTTEST FAIL 老者没讲药方来历 ", old_txt)
	# 右上角旧任务条已移除：进度只走「江湖事 → 追踪」，屏幕上不该再自动顶出一行任务文案
	quests.clear()
	inventory.clear()
	inventory.add("baozi", 1)
	inventory.add("herb", 1)
	quests[QUEST_BAOZI] = Q1
	quests[QUEST_HERB] = Q1
	_sync_quest_views()   # 不能崩，且只同步江湖事/追踪，不画任务文字
	for needle in ["【一笼热包子】", "【陈婆婆的草药】"]:
		var dup := _find_label_text(self, String(needle))
		if not dup.is_empty():
			fails += 1
			print("QUESTTEST FAIL 旧任务条文字还在屏幕上 ", dup)
	# R 键歇息：任务占满陈婆婆对话时也能过夜
	dialogue.close(false)
	var day_before := game_day
	var rk := InputEventKey.new()
	rk.keycode = KEY_R
	rk.pressed = true
	_unhandled_input(rk)
	if game_day != day_before + 1:
		fails += 1
		print("QUESTTEST FAIL 按 R 没歇到下一天 ", day_before, " -> ", game_day)

	# ---- 任务记事（J）：解锁过滤、状态字面、进度、按键开关、滚轮不穿透 ----
	if quest_ui == null or quest_btn == null:
		fails += 1
		print("QUESTTEST FAIL 任务记事/右侧木牌没建出来")
	elif quest_ui.is_open():
		fails += 1
		print("QUESTTEST FAIL 任务记事开局就是打开的")
	# 只做了包子、草药还没解锁 → 记事里只该有 1 条（前置没完成不剧透）
	quests.clear()
	inventory.clear()
	quests[QUEST_BAOZI] = Q1
	inventory.add("baozi", 1)
	quest_ui.open(inventory, quests)
	if quest_ui.rows().size() != 1:
		fails += 1
		print("QUESTTEST FAIL 前置没做完就漏出草药任务 ", quest_ui.rows())
	# 包子做完、草药可接 → 两条，字面分别是"已完成"/"可打听"
	quests[QUEST_BAOZI] = Q2
	quest_ui._refresh()
	if quest_ui.rows().size() != 2:
		fails += 1
		print("QUESTTEST FAIL 记事没列出两条任务 ", quest_ui.rows())
	else:
		var r0: Dictionary = quest_ui.rows()[0]
		var r1: Dictionary = quest_ui.rows()[1]
		if String(r0["status"]) != "已完成" or String(r1["status"]) != "可打听":
			fails += 1
			print("QUESTTEST FAIL 记事状态字面不对 ", r0.get("status"), " / ", r1.get("status"))
	# 采药进行中：目标要写"数量 × 3"和"现有 1"，酬劳要列出金疮药
	quests[QUEST_HERB] = Q1
	inventory.clear()
	inventory.add("herb", 1)
	quest_ui._sel = QUEST_HERB
	quest_ui._refresh()
	if not quest_ui._d_need.text.contains("× 3") or not quest_ui._d_need.text.contains("现有 1"):
		fails += 1
		print("QUESTTEST FAIL 记事目标没写进度 ", quest_ui._d_need.text)
	if not quest_ui._d_reward.text.contains("金疮药"):
		fails += 1
		print("QUESTTEST FAIL 记事没列酬劳 ", quest_ui._d_reward.text)
	# J 开关：按一下开、再按一下关
	quest_ui.close()
	var jk := InputEventKey.new()
	jk.keycode = KEY_J
	jk.pressed = true
	_unhandled_input(jk)
	if not quest_ui.is_open():
		fails += 1
		print("QUESTTEST FAIL 按 J 没打开任务记事")
	# 开着的时候滚轮不能穿透去缩放地图（商店那次踩过的同一个坑）
	var z_before: float = cam.zoom.x
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	_unhandled_input(wheel)
	if not is_equal_approx(cam.zoom.x, z_before):
		fails += 1
		print("QUESTTEST FAIL 记事开着滚轮还缩放地图 ", z_before, " -> ", cam.zoom.x)
	_unhandled_input(jk)
	if quest_ui.is_open():
		fails += 1
		print("QUESTTEST FAIL 再按 J 没关掉任务记事")
	# Esc 也要能关
	quest_ui.open(inventory, quests)
	var ek := InputEventKey.new()
	ek.keycode = KEY_ESCAPE
	ek.pressed = true
	_unhandled_input(ek)
	if quest_ui.is_open():
		fails += 1
		print("QUESTTEST FAIL Esc 没关掉任务记事")

	# 存档结构能过 JSON 往返
	var rt: Variant = JSON.parse_string(JSON.stringify(_build_save_dict()))
	if not rt is Dictionary:
		fails += 1
		print("QUESTTEST FAIL 存档字典不能 JSON 往返")
	elif not (rt as Dictionary).has("quests") or not (rt as Dictionary).has("picked"):
		fails += 1
		print("QUESTTEST FAIL 存档缺字段 ", rt)
	# 对话框人物头像：有图的人显示对应纹理、文字右移；没图的人不显示、文字回左边
	for pair in [["王婶", "wangshe"], ["陈婆婆", "chenpopo"], ["少侠", "hero"]]:
		dialogue.open(String(pair[0]), ["头像自检"], "")
		var tex: Texture2D = dialogue._portrait.texture
		if not dialogue._portrait.visible or tex == null:
			fails += 1
			print("QUESTTEST FAIL 头像没显示 ", pair[0])
			continue
		var want := "res://assets/portraits/" + String(pair[1]) + ".png"
		if not ResourceLoader.exists(want) or tex.get_width() != 72 or tex.get_height() != 88:
			fails += 1
			print("QUESTTEST FAIL 头像纹理不对 ", pair[0], " ", tex.get_width(), "x", tex.get_height())
		if dialogue._name_lb.offset_left < 80.0:
			fails += 1
			print("QUESTTEST FAIL 有头像文字没右移 ", pair[0], " ", dialogue._name_lb.offset_left)
		dialogue.close(false)
	# 树下老者没配头像：不该显示，文字回到左边
	dialogue.open("树下老者", ["头像自检"], "")
	if dialogue._portrait.visible or dialogue._portrait.texture != null:
		fails += 1
		print("QUESTTEST FAIL 无头像的人却显示了头像")
	if dialogue._name_lb.offset_left > 20.0:
		fails += 1
		print("QUESTTEST FAIL 无头像文字没回左边 ", dialogue._name_lb.offset_left)
	dialogue.close(false)
	print("QUESTTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


# ---------------- 存档往返自检 ----------------
## 用法: godot --headless --path . -- --save-test
## 写临时档（user://__save_test.json）→ 把内存状态打乱 → 读回来比对，
## 全程不碰玩家的 user://save.json
func _save_test() -> void:
	var fails := 0
	SaveGame.override_path = "user://__save_test.json"
	save_enabled = true
	SaveGame.erase()
	quests[QUEST_BAOZI] = Q1
	inventory.add("baozi", 1)
	# 存一个"确定可走"的格子（原来写死 (5,13)，后来那格被陈婆婆占了，
	# 纠偏会把人挪走，位置就对不上了）
	var start := Vector2i(8, 12)
	if not walkable(start.x, start.y):
		start = _nearest_walkable(start)
	px = start.x
	py = start.y
	from_tile = start
	to_tile = start
	# 武学装配 / 兵器熟练度也走一遍存档往返（main 的 _build_save_dict / _load_save 链路）
	if martial != null:
		# 2026-11-28 起开局不预置武学：先学会再装配，否则 equip 会被"未习得"挡掉
		martial.relearn("external_manual")
		martial.equip("skill1", "external_manual")
	if mastery != null:
		mastery.set_value("sword", 77)
	_save_game()
	if not SaveGame.exists():
		fails += 1
		print("SAVETEST FAIL 没写出文件")
	# 打乱内存状态，模拟"重启后从档里恢复"
	inventory.clear()
	quests.clear()
	if martial != null:
		martial.reset()
	if mastery != null:
		mastery.reset()
	px = 1
	py = 1
	_load_save()
	if martial != null and martial.skill_at("skill1") != "external_manual":
		fails += 1
		print("SAVETEST FAIL 武学装配没恢复 ", martial.to_dict())
	if mastery != null and mastery.value("sword") != 77:
		fails += 1
		print("SAVETEST FAIL 兵器熟练度没恢复 ", mastery.to_dict())
	if int(quests.get(QUEST_BAOZI, -1)) != Q1:
		fails += 1
		print("SAVETEST FAIL 任务状态没恢复 ", quests)
	if inventory.count_of("baozi") != 1:
		fails += 1
		print("SAVETEST FAIL 背包没恢复 ", inventory.count_of("baozi"))
	if Vector2i(px, py) != start:
		fails += 1
		print("SAVETEST FAIL 位置没恢复 ", Vector2i(px, py), " 期望 ", start)
	# 反例：存档把玩家存在 NPC 脚下（老档常见）→ 读档必须把人挪到可走格
	var chen := _npc_by_id("chenpopo")
	if chen != null:
		var bad := chen.cell()
		_save_game()
		var d := SaveGame.load_data()
		d["player"] = {"x": bad.x, "y": bad.y}
		SaveGame.write_data(d)
		px = 1
		py = 1
		_load_save()
		if Vector2i(px, py) == bad or not walkable(px, py):
			fails += 1
			print("SAVETEST FAIL 存档在 NPC 脚下却没被纠正 ", Vector2i(px, py))
	# 老档补齐：四批开局名单（16+18+2+1=37 件）里缺的每样补 1 件；
	# 已有/穿在身上的不重复补，再跑一次也不能重复发。
	var tinv := Inventory.new(INVENTORY_BASE)
	tinv.add("gourd", 1)
	var teq := EQUIPMENT_SCRIPT.new()
	teq.equip("blue_soft_armor")
	var topup: Array = _top_up_starters(tinv, teq)
	if topup.size() != 35 or tinv.count_of("gourd") != 1 \
		or tinv.count_of("blue_soft_armor") != 0 \
		or tinv.count_of("bamboo_hat") != 1 or tinv.count_of("cord_pendant") != 1 \
		or tinv.count_of("pouch_space") != 1:
		fails += 1
		print("SAVETEST FAIL 开局名单补齐不对 ", topup.size(), " gourd=", tinv.count_of("gourd"), " 补了=", topup)
	if not _top_up_starters(tinv, teq).is_empty():
		fails += 1
		print("SAVETEST FAIL 开局名单会重复补")
	# 版本闸门：落后才补一次并记版本，补完第二次不再发
	inventory.remove("bamboo_hat", inventory.count_of("bamboo_hat"))
	starter_grant = 0
	_grant_missing_starters()
	if inventory.count_of("bamboo_hat") != 1 or starter_grant != STARTER_GRANT_VERSION:
		fails += 1
		print("SAVETEST FAIL 老档补齐没生效 ", inventory.count_of("bamboo_hat"), " v=", starter_grant)
	inventory.remove("bamboo_hat", inventory.count_of("bamboo_hat"))
	_grant_missing_starters()
	if inventory.count_of("bamboo_hat") != 0:
		fails += 1
		print("SAVETEST FAIL 老档补齐重复发 ", inventory.count_of("bamboo_hat"))
	# 收尾：删临时档、恢复默认路径
	SaveGame.erase()
	SaveGame.override_path = ""
	save_enabled = false
	print("SAVETEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


# ---------------- 铺子 / 采集物自检 ----------------
## 用法: godot --headless --path . -- --shop-test
## 验"采 → 卖 → 买 → 生效"整条链，外加两条防呆：
##   钱不够的东西不该出现在菜单里；已经买过的也不该再摆出来。
func _shop_test() -> void:
	var fails := 0

	# 1) 采集物：数量对、物品能卖、脚站在可走格上
	#    herb（止血草）是陈婆婆任务要的，故意不可卖 —— 免得玩家顺手卖掉卡任务。
	if pickups.size() != PICKUPS.size():
		fails += 1
		print("SHOPTEST FAIL 采集物数量 ", pickups.size(), " != ", PICKUPS.size())
	for k in pickups:
		var iid := String(k.data.get("item", ""))
		if ItemDB.sell_price(iid) <= 0 and iid != "herb":
			fails += 1
			print("SHOPTEST FAIL 采集物卖不掉 ", k.name, " item=", iid)
		var kc: Vector2i = k.cell()
		if not walkable(kc.x, kc.y):
			fails += 1
			print("SHOPTEST FAIL 采集物站在不可走格 ", k.name, "@", kc)

	# 1b) 第四批 16 件必须有来源：铺子里卖 / 开局直发 / 地上能捡，三者之一。
	#     这批当初只登记了数据、没投放，玩到通关也见不着 —— 这条断言就是防再漏。
	#     以后再加新物品，记得同步加进这里，或者直接接到 SHOP_STOCK / STARTER_BATCH4 上。
	var batch4 := ["fine_wine", "gourd", "bronze_mirror", "coin_pouch", "jade_pendant",
		"writing_brush", "bronze_censer", "coin_string", "cloth_gloves", "yellow_scroll",
		"bamboo_basket", "stone_mortar", "oil_lamp", "dried_flower", "bronze_lock", "folding_fan"]
	var source_ids := {}
	for k in PICKUPS:
		source_ids[String(k["item"])] = true
	for sid in STARTER_BATCH4:
		source_ids[sid] = true
	for bid in batch4:
		if not ItemDB.has_item(bid):
			fails += 1
			print("SHOPTEST FAIL 第四批物品不在 ItemDB ", bid)
			continue
		if not SHOP_STOCK.has(bid) and not source_ids.has(bid):
			fails += 1
			print("SHOPTEST FAIL 第四批物品没有获取途径 ", bid)
		# 地上捡的东西直接用 ItemDB 图标当世界贴图，没图就是空地上一个看不见的影子
		if ItemDB.icon(bid) == null:
			fails += 1
			print("SHOPTEST FAIL 第四批物品没有图标 ", bid)
	# 开局直发的名单和 batch4 必须一一对应：发漏了就有一件永远见不着，发多了就是白给
	for sid in STARTER_BATCH4:
		if not batch4.has(sid):
			fails += 1
			print("SHOPTEST FAIL STARTER_BATCH4 里有不属于第四批的东西 ", sid)
	# 1c) 开局直发要真的落到背包里 —— 用户口径是"翻行囊就能看见，每样一个"
	for sid in STARTER_BATCH4:
		if inventory.count_of(sid) < 1:
			fails += 1
			print("SHOPTEST FAIL 开局背包里没有 ", sid)
	# 1c-2) 补漏批 18 件：必须在 ItemDB 里、且真的落到背包
	for sid in STARTER_LEFTOVERS:
		if not ItemDB.has_item(sid):
			fails += 1
			print("SHOPTEST FAIL 补漏名单里的 item 不在 ItemDB ", sid)
		elif inventory.count_of(sid) < 1:
			fails += 1
			print("SHOPTEST FAIL 补漏件没进开局背包 ", sid)
	# 1d) 全库不许出现"孤儿"物品：每件至少有一种拿到的办法
	#     （开局常备 / 第四批 / 补漏批 / 铺子在卖 / 场景里能捡 / 任务奖励）。
	#     2026-11-26 用户问"是不是还有东西没进背包"，一查 67 件里 18 件彻底无来源 ——
	#     就是因为少这层校验。以后加物品忘了接线，这里直接报名字，别再靠人眼盘。
	var reachable := {}
	for sid in ["stone_piece", "herb", "dry_ration", "copper_coin", "old_letter"]:
		reachable[sid] = true
	for sid in STARTER_BATCH4:
		reachable[sid] = true
	for sid in STARTER_LEFTOVERS:
		reachable[sid] = true
	for sid in STARTER_GEAR_UPGRADE:
		reachable[sid] = true
	for sid in STARTER_BATCH5:
		reachable[sid] = true
	for sid in SHOP_STOCK:
		reachable[sid] = true
	for k in PICKUPS:
		reachable[String(k["item"])] = true
	for p in PROPS:
		if String(p.get("interact", "")) == "pickup":
			reachable[String(p.get("item", ""))] = true
	# 伐木小游戏的产出（2026-12-01）：木材只在砍树界面里掉，地上不投放、铺子也不卖
	reachable["wood"] = true
	for q in QuestDB.QUESTS.values():
		for r in (q as Dictionary).get("reward", []):
			reachable[String((r as Dictionary).get("item", ""))] = true
	for iid in ItemDB.ITEMS.keys():
		if not reachable.has(String(iid)):
			fails += 1
			print("SHOPTEST FAIL 这件物品没有任何获取途径 ", iid, " ", ItemDB.display_name(String(iid)))
	# 1e) 补漏批里"能穿"的四件必须真的穿得上：槽位登记对、equip() 收得下。
	#     "背包里躺着却穿不进去"最招人烦，而 head / outer 两个槽一直是空的 ——
	#     斗笠、蓑衣就是它们的第一件。穿完立刻还原，别影响后面的装备断言。
	var slot_expect := {"bamboo_hat": "head", "straw_cape": "outer",
		"woodcutter_knife": "weapon", "oil_paper_umbrella": "weapon"}
	var worn_backup: Dictionary = equipment.to_dict()
	for eid in slot_expect.keys():
		var want_slot := String(slot_expect[eid])
		if equipment.slot_of(String(eid)) != want_slot:
			fails += 1
			print("SHOPTEST FAIL 槽位登记对不上 ", eid, " -> ",
				equipment.slot_of(String(eid)), " 应为 ", want_slot)
		equipment.equip(String(eid))
		if equipment.item_at(want_slot) != String(eid):
			fails += 1
			print("SHOPTEST FAIL 补漏的装备穿不上 ", eid, " → ", want_slot)
		equipment.unequip(want_slot)
	equipment.from_dict(worn_backup)
	# 同一件不该既能买又能捡，否则"珍稀件得自己走过去拿"这条设计就废了
	for k in PICKUPS:
		var pid := String(k["item"])
		if SHOP_STOCK.has(pid):
			fails += 1
			print("SHOPTEST FAIL 同一件既在铺子里卖又能在地上捡 ", pid)
	# 采集点 id 唯一、坐标不重叠：两件叠在一格上，玩家只能捡到一件
	var seen_cell := {}
	var seen_pid := {}
	for k in PICKUPS:
		var cell_key := "%d,%d" % [int(k["x"]), int(k["y"])]
		if seen_cell.has(cell_key):
			fails += 1
			print("SHOPTEST FAIL 两处采集物占了同一格 ", cell_key, " ", k["id"])
		seen_cell[cell_key] = true
		var pick_id := String(k["id"])
		if seen_pid.has(pick_id):
			fails += 1
			print("SHOPTEST FAIL 采集物 id 重复 ", pick_id)
		seen_pid[pick_id] = true

	# 2) 王婶：做完任务弹商店，没接任务仍是接任务（别把主线顶掉）
	var w := _npc_by_id("wangshe")
	quests[QUEST_BAOZI] = Q2
	if w == null or String(_npc_pages(w).get("action", "")) != "open_shop":
		fails += 1
		print("SHOPTEST FAIL 王婶 Q2 没弹商店")
	quests[QUEST_BAOZI] = Q0
	if String(_npc_pages(w).get("action", "")) != "quest_accept:baozi_delivery":
		fails += 1
		print("SHOPTEST FAIL 王婶 Q0 的接任务分支丢了")

	# 3) 卖货：3 野菜 = 3 文，一次全出手
	inventory.clear()
	inventory.add("copper_coin", 5)
	inventory.add("wild_veg", 3)
	_on_dialogue_chosen(0, "sell:wild_veg")
	if inventory.count_of("copper_coin") != 8 or inventory.count_of("wild_veg") != 0:
		fails += 1
		print("SHOPTEST FAIL 卖货结算 钱=", inventory.count_of("copper_coin"),
			" 野菜=", inventory.count_of("wild_veg"))
	# 卖完这一屏不该还列着野菜
	if _choices_contain("野菜"):
		fails += 1
		print("SHOPTEST FAIL 卖光了菜单里还有野菜")
	dialogue.close(false)

	# 4) 买草鞋：扣钱、进包、移速当场变快
	inventory.clear()
	inventory.add("copper_coin", 10)
	var t0 := step_time
	_on_dialogue_chosen(0, "buy:straw_shoes")
	if inventory.count_of("copper_coin") != 4 or inventory.count_of("straw_shoes") != 1:
		fails += 1
		print("SHOPTEST FAIL 买草鞋结算 钱=", inventory.count_of("copper_coin"),
			" 鞋=", inventory.count_of("straw_shoes"))
	if not is_equal_approx(step_time, t0):
		fails += 1
		print("SHOPTEST FAIL 没穿的草鞋就加速了 ", step_time, " vs ", t0)
	_on_wear_requested("equip", "straw_shoes")
	if step_time >= t0:
		fails += 1
		print("SHOPTEST FAIL 穿上草鞋没加速 ", step_time, " vs ", t0)
	_on_wear_requested("unequip", "shoes")
	if not is_equal_approx(step_time, t0):
		fails += 1
		print("SHOPTEST FAIL 卸下草鞋没恢复 ", step_time, " vs ", t0)
	# 买过的不再列；剩 4 文买不起背篓（5 文），也不该列
	if _choices_contain("草鞋"):
		fails += 1
		print("SHOPTEST FAIL 已买的草鞋还在菜单里")
	if _choices_contain("背篓"):
		fails += 1
		print("SHOPTEST FAIL 钱不够还把背篓摆出来")
	dialogue.close(false)

	# 5) 买背篓：买了只进包不扩容，到装备栏穿上才按 item_stats 的 bag 字段扩容
	inventory.clear()
	inventory.add("copper_coin", 20)
	var cap0 := inventory.cat_cap
	_on_dialogue_chosen(0, "buy:basket")
	if inventory.cat_cap != cap0:
		fails += 1
		print("SHOPTEST FAIL 没穿的背篓就扩容了 ", inventory.cat_cap, " 期望 ", cap0)
	_on_wear_requested("equip", "basket")
	if inventory.cat_cap != cap0 + _bag_bonus():
		fails += 1
		print("SHOPTEST FAIL 穿上背篓没扩容 ", inventory.cat_cap, " 期望 ", cap0 + _bag_bonus())
	if inv_ui != null and inv_ui._slots.size() != inventory.cat_cap:
		fails += 1
		print("SHOPTEST FAIL 背包界面格数没跟上 ", inv_ui._slots.size(), " vs ", inventory.cat_cap)
	_on_wear_requested("unequip", "bag")
	dialogue.close(false)

	# 5b) 良品容器 +12：MAX_PER_CAT 以前写死 24（只算背篓的 +6），30 会被 clampi 截到 24，
	#     表现就是"穿上劣质储物袋没加格子"。这里钉住实际能到 30。
	inventory.add("pouch_space", 1)
	_on_wear_requested("equip", "pouch_space")
	if inventory.cat_cap != INVENTORY_BASE + 12:
		fails += 1
		print("SHOPTEST FAIL 储物袋每类 +12 没生效 ", inventory.cat_cap, " 期望 ", INVENTORY_BASE + 12)
	# 缩容保护：把一件东西放到"可见区之外"，卸下容器后它必须被搬回前 18 格，不能凭空看不见。
	inventory.slots[inventory._offset("material") + 24] = {"id": "stone_piece", "count": 1}
	_on_wear_requested("unequip", "bag")
	if inventory.count_of("stone_piece") != 1:
		fails += 1
		print("SHOPTEST FAIL 卸下容器后物品掉进看不见的格子 ", inventory.count_of("stone_piece"))

	# 5c) 「行囊装备」那栏的判据是"有没有槽位映射"，所以要保证只有真装备有映射：
	#     布钱袋/铜钱串是点开得铜钱的消耗品（2026-11-27 从腰间配饰摘掉），
	#     竹编筐反过来升格成背包装备（bag +6，和背篓/储物袋同槽三选一）。
	for cid in ["coin_pouch", "coin_string"]:
		if not equipment.slot_of(String(cid)).is_empty():
			fails += 1
			print("SHOPTEST FAIL 消耗品还挂着装备槽 ", cid, " -> ", equipment.slot_of(String(cid)))
	if ITEM_STATS.value("bamboo_basket", "bag", 0) != 6:
		fails += 1
		print("SHOPTEST FAIL 竹编筐容量不是 6 ", ITEM_STATS.value("bamboo_basket", "bag", 0))
	if ItemMeta.category_of("bamboo_basket") != "equip" or ItemMeta.sub_of("bamboo_basket") != "accessory":
		fails += 1
		print("SHOPTEST FAIL 竹编筐没归装备佩饰 ", ItemMeta.category_of("bamboo_basket"), "/", ItemMeta.sub_of("bamboo_basket"))
	inventory.add("coin_pouch", 1)
	inventory.add("coin_string", 1)
	inventory.add("bamboo_basket", 1)
	if inv_ui != null:
		var wear_ids: Array = inv_ui._wearable_in_bag()
		if wear_ids.has("coin_pouch") or wear_ids.has("coin_string"):
			fails += 1
			print("SHOPTEST FAIL 钱袋/钱串还在行囊装备里 ", wear_ids)
		if not wear_ids.has("bamboo_basket"):
			fails += 1
			print("SHOPTEST FAIL 竹编筐没进行囊装备 ", wear_ids)

	# 6) 捡地上的东西：走真的 _pick_up（入包 / 从列表移除 / 记进 picked_names）
	#    采集点整体下线后 PICKUPS 是空的，这段就没东西可捡 —— 跳过而不是硬造一个假节点。
	inventory.clear()
	if pickups.is_empty():
		print("SHOPTEST SKIP 地上没有采集点（PICKUPS 为空），拾取流程暂不可测")
	else:
		var n0 := pickups.size()
		var first = pickups[0]
		var fid := String(first.data.get("item", ""))
		var fname := String(first.name)
		_pick_up(first)
		if pickups.size() != n0 - 1:
			fails += 1
			print("SHOPTEST FAIL 捡完没从列表移除 ", pickups.size(), " vs ", n0 - 1)
		if inventory.count_of(fid) != 1:
			fails += 1
			print("SHOPTEST FAIL 捡了没进包 ", fid, "=", inventory.count_of(fid))
		if not picked_names.has(fname):
			fails += 1
			print("SHOPTEST FAIL 捡了没记进 picked_names ", fname)

	# 7) 数字键真的接上了（不只是 choose() 能跑）：模拟按 "1"
	#    无头下没有帧循环，手动把逐字出字推到全出，再跑一帧 _process 让选项显现
	inventory.clear()
	inventory.add("copper_coin", 20)
	_open_shop(_npc_by_id("wangshe"))
	dialogue._chars = 9999.0
	dialogue._process(0.0)
	var ev := InputEventKey.new()
	ev.keycode = KEY_1
	ev.pressed = true
	_unhandled_input(ev)
	# 按 1 = 选「看看铺子里有什么」→ 打开独立商店界面（不再塞进对话选项）
	if shop_ui == null or not shop_ui.is_open():
		fails += 1
		print("SHOPTEST FAIL 按数字键 1 没打开商店界面")
	else:
		var buy_grid: GridContainer = shop_ui.find_child("BuyGrid", true, false)
		if buy_grid == null or buy_grid.get_child_count() < SHOP_STOCK.size():
			fails += 1
			print("SHOPTEST FAIL 商店没为每件货建卡片")
	shop_ui.close()
	dialogue.close(false)

	# 8) 任务做完说完话，必须真的把铺子摆出来（不只是 action 名字对）
	quests[QUEST_BAOZI] = Q2
	_on_dialogue_closed("open_shop")
	if not dialogue.is_open():
		fails += 1
		print("SHOPTEST FAIL Q2 说完话没弹出铺子")
	else:
		var has_entry := _choices_contain("铺子里") or _choices_contain("山货")
		if not has_entry:
			fails += 1
			print("SHOPTEST FAIL 铺子菜单里两个入口都没有：", dialogue.current_choices())
	dialogue.close(false)

	# 9) 存档要记住背包格数：背篓买的格子读档后不能缩回 20
	SaveGame.override_path = "user://_shoptest.json"
	save_enabled = true
	inventory.resize(INVENTORY_BASE + _bag_bonus())
	_save_game()
	var sd := SaveGame.load_data()
	if int(sd.get("inv_cap", 0)) != inventory.cat_cap:
		fails += 1
		print("SHOPTEST FAIL 存档没记住背包格数 ", sd.get("inv_cap"), " vs ", inventory.cat_cap)
	SaveGame.erase()
	SaveGame.override_path = ""
	save_enabled = false

	# 10) 右侧"物品"图标：模拟一次左键，必须开关行囊；角标数字 = 已占格数
	if bag_btn == null or inv_ui == null:
		fails += 1
		print("SHOPTEST FAIL 右侧物品图标没建出来")
	else:
		if inv_ui.is_open():
			inv_ui.set_open(false)
		var me := InputEventMouseButton.new()
		me.button_index = MOUSE_BUTTON_LEFT
		me.pressed = true
		bag_btn._on_input(me)
		if not inv_ui.is_open():
			fails += 1
			print("SHOPTEST FAIL 点右侧物品图标没打开行囊")
		bag_btn._on_input(me)
		if inv_ui.is_open():
			fails += 1
			print("SHOPTEST FAIL 再点一次没关上行囊")
		if bag_btn._badge_count.text != str(inventory.used_slots()):
			fails += 1
			print("SHOPTEST FAIL 角标数字不对 ", bag_btn._badge_count.text,
				" vs ", inventory.used_slots())

	# 11) 大容量行囊：基础 60 格；格子区挂在 ScrollContainer 下，内容高过视口才滚得动
	if inv_ui == null:
		fails += 1
		print("SHOPTEST FAIL 行囊界面没建出来")
	else:
		if inventory.capacity < 60:
			fails += 1
			print("SHOPTEST FAIL 基础容量没做大 ", inventory.capacity)
		var grid: GridContainer = inv_ui.find_child("Grid", true, false)
		var scroll: ScrollContainer = inv_ui.find_child("BagScroll", true, false)
		if grid == null or scroll == null:
			fails += 1
			print("SHOPTEST FAIL 格子区没挂滚动容器 grid=", grid, " scroll=", scroll)
		elif not _is_descendant_of(grid, scroll):
			fails += 1
			print("SHOPTEST FAIL Grid 不在 BagScroll 滚动区内")
		elif grid.get_parent() != scroll:
			# grid 必须直接挂在 scroll 下。旧版中间垫了个 minimum=40 的普通 Control，
			# scroll 只看到 40 高 → v_scroll_range=0 → 滚轮翻不动（用户反馈"不能下滑"）。
			# 外框高度由上层普通 Control 的 PageStack 锁死，grid 撑不大的。
			fails += 1
			print("SHOPTEST FAIL Grid 没直接挂在 BagScroll 下（垫层会让滚动失效） parent=",
				grid.get_parent())
		elif grid.get_combined_minimum_size().y <= scroll.size.y:
			fails += 1
			print("SHOPTEST FAIL 内容没超过视口，滚动条不会出现 ",
				grid.get_combined_minimum_size().y, " vs ", scroll.size.y)
		# 滚动条隐藏但滚动仍可用：用 SHOW_NEVER 而不是 DISABLED
		if scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_SHOW_NEVER:
			fails += 1
			print("SHOPTEST FAIL 侧边滚动条没隐藏 ", scroll.vertical_scroll_mode)
		# 参考图密度：一行六个。图标 2026-11-27 从 24px 改成 **32px 1:1 直显** ——
		# 24px 是 0.75 倍最近邻缩放，会把 1px 描边打碎成断点（青布软甲/安绳佩链 看着"脏"）。
		# 像素画只允许整数倍：32（格子 38，左右各留 3px）或 16。
		if grid.columns != 6:
			fails += 1
			print("SHOPTEST FAIL 格子不是一行六个 ", grid.columns)
		var ico: TextureRect = inv_ui._slots[0]["icon"]
		if ico.custom_minimum_size != Vector2(32, 32):
			fails += 1
			print("SHOPTEST FAIL 图标不是 32px 1:1 直显 ", ico.custom_minimum_size)
		# 真缩放而非"保持原尺寸"：否则 32px 纹理会溢出 38px 格子（截图实证）
		if ico.expand_mode != TextureRect.EXPAND_IGNORE_SIZE or \
			ico.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED:
			fails += 1
			print("SHOPTEST FAIL 图标没开真缩放 ", ico.expand_mode, " / ", ico.stretch_mode)
		# 选中只换边框颜色，宽度必须仍是 1，图标不缩放
		var first_slot: PanelContainer = inv_ui._slots[0]["panel"]
		var normal_border := (first_slot.get_theme_stylebox("panel") as StyleBoxFlat).border_width_left
		inv_ui._selected = 0
		inv_ui._refresh()
		var sel_border := (first_slot.get_theme_stylebox("panel") as StyleBoxFlat).border_width_left
		if normal_border != 1 or sel_border != 1:
			fails += 1
			print("SHOPTEST FAIL 选中时边框被加粗 ", normal_border, " -> ", sel_border)
		inv_ui._selected = -1
		inv_ui._refresh()

	# 12) 详情卡底部的「收起行囊」按钮已删（用户 2026-11-26）。
	#     这里反过来钉住"别又长回来"，同时确认关行囊的路还在（键盘 Esc）。
	if inv_ui == null:
		fails += 1
		print("SHOPTEST FAIL 行囊界面没建出来（详情卡按钮检查）")
	else:
		var detail: Node = inv_ui.find_child("ItemDetail", true, false)
		if detail == null:
			fails += 1
			print("SHOPTEST FAIL 找不到详情卡 ItemDetail")
		else:
			# 2026-11-28 起详情卡底部有「学习武功」（只对秘籍显形，默认隐藏）。
			# 这条断言的本意是"别把常驻按钮又加回来"，所以只数**可见**的按钮。
			var btns := 0
			for ch in detail.find_children("*", "Button", true, false):
				if ch.visible:
					btns += 1
			if btns != 0:
				fails += 1
				print("SHOPTEST FAIL 详情卡里还有常驻按钮 ", btns)
		inv_ui.set_open(true)
		var esc := InputEventKey.new()
		esc.keycode = KEY_ESCAPE
		esc.pressed = true          # 只设 keycode、pressed 默认 false，会被"按下才处理"那道门挡掉
		_unhandled_input(esc)
		if inv_ui.is_open():
			fails += 1
			print("SHOPTEST FAIL 按 Esc 没关掉行囊")

	# 13) 六个大分类：标签数、id、每类都有归属、默认选中态
	#     （「特殊」「任务」已降级成「其他」下面的小分类，不再单独占页签）
	if inv_ui == null:
		fails += 1
		print("SHOPTEST FAIL 行囊界面没建出来（分类检查）")
	else:
		var want_ids := ["equip", "book", "consum", "material", "map", "other"]
		if inv_ui._cat_buttons.size() != 6:
			fails += 1
			print("SHOPTEST FAIL 分类标签数不是 6 ", inv_ui._cat_buttons.size())
		else:
			for i in 6:
				if String(inv_ui._cat_buttons[i]["id"]) != want_ids[i]:
					fails += 1
					print("SHOPTEST FAIL 分类 id 不对 ", i, " = ", inv_ui._cat_buttons[i]["id"])
		# 每件物品都要有分类，且分类必须落在六类里
		var consts: Dictionary = inv_ui.get_script().get_script_constant_map()
		var cat_of: Dictionary = consts.get("CATEGORY_OF", {})
		var all_item_ids := ["stone_piece", "herb", "dry_ration", "copper_coin", "baozi",
			"old_letter", "wild_veg", "firewood", "mushroom", "straw_shoes", "basket"]
		for id in all_item_ids:
			var cat := String(cat_of.get(id, ""))
			if not want_ids.has(cat):
				fails += 1
				print("SHOPTEST FAIL 物品没归类或归到旧类 ", id, " -> ", cat)
		# 「任务」「珍品」落在「其他」大类；药方归消耗品（配方小类）。
		# 火折子/马灯 2026-11-26 从「其他→特殊」提到「装备→副手」，所以归 equip。
		if String(cat_of.get("firestarter", "")) != "equip" or \
			String(cat_of.get("oil_lamp", "")) != "equip" or \
			String(cat_of.get("baozi", "")) != "other" or \
			String(cat_of.get("old_letter", "")) != "other" or \
			String(cat_of.get("gold_ingot", "")) != "other" or \
			String(cat_of.get("prescription", "")) != "consum":
			fails += 1
			print("SHOPTEST FAIL 副手/任务/珍品/配方 归属不对 ",
				cat_of.get("firestarter", ""), " / ", cat_of.get("old_letter", ""), " / ",
				cat_of.get("prescription", ""))
		# 2026-11-27 用户定：紫薯/胡萝卜/土豆/止血草归材料（食材/药材），不写属性
		for mid in ["purple_yam", "carrot", "potato", "herb"]:
			if String(cat_of.get(mid, "")) != "material":
				fails += 1
				print("SHOPTEST FAIL 食材药材没归材料 ", mid, " -> ", cat_of.get(mid, ""))
		if ItemMeta.sub_of("purple_yam") != "food" or ItemMeta.sub_of("carrot") != "food" \
			or ItemMeta.sub_of("potato") != "food" or ItemMeta.sub_of("herb") != "herb":
			fails += 1
			print("SHOPTEST FAIL 食材药材小类不对")
		# 2026-11-27 用户定：灵芝、老山参从「消耗品→药物」改归「材料→药材」
		for mid in ["lingzhi", "ginseng"]:
			if String(cat_of.get(mid, "")) != "material" or ItemMeta.sub_of(mid) != "herb":
				fails += 1
				print("SHOPTEST FAIL 灵芝/老山参没归材料药材 ", mid, " -> ",
					cat_of.get(mid, ""), " / ", ItemMeta.sub_of(mid))
		# 2026-11-27 用户定：劣质储物袋 = 装备→佩饰、穿背包槽、每分类 +12 格、良品·中
		if String(cat_of.get("pouch_space", "")) != "equip" \
			or ItemMeta.sub_of("pouch_space") != "accessory":
			fails += 1
			print("SHOPTEST FAIL 劣质储物袋没归装备→佩饰 ", cat_of.get("pouch_space", ""),
				" / ", ItemMeta.sub_of("pouch_space"))
		if equipment != null and equipment.slot_of("pouch_space") != "bag":
			fails += 1
			print("SHOPTEST FAIL 劣质储物袋没接背包槽 ", equipment.slot_of("pouch_space"))
		if ITEM_STATS.value("pouch_space", "bag", 0) != 12:
			fails += 1
			print("SHOPTEST FAIL 劣质储物袋容量不是 12 ", ITEM_STATS.of("pouch_space"))
		if QualityDB.full_label("pouch_space") != "良品·中":
			fails += 1
			print("SHOPTEST FAIL 劣质储物袋品质不是良品·中 ", QualityDB.full_label("pouch_space"))
		# 竹编筐 2026-11-27 用户定改凡品：full_label 必须正好是"凡品"（凡品不分上中下）
		if QualityDB.full_label("bamboo_basket") != "凡品":
			fails += 1
			print("SHOPTEST FAIL 竹编筐品质不是凡品 ", QualityDB.full_label("bamboo_basket"))
		# 「装备 → 副手」小分类 = 副手槽：这类里的必须真能穿 offhand，反过来也成立
		# （能穿副手的物品必须落在这个小类里，否则玩家在行囊里找不到它）
		if equipment != null:
			for cid in cat_of.keys():
				if ItemMeta.sub_of(String(cid)) == "offhand" and \
					equipment.slot_of(String(cid)) != "offhand":
					fails += 1
					print("SHOPTEST FAIL 「副手」小类里混进了穿不上副手的物品 ", cid,
						" -> ", equipment.slot_of(String(cid)))
			for cid in equipment.ITEM_SLOT.keys():
				if equipment.slot_of(String(cid)) != "offhand":
					continue
				if String(cat_of.get(cid, "")) != "equip" or ItemMeta.sub_of(String(cid)) != "offhand":
					fails += 1
					print("SHOPTEST FAIL 能穿副手却没归到「装备→副手」 ", cid,
						" cat=", cat_of.get(cid, ""), " sub=", ItemMeta.sub_of(String(cid)))
		# 分类行独占最上面一排（按钮恢复 42px），紧跟一排小分类，物品介绍在下面那一行里撑满高度
		var cat_bar := inv_ui._item_page.get_child(0) as Control
		var sub_bar_node := inv_ui._item_page.get_child(1) as Control
		var item_row := inv_ui._item_page.get_child(2) as Control
		var detail_card: Control = null
		if item_row != null:
			detail_card = item_row.get_child(1) as Control
		var wide_btn: Button = inv_ui._cat_buttons[0]["button"] as Button
		var center_col: Control = null
		if item_row != null:
			center_col = item_row.get_child(0) as Control
		if cat_bar == null or sub_bar_node == null or detail_card == null or \
			wide_btn == null or center_col == null or \
			wide_btn.custom_minimum_size.x != 42 or \
			wide_btn.size_flags_horizontal != Control.SIZE_SHRINK_BEGIN or \
			center_col.custom_minimum_size.x < 260 or \
			detail_card.size_flags_vertical != Control.SIZE_EXPAND_FILL:
			fails += 1
			print("SHOPTEST FAIL 分类行/物品介绍上下结构或按钮尺寸不对")
		var bag_scroll := inv_ui.find_child("BagScroll", true, false) as Control
		var bag_grid := inv_ui.find_child("Grid", true, false) as Control
		if bag_scroll == null or bag_grid == null or bag_grid.size.x > bag_scroll.size.x + 0.5:
			fails += 1
			print("SHOPTEST FAIL 六列格子比滚动区宽，最后一列会被裁 ",
				bag_grid.size.x if bag_grid != null else -1,
				" vs ", bag_scroll.size.x if bag_scroll != null else -1)
		# 切分类后：只有匹配类的格子可见，别的都隐藏；选中被清空
		inv_ui.set_open(true)
		# 前面的买卖已消耗装备，这里补两件让断言确定（可重复 add，不会溢出 60 格）
		inventory.add("straw_shoes", 1)
		inventory.add("basket", 1)
		# 空格子是容量占位，设计上一直可见；只数"有物品且可见"的格子
		inv_ui._on_category("equip")
		var visible_n := 0
		var equip_rng := inventory.cat_range("equip")
		for i in inv_ui._slots.size():
			if (inv_ui._slots[i]["panel"] as PanelContainer).visible and \
				not inventory.slots[equip_rng.x + i].is_empty():
				visible_n += 1
		if visible_n != 2:   # 草鞋 + 背篓
			fails += 1
			print("SHOPTEST FAIL 装备分类可见物品数不对 ", visible_n, " (期望 2)")
		inv_ui._on_category("book")   # 秘籍类此时背包里没货，应无可见物品
		var bad_n := 0
		var book_rng := inventory.cat_range("book")
		for i in inv_ui._slots.size():
			if (inv_ui._slots[i]["panel"] as PanelContainer).visible and \
				not inventory.slots[book_rng.x + i].is_empty():
				bad_n += 1
		if bad_n != 0:
			fails += 1
			print("SHOPTEST FAIL 空分类显示了物品 ", bad_n)
		# 当前分类的按钮不能 disabled —— 必须能点，点了给反馈（用户报过"点了没反应"）
		inv_ui._on_category("equip")
		var equip_btn: Button = inv_ui._cat_buttons[0]["button"]
		if equip_btn.disabled:
			fails += 1
			print("SHOPTEST FAIL 当前分类按钮被禁用，点了不会有反应")
		equip_btn.pressed.emit()   # 走真实按钮信号
		# 底栏改成常驻五数值后，操作反馈走地图 toast，不再写 _status
		if inv_ui._cat != "equip" or not toast.text.contains("当前分类"):
			fails += 1
			print("SHOPTEST FAIL 点当前分类没反馈 ", inv_ui._cat, " / ", toast.text)

		# 小分类（大分类下面那排）：按钮内容跟着大分类走，切类要重建并回到「全部」
		var sub_labels: Array = []
		for e2 in inv_ui._sub_buttons:
			sub_labels.append((e2["button"] as Button).text)
		if sub_labels != ["全部", "武器", "副手", "衣甲", "佩饰", "秘宝"]:
			fails += 1
			print("SHOPTEST FAIL 装备小分类不是 全部/武器/副手/衣甲/佩饰/秘宝 ", sub_labels)
		# 选「武器」：草鞋（衣甲）和背篓（佩饰）都必须藏掉
		inv_ui._on_sub_category("weapon")
		var weapon_n := 0
		for i in inv_ui._slots.size():
			if (inv_ui._slots[i]["panel"] as PanelContainer).visible and \
				not inventory.slots[i].is_empty():
				weapon_n += 1
		if weapon_n != 0:
			fails += 1
			print("SHOPTEST FAIL 选武器小分类后仍显示非武器 ", weapon_n)
		# 选「副手」：塞一件火折子，只该看见它（草鞋/背篓都得藏掉）
		inventory.add("firestarter", 1)
		inv_ui._on_sub_category("offhand")
		var off_ids: Array = []
		for i in inv_ui._slots.size():
			if (inv_ui._slots[i]["panel"] as PanelContainer).visible and \
				not inventory.slots[i].is_empty():
				off_ids.append(String(inventory.slots[i].get("id", "")))
		if off_ids != ["firestarter"]:
			fails += 1
			print("SHOPTEST FAIL 副手小分类过滤不对 ", off_ids)
		# 换大分类必须回「全部」：上一类的小分类在这一类未必存在，留着会一片空
		inv_ui._on_category("consum")
		if inv_ui._sub != "all":
			fails += 1
			print("SHOPTEST FAIL 换大分类后小分类没回到全部 ", inv_ui._sub)
		var sub2: Array = []
		for e3 in inv_ui._sub_buttons:
			sub2.append((e3["button"] as Button).text)
		if sub2 != ["全部", "消耗", "药物", "宝箱", "配方", "其他"]:
			fails += 1
			print("SHOPTEST FAIL 消耗品小分类不对 ", sub2)
		# 秘籍是子类最多的一类（内功 + 八门武功），这一排最容易挤爆，单独核一次文案
		inv_ui._on_category("book")
		var sub3: Array = []
		for e4 in inv_ui._sub_buttons:
			sub3.append((e4["button"] as Button).text)
		if sub3 != ["全部", "内功", "拳掌", "轻功", "剑法", "刀法", "长兵", "短兵", "软兵", "弓法", "音律"]:
			fails += 1
			print("SHOPTEST FAIL 秘籍小分类不对 ", sub3)
		# 数据自洽：只要某个大分类定义了子分类，它下面每件物品都必须有归属。
		# 以后往 SUB_OF 里漏登记一件（比如新加装备忘了补），这里会直接炸出来。
		for cat_key in ItemMeta.SUBGROUPS.keys():
			var valid: Array = []
			for d in ItemMeta.subgroups_of(String(cat_key)):
				valid.append(String(d["id"]))
			for item_id in ItemMeta.CATEGORY_OF.keys():
				if ItemMeta.category_of(String(item_id)) != String(cat_key):
					continue
				var sub_id := ItemMeta.sub_of(String(item_id))
				if sub_id == "" or not valid.has(sub_id):
					fails += 1
					print("SHOPTEST FAIL 物品没登记小分类 ", item_id,
						" cat=", cat_key, " sub=", sub_id)
		inv_ui._on_category("equip")

	# 14) 用户手抠图集里的 5 件杂物：能买进包、有真图标、落在正确分类
	#     这 5 件之前只有图标没接物品表，行囊里永远看不到 —— 补齐后必须验住。
	var new_ids := ["manual", "map", "bundle", "firestarter", "bowl"]
	# 火折子归「装备 → 副手」（它唯一能穿的槽是副手）；包袱、碗是普通杂物 → 「其他 → 其他」
	var new_cats := ["book", "map", "other", "equip", "other"]
	var consts2: Dictionary = inv_ui.get_script().get_script_constant_map()
	var cat_of2: Dictionary = consts2.get("CATEGORY_OF", {})
	inventory.clear()
	inventory.add("copper_coin", 100)
	for i in new_ids.size():
		var nid: String = new_ids[i]
		if ItemDB.buy_price(nid) <= 0:
			fails += 1
			print("SHOPTEST FAIL 新杂物没定价 ", nid)
			continue
		_on_dialogue_chosen(0, "buy:" + nid)
		if inventory.count_of(nid) != 1:
			fails += 1
			print("SHOPTEST FAIL 新杂物买不进包 ", nid)
		if ItemDB.icon(nid) == null:
			fails += 1
			print("SHOPTEST FAIL 新杂物没图标 ", nid)
		if String(cat_of2.get(nid, "")) != new_cats[i]:
			fails += 1
			print("SHOPTEST FAIL 新杂物分类不对 ", nid, " -> ", cat_of2.get(nid, ""))
	dialogue.close(false)
	# 秘籍/地图两个原本空的分类，现在切过去要能看到刚买的货
	for pair in [["book", "manual"], ["map", "map"]]:
		inv_ui._on_category(pair[0])
		var shown := 0
		for i in inv_ui._slots.size():
			if (inv_ui._slots[i]["panel"] as PanelContainer).visible and \
				not inventory.slots[i].is_empty():
				shown += 1
		if shown != 1:
			fails += 1
			print("SHOPTEST FAIL 新分类看不到货 ", pair[0], " shown=", shown)

	# 15) 独立商店界面：图标+价格都摆出来；钱不够置灰；点按钮真能买卖；关闭能收起
	if shop_ui == null:
		fails += 1
		print("SHOPTEST FAIL 商店界面没建出来")
	else:
		inventory.clear()
		inventory.add("copper_coin", 30)
		inventory.add("wild_veg", 2)     # 卖货区要有货
		shop_ui.open(inventory, SHOP_STOCK, HARVEST_ORDER)
		if not shop_ui.is_open():
			fails += 1
			print("SHOPTEST FAIL 商店打不开")
		var buy_grid: GridContainer = shop_ui.find_child("BuyGrid", true, false)
		var sell_list: VBoxContainer = shop_ui.find_child("SellList", true, false)
		if buy_grid == null or sell_list == null:
			fails += 1
			print("SHOPTEST FAIL 商店买卖区没建出来")
		else:
			# 买货卡片：第一件必须有图标 + 显示价格文字
			var first_buy: Dictionary = shop_ui._buy_cards[0]
			var b_icon: TextureRect = first_buy["icon"]
			var b_price: Label = first_buy["price"]
			if b_icon.texture == null or b_price.text.is_empty() or not b_price.text.contains("文"):
				fails += 1
				print("SHOPTEST FAIL 买货卡缺图标或价格 icon=", b_icon.texture, " price=", b_price.text)
			# 钱不够的置灰：把钱清零后刷新，草鞋(6文)应被禁用
			inventory.remove("copper_coin", inventory.count_of("copper_coin"))
			shop_ui._refresh()
			if not (shop_ui._buy_cards[0]["button"] as Button).disabled:
				fails += 1
				print("SHOPTEST FAIL 钱不够的货没置灰")
			# 卖货卡片：野菜有货就显示数量和单价，点"卖"真能结算
			inventory.add("copper_coin", 30)
			shop_ui._refresh()
			var veg_card: Dictionary = shop_ui._sell_cards[0]
			var s_icon: TextureRect = veg_card["icon"]
			var s_name: Label = veg_card["name"]
			if s_icon.texture == null or not s_name.text.contains("×2"):
				fails += 1
				print("SHOPTEST FAIL 卖货卡缺图标或数量 ", s_name.text)
			veg_card["button"].pressed.emit()   # 走真实按钮信号 → 应只弹确认，不结算
			if not shop_ui.is_confirm_open():
				fails += 1
				print("SHOPTEST FAIL 点卖货没弹确认框")
			if inventory.count_of("wild_veg") != 2 or inventory.count_of("copper_coin") != 30:
				fails += 1
				print("SHOPTEST FAIL 确认前就结算了 野菜=", inventory.count_of("wild_veg"),
					" 钱=", inventory.count_of("copper_coin"))
			var cancel_btn: Button = shop_ui.find_child("ConfirmCancel", true, false)
			if cancel_btn == null:
				fails += 1
				print("SHOPTEST FAIL 确认框没有取消按钮")
			else:
				cancel_btn.pressed.emit()
				if shop_ui.is_confirm_open():
					fails += 1
					print("SHOPTEST FAIL 取消后确认框没关")
				if inventory.count_of("wild_veg") != 2:
					fails += 1
					print("SHOPTEST FAIL 取消后还是卖了 野菜=", inventory.count_of("wild_veg"))
			# 再来一次并确认，才真结算
			veg_card["button"].pressed.emit()
			var ok_btn: Button = shop_ui.find_child("ConfirmOk", true, false)
			if ok_btn == null:
				fails += 1
				print("SHOPTEST FAIL 确认框没有确认按钮")
			else:
				ok_btn.pressed.emit()
			if shop_ui.is_confirm_open():
				fails += 1
				print("SHOPTEST FAIL 确认后确认框没关")
			if inventory.count_of("wild_veg") != 0 or inventory.count_of("copper_coin") != 32:
				fails += 1
				print("SHOPTEST FAIL 商店卖货结算错 野菜=", inventory.count_of("wild_veg"),
					" 钱=", inventory.count_of("copper_coin"))
			# 点买货卡：同样先确认，确认后才扣钱进包
			shop_ui._buy_cards[0]["button"].pressed.emit()
			if not shop_ui.is_confirm_open():
				fails += 1
				print("SHOPTEST FAIL 点买货没弹确认框")
			if inventory.count_of("straw_shoes") != 0 or inventory.count_of("copper_coin") != 32:
				fails += 1
				print("SHOPTEST FAIL 买货确认前就结算了 草鞋=", inventory.count_of("straw_shoes"),
					" 钱=", inventory.count_of("copper_coin"))
			shop_ui._on_confirm_ok()
			if inventory.count_of("straw_shoes") != 1 or inventory.count_of("copper_coin") != 26:
				fails += 1
				print("SHOPTEST FAIL 商店买货结算错 草鞋=", inventory.count_of("straw_shoes"),
					" 钱=", inventory.count_of("copper_coin"))
			# 关闭按钮收起界面
			var close_btn: Button = shop_ui.find_child("ShopClose", true, false)
			if close_btn == null:
				fails += 1
				print("SHOPTEST FAIL 商店关闭按钮没建出来")
			else:
				close_btn.pressed.emit()
				if shop_ui.is_open():
					fails += 1
					print("SHOPTEST FAIL 点离开没关掉商店")

	# 16) 手抠图标（第二批 16 件 + 粗布衣裤 2 件）：在货单里、真 PNG、分类对、能买进包
	var batch2 := [
		["wooden_sword", "equip"], ["wooden_gloves", "equip"],
		["dagger", "equip"], ["jade", "equip"],
		["external_manual", "book"], ["internal_manual", "book"],
		["purple_yam", "material"], ["carrot", "material"],
		["potato", "material"], ["water_flask", "consum"],
		["rope", "material"], ["dead_branch", "material"], ["poison_mushroom", "material"],
		["gold_ingot", "other"], ["silver", "other"], ["windmill", "other"],
		["cloth_shirt", "equip"], ["cloth_pants", "equip"],   # 粗布衣裤
	]
	inventory.clear()
	inventory.add("copper_coin", 500)
	var cat_of3: Dictionary = inv_ui.CATEGORY_OF
	for pair in batch2:
		var bid: String = pair[0]
		if not ItemDB.has_item(bid) or not SHOP_STOCK.has(bid):
			fails += 1
			print("SHOPTEST FAIL 第二批物品没接入 ", bid)
			continue
		var tex: Texture2D = ItemDB.icon(bid)   # 真 PNG 应是 32×32；字符画回退也是 32×32 但下面查路径
		if tex == null or tex.get_width() != 32 or tex.get_height() != 32:
			fails += 1
			print("SHOPTEST FAIL 第二批图标尺寸不对 ", bid)
		if not ResourceLoader.exists("res://assets/icons/" + bid + ".png"):
			fails += 1
			print("SHOPTEST FAIL 第二批缺真 PNG ", bid)
		if String(cat_of3.get(bid, "")) != String(pair[1]):
			fails += 1
			print("SHOPTEST FAIL 第二批分类不对 ", bid, " -> ", cat_of3.get(bid, ""))
		_on_dialogue_chosen(0, "buy:" + bid)
		if inventory.count_of(bid) != 1:
			fails += 1
			print("SHOPTEST FAIL 第二批买不进包 ", bid)
	dialogue.close(false)
	# 商店买货卡片池要装得下整张货单（23 件），不能卡在旧的 12 张
	var cards_n: int = shop_ui._buy_cards.size()
	if cards_n < SHOP_STOCK.size():
		fails += 1
		print("SHOPTEST FAIL 买货卡片池不够 ", cards_n, " < ", SHOP_STOCK.size())

	# 16b) 2026-11-26 的品质重排 + 改名 + 毛笔改武器（用户对着清单手改的数据）
	#      秘境：秘籍走"天地玄黄甲乙丙"另一套档名，器物仍走凡/良/优；两套共用同一套阶。
	var want_tier := {
		"wooden_sword": "white", "folding_fan": "white", "writing_brush": "white",
		"dagger": "green", "woodcutter_knife": "green", "oil_paper_umbrella": "green",
		"water_flask": "white", "coin_pouch": "white", "coin_string": "white",
		"cloth_gloves": "white", "jade": "green", "jade_pendant": "green",
		"bronze_mirror": "green", "oil_lamp": "green", "healing_salve": "green",
		"gold_ingot": "blue", "blue_soft_armor": "green",
		# 竹编筐 2026-11-27 用户定从良品·中降为凡品（bag +6 本来就是凡品档，降完不再是例外）
		"bamboo_basket": "white",
	}
	for qid in want_tier.keys():
		if QualityDB.tier_of(String(qid)) != String(want_tier[qid]):
			fails += 1
			print("SHOPTEST FAIL 品质重排没生效 ", qid, " -> ", QualityDB.tier_of(String(qid)),
				" 期望 ", want_tier[qid])
	# 阶也要对：匕首 良品·中、柴刀 良品·下、玉平安扣 良品·上、
	# 青布软甲 良品·上（"标上等、给中档数"的例外，数值在下面单独断言）
	var want_grade := {"dagger": "中", "woodcutter_knife": "下", "jade_pendant": "上",
		"blue_soft_armor": "上"}
	for gid in want_grade.keys():
		if QualityDB.grade_of(String(gid)) != String(want_grade[gid]):
			fails += 1
			print("SHOPTEST FAIL 品质阶不对 ", gid, " -> ", QualityDB.grade_of(String(gid)))
	if QualityDB.full_label("blue_soft_armor") != "良品·上":
		fails += 1
		print("SHOPTEST FAIL 青布软甲品质标注不对 ", QualityDB.full_label("blue_soft_armor"))
	if ITEM_STATS.value("blue_soft_armor", "hp", 0) != 45 \
		or ITEM_STATS.value("blue_soft_armor", "mp", 0) != 16:
		fails += 1
		print("SHOPTEST FAIL 青布软甲数值不对 ", ITEM_STATS.of("blue_soft_armor"))
	if QualityDB.full_label("wooden_sword") != "凡品":
		fails += 1
		print("SHOPTEST FAIL 凡品不该拼阶 ", QualityDB.full_label("wooden_sword"))
	if QualityDB.full_label("dagger") != "良品·中":
		fails += 1
		print("SHOPTEST FAIL 良品·中 显示不对 ", QualityDB.full_label("dagger"))
	# 秘籍：四本都是丙档，且**必须拼阶**（丙不是"默认档"，不能像凡品那样省掉阶）
	var book_tier := {"manual": "中", "external_manual": "下", "internal_manual": "中", "yellow_scroll": "上"}
	for bkid in book_tier.keys():
		if not QualityDB.has_quality(String(bkid)):
			fails += 1
			print("SHOPTEST FAIL 秘籍没标等第 ", bkid)
			continue
		if QualityDB.tier_of(String(bkid)) != "bing" or QualityDB.tier_name("bing") != "丙":
			fails += 1
			print("SHOPTEST FAIL 秘籍不是丙档 ", bkid, " -> ", QualityDB.tier_name(QualityDB.tier_of(String(bkid))))
		if QualityDB.full_label(String(bkid)) != "丙·" + String(book_tier[bkid]):
			fails += 1
			print("SHOPTEST FAIL 秘籍等第显示不对 ", bkid, " -> ", QualityDB.full_label(String(bkid)))
		if QualityDB.grade_suffix(String(bkid)) != "·" + String(book_tier[bkid]):
			fails += 1
			print("SHOPTEST FAIL 秘籍名字后没带阶 ", bkid, " -> ", QualityDB.grade_suffix(String(bkid)))
	# 改名 + 毛笔改武器（复用原 id，不新增）
	if ItemDB.display_name("dagger") != "铁匕首" or ItemDB.display_name("manual") != "养元诀" \
		or ItemDB.display_name("external_manual") != "青石拳" \
		or ItemDB.display_name("internal_manual") != "踏草步" \
		or ItemDB.display_name("yellow_scroll") != "碎石剑法":
		fails += 1
		print("SHOPTEST FAIL 改名没落进 ItemDB")
	if ItemMeta.category_of("writing_brush") != "equip" or ItemMeta.sub_of("writing_brush") != "weapon" \
		or equipment.slot_of("writing_brush") != "weapon":
		fails += 1
		print("SHOPTEST FAIL 毛笔没改成武器 ", ItemMeta.category_of("writing_brush"), " / ",
			ItemMeta.sub_of("writing_brush"), " / ", equipment.slot_of("writing_brush"))
	# 踏草步归「轻功」，不再是内功
	if ItemMeta.sub_of("internal_manual") != "lightfoot":
		fails += 1
		print("SHOPTEST FAIL 踏草步没归轻功 ", ItemMeta.sub_of("internal_manual"))

	# 17) BUG 回归：商店开着时滚轮只滚商店，不缩放地图；关掉后滚轮恢复正常
	overview = false
	play_zoom = 1.0
	if inv_ui != null and inv_ui.is_open():
		inv_ui.set_open(false)
	dialogue.close(false)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	shop_ui.open(inventory, SHOP_STOCK, HARVEST_ORDER)
	_unhandled_input(wheel)
	if not is_equal_approx(play_zoom, 1.0):
		fails += 1
		print("SHOPTEST FAIL 商店开着滚轮仍缩放地图 zoom=", play_zoom)
	shop_ui.close()
	_unhandled_input(wheel)
	if is_equal_approx(play_zoom, 1.0):
		fails += 1
		print("SHOPTEST FAIL 关掉商店后滚轮失效 zoom=", play_zoom)

	# 物品数值显示：详情卡读的 display_rows 映射要对（装备/消耗品/机制字段）
	var sword_rows: Array = ITEM_STATS.display_rows("wooden_sword")
	if sword_rows.size() != 2 or String(sword_rows[0]["value"]) != "+10" \
		or String(sword_rows[1]["value"]) != "+2%":
		fails += 1
		print("SHOPTEST FAIL 木剑数值行 ", sword_rows)
	var salve_rows: Array = ITEM_STATS.display_rows("healing_salve")
	var salve_txt := ""
	for r in salve_rows:
		salve_txt += String(r["label"]) + "=" + String(r["value"]) + ";"
	if not salve_txt.contains("回复气血=+60") or not salve_txt.contains("解除「流血」"):
		fails += 1
		print("SHOPTEST FAIL 金疮药数值行 ", salve_txt)
	var bag_rows: Array = ITEM_STATS.display_rows("basket")
	if bag_rows.size() != 1 or String(bag_rows[0]["value"]) != "每类 +6 格":
		fails += 1
		print("SHOPTEST FAIL 背篓机制行 ", bag_rows)
	var pouch_rows: Array = ITEM_STATS.display_rows("coin_pouch")
	if pouch_rows.size() != 1 or String(pouch_rows[0]["value"]) != "+20~30":
		fails += 1
		print("SHOPTEST FAIL 钱袋区间行 ", pouch_rows)
	if not ITEM_STATS.display_rows("manual").is_empty():
		fails += 1
		print("SHOPTEST FAIL 秘籍不该有数值行 ", ITEM_STATS.display_rows("manual"))
	# 紫薯/胡萝卜/土豆归材料后不再有数值（用户 2026-11-27 "删了"）
	for fid in ["purple_yam", "carrot", "potato"]:
		if not ITEM_STATS.of(String(fid)).is_empty() or not ITEM_STATS.display_rows(String(fid)).is_empty():
			fails += 1
			print("SHOPTEST FAIL 食材残留数值 ", String(fid), " ", ITEM_STATS.of(String(fid)))
	# 照明道具只保留照明范围：不给攻击/招架，详情卡也不该显示这两种数值
	for lid in ["firestarter", "oil_lamp"]:
		var lrows: Array = ITEM_STATS.display_rows(String(lid))
		var ltxt := ""
		for r in lrows:
			ltxt += String(r["label"]) + "=" + String(r["value"]) + ";"
		if lrows.size() != 1 or not ltxt.contains("照明范围") \
			or ltxt.contains("攻击") or ltxt.contains("招架"):
			fails += 1
			print("SHOPTEST FAIL 照明道具不该有攻防数值 ", String(lid), " ", lrows)

	# 用户 11-30：进物品页默认选中当前分类第一个物品，详情卡直接有介绍（不是空态）
	if inv_ui != null:
		inv_ui._cat = "equip"     # 装备类开局必有 straw_shoes/basket
		inv_ui._sub = "all"
		inv_ui._on_tab_pressed("角色")
		inv_ui._on_tab_pressed("物品")
		var first_gidx := -1
		var rng := inventory.cat_range("equip")
		for i in inv_ui._slots.size():
			var gi: int = rng.x + i
			if gi < inventory.slots.size() and not inventory.slots[gi].is_empty() \
					and ItemMeta.category_of(String(inventory.slots[gi]["id"])) == "equip":
				first_gidx = gi
				break
		if first_gidx < 0:
			fails += 1
			print("SHOPTEST FAIL 装备类没有物品可测默认选中")
		elif inv_ui._selected != first_gidx or inv_ui._selected_id.is_empty():
			fails += 1
			print("SHOPTEST FAIL 进物品页没默认选中第一个 ", inv_ui._selected, " 期望 ", first_gidx)
		elif inv_ui._d_name.text == "物品" or inv_ui._d_desc.text.contains("点左边的格子"):
			fails += 1
			print("SHOPTEST FAIL 默认选中的详情卡还是空态 ", inv_ui._d_name.text)
		# 从物品页切走再切回来，仍默认选中（不是空态）
		inv_ui._on_tab_pressed("角色")
		inv_ui._on_tab_pressed("物品")
		if inv_ui._selected != first_gidx:
			fails += 1
			print("SHOPTEST FAIL 重进物品页没默认选中 ", inv_ui._selected)
		# 用户 11-30 补：切换大分类后也要默认选中该分类第一个物品
		inv_ui._on_category("consum")
		var consum_rng := inventory.cat_range("consum")
		var consum_first := -1
		for i in inv_ui._slots.size():
			var ci: int = consum_rng.x + i
			if ci < inventory.slots.size() and not inventory.slots[ci].is_empty() \
					and ItemMeta.category_of(String(inventory.slots[ci]["id"])) == "consum":
				consum_first = ci
				break
		if consum_first >= 0 and inv_ui._selected != consum_first:
			fails += 1
			print("SHOPTEST FAIL 切大分类后没默认选中 ", inv_ui._selected, " 期望 ", consum_first)
		elif consum_first < 0 and inv_ui._selected != -1:
			fails += 1
			print("SHOPTEST FAIL 空分类却硬选了 ", inv_ui._selected)
		# 切换小分类后同样默认选中该小分类第一个物品
		inv_ui._on_category("equip")
		inv_ui._on_sub_category("armor")
		var armor_first := -1
		var erng := inventory.cat_range("equip")
		for i in inv_ui._slots.size():
			var ai: int = erng.x + i
			if ai < inventory.slots.size() and not inventory.slots[ai].is_empty() \
					and ItemMeta.category_of(String(inventory.slots[ai]["id"])) == "equip" \
					and ItemMeta.sub_of(String(inventory.slots[ai]["id"])) == "armor":
				armor_first = ai
				break
		if armor_first >= 0 and inv_ui._selected != armor_first:
			fails += 1
			print("SHOPTEST FAIL 切小分类后没默认选中 ", inv_ui._selected, " 期望 ", armor_first)

	print("SHOPTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


# ---------------- 武学自检 ----------------
## 用法: godot --headless --path . -- --martial-test
## 四门武学的数值/品质、槽位类型匹配、存档往返。
## 生活技能自检：9 项数据、品阶跳档、升级/点数、存档往返、UI 探针。
func _skill_test() -> void:
	var fails := 0
	var s := LIFE_SKILLS_SCRIPT.new()
	# 1) ORDER 与 DEFS 一一对应，9 项
	if s.ORDER.size() != 9 or s.DEFS.size() != 9:
		fails += 1
		print("SKILLTEST FAIL 技能数量不对 ORDER=", s.ORDER.size(), " DEFS=", s.DEFS.size())
	for id in s.ORDER:
		if not s.DEFS.has(id) or String(s.DEFS[id]["name"]).is_empty():
			fails += 1
			print("SKILLTEST FAIL DEFS 缺项或空名 ", id)
	# 2) 开局 9 项 Lv1 + 12 点；品阶跳档边界
	if s.points != 12:
		fails += 1
		print("SKILLTEST FAIL 开局点数 ", s.points)
	for id in s.ORDER:
		if s.level(id) != 1 or s.tier_of(id) != 0:
			fails += 1
			print("SKILLTEST FAIL 开局等级/品阶 ", id)
	var expect := {1: 0, 3: 1, 5: 2, 7: 3, 8: 4, 9: 5, 10: 6}
	for lv in expect:
		s.levels["gather"] = lv
		if s.tier_of("gather") != int(expect[lv]):
			fails += 1
			print("SKILLTEST FAIL Lv%d 品阶档 " % lv, s.tier_of("gather"), " 期望 ", expect[lv])
	# 3) 连升 9 次到 Lv10，剩 3 点；再升被拒且原因含「已满级」
	s.reset()
	for i in 9:
		if not s.raise("gather"):
			fails += 1
			print("SKILLTEST FAIL 第 %d 次升级失败" % (i + 1))
	if s.level("gather") != 10 or s.points != 3:
		fails += 1
		print("SKILLTEST FAIL 满级点数 ", s.level("gather"), s.points)
	if s.raise("gather") or not String(s.raise_block_reason("gather")).contains("已满级"):
		fails += 1
		print("SKILLTEST FAIL 满级还能升 ", s.raise_block_reason("gather"))
	# 4) 点数花光后另一技能被拒，原因含「技能点不足」
	for i in 3:
		s.raise("forge")
	if s.points != 0 or s.can_raise("cook") \
			or not String(s.raise_block_reason("cook")).contains("技能点不足"):
		fails += 1
		print("SKILLTEST FAIL 点数耗尽判断 ", s.points, s.raise_block_reason("cook"))
	# 5) 存档往返：等级与点数都还原
	var s2 := LIFE_SKILLS_SCRIPT.new()
	s2.from_dict(s.to_dict())
	if s2.points != s.points or s2.level("gather") != 10 or s2.level("forge") != 4:
		fails += 1
		print("SKILLTEST FAIL 存档往返 ", s2.to_dict())
	# 6) 老档 {} 不报错，回开局值
	var s3 := LIFE_SKILLS_SCRIPT.new()
	s3.from_dict({})
	if s3.points != 12 or s3.level("gather") != 1:
		fails += 1
		print("SKILLTEST FAIL 老档开局值 ", s3.to_dict())
	# 7) UI 探针：进能力页、9 行齐、选中切换、满级时升级按钮藏起
	if inv_ui == null or inv_ui.life_skills != life_skills:
		fails += 1
		print("SKILLTEST FAIL 界面没注入生活技能数据")
	else:
		inv_ui._on_tab_pressed("能力")
		if inv_ui._page != "能力" or inv_ui._ability_page == null or not inv_ui._ability_page.visible:
			fails += 1
			print("SKILLTEST FAIL 能力页没显示")
		if inv_ui._ability_cards.size() != 9:
			fails += 1
			print("SKILLTEST FAIL 能力页格子数 ", inv_ui._ability_cards.size())
		inv_ui._on_ability_select("tame")
		if inv_ui._ability_sel != "tame":
			fails += 1
			print("SKILLTEST FAIL 技能切换无效 ", inv_ui._ability_sel)
		# 用真实注入的数据对象设成满级，刷新后该格的「+」应隐藏
		life_skills.levels["tame"] = 10
		inv_ui._refresh_ability()
		var tame_up: Button = null
		for e in inv_ui._ability_cards:
			if e["id"] == "tame":
				tame_up = e["up"]
				break
		if tame_up == null or tame_up.visible:
			fails += 1
			print("SKILLTEST FAIL 满级升级按钮没藏")
		life_skills.reset()   # 测试不写盘，复原
		inv_ui._on_tab_pressed("物品")
	print("SKILLTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


func _wudao_test() -> void:
	var fails := 0
	var w := WUDAO_SCRIPT.new()
	# 1) 开局未选；六条路线和文档 §2 的流派定位都在
	if not w.path.is_empty():
		fails += 1
		print("WUDAOTEST FAIL 开局不该已选 ", w.path)
	for id in ["风", "山", "火", "林", "雷", "阴"]:
		if not WUDAO_SCRIPT.PATHS.has(id) or w.style_of(id).is_empty():
			fails += 1
			print("WUDAOTEST FAIL 缺路线或定位 ", id)
	# 2) 选择 / 重选 / 非法 id
	if not w.select("风") or w.path != "风":
		fails += 1
		print("WUDAOTEST FAIL 选风失败")
	if not w.select("雷") or w.path != "雷":
		fails += 1
		print("WUDAOTEST FAIL 重选雷失败")
	if w.select("不存在的路线") or w.path != "雷":
		fails += 1
		print("WUDAOTEST FAIL 非法路线被接受")
	# 3) 存档往返 + 老档缺字段保持未选
	var w2 := WUDAO_SCRIPT.new()
	w2.from_dict(w.to_dict())
	if w2.path != "雷":
		fails += 1
		print("WUDAOTEST FAIL 存档往返丢了路线 ", w2.path)
	w2.from_dict({})
	if not w2.path.is_empty():
		fails += 1
		print("WUDAOTEST FAIL 老档缺字段却自动选了 ", w2.path)
	# 4) 界面：六格建全、切页能显示、点格子数据跟着变
	if inv_ui == null or inv_ui.wudao != wudao:
		fails += 1
		print("WUDAOTEST FAIL 界面没注入武道数据")
	else:
		var btns: Array = []
		for item in inv_ui._wudao_buttons:
			btns.append(String(item["id"]))
		for id in WUDAO_SCRIPT.PATHS:
			if not btns.has(id):
				fails += 1
				print("WUDAOTEST FAIL 界面缺格子 ", id)
		inv_ui._on_tab_pressed("武道")
		if inv_ui._page != "武道" or inv_ui._wudao_page == null or not inv_ui._wudao_page.visible:
			fails += 1
			print("WUDAOTEST FAIL 武道页没显示")
		# 用户 11-30：即使存档已选路线，进武道页默认也是六门，数据不动。
		# 先强行选一条路线模拟老档，再重进页面验证默认态
		inv_ui._on_wudao_select("雷")
		if wudao.path != "雷":
			fails += 1
			print("WUDAOTEST FAIL 预设路线失败 ", wudao.path)
		inv_ui._on_tab_pressed("角色")
		inv_ui._on_tab_pressed("武道")
		if inv_ui._wudao_gates == null or not inv_ui._wudao_gates.visible \
				or (inv_ui._wudao_tree != null and inv_ui._wudao_tree.visible):
			fails += 1
			print("WUDAOTEST FAIL 进武道页默认不是六门 gates=", inv_ui._wudao_gates.visible if inv_ui._wudao_gates != null else "<无>")
		if wudao.path != "雷":
			fails += 1
			print("WUDAOTEST FAIL 默认呈现把存档路线清了 ", wudao.path)
		# 用户 11-30：六门平等——已选的雷门也不许有「已选定」字样/金边高亮
		for item in inv_ui._wudao_buttons:
			var st: Label = item["status"]
			var gb: Button = item["button"]
			var normal_sb := gb.get_theme_stylebox("normal") as StyleBoxFlat
			if st.text.contains("已选定") or st.text != "点击进入\n行迹" \
					or normal_sb == null or normal_sb.border_width_left != 1:
				fails += 1
				print("WUDAOTEST FAIL 六门不平等 ", String(item["id"]), " status=", st.text,
					" edge=", normal_sb.border_color if normal_sb != null else "<无>")
		# 点门才进树（哪怕点的是已选路线）
		inv_ui._on_wudao_select("雷")
		if inv_ui._wudao_gates == null or inv_ui._wudao_gates.visible \
				or inv_ui._wudao_tree == null or not inv_ui._wudao_tree.visible:
			fails += 1
			print("WUDAOTEST FAIL 点门后没进行迹树")
		# 复原到六门默认态，再往下测点格子
		inv_ui._on_tab_pressed("武道")
		# 走真实按钮信号链路（pressed.emit），而不是直接调处理函数，确认"点格子"接上了
		var btn_mountain: Button = null
		var btn_wind: Button = null
		for item in inv_ui._wudao_buttons:
			if String(item["id"]) == "山":
				btn_mountain = item["button"]
			elif String(item["id"]) == "风":
				btn_wind = item["button"]
		if btn_mountain == null or btn_wind == null:
			fails += 1
			print("WUDAOTEST FAIL 找不到山/风格子按钮")
		else:
			btn_mountain.pressed.emit()
			if wudao.path != "山":
				fails += 1
				print("WUDAOTEST FAIL 点格子没改数据 ", wudao.path)
			# 山派这次接进了节点树：切过去要真的是山派 18 个节点，不是"制作中"
			if inv_ui._wudao_tree == null or inv_ui._wudao_tree.path != "山" \
					or inv_ui._wudao_tree._nodes.size() != 18:
				fails += 1
				print("WUDAOTEST FAIL 山派节点树没接上 ",
					inv_ui._wudao_tree.path if inv_ui._wudao_tree != null else "<null>")
			btn_wind.pressed.emit()   # 复原：这个测试不写盘，也别留下测试选择
	# 5) 风派节点：前置点亮即可、不能跳点、大节点前置、存档往返
	var nw := WUDAO_SCRIPT.new()
	nw.select("风")
	if nw.points != 20:
		fails += 1
		print("WUDAOTEST FAIL 测试领悟点不是 20 ", nw.points)
	if nw.allocate("疾行") or not nw.allocate_block_reason("疾行").contains("前置"):
		fails += 1
		print("WUDAOTEST FAIL 前置没点亮却能加点/原因不对")
	if not nw.allocate("轻身") or nw.level("轻身") != 1 or nw.points != 19:
		fails += 1
		print("WUDAOTEST FAIL 根节点加点失败 ", nw.points, nw.level("轻身"))
	if not nw.allocate("疾行") or nw.level("疾行") != 1:
		fails += 1
		print("WUDAOTEST FAIL 前置点亮后仍不能加 ", nw.allocate_block_reason("疾行"))
	if nw.allocate("追风掣电") or not nw.allocate_block_reason("追风掣电").contains("前置"):
		fails += 1
		print("WUDAOTEST FAIL 大节点跳点成功")
	var nw2 := WUDAO_SCRIPT.new()
	nw2.from_dict(nw.to_dict())
	if nw2.level("轻身") != 1 or nw2.level("疾行") != 1 or nw2.points != 18:
		fails += 1
		print("WUDAOTEST FAIL 节点存档往返丢了 ", nw2.to_dict())
	# 5a) 重修：清当前派节点 + 全额退点 + 回六门，其他派的节点不受影响
	var nr := WUDAO_SCRIPT.new()
	nr.select("山")
	nr.allocate("壮体")            # 山派节点，重修风派时不该被动
	nr.select("风")
	nr.allocate("轻身")
	nr.allocate("疾行")
	var before_respec: int = nr.points
	if nr.respec_refund() != 2:
		fails += 1
		print("WUDAOTEST FAIL 重修退款预估不对 ", nr.respec_refund())
	var got_refund: int = nr.respec()
	if got_refund != 2 or nr.points != before_respec + 2 \
			or nr.level("轻身") != 0 or nr.level("疾行") != 0 or not nr.path.is_empty():
		fails += 1
		print("WUDAOTEST FAIL 重修没退点/没清节点/没回六门 ", nr.to_dict(), " refund=", got_refund)
	if nr.level("壮体") != 1:
		fails += 1
		print("WUDAOTEST FAIL 重修误清了其他派节点 ", nr.to_dict())
	# 5b) 山派：18 节点、起点可加、大节点不能跳、加成按派隔离（换派后旧派不再加）
	var nm := WUDAO_SCRIPT.new()
	nm.select("山")
	if not nm.has_tree("山") or nm.nodes_for("山").size() != 18:
		fails += 1
		print("WUDAOTEST FAIL 山派节点不是 18 个 ", nm.nodes_for("山").size())
	if not nm.allocate("壮体") or nm.level("壮体") != 1:
		fails += 1
		print("WUDAOTEST FAIL 山派起点加点失败 ", nm.allocate_block_reason("壮体"))
	if nm.allocate("金刚不坏") or not nm.allocate_block_reason("金刚不坏").contains("前置"):
		fails += 1
		print("WUDAOTEST FAIL 山派大节点跳点成功")
	if nm.bonus_total("hp") < 30.0:
		fails += 1
		print("WUDAOTEST FAIL 山派气血加成没算上 ", nm.bonus_total("hp"))
	if absf(nm.bonus_total("move")) > 0.001:
		fails += 1
		print("WUDAOTEST FAIL 山派不该吃风派加成 ", nm.bonus_total("move"))
	nm.select("风")
	if absf(nm.bonus_total("hp")) > 0.001:
		fails += 1
		print("WUDAOTEST FAIL 换派后旧派加成还在 ", nm.bonus_total("hp"))
	# 5c) 火派：18 节点、起点可加、大节点不能跳、只吃火派自己的加成
	var nf := WUDAO_SCRIPT.new()
	nf.select("火")
	if not nf.has_tree("火") or nf.nodes_for("火").size() != 18:
		fails += 1
		print("WUDAOTEST FAIL 火派节点不是 18 个 ", nf.nodes_for("火").size())
	if not nf.allocate("刚力") or nf.level("刚力") != 1:
		fails += 1
		print("WUDAOTEST FAIL 火派起点加点失败 ", nf.allocate_block_reason("刚力"))
	if nf.allocate("力拔千钧") or not nf.allocate_block_reason("力拔千钧").contains("前置"):
		fails += 1
		print("WUDAOTEST FAIL 火派大节点跳点成功")
	if nf.bonus_total("atk") < 4.0:
		fails += 1
		print("WUDAOTEST FAIL 火派攻击加成没算上 ", nf.bonus_total("atk"))
	if absf(nf.bonus_total("hp")) > 0.001:
		fails += 1
		print("WUDAOTEST FAIL 火派不该吃山派加成 ", nf.bonus_total("hp"))
	# 5d) 林派：18 节点、起点可加、大节点不能跳、只吃林派自己的加成
	var nl := WUDAO_SCRIPT.new()
	nl.select("林")
	if not nl.has_tree("林") or nl.nodes_for("林").size() != 18:
		fails += 1
		print("WUDAOTEST FAIL 林派节点不是 18 个 ", nl.nodes_for("林").size())
	if not nl.allocate("调息") or nl.level("调息") != 1:
		fails += 1
		print("WUDAOTEST FAIL 林派起点加点失败 ", nl.allocate_block_reason("调息"))
	if nl.allocate("万木回春") or not nl.allocate_block_reason("万木回春").contains("前置"):
		fails += 1
		print("WUDAOTEST FAIL 林派大节点跳点成功")
	if nl.bonus_total("recover") < 2.0:
		fails += 1
		print("WUDAOTEST FAIL 林派恢复加成没算上 ", nl.bonus_total("recover"))
	if absf(nl.bonus_total("atk")) > 0.001:
		fails += 1
		print("WUDAOTEST FAIL 林派不该吃火派加成 ", nl.bonus_total("atk"))
	# 5e) 雷派：18 节点、起点可加、大节点不能跳、只吃雷派自己的加成
	var nt := WUDAO_SCRIPT.new()
	nt.select("雷")
	if not nt.has_tree("雷") or nt.nodes_for("雷").size() != 18:
		fails += 1
		print("WUDAOTEST FAIL 雷派节点不是 18 个 ", nt.nodes_for("雷").size())
	if not nt.allocate("破防") or nt.level("破防") != 1:
		fails += 1
		print("WUDAOTEST FAIL 雷派起点加点失败 ", nt.allocate_block_reason("破防"))
	if nt.allocate("破军") or not nt.allocate_block_reason("破军").contains("前置"):
		fails += 1
		print("WUDAOTEST FAIL 雷派大节点跳点成功")
	if nt.bonus_total("atk") < 2.0:
		fails += 1
		print("WUDAOTEST FAIL 雷派攻击加成没算上 ", nt.bonus_total("atk"))
	if absf(nt.bonus_total("recover")) > 0.001:
		fails += 1
		print("WUDAOTEST FAIL 雷派不该吃林派加成 ", nt.bonus_total("recover"))
	# 6) UI：选中风后节点树显示、六门隐藏；点节点只选中，点「领悟」才加点并联动二级属性
	if inv_ui._wudao_tree == null or not inv_ui._wudao_tree.visible:
		fails += 1
		print("WUDAOTEST FAIL 节点树没显示")
	elif inv_ui._wudao_gates != null and inv_ui._wudao_gates.visible:
		fails += 1
		print("WUDAOTEST FAIL 节点树显示时六门没隐藏")
	var move_before: float = float(inv_ui.derived.value("move"))
	inv_ui._on_wudao_node_pressed("轻身")
	if not is_equal_approx(inv_ui.derived.value("move"), move_before):
		fails += 1
		print("WUDAOTEST FAIL 点节点不该直接加点 ", move_before, inv_ui.derived.value("move"))
	inv_ui._on_wudao_allocate("轻身")
	if not is_equal_approx(inv_ui.derived.value("move"), move_before + 1.0):
		fails += 1
		print("WUDAOTEST FAIL 领悟按钮没联动二级属性 ", move_before, inv_ui.derived.value("move"))
	print("WUDAOTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


func _martial_test() -> void:
	var fails := 0
	var m := MARTIAL_SCRIPT.new()
	# 1) 2026-11-28 起开局**不预置**武学（靠读秘籍习得）；四门都在数据表里、都学得进
	if not m.learned.is_empty():
		fails += 1
		print("MARTIALTEST FAIL 开局不该预置武学 ", m.learned)
	for id in ["manual", "external_manual", "internal_manual", "yellow_scroll"]:
		if not MARTIAL_SCRIPT.MARTIALS.has(id):
			fails += 1
			print("MARTIALTEST FAIL 数据表缺 ", id)
		if not m.relearn(id):
			fails += 1
			print("MARTIALTEST FAIL 学不进 ", id)
		if not m.learned.has(id):
			fails += 1
			print("MARTIALTEST FAIL 学完不在 learned ", id)
	# 2) 技能两门有倍率/真气，被动两门没有；品质都标了等第
	for id in ["external_manual", "yellow_scroll"]:
		if m.mul_of(id) <= 0 or m.mp_of(id) <= 0:
			fails += 1
			print("MARTIALTEST FAIL 技能招式缺倍率/真气 ", id)
	# 品质细分影响倍率：丙·下青石拳 1.32 < 丙·上碎石剑法 1.43（招式表 §8 区间 ×0.55）
	if not is_equal_approx(m.base_mul_of("external_manual"), 1.32) \
		or not is_equal_approx(m.base_mul_of("yellow_scroll"), 1.43):
		fails += 1
		print("MARTIALTEST FAIL 品质细分没拉开倍率 ",
			m.base_mul_of("external_manual"), " / ", m.base_mul_of("yellow_scroll"))
	for id in ["manual", "internal_manual"]:
		if m.mul_of(id) != 0:
			fails += 1
			print("MARTIALTEST FAIL 被动不该有倍率 ", id)
	# 被动数值按《物品数值填写.md》秘籍表填在 item_stats，弹窗文案要能读到
	if m.passive_text_of("manual") != "真气上限 +20" \
		or m.passive_text_of("internal_manual") != "移动力 +1":
		fails += 1
		print("MARTIALTEST FAIL 被动数值没填 ",
			m.passive_text_of("manual"), " / ", m.passive_text_of("internal_manual"))
	for id in ["external_manual", "yellow_scroll"]:
		if not m.passive_text_of(id).is_empty():
			fails += 1
			print("MARTIALTEST FAIL 技能武学不该有被动文案 ", id, " ", m.passive_text_of(id))
	for id in m.learned:
		if m.quality_label(id) == "":
			fails += 1
			print("MARTIALTEST FAIL 没标等第 ", id)
	# 3) 槽位类型匹配：技能进不了公共槽，被动进不了技能槽
	if m.equip("common1", "external_manual"):
		fails += 1
		print("MARTIALTEST FAIL 技能招式竟能装进公共槽")
	if m.equip("skill1", "manual"):
		fails += 1
		print("MARTIALTEST FAIL 被动竟能装进技能槽")
	if not m.equip("skill1", "external_manual"):
		fails += 1
		print("MARTIALTEST FAIL 技能招式装不进技能槽")
	if m.equip("skill2", "external_manual"):
		fails += 1
		print("MARTIALTEST FAIL 同一门武学能装两个槽")
	if not m.equip("common1", "manual"):
		fails += 1
		print("MARTIALTEST FAIL 被动装不进公共槽")
	# 4) 江湖历练升级：倍率每层 +0.1、扣经验、到上限不能再升
	var base_mul: float = m.mul_of("external_manual")
	var cost: int = m.upgrade_cost("external_manual")
	var exp_before: int = m.exp
	if not m.upgrade("external_manual"):
		fails += 1
		print("MARTIALTEST FAIL 有历练却升不了级")
	if not is_equal_approx(m.mul_of("external_manual"), base_mul + 0.1):
		fails += 1
		print("MARTIALTEST FAIL 升级后倍率没涨 ", m.mul_of("external_manual"))
	if m.level_of("external_manual") != 2 or m.exp != exp_before - cost:
		fails += 1
		print("MARTIALTEST FAIL 升级没涨重数或没扣历练 ", m.to_dict())
	if m.level_text("external_manual") != "第二重":
		fails += 1
		print("MARTIALTEST FAIL 重数文案不对 ", m.level_text("external_manual"))
	# 5) 遗忘 → 卸下槽 → 重学
	if not m.forget("external_manual"):
		fails += 1
		print("MARTIALTEST FAIL 遗忘失败")
	if m.learned.has("external_manual") or m.skill_at("skill1") != "" or m.level_of("external_manual") != 1:
		fails += 1
		print("MARTIALTEST FAIL 遗忘没清空状态 ", m.to_dict())
	if not m.relearn("external_manual"):
		fails += 1
		print("MARTIALTEST FAIL 重学失败")
	# 重学后重新装回技能槽（遗忘会卸下），下面的存档往返才有东西可验
	m.equip("skill1", "external_manual")
	# 6) 存档往返（含等级/历练）
	var before: Dictionary = m.to_dict()
	var m2 := MARTIAL_SCRIPT.new()
	m2.from_dict(before)
	if m2.skill_at("skill1") != "external_manual" or m2.skill_at("common1") != "manual":
		fails += 1
		print("MARTIALTEST FAIL 存档没还原装配 ", m2.to_dict())
	if m2.exp != m.exp or m2.level_of("external_manual") != m.level_of("external_manual"):
		fails += 1
		print("MARTIALTEST FAIL 存档没还原历练/重数 ", m2.to_dict())
	# 7) 窗口界面：武学页能切出来，槽位数与数据表一致
	if inv_ui != null:
		inv_ui._on_tab_pressed("武学")
		if inv_ui._martial_page == null or not inv_ui._martial_page.visible:
			fails += 1
			print("MARTIALTEST FAIL 武学页没显示")
		if inv_ui._m_slot_cells.size() != MARTIAL_SCRIPT.SLOTS.size():
			fails += 1
			print("MARTIALTEST FAIL 槽位数不符 ", inv_ui._m_slot_cells.size())
		# 悬停文案：被动两门带数值、技能两门带倍率，不再出现"数值待定"
		var tip_passive: String = inv_ui._martial_tip_text("manual")
		if not tip_passive.contains("真气上限 +20") or tip_passive.contains("待定"):
			fails += 1
			print("MARTIALTEST FAIL 被动弹窗没显示数值 ", tip_passive)
		var tip_skill: String = inv_ui._martial_tip_text("external_manual")
		if not tip_skill.contains("倍率 ×1.32") or tip_skill.contains("待定"):
			fails += 1
			print("MARTIALTEST FAIL 技能弹窗不对 ", tip_skill)
		# 秘籍详情卡「主要属性」：技能显示倍率/真气/冷却，被动显示具体数值，不能留空
		var skill_rows: Array = inv_ui.martial.detail_rows("yellow_scroll")
		if skill_rows.size() != 3 or String(skill_rows[0]["label"]) != "倍率" \
			or not String(skill_rows[0]["value"]).begins_with("×"):
			fails += 1
			print("MARTIALTEST FAIL 秘籍详情卡技能属性不对 ", skill_rows)
		var passive_rows: Array = inv_ui.martial.detail_rows("manual")
		if passive_rows.size() != 1 or String(passive_rows[0]["value"]) != "+20":
			fails += 1
			print("MARTIALTEST FAIL 秘籍详情卡被动属性不对 ", passive_rows)
		# 地图/材料/其他不写属性：整块属性区隐藏；装备/秘籍/消耗品照常显示
		for cat in ["map", "material", "other"]:
			if inv_ui.stat_block_visible_for(cat):
				fails += 1
				print("MARTIALTEST FAIL 不该显示属性区的大类 ", cat)
		for cat in ["equip", "book", "consum"]:
			if not inv_ui.stat_block_visible_for(cat):
				fails += 1
				print("MARTIALTEST FAIL 该显示属性区的大类被藏了 ", cat)
		inv_ui._set_stat_block_visible(false)
		if inv_ui._d_stat_title == null or inv_ui._d_stat_title.visible \
			or inv_ui._d_stats.visible or inv_ui._d_stat_divider.visible:
			fails += 1
			print("MARTIALTEST FAIL 属性区没整块隐藏")
		inv_ui._set_stat_block_visible(true)
		inv_ui._fill_detail_stats("yellow_scroll")
		if inv_ui._d_stats == null or inv_ui._d_stats.get_child_count() < skill_rows.size():
			fails += 1
			print("MARTIALTEST FAIL 详情卡没渲染秘籍属性")
		else:
			var first_val: Label = inv_ui._d_stats.get_child(0).get_child(1) as Label
			if first_val == null or not first_val.text.begins_with("×"):
				fails += 1
				print("MARTIALTEST FAIL 详情卡秘籍属性没显示倍率 ",
					first_val.text if first_val != null else "<空>")
	print("MARTIALTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


## 用法: godot --headless --path . -- --derived-test
## 二级属性：六维=10 逐项对上《战斗数值与机制设计.md》§3 参考值，加点后按公式联动；
## 再验证已穿装备的数值并进总和（不分段显示）。
func _derived_test() -> void:
	var fails := 0
	var a := ATTRIBUTES_SCRIPT.new()
	var d := DERIVED_SCRIPT.new()
	d.setup(a)

	# 1) 基准值：六维=10、没穿装备，20 项全对上文档参考值
	for id in DERIVED_SCRIPT.ORDER:
		var sid := String(id)
		var want: float = float(DERIVED_SCRIPT.REFERENCE[sid])
		var got: float = d.value(sid)
		if not is_equal_approx(got, want):
			fails += 1
			print("DERIVEDTEST FAIL 基准值 ", sid, " want=", want, " got=", got)
	if d.display("hp") != "220" or d.display("crit") != "14%" or d.display("dodge") != "16%":
		fails += 1
		print("DERIVEDTEST FAIL 显示格式 ", d.display("hp"), " / ", d.display("crit"), " / ", d.display("dodge"))

	# 2) 加点联动：力→攻+2/会心+0.5，体→血+12/防+0.5，悟→真气-2/攻+1/命中+0.3
	a.allocate("strength")
	if not is_equal_approx(d.value("atk"), 42.0) or not is_equal_approx(d.value("crit"), 14.5):
		fails += 1
		print("DERIVEDTEST FAIL 力量联动 ", d.value("atk"), " / ", d.value("crit"))
	a.allocate("constitution")
	if not is_equal_approx(d.value("hp"), 232.0) or not is_equal_approx(d.value("def"), 20.0) \
		or not is_equal_approx(d.value("damage_reduce"), 4.4):
		fails += 1
		print("DERIVEDTEST FAIL 体质联动 ", d.value("hp"), " / ", d.value("def"))
	a.allocate("wisdom")
	if not is_equal_approx(d.value("mp"), 68.0) or not is_equal_approx(d.value("atk"), 43.0) \
		or not is_equal_approx(d.value("hit"), 93.3):
		fails += 1
		print("DERIVEDTEST FAIL 悟性联动 ", d.value("mp"), " / ", d.value("atk"), " / ", d.value("hit"))

	# 3) 真气下限 20（低定力/高悟性）
	a.reset()
	a.values["will"] = 0
	a.values["wisdom"] = 30
	if not is_equal_approx(d.value("mp"), 20.0):
		fails += 1
		print("DERIVEDTEST FAIL 真气下限 ", d.value("mp"))

	# 4) 装备加成并进总和：六维=10 的基础值 + 已穿装备数值
	#    木剑 atk+10/crit+2、布衣 def+6/hp+15、草鞋 dodge+2/集气+5
	var eq := EQUIPMENT_SCRIPT.new()
	var a2 := ATTRIBUTES_SCRIPT.new()
	var d2 := DERIVED_SCRIPT.new()
	d2.setup(a2)
	d2.setup_equipment(eq)
	if not is_equal_approx(d2.value("atk"), 40.0):
		fails += 1
		print("DERIVEDTEST FAIL 装备前攻击 ", d2.value("atk"))
	eq.equip("wooden_sword")
	eq.equip("cloth_shirt")
	eq.equip("straw_shoes")
	if not is_equal_approx(d2.value("atk"), 50.0) \
		or not is_equal_approx(d2.value("def"), 25.0) \
		or not is_equal_approx(d2.value("hp"), 235.0) \
		or not is_equal_approx(d2.value("crit"), 16.0) \
		or not is_equal_approx(d2.value("dodge"), 18.0) \
		or not is_equal_approx(d2.value("qi_speed"), 185.0):
		fails += 1
		print("DERIVEDTEST FAIL 装备加成总和 ",
			d2.value("atk"), "/", d2.value("def"), "/", d2.value("hp"),
			"/", d2.value("crit"), "/", d2.value("dodge"), "/", d2.value("qi_speed"))
	# 卸下立刻回落（equipment.changed 也会让 UI 重画，这里只验数值）
	eq.unequip("weapon")
	if not is_equal_approx(d2.value("atk"), 40.0):
		fails += 1
		print("DERIVEDTEST FAIL 卸下装备没回落 ", d2.value("atk"))
	# 定力/福缘/背包格等机制字段不进二级属性表：斗笠只加 def+3，dingli+2 不进会心抗性
	eq.equip("bamboo_hat")
	if not is_equal_approx(d2.value("def"), 28.0) or not is_equal_approx(d2.value("crit_res"), 5.0):
		fails += 1
		print("DERIVEDTEST FAIL 机制字段误入表 ", d2.value("def"), "/", d2.value("crit_res"))
	# 秘宝古铜镜（免伤 +3、状态抗性 +5）也要并进总和：基准 4/10 → 7/15
	eq.equip("bronze_mirror")
	if not is_equal_approx(d2.value("damage_reduce"), 7.0) \
		or not is_equal_approx(d2.value("status_res"), 15.0):
		fails += 1
		print("DERIVEDTEST FAIL 秘宝护身属性没并进表 ",
			d2.value("damage_reduce"), "/", d2.value("status_res"))

	# 5) 兵器熟练度：演示开局值、0~100 截断、存档往返
	var m := MASTERY_SCRIPT.new()
	if m.value("blade") != 10 or m.value("sword") != 30 or m.value("fist") != 15 \
		or m.value("long") != 5 or m.value("short") != 0:
		fails += 1
		print("DERIVEDTEST FAIL 熟练度开局值 ", m.to_dict())
	m.set_value("sword", 150)
	if m.value("sword") != 100:
		fails += 1
		print("DERIVEDTEST FAIL 熟练度上限 ", m.value("sword"))
	m.set_value("sword", -5)
	if m.value("sword") != 0:
		fails += 1
		print("DERIVEDTEST FAIL 熟练度下限 ", m.value("sword"))
	var md: Dictionary = m.to_dict()
	var m2 := MASTERY_SCRIPT.new()
	m2.from_dict(md)
	for id in MASTERY_SCRIPT.ORDER:
		if m2.value(String(id)) != m.value(String(id)):
			fails += 1
			print("DERIVEDTEST FAIL 熟练度存档往返 ", String(id), " ", m2.value(String(id)))

	# 5) 界面：角色页第二屏 28 行（20 派生 + 8 熟练度）都填了数
	if inv_ui != null:
		inv_ui._on_tab_pressed("角色")
		if inv_ui._derived_rows.size() != DERIVED_SCRIPT.ORDER.size() + MASTERY_SCRIPT.ORDER.size():
			fails += 1
			print("DERIVEDTEST FAIL UI 行数 ", inv_ui._derived_rows.size())
		var first: Label = inv_ui._derived_rows[0]["value"]
		if first.text.is_empty() or first.text == "—":
			fails += 1
			print("DERIVEDTEST FAIL UI 首行没填 ", first.text)
		# 熟练度段接在同一张表里：index 20 = 刀法，index 21 = 剑法
		if inv_ui._derived_rows.size() > 21 and inv_ui.mastery != null:
			var blade: Label = inv_ui._derived_rows[20]["value"]
			var sword: Label = inv_ui._derived_rows[21]["value"]
			# 跟当前注入的数据比，不硬编码开局值（save-test 可能已把别的存档写到磁盘）
			if blade.text != inv_ui.mastery.display("blade") or sword.text != inv_ui.mastery.display("sword"):
				fails += 1
				print("DERIVEDTEST FAIL UI 熟练度行 ", blade.text, " / ", sword.text)
		# 加点后 UI 实时变：attributes.changed → _refresh → _refresh_derived
		# 不硬编码 232（存档可能穿着装备、derived 现在是总和），改成比对加点前后差值
		if inv_ui.attributes != null and inv_ui.attributes.can_allocate("constitution"):
			var hp_before: float = inv_ui.derived.value("hp")
			inv_ui.attributes.allocate("constitution")
			if not is_equal_approx(inv_ui.derived.value("hp"), hp_before + 12.0) \
				or first.text != inv_ui.derived.display("hp"):
				fails += 1
				print("DERIVEDTEST FAIL UI 加点没联动 ", first.text, " / ", inv_ui.derived.display("hp"))
	print("DERIVEDTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


# ---------------- 日循环自检 ----------------
## 用法: godot --headless --path . -- --day-test
## 走一遍"时钟推进 → 跨天 → 歇一晚 → 山货再生 → 存档往返"，外加时辰/天色的防呆。
func _day_test() -> void:
	var fails := 0
	# 1) 开局：第 1 天辰时 08:00
	if game_day != 1 or not is_equal_approx(clock_min, 480.0):
		fails += 1
		print("DAYTEST FAIL 开局天数/时刻不对 ", game_day, " / ", clock_min)
	if _hour_index() != 4:   # 辰 = index 4
		fails += 1
		print("DAYTEST FAIL 开局时辰不是辰 ", _hour_index(), " ", SHICHEN[_hour_index()])
	# 十二时辰边界：23:00 与 00:00 都是子时
	var keep_clock := clock_min
	clock_min = 23 * 60.0
	if SHICHEN[_hour_index()] != "子":
		fails += 1
		print("DAYTEST FAIL 23 点不是子时 ", SHICHEN[_hour_index()])
	clock_min = 0.0
	if SHICHEN[_hour_index()] != "子":
		fails += 1
		print("DAYTEST FAIL 0 点不是子时 ", SHICHEN[_hour_index()])
	clock_min = keep_clock

	# 2) 天色：白天必须完全不盖（alpha=0），深夜必须有明显叠加
	clock_min = 12 * 60.0
	var noon := _sky_color()
	if noon.a > 0.001:
		fails += 1
		print("DAYTEST FAIL 正午天色不该盖住画面 alpha=", noon.a)
	clock_min = 0.0
	var midnight := _sky_color()
	if midnight.a < 0.3:
		fails += 1
		print("DAYTEST FAIL 午夜天色太淡 alpha=", midnight.a)
	clock_min = keep_clock
	if day_tint == null or hour_hud == null:
		fails += 1
		print("DAYTEST FAIL 天色层/时辰条没建出来")

	# 3) 走 6 格 = 60 分钟：时钟必须推进且时辰跟着变
	var before := clock_min
	for i in 6:
		_advance_clock()
	if not is_equal_approx(clock_min, before + 6 * MIN_PER_STEP):
		fails += 1
		print("DAYTEST FAIL 走格没推进时钟 ", before, " -> ", clock_min)

	# 4) 跨午夜：天数 +1，采集物自动再生
	# 采集点整体下线后场上可能一个都没有：那就只测天数与时刻，不硬造节点。
	# 将来把 PICKUPS 填回来，这段会自动重新覆盖"捡 → 跨天 → 长回来"。
	var victim: PickupItem = null
	for k in pickups:
		if k != null and is_instance_valid(k):
			victim = k
			break
	if victim == null and not PICKUPS.is_empty():
		fails += 1
		print("DAYTEST FAIL 有采集点数据但场上没建出节点")
	elif victim != null:
		picked_names[String(victim.name)] = true
	# 逼近午夜再走一格跨过去
	var day_before := game_day
	clock_min = DAY_MINUTES - MIN_PER_STEP * 0.5
	_advance_clock()
	if game_day != day_before + 1:
		fails += 1
		print("DAYTEST FAIL 跨午夜天数没 +1 ", day_before, " -> ", game_day)
	if clock_min >= MIN_PER_STEP * 2:
		fails += 1
		print("DAYTEST FAIL 跨午夜后时刻没归零 ", clock_min)
	# 再生：picked_names 里不该再有 Pickup_ 开头，且场上采集物数量恢复
	var leftover := 0
	for k in picked_names.keys():
		if String(k).begins_with("Pickup_"):
			leftover += 1
	if leftover != 0:
		fails += 1
		print("DAYTEST FAIL 跨天后采集物没重生，残留 ", leftover)
	if pickups.size() != PICKUPS.size():
		fails += 1
		print("DAYTEST FAIL 采集物数量没恢复 ", pickups.size(), " vs ", PICKUPS.size())

	# 5) 歇一晚：直接跳次日辰时 + 山货再生
	var day2 := game_day
	picked_names["Pickup_veg_mid"] = true
	_rest_until_morning()
	if game_day != day2 + 1:
		fails += 1
		print("DAYTEST FAIL 歇一晚天数没 +1 ", day2, " -> ", game_day)
	if not is_equal_approx(clock_min, REST_HOUR * 60.0):
		fails += 1
		print("DAYTEST FAIL 歇一晚没到辰时 ", clock_min)
	if picked_names.has("Pickup_veg_mid"):
		fails += 1
		print("DAYTEST FAIL 歇一晚后已采标记没清")
	# 桌上包子（非 Pickup_ 前缀）不能被动过——它是一次性任务道具
	picked_names["baozi_table"] = true
	_rest_until_morning()
	if not picked_names.has("baozi_table"):
		fails += 1
		print("DAYTEST FAIL 歇一晚误清了非采集物标记")

	# 6) 存档往返：day/clock 必须写进去再读回来
	SaveGame.override_path = "user://_daytest.json"
	save_enabled = true
	var dd := game_day
	var cc := clock_min
	_save_game()
	var sd := SaveGame.load_data()
	if int(sd.get("day", 0)) != dd or not is_equal_approx(float(sd.get("clock", -1.0)), cc):
		fails += 1
		print("DAYTEST FAIL 存档没记住天数时刻 ", sd.get("day"), " / ", sd.get("clock"),
			" vs ", dd, " / ", cc)
	SaveGame.erase()
	SaveGame.override_path = ""
	save_enabled = false

	print("DAYTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


## 金钱 / 心情 / 体力 / 声望 / 灵石 自检（单独跑，别和别的 test 混传）
func _economy_test() -> void:
	var fails := 0
	# 1) 开局值
	if inventory.count_of("copper_coin") != 500:
		fails += 1
		print("ECONOMYTEST FAIL 开局铜钱不是 500 文 ", inventory.count_of("copper_coin"))
	if mood == null or mood.value != 70 or reputation != 0 or spirit_stones != 0:
		fails += 1
		print("ECONOMYTEST FAIL 开局心情/声望/灵石不对 ", mood.value if mood != null else -1,
			" / ", reputation, " / ", spirit_stones)
	# 2) 碎银/金元宝只是背包物品，没有 wallet 换算层
	if not ItemDB.has_item("silver") or not ItemDB.has_item("gold_ingot"):
		fails += 1
		print("ECONOMYTEST FAIL 碎银/金元宝不是背包物品")
	if ResourceLoader.exists("res://scripts/wallet.gd"):
		fails += 1
		print("ECONOMYTEST FAIL 不该存在 wallet.gd（碎银金元宝不换算）")
	# 3) 心情三档边界
	var cases: Array = [[0, "低落"], [29, "低落"], [30, "平常"], [69, "平常"],
		[70, "愉悦"], [100, "愉悦"]]
	for c in cases:
		mood.value = int(c[0])
		if mood.state() != String(c[1]):
			fails += 1
			print("ECONOMYTEST FAIL 心情档位错 ", c[0], " -> ", mood.state())
	mood.value = 70
	if not is_equal_approx(mood.efficiency(), 1.05):
		fails += 1
		print("ECONOMYTEST FAIL 愉悦档效率不是 1.05")
	mood.value = 10
	if not is_equal_approx(mood.efficiency(), 0.9):
		fails += 1
		print("ECONOMYTEST FAIL 低落档效率不是 0.9")
	# 4) add 两端夹取
	mood.value = 70
	mood.add(999, "test")
	if mood.value != 100:
		fails += 1
		print("ECONOMYTEST FAIL 心情上限没夹住 ", mood.value)
	mood.add(-999, "test")
	if mood.value != 0:
		fails += 1
		print("ECONOMYTEST FAIL 心情下限没夹住 ", mood.value)
	mood.value = 70
	# 5) 四时段边界
	var periods: Array = [[4.0, "夜晚"], [6.98, "清晨"], [9.0, "白天"],
		[17.0, "黄昏"], [19.0, "夜晚"]]
	for p in periods:
		if _period_of_hour(float(p[0])) != String(p[1]):
			fails += 1
			print("ECONOMYTEST FAIL 时段错 ", p[0], " -> ", _period_of_hour(float(p[0])))
	# 6) 打坐 4 时辰跨午夜：22:00 + 8h = 次日 6:00；体力每时辰 +5，共 +20
	var day_before := game_day
	clock_min = 22.0 * 60.0
	stamina = 100
	_meditate(4)
	if game_day != day_before + 1 or not is_equal_approx(clock_min, 6.0 * 60.0):
		fails += 1
		print("ECONOMYTEST FAIL 打坐跨午夜错 ", day_before, " -> ", game_day, " / ", _clock_text())
	if stamina != 120:
		fails += 1
		print("ECONOMYTEST FAIL 打坐 4 时辰体力没 +20 ", stamina)
	# 6b) 打坐恢复封顶：临近上限时不溢出
	stamina = _stamina_max() - 3
	_meditate(1)
	if stamina != _stamina_max():
		fails += 1
		print("ECONOMYTEST FAIL 打坐体力溢出上限 ", stamina, " / ", _stamina_max())
	# 7) 歇一晚心情 +8、体力回满，完成任务 +3
	mood.value = 70
	stamina = 10
	_rest_until_morning()
	if mood.value != 78:
		fails += 1
		print("ECONOMYTEST FAIL 歇一晚没加 8 心情 ", mood.value)
	if stamina != _stamina_max():
		fails += 1
		print("ECONOMYTEST FAIL 歇一晚体力没回满 ", stamina, " / ", _stamina_max())
	inventory.add("baozi", 1)
	quests[QUEST_BAOZI] = QuestDB.Q1
	mood.value = 70
	_quest_deliver(QUEST_BAOZI)
	if mood.value != 73:
		fails += 1
		print("ECONOMYTEST FAIL 完成任务没加 3 心情 ", mood.value)
	# 8) 效率只算不接：改心情不能改二级属性面板数字
	mood.value = 70
	var atk_high: float = inv_ui.derived.value("atk")
	mood.value = 10
	var atk_low: float = inv_ui.derived.value("atk")
	if not is_equal_approx(atk_high, atk_low):
		fails += 1
		print("ECONOMYTEST FAIL 心情改了二级属性（不该接） ", atk_high, " -> ", atk_low)
	mood.value = 70
	# 9) 存档往返 + 老档默认
	var sd: Dictionary = _build_save_dict()
	if not sd.has("mood") or not sd.has("stamina") or not sd.has("reputation") or not sd.has("spirit_stones"):
		fails += 1
		print("ECONOMYTEST FAIL 存档缺字段 ", sd.keys())
	var exp_mood := int((sd.get("mood", {}) as Dictionary).get("value", 70))
	var exp_stam := int(sd.get("stamina", 150))
	var exp_rep := int(sd.get("reputation", 0))
	var exp_spirit := int(sd.get("spirit_stones", 0))
	mood.value = 10
	stamina = 10
	reputation = 10
	spirit_stones = 10
	mood.from_dict(sd.get("mood", {}))
	stamina = int(sd.get("stamina", 150))
	reputation = int(sd.get("reputation", 0))
	spirit_stones = int(sd.get("spirit_stones", 0))
	if mood.value != exp_mood or stamina != exp_stam or reputation != exp_rep or spirit_stones != exp_spirit:
		fails += 1
		print("ECONOMYTEST FAIL 存档往返没还原 ", mood.value, " / ", stamina,
			" / ", reputation, " / ", spirit_stones, " 期望 ", exp_mood, " / ", exp_stam,
			" / ", exp_rep, " / ", exp_spirit)
	mood.from_dict({})
	if mood.value != 70:
		fails += 1
		print("ECONOMYTEST FAIL 老档心情没取默认 70")
	# 10) 行囊底栏五段常驻，切页后不被反馈覆盖
	if inv_ui != null and inv_ui.has_method("refresh_status_values"):
		inv_ui.call("refresh_status_values")
		var joined := ""
		for lb in inv_ui._status_labels:
			joined += String((lb as Label).text)
		for needle in ["铜钱", "心情", "体力", "声望", "灵石"]:
			if not joined.contains(needle):
				fails += 1
				print("ECONOMYTEST FAIL 底栏缺段 ", needle, " 实际=", joined)
		inv_ui._on_tab_pressed("角色")
		var joined2 := ""
		for lb in inv_ui._status_labels:
			joined2 += String((lb as Label).text)
		if not joined2.contains("灵石"):
			fails += 1
			print("ECONOMYTEST FAIL 切页后底栏被覆盖 ", joined2)
	else:
		fails += 1
		print("ECONOMYTEST FAIL 行囊底栏没有 refresh_status_values")

	# 11) 年龄随天数增长：第 366 天显示「十九」
	var day_saved := game_day
	game_day = 366
	if inv_ui != null and inv_ui.has_method("_refresh_age"):
		inv_ui.call("_refresh_age")
	if inv_ui == null or inv_ui._age_label == null or inv_ui._age_label.text != "十九":
		fails += 1
		print("ECONOMYTEST FAIL 第 366 天年岁不对 ",
			inv_ui._age_label.text if inv_ui != null and inv_ui._age_label != null else "无标签")
	game_day = day_saved
	if inv_ui != null and inv_ui.has_method("_refresh_age"):
		inv_ui.call("_refresh_age")

	# 12) 声望 5 档成语映射
	var rep_cases := [[0, "默默无闻"], [1, "初露锋芒"], [19, "初露锋芒"],
		[20, "声名鹊起"], [49, "声名鹊起"], [50, "名震一方"], [79, "名震一方"],
		[80, "威震江湖"], [999, "威震江湖"]]
	for c in rep_cases:
		if _reputation_phrase(int(c[0])) != String(c[1]):
			fails += 1
			print("ECONOMYTEST FAIL 声望成语错 ", c[0], " -> ", _reputation_phrase(int(c[0])), " 期望 ", c[1])
	# 13) 左上角状态牌：数据源同源 + 成语不露数字 + 条/数字都在
	if status_hud == null:
		fails += 1
		print("ECONOMYTEST FAIL 左上角状态牌没建出来")
	else:
		stamina = 130
		mood.value = 82
		reputation = 55
		spirit_stones = 7
		inventory.remove("copper_coin", inventory.count_of("copper_coin"))
		inventory.add("copper_coin", 321)
		_on_state_changed()
		var hd: Dictionary = _status_hud_data()
		if int(hd.get("stamina", 0)) != 130 or int(hd.get("coin", 0)) != 321 \
				or int(hd.get("spirit", 0)) != 7 or String(hd.get("reputation_phrase", "")) != "名震一方":
			fails += 1
			print("ECONOMYTEST FAIL 状态牌数据源不同源 ", hd)
		var nums: Label = status_hud.find_child("StatusNumbers", true, false) as Label
		if nums == null or not nums.text.contains("铜钱 321") or not nums.text.contains("灵石 7") \
				or not nums.text.contains("名震一方") or nums.text.contains("55"):
			fails += 1
			print("ECONOMYTEST FAIL 状态牌数字行错 ", nums.text if nums != null else "<无>")
		var sb: ProgressBar = status_hud.find_child("StamBar", true, false) as ProgressBar
		var mb: ProgressBar = status_hud.find_child("MoodBar", true, false) as ProgressBar
		var sv: Label = status_hud.find_child("StamVal", true, false) as Label
		var mv: Label = status_hud.find_child("MoodVal", true, false) as Label
		if sb == null or mb == null or sv == null or mv == null:
			fails += 1
			print("ECONOMYTEST FAIL 状态牌缺条/数值节点")
		else:
			if not is_equal_approx(sb.value, 130.0) or not sv.text.contains("130/"):
				fails += 1
				print("ECONOMYTEST FAIL 体力条/数值没刷 ", sb.value, " / ", sv.text)
			if not is_equal_approx(mb.value, 82.0) or not mv.text.contains("愉悦 82"):
				fails += 1
				print("ECONOMYTEST FAIL 心情条/数值没刷 ", mb.value, " / ", mv.text)

	print("ECONOMYTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


## 好感度/关系页自检（好感度系统.md + 关系页面设计.md）
func _relationship_test() -> void:
	var fails := 0
	if relationship == null:
		relationship = RELATIONSHIP_SCRIPT.new()

	# 1) 六档边界（§1）：−100仇敌 / −60厌恶 / −20陌生 / 20友好 / 60信赖 / 80信赖满 / 81至交
	var cases := [[-100, "仇敌"], [-60, "仇敌"], [-59, "厌恶"], [-20, "厌恶"],
		[-19, "陌生"], [20, "陌生"], [21, "友好"], [60, "友好"], [61, "信赖"],
		[80, "信赖"], [81, "至交"], [100, "至交"]]
	for c in cases:
		var got: String = relationship.tier_of(int(c[0]))
		if got != String(c[1]):
			fails += 1
			print("RELTEST FAIL 档位 ", c[0], " 期望 ", c[1], " 实得 ", got)

	# 2) 发现制（关系页 §3）：开局三人全未发现；发现后才计数
	relationship.reset()
	if relationship.discovered_count() != 0 or relationship.total_count() != 3:
		fails += 1
		print("RELTEST FAIL 开局发现数不对 ", relationship.discovered_count(), "/", relationship.total_count())
	if relationship.is_discovered("wangshe"):
		fails += 1
		print("RELTEST FAIL 开局不该已发现王婶")
	if not relationship.discover("wangshe"):
		fails += 1
		print("RELTEST FAIL 首次发现应返回 true")
	if relationship.discover("wangshe"):
		fails += 1
		print("RELTEST FAIL 重复发现不该再 true")
	if relationship.discovered_count() != 1:
		fails += 1
		print("RELTEST FAIL 发现后计数不对 ", relationship.discovered_count())

	# 3) 好感全局唯一：同一 id 只有一份值；加好感不影响另一个人
	relationship.discover("chenpopo")
	relationship.add("wangshe", 30)
	if relationship.value_of("wangshe") != 30 or relationship.value_of("chenpopo") != 0:
		fails += 1
		print("RELTEST FAIL 好感不是按人独立 ", relationship.value_of("wangshe"), "/", relationship.value_of("chenpopo"))

	# 4) 送礼（§4）：送对大幅 +12、送错小幅 +3；未发现的人送不了
	relationship.reset()
	relationship.discover("wangshe")
	var like_gift: Dictionary = relationship.gift("wangshe", "baozi")
	if int(like_gift.get("delta", 0)) != 12 or not bool(like_gift.get("liked", false)):
		fails += 1
		print("RELTEST FAIL 送对喜好应 +12 ", like_gift)
	var miss_gift: Dictionary = relationship.gift("wangshe", "bronze_mirror")
	if int(miss_gift.get("delta", 0)) != 3 or bool(miss_gift.get("liked", false)):
		fails += 1
		print("RELTEST FAIL 送错应小幅 +3 ", miss_gift)
	var hidden_gift: Dictionary = relationship.gift("laozhe", "fine_wine")
	if int(hidden_gift.get("delta", 0)) != 0:
		fails += 1
		print("RELTEST FAIL 未发现的人不该能送礼")

	# 5) 日常封顶 80（§3），剧情可突破（story=true）
	relationship.reset()
	relationship.discover("wangshe")
	relationship.add("wangshe", 500)   # 日常途径
	if relationship.value_of("wangshe") != 80:
		fails += 1
		print("RELTEST FAIL 日常没封顶80 ", relationship.value_of("wangshe"))
	relationship.add("wangshe", 10, true)  # 专属剧情
	if relationship.value_of("wangshe") != 90:
		fails += 1
		print("RELTEST FAIL 剧情没突破80 ", relationship.value_of("wangshe"))
	if relationship.tier_of(relationship.value_of("wangshe")) != "至交":
		fails += 1
		print("RELTEST FAIL 90 应为至交")

	# 6) 阶段性身份文本（关系页 §7）：树下老者主线解锁后身份变化
	relationship.reset()
	var before: String = relationship.identity_of("laozhe")
	if not relationship.advance_identity("laozhe", 1):
		fails += 1
		print("RELTEST FAIL 身份阶段没推进")
	var after: String = relationship.identity_of("laozhe")
	if before == after:
		fails += 1
		print("RELTEST FAIL 身份文本没变 ", before, " -> ", after)

	# 7) 存档往返：to_dict/from_dict 保住好感/发现/阶段
	var snap: Dictionary = relationship.to_dict()
	var fresh := RELATIONSHIP_SCRIPT.new()
	fresh.from_dict(snap)
	if fresh.value_of("laozhe") != relationship.value_of("laozhe") \
			or fresh.is_discovered("laozhe") != relationship.is_discovered("laozhe") \
			or fresh.identity_stage("laozhe") != relationship.identity_stage("laozhe"):
		fails += 1
		print("RELTEST FAIL 存档往返丢数据")
	# 老档：空字典应全员未发现、好感 0
	var old := RELATIONSHIP_SCRIPT.new()
	old.from_dict({})
	if old.discovered_count() != 0 or old.value_of("wangshe") != 0:
		fails += 1
		print("RELTEST FAIL 老档默认值不对")

	# 8) 关系页控件：树/列表/详情层级联动（用户 12-01）
	#    默认只沧淮州 → 列表/详情空白；展开到居民才出列表+默认选中介绍；收起再空白。
	if inv_ui != null and inv_ui._relation_page != null:
		relationship.reset()
		relationship.discover("wangshe")
		relationship.add("wangshe", 72)
		inv_ui.relationship = relationship
		if inv_ui._relation_page.has_method("setup"):
			inv_ui._relation_page.call("setup", relationship, inventory, inv_ui.toast_callback)
		var rp = inv_ui._relation_page
		var tb: VBoxContainer = rp.get("_tree_box")
		var lb: VBoxContainer = rp.get("_list_box")
		var db: VBoxContainer = rp.get("_detail_box")
		if rp.get("_count_label") == null or String(rp.get("_count_label").text) != "已识 1 / 3":
			fails += 1
			print("RELTEST FAIL 关系页计数不对 ", rp.get("_count_label").text if rp.get("_count_label") != null else "null")
		# 默认：树 1 节点带 ▸，列表/详情都空
		if tb == null or tb.get_child_count() != 1:
			fails += 1
			print("RELTEST FAIL 树默认不该展开 ", tb.get_child_count() if tb != null else -1)
		else:
			var b0: Button = tb.get_child(0).get_child(0) as Button
			if b0 == null or not String(b0.text).ends_with("▸"):
				fails += 1
				print("RELTEST FAIL 沧淮州该带收起箭头 ", b0.text if b0 != null else "null")
		if lb == null or lb.get_child_count() != 0 or db == null or db.get_child_count() != 0:
			fails += 1
			print("RELTEST FAIL 默认该列表详情空白 ")
		# 展开州（未到居民）：树 2 节点，列表/详情仍空
		rp.call("debug_expand_tree", true)
		rp.call("debug_set_town_open", false)
		if tb.get_child_count() != 2 or lb.get_child_count() != 0 or db.get_child_count() != 0:
			fails += 1
			print("RELTEST FAIL 只展开州时列表详情不该出现 ", tb.get_child_count(), "/", lb.get_child_count())
		# 展开到居民：树 3 节点，列表列 1 人，详情默认选中王婶
		rp.call("debug_expand_tree", true)
		if tb.get_child_count() != 3 or rp.get("_list_rows").size() != 1:
			fails += 1
			print("RELTEST FAIL 展开居民该列1人 ", tb.get_child_count(), "/", rp.get("_list_rows").size())
		if String(rp.get("_selected")) != "wangshe" or db.get_child_count() == 0:
			fails += 1
			print("RELTEST FAIL 展开居民该默认选中王婶显示详情 ", rp.get("_selected"))
		# 收起：树 1 节点，列表/详情回空白
		rp.call("debug_expand_tree", false)
		if tb.get_child_count() != 1 or lb.get_child_count() != 0 or db.get_child_count() != 0:
			fails += 1
			print("RELTEST FAIL 收起后该列表详情空白 ", tb.get_child_count())

	print("RELTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


## 江湖事自检：`Godot --headless --path . -- --journal-test`
## 覆盖：分类/地点筛选、见闻发现制、追踪上限 3、任务状态进度 provider、存档往返、UI 层级。
func _journal_test() -> void:
	var fails := 0
	var j := JOURNAL_SCRIPT.new()
	j.status_provider = _journal_status
	j.progress_provider = _journal_progress

	# 1) 两条任务默认可见；见闻/线索按发现制。
	if j.visible_count(JOURNAL_SCRIPT.CAT_TASK, "青石镇") != 2:
		fails += 1
		print("JOURNALTEST FAIL 青石镇任务数不对 ", j.visible_count(JOURNAL_SCRIPT.CAT_TASK, "青石镇"))
	if not j.visible_entries(JOURNAL_SCRIPT.CAT_RUMOR, "青石镇").has("rumor_qingshi_name"):
		fails += 1
		print("JOURNALTEST FAIL 开局镇名传闻该已记下")
	if j.visible_entries(JOURNAL_SCRIPT.CAT_CLUE, "青石镇").has("clue_old_man"):
		fails += 1
		print("JOURNALTEST FAIL 老者线索不该开局可见")
	if j.visible_count(JOURNAL_SCRIPT.CAT_TASK, "淮陵城") != 0:
		fails += 1
		print("JOURNALTEST FAIL 淮陵城不该有青石镇任务")

	# 2) 发现制：discover 只能新增一次。
	if not j.discover("clue_old_man") or j.discover("clue_old_man"):
		fails += 1
		print("JOURNALTEST FAIL 发现制重复触发")
	if not j.is_visible("clue_old_man"):
		fails += 1
		print("JOURNALTEST FAIL 发现后仍不可见")

	# 3) 追踪上限 3 条。
	var ids := ["baozi_delivery", "herb_gather", "rumor_qingshi_name"]
	for id in ids:
		var r: Dictionary = j.toggle_track(String(id))
		if not bool(r.get("ok", false)):
			fails += 1
			print("JOURNALTEST FAIL 追踪失败 ", id, " ", r.get("reason", ""))
	if j.tracked_count() != 3:
		fails += 1
		print("JOURNALTEST FAIL 追踪上限不是 3 ", j.tracked_count())
	var over: Dictionary = j.toggle_track("clue_old_man")
	if bool(over.get("ok", false)):
		fails += 1
		print("JOURNALTEST FAIL 第 4 条追踪没拦住")
	var off: Dictionary = j.toggle_track("baozi_delivery")
	if not bool(off.get("ok", false)) or j.tracked_count() != 2:
		fails += 1
		print("JOURNALTEST FAIL 取消追踪失败 ", j.tracked_count())

	# 4) 任务状态/进度走 main 注入，不另立真值。
	quests[QUEST_BAOZI] = QuestDB.Q1
	quests[QUEST_HERB] = QuestDB.Q1
	inventory.remove("herb", inventory.count_of("herb"))  # 开局带 3 株，先清掉才能验 0/3
	if j.status_of(QUEST_BAOZI) != JOURNAL_SCRIPT.ST_ACTIVE:
		fails += 1
		print("JOURNALTEST FAIL 进行中状态不对 ", j.status_of(QUEST_BAOZI))
	if j.progress_text_of(QUEST_HERB) != "0/3":
		fails += 1
		print("JOURNALTEST FAIL 采药进度不对 ", j.progress_text_of(QUEST_HERB))
	quests[QUEST_HERB] = QuestDB.Q2
	if j.status_of(QUEST_HERB) != JOURNAL_SCRIPT.ST_DONE or j.progress_text_of(QUEST_HERB) != "3/3":
		fails += 1
		print("JOURNALTEST FAIL 完成态进度不对 ", j.status_of(QUEST_HERB), "/", j.progress_text_of(QUEST_HERB))

	# 5) 存档往返：发现 + 追踪 + 覆盖状态。
	var snap: Dictionary = j.to_dict()
	var fresh := JOURNAL_SCRIPT.new()
	fresh.from_dict(snap)
	if fresh.tracked_count() != j.tracked_count() or not fresh.is_discovered("clue_old_man"):
		fails += 1
		print("JOURNALTEST FAIL 存档往返丢数据 ", fresh.tracked_count(), "/", j.tracked_count())
	var old := JOURNAL_SCRIPT.new()
	old.from_dict({})
	if old.tracked_count() != 0 or old.is_discovered("clue_old_man"):
		fails += 1
		print("JOURNALTEST FAIL 老档默认值不对")

	# 6) 记事页控件：默认任务/青石镇，列表两条 + 详情有内容；切见闻列表按发现制。
	if inv_ui != null and inv_ui._journal_page != null:
		inv_ui.journal = j
		var jp = inv_ui._journal_page
		jp.call("setup", j, inv_ui.toast_callback, inv_ui._on_journal_open_relation, inv_ui._journal_npc_name)
		jp.call("debug_set_category", JOURNAL_SCRIPT.CAT_TASK)
		jp.call("debug_set_place", "青石镇")
		if (jp.get("_list_rows") as Array).size() != 2:
			fails += 1
			print("JOURNALTEST FAIL 记事页默认列表不是 2 条 ", (jp.get("_list_rows") as Array).size())
		var db: VBoxContainer = jp.get("_detail_box")
		if db == null or db.get_child_count() < 3:
			fails += 1
			print("JOURNALTEST FAIL 默认详情空白 ", db.get_child_count() if db != null else -1)
		jp.call("debug_set_category", JOURNAL_SCRIPT.CAT_RUMOR)
		if (jp.get("_list_rows") as Array).size() != 1:
			fails += 1
			print("JOURNALTEST FAIL 见闻页未按发现制 ", (jp.get("_list_rows") as Array).size())

	# 7) 追踪 HUD：最多 3 行 + 计数头。
	journal = j
	_update_tracked_hud()
	if tracked_hud == null or not tracked_hud.visible or not tracked_hud.text.begins_with("追踪 2/3"):
		fails += 1
		print("JOURNALTEST FAIL 追踪 HUD 不对 ", tracked_hud.text if tracked_hud != null else "null")

	print("JOURNALTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


## 伐木小游戏自检：靠近圆冠树 → F 开界面（不预扣体力）→ 按刀扣体力 → 砍满 5 刀掉 5 份木材
## → 关界面自动结算 → 树不离场；另验体力不足不开界面 / 砍到一半停手 / Esc 关。
func _chop_test() -> void:
	var fails := 0
	var tree: IsoProp = null
	for p in props:
		if String(p.data.get("interact", "")) == "chop":
			tree = p
			break
	if tree == null:
		fails += 1
		print("CHOPTEST FAIL 场景里没有 interact=chop 的树")
	else:
		# 资源类实体：不显示名字/按 F 提示，靠轮廓描白表示可交互
		if tree.data.has("label") or tree.data.has("prompt"):
			fails += 1
			print("CHOPTEST FAIL 树上不该有名字/按 F 提示标签")
		if tree.name_label != null or tree.prompt_label != null:
			fails += 1
			print("CHOPTEST FAIL 树生成了标签节点")
		if tree.glow_mat == null:
			fails += 1
			print("CHOPTEST FAIL 树没有描边高亮材质")
		var n_before := props.size()
		# 站到树北边一格（13,15），应锁定树而不是别的 NPC/物件
		px = 13
		py = 15
		player.position = tile_center(px, py)
		_update_interact()
		if interact_target != tree:
			fails += 1
			print("CHOPTEST FAIL 靠近树没锁定它，target=", interact_target)
		# 按 F：打开小游戏，但**不预扣体力**（2026-12-01 起改成按刀扣）
		stamina = _stamina_max()
		var stam_before := stamina
		var ev := InputEventKey.new()
		ev.keycode = KEY_F
		ev.pressed = true
		_unhandled_input(ev)
		if chop_ui == null or not chop_ui.is_open():
			fails += 1
			print("CHOPTEST FAIL 按 F 没打开伐木小游戏")
		if stamina != stam_before:
			fails += 1
			print("CHOPTEST FAIL 进界面就扣体力了 ", stam_before, " -> ", stamina)
		if props.size() != n_before or not is_instance_valid(tree):
			fails += 1
			print("CHOPTEST FAIL 按 F 后树被移除了（误走拾取分支）")
		if chop_ui != null:
			# 界面结构：树+斧视图、砍伐进度条、5 个收获格
			if chop_ui.find_child("ChopPanel", true, false) == null:
				fails += 1
				print("CHOPTEST FAIL 找不到 ChopPanel")
			if (chop_ui._loot_cells as Array).size() != 5:
				fails += 1
				print("CHOPTEST FAIL 收获格不是 5 个 ", (chop_ui._loot_cells as Array).size())
			# 砍一刀：扣 STAMINA_PER_CHOP、格子里多一份木材
			stamina = _stamina_max()
			var s0 := stamina
			chop_ui.call("_hit")
			if stamina != s0 - STAMINA_PER_CHOP:
				fails += 1
				print("CHOPTEST FAIL 砍一刀没扣体力 ", s0, " -> ", stamina)
			if (chop_ui._loot as Array).size() != 1:
				fails += 1
				print("CHOPTEST FAIL 砍一刀没收获木材 ", (chop_ui._loot as Array).size())
			# 砍满一棵：5 刀后树放倒，关界面即结算进包
			inventory.clear()
			stamina = _stamina_max()
			chop_ui.debug_loot(0)
			for i in int(CHOP_UI_SCRIPT.CHOPS_PER_TREE):
				chop_ui.call("_hit")
			if (chop_ui._loot as Array).size() != int(CHOP_UI_SCRIPT.CHOPS_PER_TREE):
				fails += 1
				print("CHOPTEST FAIL 砍满没攒够 5 份木材 ", (chop_ui._loot as Array).size())
			chop_ui.close()          # 关界面 = 结算，不让玩家白砍
			if inventory.count_of("wood") != int(CHOP_UI_SCRIPT.CHOPS_PER_TREE):
				fails += 1
				print("CHOPTEST FAIL 木材没进包 ", inventory.count_of("wood"))
			if is_instance_valid(tree) == false or props.size() != n_before:
				fails += 1
				print("CHOPTEST FAIL 砍完之后树从场景消失了")
			# 体力不足连界面都不开
			stamina = STAMINA_PER_CHOP - 1
			_update_interact()
			var ev2 := InputEventKey.new()
			ev2.keycode = KEY_F
			ev2.pressed = true
			_unhandled_input(ev2)
			if chop_ui.is_open():
				fails += 1
				print("CHOPTEST FAIL 体力不足却打开了伐木界面")
			if stamina != STAMINA_PER_CHOP - 1:
				fails += 1
				print("CHOPTEST FAIL 体力不足仍扣了体力 ", stamina)
			if toast == null or not toast.text.contains("体力不够"):
				fails += 1
				print("CHOPTEST FAIL 体力不足没提示，toast=", toast.text if toast else "<null>")
			# 砍到一半体力见底：界面自己停手，不会扣成负数
			stamina = STAMINA_PER_CHOP
			_open_chop_ui()
			chop_ui.toggle_run()
			chop_ui.call("_hit")
			chop_ui.call("_hit")
			if stamina != 0:
				fails += 1
				print("CHOPTEST FAIL 体力见底还接着扣 ", stamina)
			if chop_ui.is_running():
				fails += 1
				print("CHOPTEST FAIL 体力见底没停手")
			# Esc 关界面
			var esc := InputEventKey.new()
			esc.keycode = KEY_ESCAPE
			esc.pressed = true
			_unhandled_input(esc)
			if chop_ui.is_open():
				fails += 1
				print("CHOPTEST FAIL 按 Esc 没关掉伐木界面")
		# 演出：砍中时树抖一下，抖动要自己衰减（不然树会一直歪着）
		stamina = _stamina_max()
		_open_chop_ui()
		if chop_ui != null:
			chop_ui._view.kick()
			if chop_ui._view.shake <= 0.0:
				fails += 1
				print("CHOPTEST FAIL 砍中没触发树抖")
			var shake_before := float(chop_ui._view.shake)
			chop_ui._view.tick(0.1)
			if float(chop_ui._view.shake) >= shake_before:
				fails += 1
				print("CHOPTEST FAIL 树抖不衰减 ", shake_before, " -> ", chop_ui._view.shake)
			# 定时驱动：开跑 1.2 秒至少砍中一刀（_process 真接上了才算过）
			chop_ui.debug_start()
			var chops_before := int(chop_ui._chops)
			await get_tree().create_timer(1.2).timeout
			if int(chop_ui._chops) <= chops_before:
				fails += 1
				print("CHOPTEST FAIL 自动砍 1.2 秒没砍出一刀 ", chop_ui._chops)
			chop_ui.close()
	if chop_ui == null:
		fails += 1
		print("CHOPTEST FAIL chop_ui 没建出来")

	print("CHOPTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


## 敌人数据 + 状态 + AI 自检：`Godot --headless --path . -- --ai-test`
## 覆盖：《敌人AI设计.md》§1 数值生成 / §2 招式表 / §3 四档 AI / §4 转阶段
##       + 主文档 §9 状态 8 种 + §8 侧背击系数。
## 这一套全是纯函数断言、不建任何界面 —— AI 到底有没有按文档行事，看这个就够。
## 遭遇/敌人数据自检：`Godot --headless --path . -- --encounter-test`
## 覆盖：职能标签 / 经验产出 / 掉落表（物品必须真实存在）/ 遭遇编排 /
##       三种定级（固定·跟随主角·秘境）/ 角色型单位与主角面板同源 / 剧情倍率 / 掷骰可重放。
func _encounter_test() -> void:
	var fails := 0

	# A. 每只怪都要有职能，且职能必须是登记过的；首领职能不能配错
	for raw_id in ENEMY_DB_SCRIPT.DEFS:
		var eid := String(raw_id)
		var e: Dictionary = ENEMY_DB_SCRIPT.make(eid)
		var role := String(e.get("role", ""))
		if role.is_empty() or not ENEMY_DB_SCRIPT.ROLE_NAMES.has(role):
			fails += 1
			print("ENCTEST FAIL 职能缺失或未登记 ", eid, " → ", role)
		if String(e.get("tier", "")) == ENEMY_DB_SCRIPT.TIER_BOSS and role != ENEMY_DB_SCRIPT.ROLE_BOSS:
			fails += 1
			print("ENCTEST FAIL 首领却配了别的职能 ", eid, " → ", role)

	# A2. 职能要在数值上真拉得开：游斗比同档前排脆、但更快多走一格
	var front: Dictionary = ENEMY_DB_SCRIPT.make("bandit", 1)
	var dog: Dictionary = ENEMY_DB_SCRIPT.make("stray_dog", 1)
	if float(dog.get("hp", 0)) >= float(front.get("hp", 0)):
		fails += 1
		print("ENCTEST FAIL 游斗不比前排脆 ", dog.get("hp"), " vs ", front.get("hp"))
	if float(dog.get("move", 0)) <= float(front.get("move", 0)):
		fails += 1
		print("ENCTEST FAIL 游斗不比前排快（移动） ", dog.get("move"), " vs ", front.get("move"))
	if float(dog.get("qi_speed", 0)) <= float(front.get("qi_speed", 0)):
		fails += 1
		print("ENCTEST FAIL 游斗不比前排快（集气） ", dog.get("qi_speed"), " vs ", front.get("qi_speed"))

	# B. 掉落表：物品 id 必须真的存在（写错 id 就是永远掉不出来的空奖励）
	for raw_id2 in ENEMY_DB_SCRIPT.DEFS:
		var eid2 := String(raw_id2)
		var e2: Dictionary = ENEMY_DB_SCRIPT.make(eid2)
		for raw in e2.get("loot", []):
			if not (raw is Dictionary):
				fails += 1
				print("ENCTEST FAIL 掉落项不是字典 ", eid2)
				continue
			var it: Dictionary = raw
			var iid := String(it.get("id", ""))
			if not ItemDB.ITEMS.has(iid):
				fails += 1
				print("ENCTEST FAIL 掉落物在 item_db 里不存在 ", eid2, " → ", iid)
			var lo := int(it.get("min", 1))
			var hi := int(it.get("max", 1))
			var ch := float(it.get("chance", 1.0))
			if lo < 1 or hi < lo:
				fails += 1
				print("ENCTEST FAIL 掉落数量区间不合法 ", eid2, " → ", iid, " ", lo, "~", hi)
			if ch <= 0.0 or ch > 1.0:
				fails += 1
				print("ENCTEST FAIL 掉落概率越界 ", eid2, " → ", iid, " ", ch)

	# C. 经验：杂兵 L1=20、L5=60；精英 ×3；头目 ×10
	if ENEMY_DB_SCRIPT.exp_of("mob", 1) != 20 or ENEMY_DB_SCRIPT.exp_of("mob", 5) != 60:
		fails += 1
		print("ENCTEST FAIL 杂兵经验曲线 ", ENEMY_DB_SCRIPT.exp_of("mob", 1), "/", ENEMY_DB_SCRIPT.exp_of("mob", 5))
	if ENEMY_DB_SCRIPT.exp_of("elite", 1) != 60 or ENEMY_DB_SCRIPT.exp_of("boss", 1) != 200:
		fails += 1
		print("ENCTEST FAIL 精英/头目经验倍率 ",
			ENEMY_DB_SCRIPT.exp_of("elite", 1), "/", ENEMY_DB_SCRIPT.exp_of("boss", 1))
	# 打完一只 L1 杂兵拿到的经验，和等级系统同源：5 只正好够升第 2 级
	if ENEMY_DB_SCRIPT.exp_of("mob", 1) * 5 != LEVEL_SCRIPT.EXP_BASE:
		fails += 1
		print("ENCTEST FAIL 杂兵经验与升级曲线没配平 ",
			ENEMY_DB_SCRIPT.exp_of("mob", 1) * 5, " vs ", LEVEL_SCRIPT.EXP_BASE)

	# D. 定级：现实场景的野怪按 5 级一档跟随，剧情岗写死不动
	# 档首规则：1~5→1、6~10→6、11~15→11…（用户 2026-12-01 拍板分段跟随）
	var road_bandit: Dictionary = ENEMY_DB_SCRIPT.make_for("bandit", 5)
	if int(road_bandit.get("level", 0)) != 1 or int(road_bandit.get("hp", 0)) != 150:
		fails += 1
		print("ENCTEST FAIL L5 玩家的野怪应仍在 1 级档 150 血 ",
			road_bandit.get("level"), " ", road_bandit.get("hp"))
	if ENEMY_DB_SCRIPT.follow_level(1) != 1 or ENEMY_DB_SCRIPT.follow_level(5) != 1:
		fails += 1
		print("ENCTEST FAIL 档位 1~5 应折成 1 级")
	if ENEMY_DB_SCRIPT.follow_level(6) != 6 or ENEMY_DB_SCRIPT.follow_level(10) != 6:
		fails += 1
		print("ENCTEST FAIL 档位 6~10 应折成 6 级 ",
			ENEMY_DB_SCRIPT.follow_level(6), "/", ENEMY_DB_SCRIPT.follow_level(10))
	if ENEMY_DB_SCRIPT.follow_level(11) != 11 or ENEMY_DB_SCRIPT.follow_level(15) != 11:
		fails += 1
		print("ENCTEST FAIL 档位 11~15 应折成 11 级")
	if ENEMY_DB_SCRIPT.follow_level(30) != 26 or ENEMY_DB_SCRIPT.follow_level(0) != 1:
		fails += 1
		print("ENCTEST FAIL 满级/脏值档位不对 ",
			ENEMY_DB_SCRIPT.follow_level(30), "/", ENEMY_DB_SCRIPT.follow_level(0))
	# 档内不变、跨档才跳：L6 的山贼必须是 6 级 250 血（150 + 5×20）
	var lv6_bandit: Dictionary = ENEMY_DB_SCRIPT.make_for("bandit", 9)
	if int(lv6_bandit.get("level", 0)) != 6 or int(lv6_bandit.get("hp", 0)) != 250:
		fails += 1
		print("ENCTEST FAIL L9 玩家的野怪应为 6 级 250 血 ",
			lv6_bandit.get("level"), " ", lv6_bandit.get("hp"))
	var thug: Dictionary = ENEMY_DB_SCRIPT.make_for("caobang_thug", 9)
	if int(thug.get("level", 0)) != 2:
		fails += 1
		print("ENCTEST FAIL 剧情岗不该跟玩家变级 ", thug.get("level"))
	# 遭遇的 scale=player 也必须走同一档位（否则两套规则会打架）
	var ambush: Dictionary = ENEMY_DB_SCRIPT.encounter("road_ambush", 8)
	if int(ambush.get("level", 0)) != 6:
		fails += 1
		print("ENCTEST FAIL 跟随型遭遇应按档位取 6 级，实为 ", ambush.get("level"))

	# E. 秘境：等级由秘境定，玩家多少级进来都一样
	# 头目 L3：六维 floor(10+4)=14，×1.5=21 → 气血 100+21×12 = 352
	var in_d3: Dictionary = ENEMY_DB_SCRIPT.make_in_dungeon("caobang_helmsman", 3)
	if int(in_d3.get("level", 0)) != 3 or int(in_d3.get("hp", 0)) != 352:
		fails += 1
		print("ENCTEST FAIL 秘境定级不对 ", in_d3.get("level"), " ", in_d3.get("hp"))
	var in_d10: Dictionary = ENEMY_DB_SCRIPT.make_in_dungeon("bandit", 10)
	if int(in_d10.get("level", 0)) != 10 or int(in_d10.get("hp", 0)) != 330:
		fails += 1
		print("ENCTEST FAIL 秘境杂兵 L10 应为 330 血 ", in_d10.get("hp"))

	# E2. 秘境表：秘境里所有的怪都必须锁在秘境等级，玩家等级不参与
	for dun_id in ENEMY_DB_SCRIPT.DUNGEONS:
		var dun: Dictionary = ENEMY_DB_SCRIPT.dungeon(String(dun_id))
		if dun.is_empty() or (dun.get("waves", []) as Array).is_empty():
			fails += 1
			print("ENCTEST FAIL 秘境没有波次 ", dun_id)
			continue
		for w in dun["waves"]:
			for u in w:
				var du: Dictionary = u
				if int(du.get("level", 0)) != int(dun.get("level", -1)):
					fails += 1
					print("ENCTEST FAIL 秘境怪等级没锁死 ", dun_id, " → ", du.get("level"))

	# F. 遭遇：波次非空、每波都生成得出人、定级方式正确
	for enc_id in ENEMY_DB_SCRIPT.ENCOUNTERS:
		for plv in [1, 12]:
			var enc: Dictionary = ENEMY_DB_SCRIPT.encounter(String(enc_id), plv)
			if enc.is_empty() or (enc.get("waves", []) as Array).is_empty():
				fails += 1
				print("ENCTEST FAIL 遭遇为空 ", enc_id)
				continue
			for w in enc["waves"]:
				if (w as Array).is_empty():
					fails += 1
					print("ENCTEST FAIL 有空的波次 ", enc_id)
					continue
				for u in w:
					var unit: Dictionary = u
					if unit.is_empty():
						fails += 1
						print("ENCTEST FAIL 遭遇里有生成失败的敌人 ", enc_id)
					var want_lv: int = int(enc.get("level", plv))
					if int(unit.get("level", 0)) != want_lv:
						fails += 1
						print("ENCTEST FAIL 遭遇内等级不一致 ", enc_id, " want=", want_lv,
							" got=", unit.get("level"))
	var road: Dictionary = ENEMY_DB_SCRIPT.encounter("road_ambush", 7)
	if int(road.get("level", 0)) != 6:
		fails += 1
		print("ENCTEST FAIL 跟随型遭遇应按档位取 6 级 ", road.get("level"))
	var quarry: Dictionary = ENEMY_DB_SCRIPT.encounter("quarry_shift", 20)
	if int(quarry.get("level", 0)) != 3:
		fails += 1
		print("ENCTEST FAIL 固定型遭遇不该随玩家涨 ", quarry.get("level"))

	# G. 结算数据是副本：改了返回值不能污染定义表
	var b: Dictionary = ENEMY_DB_SCRIPT.make("bandit")
	var reward: Dictionary = ENEMY_DB_SCRIPT.reward_of(b)
	if int(reward.get("exp", 0)) != int(b.get("exp", -1)):
		fails += 1
		print("ENCTEST FAIL 结算经验对不上 ", reward.get("exp"), " vs ", b.get("exp"))
	(reward["loot"] as Array).clear()
	if (b.get("loot", []) as Array).is_empty():
		fails += 1
		print("ENCTEST FAIL 结算掉落没做副本，清空把定义表也清了")

	# H. 掷骰：必掉项的累计数量落在区间内；概率 0 的永远不掉
	var rng = RandomNumberGenerator.new()
	rng.seed = 20261201
	var coins := 0
	for i in 80:
		for raw2 in ENEMY_DB_SCRIPT.roll_loot(b, rng):
			if String(raw2.get("id", "")) == "copper_coin":
				coins += int(raw2.get("count", 0))
	if coins < 80 * 8 or coins > 80 * 15:
		fails += 1
		print("ENCTEST FAIL 铜钱掉落总量越界 ", coins)
	var never := {"loot": [{"id": "herb", "min": 1, "max": 1, "chance": 0.0}]}
	for i in 50:
		if not ENEMY_DB_SCRIPT.roll_loot(never, rng).is_empty():
			fails += 1
			print("ENCTEST FAIL 概率 0 的掉落居然掉了")
			break

	# I. 角色型单位：和主角走同一条公式链（这是"她该按六维还是按怪"的硬证据）
	var six10 := {
		"strength": 10, "agility": 10, "constitution": 10,
		"wisdom": 10, "fortune": 10, "will": 10,
	}
	var a1: Dictionary = ENEMY_DB_SCRIPT.actor_unit("qingyi", "青衣", 1, six10)
	if int(a1.get("hp", 0)) != 220 or int(a1.get("atk", 0)) != 40 or int(a1.get("def", 0)) != 19:
		fails += 1
		print("ENCTEST FAIL 角色型 L1 应等于主角参考值 220/40/19，实得 ",
			a1.get("hp"), "/", a1.get("atk"), "/", a1.get("def"))
	var a5: Dictionary = ENEMY_DB_SCRIPT.actor_unit("qingyi", "青衣", 5, six10)
	if int(a5.get("hp", 0)) != 340 or int(a5.get("atk", 0)) != 60 or int(a5.get("def", 0)) != 31:
		fails += 1
		print("ENCTEST FAIL 角色型 L5 成长不对 ", a5.get("hp"), "/", a5.get("atk"), "/", a5.get("def"))
	# 与真实主角面板逐项对账（DERIVED + LEVEL 实例 vs actor_unit）
	var attrs_a = ATTRIBUTES_SCRIPT.new()
	var lv_a = LEVEL_SCRIPT.new()
	lv_a.from_dict({"level": 5, "exp": 0})
	var d_a = DERIVED_SCRIPT.new()
	d_a.setup(attrs_a)
	d_a.setup_level(lv_a)
	for k in ["hp", "mp", "atk", "def", "hit", "dodge", "qi_speed", "move", "crit"]:
		if not is_equal_approx(float(a5.get(String(k), -1.0)), d_a.value(String(k))):
			fails += 1
			print("ENCTEST FAIL 角色型与主角面板不同源 ", k, " ",
				a5.get(String(k)), " vs ", d_a.value(String(k)))
	# 装备加成同样生效：+10 攻 → 70
	var a5e: Dictionary = ENEMY_DB_SCRIPT.actor_unit("qingyi", "青衣", 5, six10, {"atk": 10})
	if int(a5e.get("atk", 0)) != 70:
		fails += 1
		print("ENCTEST FAIL 角色型没吃装备加成 ", a5e.get("atk"))
	# 剧情倍率只动三项核心：血量 340×0.9=306，命中/速度/移动不变
	var p9: Dictionary = ENEMY_DB_SCRIPT.actor_unit("qingyi", "青衣", 5, six10, {}, [], 0.9)
	if not is_equal_approx(float(p9.get("hp", 0)), 306.0):
		fails += 1
		print("ENCTEST FAIL 剧情倍率没作用在气血 ", p9.get("hp"))
	if not is_equal_approx(float(p9.get("hit", 0)), float(a5.get("hit", 0))) \
			or not is_equal_approx(float(p9.get("qi_speed", 0)), float(a5.get("qi_speed", 0))) \
			or not is_equal_approx(float(p9.get("move", 0)), float(a5.get("move", 0))):
		fails += 1
		print("ENCTEST FAIL 剧情倍率不该改命中/速度/移动 ",
			p9.get("hit"), "/", p9.get("qi_speed"), "/", p9.get("move"))
	# 确定性：同参数生成两次必须完全一致（面板要能被玩家记住）
	var a5b: Dictionary = ENEMY_DB_SCRIPT.actor_unit("qingyi", "青衣", 5, six10)
	if int(a5b.get("hp", 0)) != int(a5.get("hp", 0)) or int(a5b.get("def", 0)) != int(a5.get("def", 0)):
		fails += 1
		print("ENCTEST FAIL 角色型生成不确定")

	print("ENCTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


## 等级自检：`Godot --headless --path . -- --level-test`
## 覆盖：L1 基准 / 经验曲线 / 差一点不升 / 单升与连升 / 成长只加四项 /
##       满级收口 / 存档往返（含老档缺字段、脏档）/ 升级发加点 / 与敌人同级的平衡落点。
func _level_test() -> void:
	var fails := 0
	var lv = LEVEL_SCRIPT.new()
	var a = ATTRIBUTES_SCRIPT.new()
	var d = DERIVED_SCRIPT.new()
	d.setup(a)
	d.setup_level(lv)

	# 1) 开局 L1：等级零加成，二级属性就是文档参考值
	if int(lv.level) != 1 or int(lv.exp) != 0 or int(lv.need_exp()) != 100:
		fails += 1
		print("LEVELTEST FAIL 开局应为 L1/0/100，实为 ", lv.level, "/", lv.exp, "/", lv.need_exp())
	if not is_equal_approx(d.value("hp"), 220.0) or not is_equal_approx(d.value("atk"), 40.0):
		fails += 1
		print("LEVELTEST FAIL L1 不该有成长加成 ", d.value("hp"), "/", d.value("atk"))

	# 2) 差 1 点不升级
	var ups: int = lv.add_exp(99)
	if ups != 0 or int(lv.level) != 1 or int(lv.exp) != 99:
		fails += 1
		print("LEVELTEST FAIL 99 经验不该升级 ", ups, " ", lv.level, " ", lv.exp)

	# 3) 补 1 点升到 L2：经验归零、下一级要 150
	ups = lv.add_exp(1)
	if ups != 1 or int(lv.level) != 2 or int(lv.exp) != 0 or int(lv.need_exp()) != 150:
		fails += 1
		print("LEVELTEST FAIL 升 L2 结果不对 ", ups, " ", lv.level, " ", lv.exp, " ", lv.need_exp())
	#    自动成长：气血 +30 / 真气 +6 / 攻击 +5 / 防御 +3
	if not is_equal_approx(d.value("hp"), 250.0) or not is_equal_approx(d.value("mp"), 76.0) \
			or not is_equal_approx(d.value("atk"), 45.0) or not is_equal_approx(d.value("def"), 22.0):
		fails += 1
		print("LEVELTEST FAIL L2 自动成长不对 ", d.display("hp"), "/", d.display("mp"),
			"/", d.display("atk"), "/", d.display("def"))
	#    其余项不吃等级：移动/会心/命中/集气必须还是 L1 的值（文档 §10 不做固定加值）
	if not is_equal_approx(d.value("move"), 4.0) or not is_equal_approx(d.value("crit"), 14.0) \
			or not is_equal_approx(d.value("hit"), 93.0) or not is_equal_approx(d.value("qi_speed"), 180.0):
		fails += 1
		print("LEVELTEST FAIL 非成长项被等级改了 ", d.value("move"), "/", d.value("crit"),
			"/", d.value("hit"), "/", d.value("qi_speed"))

	# 4) 连升两级：L2 的 150 + L3 的 200 = 350 正好到 L4
	ups = lv.add_exp(350)
	if ups != 2 or int(lv.level) != 4 or int(lv.exp) != 0:
		fails += 1
		print("LEVELTEST FAIL 连升两级不对 ", ups, " ", lv.level, " ", lv.exp)
	if not is_equal_approx(d.value("hp"), 310.0) or int(lv.growth_total()) != 132:
		fails += 1
		print("LEVELTEST FAIL L4 成长总量 ", d.value("hp"), "/", lv.growth_total())

	# 5) 满级收口：经验清零、不再涨、need 返回 0
	lv.from_dict({"level": LEVEL_SCRIPT.MAX_LEVEL - 1, "exp": 0})
	ups = lv.add_exp(999999)
	if ups != 1 or int(lv.level) != LEVEL_SCRIPT.MAX_LEVEL or int(lv.exp) != 0 or int(lv.need_exp()) != 0:
		fails += 1
		print("LEVELTEST FAIL 满级收口不对 ", ups, " ", lv.level, " ", lv.exp, " ", lv.need_exp())
	if lv.add_exp(500) != 0:
		fails += 1
		print("LEVELTEST FAIL 满级还能继续升")

	# 6) 存档往返 + 老档缺字段 + 脏档收敛
	lv.from_dict({"level": 7, "exp": 33})
	var lv2 = LEVEL_SCRIPT.new()
	lv2.from_dict(lv.to_dict())
	if int(lv2.level) != 7 or int(lv2.exp) != 33:
		fails += 1
		print("LEVELTEST FAIL 等级存档往返 ", lv2.level, " ", lv2.exp)
	var lv3 = LEVEL_SCRIPT.new()
	lv3.from_dict({})
	if int(lv3.level) != 1 or int(lv3.exp) != 0:
		fails += 1
		print("LEVELTEST FAIL 老档缺 level 字段应回落 L1 ", lv3.level, " ", lv3.exp)
	lv3.from_dict({"level": 999, "exp": -5})
	if int(lv3.level) != LEVEL_SCRIPT.MAX_LEVEL or int(lv3.exp) != 0:
		fails += 1
		print("LEVELTEST FAIL 脏档没收敛 ", lv3.level, " ", lv3.exp)

	# 7) 升级发 1 点：走 main 的真实回调（leveled_up → _on_level_up → attributes.points +1）
	var pts_before: int = attributes.points
	var lv_before: Dictionary = level.to_dict()
	level.from_dict({"level": 1, "exp": 0})
	level.add_exp(100)
	if attributes.points != pts_before + 1:
		fails += 1
		print("LEVELTEST FAIL 升级没发加点 ", pts_before, " -> ", attributes.points)
	if int(level.level) != 2:
		fails += 1
		print("LEVELTEST FAIL main 的等级没升 ", level.level)
	# 还原，别污染后面的自检与真档
	level.from_dict(lv_before)
	attributes.points = pts_before
	attributes.changed.emit()

	# 8) 同级平衡落点（文档 §11）：杂兵 60~70%、精英 ≈100%
	var d1 = DERIVED_SCRIPT.new()
	d1.setup(ATTRIBUTES_SCRIPT.new())
	d1.setup_level(LEVEL_SCRIPT.new())   # L1，零成长
	var hero_hp: float = d1.value("hp")
	var mob: Dictionary = ENEMY_DB_SCRIPT.make("bandit", 1)
	var elite: Dictionary = ENEMY_DB_SCRIPT.make("caobang_thug", 1)
	var boss: Dictionary = ENEMY_DB_SCRIPT.make("caobang_helmsman", 1)
	var r_mob: float = float(mob.get("hp", 0)) / hero_hp
	var r_elite: float = float(elite.get("hp", 0)) / hero_hp
	var r_boss: float = float(boss.get("hp", 0)) / hero_hp
	if r_mob < 0.60 or r_mob > 0.70:
		fails += 1
		print("LEVELTEST FAIL 同级杂兵气血占比越界 ", r_mob)
	if r_elite < 0.95 or r_elite > 1.05:
		fails += 1
		print("LEVELTEST FAIL 同级精英气血占比应约 100% ", r_elite)
	# 头目：文档 §1 的「六维 ×1.5」经 §3 公式放大后只到 ~127%，达不到 §11 写的 ≈150%。
	# 这里只卡"明显高于精英"的底线，不按 150% 断言 —— 口径待用户拍板（见 HANDOFF）。
	if r_boss < 1.20:
		fails += 1
		print("LEVELTEST FAIL 同级头目没明显强于精英 ", r_boss)
	print("LEVELTEST 同级气血比：杂兵 %.0f%% · 精英 %.0f%% · 头目 %.0f%%" % [
		r_mob * 100.0, r_elite * 100.0, r_boss * 100.0])

	print("LEVELTEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


func _ai_test() -> void:
	var fails := 0

	# ---------------- A. 数值层（§1） ----------------
	var mob1: Dictionary = ENEMY_DB_SCRIPT.make("bandit")
	if int(mob1.get("hp", 0)) != 150 or int(mob1.get("atk", 0)) != 28 or int(mob1.get("def", 0)) != 12:
		fails += 1
		print("AITEST FAIL 杂兵L1 三值应为 150/28/12，实得 ",
			mob1.get("hp"), "/", mob1.get("atk"), "/", mob1.get("def"))
	if int(mob1.get("mp", 0)) != 40 or int(mob1.get("hit", 0)) != 90 or int(mob1.get("qi_speed", 0)) != 150 \
			or int(mob1.get("move", 0)) != 3 or int(mob1.get("dodge", 0)) != 5 or int(mob1.get("crit", 0)) != 5:
		fails += 1
		print("AITEST FAIL 杂兵固定模板不对 ", mob1.get("mp"), "/", mob1.get("hit"),
			"/", mob1.get("qi_speed"), "/", mob1.get("move"))

	var mob3: Dictionary = ENEMY_DB_SCRIPT.make("bandit", 3)
	if int(mob3.get("hp", 0)) != 190 or int(mob3.get("atk", 0)) != 36 or int(mob3.get("def", 0)) != 16:
		fails += 1
		print("AITEST FAIL 杂兵L3 三值应为 190/36/16，实得 ",
			mob3.get("hp"), "/", mob3.get("atk"), "/", mob3.get("def"))

	# 精英 L1：六维=10 → 逐项对上文档 §3 的参考值（和角色面板同一张表）
	var elite: Dictionary = ENEMY_DB_SCRIPT.make("caobang_thug", 1)
	for key in DERIVED_SCRIPT.REFERENCE:
		if not is_equal_approx(float(elite.get(key, -1.0)), float(DERIVED_SCRIPT.REFERENCE[key])):
			fails += 1
			print("AITEST FAIL 精英L1 的 ", key, " 应为 ", DERIVED_SCRIPT.REFERENCE[key],
				"，实得 ", elite.get(key, -1))
	if int(elite.get("ai", -1)) != 1:
		fails += 1
		print("AITEST FAIL 精英的 AI 档应为 1，实得 ", elite.get("ai"))

	# 头目 L2：六维 =（10+2）×1.5 = 18 → 气血 316 / 攻击 64 / 防御 31
	var boss: Dictionary = ENEMY_DB_SCRIPT.make("caobang_helmsman", 2)
	if int(boss.get("hp", 0)) != 316 or int(boss.get("atk", 0)) != 64 or int(boss.get("def", 0)) != 31:
		fails += 1
		print("AITEST FAIL 头目L2 应为 316/64/31，实得 ",
			boss.get("hp"), "/", boss.get("atk"), "/", boss.get("def"))
	if int(boss.get("ai", -1)) != 2:
		fails += 1
		print("AITEST FAIL 头目的 AI 档应为 2，实得 ", boss.get("ai"))

	# 招式表照抄《招式数值表》§3，一个数都不能改
	var rift: Dictionary = ENEMY_DB_SCRIPT.skill("rift")
	if not is_equal_approx(float(rift.get("mul", 0.0)), 2.8) or int(rift.get("mp", 0)) != 80 \
			or int(rift.get("cd", 0)) != 3 or not bool(rift.get("pierce", false)):
		fails += 1
		print("AITEST FAIL 裂地拳与招式表 §3 不符 ", rift)
	if not is_equal_approx(ENEMY_DB_SCRIPT.burst_of(boss), float(boss.get("atk", 0)) * 2.8):
		fails += 1
		print("AITEST FAIL burst_of 没取到最高倍率")

	var grp: Array = ENEMY_DB_SCRIPT.party(["bandit", "bandit", "不存在的敌人"])
	if grp.size() != 2:
		fails += 1
		print("AITEST FAIL party 生成数量不对 ", grp.size())

	# ---------------- B. 状态（主文档 §9） ----------------
	var st: Array = []
	var r1 := STATUS_SCRIPT.apply(st, "poison", {"status_res": 0.0})
	if not bool(r1.get("ok", false)) or int(r1.get("duration", 0)) != 3:
		fails += 1
		print("AITEST FAIL 中毒时长应为 3 ", r1)
	var team_hp := {"hp_max": 200.0, "hp": 200.0}
	var tk := STATUS_SCRIPT.tick(st, team_hp)
	if not is_equal_approx(float(tk.get("damage", 0.0)), 10.0):
		fails += 1
		print("AITEST FAIL 中毒每行动应扣 5% 上限(=10)，实得 ", tk.get("damage"))
	STATUS_SCRIPT.tick(st, team_hp)
	STATUS_SCRIPT.tick(st, team_hp)
	if not st.is_empty():
		fails += 1
		print("AITEST FAIL 中毒 3 次行动后应消失，还剩 ", st)

	if STATUS_SCRIPT.duration_after_resist(3, 15.0) != 2:
		fails += 1
		print("AITEST FAIL 状态抗性 15% 应把 3 次削到 2 次，实得 ",
			STATUS_SCRIPT.duration_after_resist(3, 15.0))

	# 八风不动：定力 25 免疫眩晕，24 不免疫
	var st_i: Array = []
	var ri := STATUS_SCRIPT.apply(st_i, "stun", {"will": 25.0})
	if bool(ri.get("ok", true)) or not bool(ri.get("immune", false)):
		fails += 1
		print("AITEST FAIL 定力25 应免疫眩晕 ", ri)
	var st_i2: Array = []
	var ri2 := STATUS_SCRIPT.apply(st_i2, "stun", {"will": 24.0})
	if not bool(ri2.get("ok", false)) or int(ri2.get("duration", 0)) != 1:
		fails += 1
		print("AITEST FAIL 定力24 不该免疫眩晕 ", ri2)

	# 流血按施加者攻击 ×0.2
	var st_b: Array = []
	STATUS_SCRIPT.apply(st_b, "bleed", {"src_atk": 40.0})
	var tb := STATUS_SCRIPT.tick(st_b, {"hp_max": 200.0})
	if not is_equal_approx(float(tb.get("damage", 0.0)), 8.0):
		fails += 1
		print("AITEST FAIL 流血应扣 40×0.2=8，实得 ", tb.get("damage"))

	# 内伤 −20% / 破甲 −50% 累乘；减速 −30%
	var st_m: Array = []
	STATUS_SCRIPT.apply(st_m, "internal")
	STATUS_SCRIPT.apply(st_m, "armor_break")
	if not is_equal_approx(STATUS_SCRIPT.stat_mult(st_m, "atk"), 0.8):
		fails += 1
		print("AITEST FAIL 内伤攻击倍率应 0.8，实得 ", STATUS_SCRIPT.stat_mult(st_m, "atk"))
	if not is_equal_approx(STATUS_SCRIPT.stat_mult(st_m, "def"), 0.4):
		fails += 1
		print("AITEST FAIL 内伤+破甲防御倍率应 0.8×0.5=0.4，实得 ", STATUS_SCRIPT.stat_mult(st_m, "def"))
	var st_s: Array = []
	STATUS_SCRIPT.apply(st_s, "slow")
	if not is_equal_approx(STATUS_SCRIPT.stat_mult(st_s, "qi"), 0.7):
		fails += 1
		print("AITEST FAIL 减速集气倍率应 0.7")

	# 恐惧禁技能但不禁普攻；魅惑强制换目标
	var st_f: Array = []
	STATUS_SCRIPT.apply(st_f, "fear")
	if not STATUS_SCRIPT.blocks_skill(st_f, "skill") or STATUS_SCRIPT.blocks_skill(st_f, "basic"):
		fails += 1
		print("AITEST FAIL 恐惧应只禁技能、不禁普攻")
	var st_c: Array = []
	STATUS_SCRIPT.apply(st_c, "charm")
	if not STATUS_SCRIPT.forces_random_target(st_c):
		fails += 1
		print("AITEST FAIL 魅惑应强制随机目标")

	var st_sum: Array = []
	STATUS_SCRIPT.apply(st_sum, "poison")
	STATUS_SCRIPT.apply(st_sum, "armor_break")
	if STATUS_SCRIPT.summary(st_sum) != "中毒3·破甲2":
		fails += 1
		print("AITEST FAIL 状态摘要应为 中毒3·破甲2，实得 ", STATUS_SCRIPT.summary(st_sum))

	# ---------------- C. AI 四档（§3） ----------------
	var grid := {"w": 12, "h": 12, "blocked": []}

	# C1 杂兵：打最近的；一回合能走到就走到位再打（MOVE_THEN_ATTACK 口径）
	var mob_a := _ai_unit("mob_a", 1, 1, {"ai": 0})
	var d1 := ENEMY_AI_SCRIPT.decide({
		"actor": mob_a, "allies": [],
		"enemies": [_ai_unit("far", 5, 1), _ai_unit("near", 1, 3)], "grid": grid,
	})
	if String(d1.get("target", "")) != "near":
		fails += 1
		print("AITEST FAIL 杂兵应打最近的(near)，实选 ", d1.get("target"))
	if String(d1.get("action", "")) != "attack":
		fails += 1
		print("AITEST FAIL 杂兵走到位后应出手，实为 ", d1.get("action"))
	if d1.get("move_to", []) != [1, 2]:
		fails += 1
		print("AITEST FAIL 杂兵应走到 (1,2) 再打，实为 ", d1.get("move_to"))

	# C1b 真够不着（距离 9 > 移动力）：这回合只移动，且往目标方向靠近
	var mob_far := _ai_unit("mob_far", 1, 1, {"ai": 0})
	var d1b := ENEMY_AI_SCRIPT.decide({
		"actor": mob_far, "allies": [], "enemies": [_ai_unit("veryfar", 1, 10)], "grid": grid,
	})
	if String(d1b.get("action", "")) != "move":
		fails += 1
		print("AITEST FAIL 够不着时应只移动，实为 ", d1b.get("action"))
	var m1b: Array = d1b.get("move_to", [])
	if m1b.size() != 2 or int(m1b[1]) <= 1:
		fails += 1
		print("AITEST FAIL 够不着时应往南靠近目标，实为 ", m1b)

	# C2 杂兵：贴身就打，且站在目标背格就是背击（目标面朝 S，杂兵在北）
	var mob_b := _ai_unit("mob_b", 1, 2, {"ai": 0})
	var d2 := ENEMY_AI_SCRIPT.decide({
		"actor": mob_b, "allies": [], "enemies": [_ai_unit("dog", 1, 3)], "grid": grid,
	})
	if String(d2.get("action", "")) != "attack":
		fails += 1
		print("AITEST FAIL 杂兵贴身应普攻，实为 ", d2.get("action"))
	if not (d2.get("move_to", []) as Array).is_empty():
		fails += 1
		print("AITEST FAIL 杂兵能打到就不该移动 ", d2.get("move_to"))
	if not String(d2.get("reason", "")).contains("back"):
		fails += 1
		print("AITEST FAIL 站背格没识别成背击 ", d2.get("reason"))

	# C3 精英：优先残血
	var elite_a := _ai_unit("elite_a", 0, 3, {"ai": 1})
	var d3 := ENEMY_AI_SCRIPT.decide({
		"actor": elite_a, "allies": [],
		"enemies": [
			_ai_unit("strong", 3, 5, {"hp": 100.0, "atk": 60.0}),
			_ai_unit("weak", 3, 3, {"hp": 30.0}),
		], "grid": grid,
	})
	if String(d3.get("target", "")) != "weak":
		fails += 1
		print("AITEST FAIL 精英应优先残血(weak)，实选 ", d3.get("target"))

	# C4 精英：有状态技 → 招呼高威胁主力（哪怕它血更多）
	var elite_b := _ai_unit("elite_b", 3, 0, {"ai": 1, "skills": ["entangle"]})
	var d4 := ENEMY_AI_SCRIPT.decide({
		"actor": elite_b, "allies": [],
		"enemies": [
			_ai_unit("weak2", 4, 5, {"hp": 30.0, "atk": 20.0}),
			_ai_unit("strong2", 3, 4, {"hp": 100.0, "atk": 60.0}),
		], "grid": grid,
	})
	if String(d4.get("target", "")) != "strong2":
		fails += 1
		print("AITEST FAIL 精英有状态技应打主力(strong2)，实选 ", d4.get("target"))
	if String(d4.get("skill", "")) != "entangle":
		fails += 1
		print("AITEST FAIL 精英应放状态技 entangle，实为 ", d4.get("skill"))

	# C5 精英：低血回撤，且回撤后不比原来更近
	var elite_c := _ai_unit("elite_c", 3, 0, {"ai": 1, "hp": 10.0, "hp_max": 100.0})
	var d5 := ENEMY_AI_SCRIPT.decide({
		"actor": elite_c, "allies": [], "enemies": [_ai_unit("hunter", 3, 3)], "grid": grid,
	})
	if String(d5.get("action", "")) != "retreat":
		fails += 1
		print("AITEST FAIL 精英低血应回撤，实为 ", d5.get("action"))
	var mt5: Array = d5.get("move_to", [])
	if mt5.size() == 2:
		var nd := absi(int(mt5[0]) - 3) + absi(int(mt5[1]) - 3)
		if nd < 3:
			fails += 1
			print("AITEST FAIL 回撤反而更近了，落点 ", mt5, " 距离 ", nd)

	# C6 头目：血 <20% 调息保命
	var boss_a := _ai_unit("boss_a", 3, 3, {"ai": 2, "hp": 15.0, "hp_max": 100.0})
	var d6 := ENEMY_AI_SCRIPT.decide({
		"actor": boss_a, "allies": [], "enemies": [_ai_unit("hero", 3, 4)], "grid": grid,
	})
	if String(d6.get("action", "")) != "rest":
		fails += 1
		print("AITEST FAIL 头目血 15% 应调息，实为 ", d6.get("action"))

	# C7 头目：优先破防绝式（裂地拳穿透招架）
	var boss_b := _ai_unit("boss_b", 3, 3, {"ai": 2, "skills": ["crush", "rift"], "mp": 100.0})
	var d7 := ENEMY_AI_SCRIPT.decide({
		"actor": boss_b, "allies": [], "enemies": [_ai_unit("hero2", 3, 4)], "grid": grid,
	})
	if String(d7.get("skill", "")) != "rift":
		fails += 1
		print("AITEST FAIL 头目应优先破防绝式 rift，实为 ", d7.get("skill"))

	# C8 头目集火：focus 广播优先，且 focus_target 挑血最少的
	var a8 := _ai_unit("a8", 4, 4, {"hp": 50.0})
	var b8 := _ai_unit("b8", 5, 5, {"hp": 90.0})
	var boss_c := _ai_unit("boss_c", 3, 3, {"ai": 2})
	var d8 := ENEMY_AI_SCRIPT.decide({
		"actor": boss_c, "allies": [], "enemies": [a8, b8], "focus": "b8", "grid": grid,
	})
	if String(d8.get("target", "")) != "b8":
		fails += 1
		print("AITEST FAIL 头目应跟着 focus(b8) 打，实选 ", d8.get("target"))
	var ft := ENEMY_AI_SCRIPT.focus_target([a8, b8])
	if String(ft.get("id", "")) != "a8":
		fails += 1
		print("AITEST FAIL focus_target 应选血最少的 a8，实为 ", ft.get("id"))

	# C9 妖：优先打断正在调息的目标
	var yao_a := _ai_unit("yao_a", 5, 0, {"ai": 3, "skills": ["entangle"]})
	var d9 := ENEMY_AI_SCRIPT.decide({
		"actor": yao_a, "allies": [],
		"enemies": [
			_ai_unit("fast", 2, 2, {"qi": 900.0}),
			_ai_unit("resting", 5, 5, {"resting": true}),
		], "grid": grid,
	})
	if String(d9.get("target", "")) != "resting":
		fails += 1
		print("AITEST FAIL 妖应打断正在调息的目标，实选 ", d9.get("target"))

	# C9b 杂兵：头目广播集火后，打 focus 指定的目标（哪怕它不是最近的）
	var mob_c := _ai_unit("mob_c", 1, 1, {"ai": 0})
	var d9b := ENEMY_AI_SCRIPT.decide({
		"actor": mob_c, "allies": [],
		"enemies": [_ai_unit("closest", 1, 2), _ai_unit("focused", 6, 6)],
		"focus": "focused", "grid": grid,
	})
	if String(d9b.get("target", "")) != "focused":
		fails += 1
		print("AITEST FAIL 杂兵应跟头目集火(focused)，实选 ", d9b.get("target"))

	# C10 眩晕：跳过行动
	var stunned := _ai_unit("stunned", 1, 1, {"ai": 0, "statuses": [{"id": "stun", "dur": 1}]})
	var d10 := ENEMY_AI_SCRIPT.decide({
		"actor": stunned, "allies": [], "enemies": [_ai_unit("x10", 2, 2)], "grid": grid,
	})
	if String(d10.get("action", "")) != "idle":
		fails += 1
		print("AITEST FAIL 眩晕应跳过行动，实为 ", d10.get("action"))

	# C11 恐惧：只能用普攻（技能被禁）
	var feared := _ai_unit("feared", 3, 3, {"ai": 1, "skills": ["punch"],
		"statuses": [{"id": "fear", "dur": 3}]})
	var d11 := ENEMY_AI_SCRIPT.decide({
		"actor": feared, "allies": [], "enemies": [_ai_unit("hero11", 3, 4)], "grid": grid,
	})
	if String(d11.get("action", "")) != "attack" or String(d11.get("skill", "")) != "":
		fails += 1
		print("AITEST FAIL 恐惧下应只能普攻，实为 ", d11.get("action"), "/", d11.get("skill"))

	# C12 魅惑：按调用方掷的目标打（可以打自己人）
	var charmed := _ai_unit("charmed", 3, 3, {"ai": 0, "statuses": [{"id": "charm", "dur": 2}]})
	var d12 := ENEMY_AI_SCRIPT.decide({
		"actor": charmed, "allies": [_ai_unit("buddy", 3, 2)],
		"enemies": [_ai_unit("hero12", 3, 4)], "charm_target": "buddy", "grid": grid,
	})
	if String(d12.get("target", "")) != "buddy":
		fails += 1
		print("AITEST FAIL 魅惑应打 buddy，实选 ", d12.get("target"))

	# C13 冷却 / 真气不够 → 退回普攻
	var boss_d := _ai_unit("boss_d", 3, 3, {"ai": 2, "skills": ["rift"], "mp": 100.0})
	var d13 := ENEMY_AI_SCRIPT.decide({
		"actor": boss_d, "allies": [], "enemies": [_ai_unit("hero13", 3, 4)],
		"cooldowns": {"rift": 2}, "grid": grid,
	})
	if String(d13.get("skill", "")) != "" or String(d13.get("action", "")) != "attack":
		fails += 1
		print("AITEST FAIL 技能冷却中应退回普攻，实为 ", d13.get("action"), "/", d13.get("skill"))
	var boss_e := _ai_unit("boss_e", 3, 3, {"ai": 2, "skills": ["rift"], "mp": 10.0})
	var d14 := ENEMY_AI_SCRIPT.decide({
		"actor": boss_e, "allies": [], "enemies": [_ai_unit("hero14", 3, 4)], "grid": grid,
	})
	if String(d14.get("skill", "")) != "":
		fails += 1
		print("AITEST FAIL 真气不够不该放 rift，实为 ", d14.get("skill"))

	# C14 走不动（四周被封）也不报错，原地不动
	var boxed := _ai_unit("boxed", 0, 0, {"ai": 0, "move": 1})
	var d15 := ENEMY_AI_SCRIPT.decide({
		"actor": boxed, "allies": [], "enemies": [_ai_unit("out", 5, 5)],
		"grid": {"w": 12, "h": 12, "blocked": ["0,1", "1,0"]},
	})
	if d15.get("move_to", []) != [0, 0]:
		fails += 1
		print("AITEST FAIL 被围住应原地不动，实为 ", d15.get("move_to"))

	# ---------------- D. 转阶段（§4） ----------------
	var keeps := [
		ENEMY_AI_SCRIPT.phase_of(100.0, 100.0) == 1,
		ENEMY_AI_SCRIPT.phase_of(50.0, 100.0) == 1,
		ENEMY_AI_SCRIPT.phase_of(49.0, 100.0) == 2,
		ENEMY_AI_SCRIPT.phase_of(25.0, 100.0) == 2,
		ENEMY_AI_SCRIPT.phase_of(24.0, 100.0) == 3,
	]
	var phase_ok := true
	for k in keeps:
		if not bool(k):
			phase_ok = false
	if not phase_ok:
		fails += 1
		print("AITEST FAIL 转阶段血线不对（应 100~50 一阶段 / 50~25 二阶段 / <25 三阶段）")
	var pc := ENEMY_AI_SCRIPT.phase_change_effect()
	if not bool(pc.get("gets_action", false)) or not bool(pc.get("clear_debuff", false)) \
			or not is_equal_approx(float(pc.get("mp_restore", 0.0)), 0.3):
		fails += 1
		print("AITEST FAIL 转阶段效果应为 多一次行动/清负面/回 30% 真气 ", pc)

	# ---------------- E. 侧背击（主文档 §8） ----------------
	var tgt := {"id": "t", "pos": [5, 5], "facing": "N"}
	if ENEMY_AI_SCRIPT.attack_angle(Vector2i(5, 6), tgt) != "back":
		fails += 1
		print("AITEST FAIL 目标面朝北，站在它南边应是背击")
	if ENEMY_AI_SCRIPT.attack_angle(Vector2i(4, 5), tgt) != "side":
		fails += 1
		print("AITEST FAIL 站在侧面应是侧击")
	if ENEMY_AI_SCRIPT.attack_angle(Vector2i(5, 4), tgt) != "front":
		fails += 1
		print("AITEST FAIL 站在正面应是正面攻击")
	if not is_equal_approx(ENEMY_AI_SCRIPT.angle_mult("back"), 1.3) \
			or not is_equal_approx(ENEMY_AI_SCRIPT.angle_mult("side"), 1.15) \
			or not is_equal_approx(ENEMY_AI_SCRIPT.angle_mult("front"), 1.0):
		fails += 1
		print("AITEST FAIL 侧背击系数应为 背1.3/侧1.15/正1.0")

	print("AITEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


## 遭遇/角色样例打印：不结算，只把"编排长什么样"摆出来。
## `Godot --headless --path . -- --encounter-demo`
func _encounter_demo() -> void:
	print("—— 遭遇编排（按主角 L7 演一遍，跟随型落到 6 级档）——")
	for enc_id in ENEMY_DB_SCRIPT.ENCOUNTERS:
		var enc: Dictionary = ENEMY_DB_SCRIPT.encounter(String(enc_id), 7)
		print("%s（%s）· %d 级 · %d 波 —— %s" % [
			String(enc.get("name", "")), String(enc.get("scale", "")),
			int(enc.get("level", 0)), (enc.get("waves", []) as Array).size(),
			String(enc.get("desc", "")),
		])
		var waves: Array = enc.get("waves", [])
		for i in waves.size():
			var line := ""
			for u in waves[i]:
				var unit: Dictionary = u
				if not line.is_empty():
					line += "、"
				line += "%s L%d %d血/%d攻 %s" % [
					String(unit.get("name", "")), int(unit.get("level", 0)),
					int(unit.get("hp", 0)), int(unit.get("atk", 0)),
					String(ENEMY_DB_SCRIPT.ROLE_NAMES.get(String(unit.get("role", "")), "?")),
				]
			print("   第 %d 波：%s" % [i + 1, line])

	print("—— 现实野怪的 5 级一档跟随（同一只山贼）——")
	var lv_list := [1, 5, 6, 10, 11, 15, 20, 26, 30]
	var nums := ""
	var towns := ""
	for raw in lv_list:
		var lv := int(raw)
		var u: Dictionary = ENEMY_DB_SCRIPT.make_for("bandit", lv)
		nums += "%d级/" % lv
		towns += "L%d %d血  " % [int(u.get("level", 0)), int(u.get("hp", 0))]
	print("   玩家等级：" + nums)
	print("   山贼实际：" + towns)
	print("   （档内不变、跨档才跳；秘境与剧情岗不受此影响）")

	print("—— 角色型单位：同一份六维，入队与敌对共用一个面板 ——")
	var six10 := {
		"strength": 10, "agility": 10, "constitution": 10,
		"wisdom": 10, "fortune": 10, "will": 10,
	}
	for lv in [1, 5, 10]:
		var a: Dictionary = ENEMY_DB_SCRIPT.actor_unit("qingyi", "青衣", int(lv), six10)
		var p: Dictionary = ENEMY_DB_SCRIPT.actor_unit("qingyi", "青衣", int(lv), six10, {}, [], 0.9)
		print("   L%d：入队 %d血/%d攻/%d防 · 敌对（切磋 ×0.9）%d血/%d攻/%d防" % [
			int(lv), int(a["hp"]), int(a["atk"]), int(a["def"]),
			int(p["hp"]), int(p["atk"]), int(p["def"]),
		])
	get_tree().quit(0)


## AI 决策样例打印：不结算伤害，只让四档 AI 的差别看得见。
## `Godot --headless --path . -- --ai-demo`
func _ai_demo() -> void:
	var grid := {"w": 20, "h": 20, "blocked": []}
	var hero := _ai_unit("hero", 5, 6, {"hp": 220.0, "hp_max": 220.0, "atk": 40.0, "qi_speed": 180.0})
	var mate := _ai_unit("companion", 7, 8, {"hp": 80.0, "hp_max": 80.0, "atk": 30.0, "qi_speed": 160.0})
	var party := [hero, mate]
	print("—— 四档 AI 决策样例 ——")
	print("战场：主角 hero(5,6) 血 220 攻 40；同伴 companion(7,8) 血 80 攻 30（更脆但威胁低）")
	var cases := [
		{"label": "AI-0 杂兵   ", "u": _ai_unit("bandit", 5, 2,
			{"ai": 0, "skills": ["punch"], "hp": 150.0, "hp_max": 150.0, "atk": 28.0})},
		{"label": "AI-0 跟集火 ", "u": _ai_unit("bandit_2", 5, 2,
			{"ai": 0, "skills": ["punch"], "hp": 150.0, "hp_max": 150.0, "atk": 28.0}),
			"focus": "companion"},
		{"label": "AI-1 精英   ", "u": _ai_unit("thug", 8, 6,
			{"ai": 1, "skills": ["punch", "entangle", "armor_break_strike"],
			"hp": 200.0, "hp_max": 200.0, "atk": 50.0})},
		{"label": "AI-1 低血   ", "u": _ai_unit("thug_hurt", 8, 6,
			{"ai": 1, "hp": 30.0, "hp_max": 200.0, "atk": 50.0})},
		{"label": "AI-2 头目   ", "u": _ai_unit("helmsman", 5, 9,
			{"ai": 2, "skills": ["crush", "rift", "entangle"],
			"hp": 388.0, "hp_max": 388.0, "atk": 82.0, "mp": 200.0})},
		{"label": "AI-2 快死了 ", "u": _ai_unit("helmsman_2", 5, 9,
			{"ai": 2, "hp": 60.0, "hp_max": 388.0, "atk": 82.0})},
		{"label": "AI-3 妖     ", "u": _ai_unit("yao", 2, 6,
			{"ai": 3, "skills": ["entangle"], "atk": 60.0})},
	]
	for c in cases:
		var u: Dictionary = c["u"]
		var ctx := {"actor": u, "allies": [], "enemies": party, "grid": grid}
		if c.has("focus"):
			ctx["focus"] = String(c["focus"])
		var r := ENEMY_AI_SCRIPT.decide(ctx)
		var skill_txt := ""
		if String(r.get("skill", "")) != "":
			skill_txt = "·" + String(r["skill"])
		print("%s 目标 %-9s｜动作 %s%s｜落点 %s｜%s" % [
			String(c["label"]), String(r.get("target", "")),
			String(r.get("action", "")), skill_txt,
			str(r.get("move_to", [])), String(r.get("reason", "")),
		])
	get_tree().quit(0)


## 自检用的单位构造器：字段齐全、位置可指定，其余走默认值。
func _ai_unit(id: String, x: int, y: int, extra: Dictionary = {}) -> Dictionary:
	var u := {
		"id": id, "pos": [x, y], "hp": 100.0, "hp_max": 100.0, "mp": 100.0,
		"move": 3, "atk": 40.0, "def": 19.0, "qi_speed": 180.0, "qi": 0.0,
		"facing": "S", "skills": [], "statuses": [], "alive": true, "ai": 0,
	}
	u.merge(extra, true)
	return u


## 消耗品「使用」自检：`Godot --headless --path . -- --use-test`
## 覆盖：真效果当场结算 / 满值不浪费 / 提示型不扣件 / 非消耗品拒绝 / 按钮显隐。
func _use_test() -> void:
	var fails := 0

	# 1) 干粮：体力 +40，扣 1 件，提示里带数字
	inventory.clear()
	inventory.add("dry_ration", 2)
	stamina = 10
	var r1: Dictionary = _on_use_item("dry_ration")
	if not bool(r1.get("ok", false)):
		fails += 1
		print("USETEST FAIL 干粮没生效 ", r1)
	if stamina != 50:
		fails += 1
		print("USETEST FAIL 干粮体力不对 ", stamina)
	if inventory.count_of("dry_ration") != 1:
		fails += 1
		print("USETEST FAIL 干粮没扣件 ", inventory.count_of("dry_ration"))
	if not String(r1.get("msg", "")).contains("体力 +40"):
		fails += 1
		print("USETEST FAIL 干粮提示没写回复量 ", r1.get("msg", ""))

	# 2) 体力已满：不生效也不扣件（宁可让玩家留着）
	stamina = _stamina_max()
	var r2: Dictionary = _on_use_item("dry_ration")
	if bool(r2.get("ok", true)) or inventory.count_of("dry_ration") != 1:
		fails += 1
		print("USETEST FAIL 体力满还吃了干粮 ", r2, " 件数=", inventory.count_of("dry_ration"))
	if stamina != _stamina_max():
		fails += 1
		print("USETEST FAIL 体力溢出上限 ", stamina, "/", _stamina_max())

	# 3) 望禾酒：体力 +18、心情 +6 两个效果一起结算
	inventory.clear()
	inventory.add("wine", 1)
	stamina = 50
	mood.value = 60
	var r3: Dictionary = _on_use_item("wine")
	if stamina != 68 or mood.value != 66:
		fails += 1
		print("USETEST FAIL 酒的双效果不对 ", stamina, " / ", mood.value)
	if inventory.count_of("wine") != 0:
		fails += 1
		print("USETEST FAIL 酒没扣件 ", inventory.count_of("wine"))

	# 4) 布钱袋：开出 20~30 文，铜钱进背包
	inventory.clear()
	inventory.add("coin_pouch", 1)
	var coin_before := inventory.count_of("copper_coin")
	_on_use_item("coin_pouch")
	var gained := inventory.count_of("copper_coin") - coin_before
	if gained < 20 or gained > 30:
		fails += 1
		print("USETEST FAIL 钱袋开出的钱不在 20~30 ", gained)
	if inventory.count_of("coin_pouch") != 0:
		fails += 1
		print("USETEST FAIL 钱袋用完没扣件 ", inventory.count_of("coin_pouch"))

	# 5) 金疮药 / 药方：一个要气血、一个没效果，都只提示不扣件
	for tid in ["healing_salve", "prescription", "qi_pill"]:
		inventory.clear()
		inventory.add(String(tid), 1)
		var r: Dictionary = _on_use_item(String(tid))
		if bool(r.get("ok", true)):
			fails += 1
			print("USETEST FAIL 提示型消耗品却生效了 ", tid, " ", r)
		if inventory.count_of(String(tid)) != 1:
			fails += 1
			print("USETEST FAIL 提示型消耗品被扣了件 ", tid)
		if String(r.get("msg", "")).is_empty():
			fails += 1
			print("USETEST FAIL 提示型消耗品没有提示文案 ", tid)

	# 6) 非消耗品：材料/装备不该能被“用掉”
	inventory.clear()
	inventory.add("herb", 1)
	inventory.add("wooden_sword", 1)
	for tid2 in ["herb", "wooden_sword"]:
		var r6: Dictionary = _on_use_item(String(tid2))
		if bool(r6.get("ok", true)):
			fails += 1
			print("USETEST FAIL 非消耗品被用掉了 ", tid2)
		if inventory.count_of(String(tid2)) != 1:
			fails += 1
			print("USETEST FAIL 非消耗品被扣了件 ", tid2)

	# 7) 界面：使用按钮只对消耗品显形，材料/装备整颗藏掉
	if inv_ui == null or inv_ui._d_use == null:
		fails += 1
		print("USETEST FAIL 详情卡没有「使用」按钮")
	else:
		inventory.add("dry_ration", 1)   # 消耗品页得真有东西，才选得出选中项
		inv_ui._on_category("consum")
		inv_ui._select_first_item()
		if not inv_ui._d_use.visible:
			fails += 1
			print("USETEST FAIL 消耗品页没显示使用按钮")
		inv_ui._on_category("material")
		inv_ui._select_first_item()
		if inv_ui._d_use.visible:
			fails += 1
			print("USETEST FAIL 材料页也显示了使用按钮")

	print("USETEST fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)


## 当前对话选项里有没有含这段文字的（自检用）
func _choices_contain(needle: String) -> bool:
	if dialogue == null:
		return false
	for c in dialogue.current_choices():
		if String((c as Dictionary).get("label", "")).contains(needle):
			return true
	return false


func _who_debug() -> void:
	await get_tree().create_timer(0.6).timeout
	var n: Npc = npcs[0]
	print("[who] interact_target=", interact_target, " is_npc=", interact_target is Npc)
	print("[who] npc=", n.name, " cell=", n.cell(), " pos=", n.position, " player=", player.position)
	print("[who] name_label: vis=", n.name_label.visible, " pos=", n.name_label.position, " gpos=", n.name_label.global_position, " text=", n.name_label.text)
	print("[who] prompt: vis=", n.prompt_label.visible, " pos=", n.prompt_label.position, " text=", n.prompt_label.text)
	for m in npcs:
		var sh: Texture2D = load(String(m.data["sheet"]))
		var ht: float = m._measure_head_top(sh)
		print("[who] ", m.data["id"], " head_top(frame)=", ht,
			" 预期头顶y=", (-Npc.FEET_Y + ht) * Npc.SCALE,
			" 名字rect=", Rect2(m.name_label.position, m.name_label.size),
			" 字高min=", m.name_label.get_minimum_size(),
			" 精灵=", Rect2(m.sprite.position, Vector2(64, 64) * Npc.SCALE))
	print("[who] dist=", n.position.distance_to(player.position))
	print("[who] player z=", player.z_index, " pos=", player.position)
	for m in npcs:
		print("[who] npc ", m.data.get("id"), " z=", m.z_index, " pos=", m.position,
			" dy=", m.position.y - player.position.y, " dx=", m.position.x - player.position.x)
	var chen := _npc_by_id("chenpopo")
	if chen != null:
		var c: Vector2i = chen.cell()
		print("[who] chen cell=", c, " blocked=", blocked[c.y][c.x], " walkable=", walkable(c.x, c.y))
		print("[who] 四邻 walkable: N=", walkable(c.x, c.y - 1), " S=", walkable(c.x, c.y + 1),
			" W=", walkable(c.x - 1, c.y), " E=", walkable(c.x + 1, c.y))
		print("[who] path from player ", Vector2i(px, py), " to chen=", _find_path(Vector2i(px, py), c))
		print("[who] player px,py=", px, ",", py, " pos=", player.position, " chenpos=", chen.position)


## 用法: godot --headless --path . -- --codex-test
func _codex_test() -> void:
	var fails := 0
	# 1) 分类表：每个物品都必须有归类，图鉴条数与物品表一致
	for id in ItemDB.ITEMS.keys():
		if not ItemMeta.CATEGORY_OF.has(String(id)):
			fails += 1
			print("CODEXTEST FAIL 物品没分类 ", id)
	var all_ids: Array = ItemMeta.ordered_ids(ItemDB.ITEMS.keys())
	if all_ids.size() != ItemDB.ITEMS.size():
		fails += 1
		print("CODEXTEST FAIL 图鉴条数不对 ", all_ids.size(), " != ", ItemDB.ITEMS.size())
	if codex_ui == null or codex_btn == null:
		fails += 1
		print("CODEXTEST FAIL 图鉴界面或木牌没建出来")
		return

	# 2) 开局背包里的东西自动算"见过"
	for id in ["stone_piece", "herb", "dry_ration", "copper_coin", "old_letter"]:
		if not discovered.has(id):
			fails += 1
			print("CODEXTEST FAIL 初始物品没记进图鉴 ", id)

	# 3) 三条获得路径都经 inventory.add → changed，自动落进图鉴
	inventory.add("wild_veg", 2)                 # 拾取
	if not discovered.has("wild_veg"):
		fails += 1
		print("CODEXTEST FAIL 拾取没记进图鉴")
	inventory.add("copper_coin", 100)
	_do_buy("cloth_shirt")                        # 买货
	if not discovered.has("cloth_shirt"):
		fails += 1
		print("CODEXTEST FAIL 买货没记进图鉴")
	inventory.add("healing_salve", 1)            # 任务奖励走的就是 inventory.add
	if not discovered.has("healing_salve"):
		fails += 1
		print("CODEXTEST FAIL 奖励没记进图鉴")

	# 4) 卖掉不撤销：只增不减
	inventory.remove("wild_veg", 2)
	if not discovered.has("wild_veg"):
		fails += 1
		print("CODEXTEST FAIL 卖掉后图鉴倒退了")

	# 5) 存档带上发现记录
	var sd: Dictionary = _build_save_dict()
	if not sd.has("discovered") or not (sd["discovered"] as Array).has("cloth_shirt"):
		fails += 1
		print("CODEXTEST FAIL 存档没带图鉴发现记录")

	# 6) T 开关、Esc 关闭、开着时滚轮不穿透（C 已经还给"角色界面"，图鉴改用 T）
	if shop_ui != null and shop_ui.is_open():
		shop_ui.close()
	if dialogue != null and dialogue.is_open():
		dialogue.close(false)
	var ck := InputEventKey.new()
	ck.keycode = KEY_T
	ck.pressed = true
	_unhandled_input(ck)
	if not codex_ui.is_open():
		fails += 1
		print("CODEXTEST FAIL 按 T 没打开图鉴")
	var z_before: float = cam.zoom.x
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	_unhandled_input(wheel)
	if not is_equal_approx(cam.zoom.x, z_before):
		fails += 1
		print("CODEXTEST FAIL 图鉴开着滚轮缩放了地图")
	# 图鉴开着时按 B 不该叠出行囊
	ck.keycode = KEY_B
	_unhandled_input(ck)
	if inv_ui != null and inv_ui.is_open():
		fails += 1
		print("CODEXTEST FAIL 图鉴开着还能叠开行囊")
	ck.keycode = KEY_T
	_unhandled_input(ck)
	if codex_ui.is_open():
		fails += 1
		print("CODEXTEST FAIL 再按 T 没关掉图鉴")

	# 6b) C 现在是"角色界面"：打开→落在角色页；物品页按 C→切回角色页；角色页再按 C→关闭
	if inv_ui == null:
		fails += 1
		print("CODEXTEST FAIL 行囊界面没建出来（C 键检查）")
	else:
		ck.keycode = KEY_C
		_unhandled_input(ck)
		if not inv_ui.is_open() or inv_ui._page != "角色":
			fails += 1
			print("CODEXTEST FAIL 按 C 没打开角色页 ", inv_ui.is_open(), " / ", inv_ui._page)
		inv_ui._on_tab_pressed("物品")
		ck.keycode = KEY_C
		_unhandled_input(ck)
		if not inv_ui.is_open() or inv_ui._page != "角色":
			fails += 1
			print("CODEXTEST FAIL 物品页按 C 没切回角色页 ", inv_ui._page)
		ck.keycode = KEY_C
		_unhandled_input(ck)
		if inv_ui.is_open():
			fails += 1
			print("CODEXTEST FAIL 角色页再按 C 没关闭行囊")

	# 7) 未发现的不泄露名字与说明
	discovered.erase("gold_ingot")
	_open_codex()
	codex_ui._cat = "all"
	codex_ui._sel = "gold_ingot"
	codex_ui.refresh()
	if codex_ui._d_name.text != "？？？":
		fails += 1
		print("CODEXTEST FAIL 未收录却显示了名字 ", codex_ui._d_name.text)
	if codex_ui._d_desc.text.contains(ItemDB.display_name("gold_ingot")):
		fails += 1
		print("CODEXTEST FAIL 未收录却泄露了说明")
	var hidden_cell: Control = codex_ui.find_child("Cell_gold_ingot", true, false)
	if hidden_cell == null:
		fails += 1
		print("CODEXTEST FAIL 未收录的物品没有占位格")
	else:
		var has_q := false
		for c in hidden_cell.find_children("*", "Label", true, false):
			if (c as Label).text == "?":
				has_q = true
		if not has_q:
			fails += 1
			print("CODEXTEST FAIL 未收录的格子没显示问号")
	var known_cell: Control = codex_ui.find_child("Cell_stone_piece", true, false)
	if known_cell == null:
		fails += 1
		print("CODEXTEST FAIL 已收录的物品没有格子")
	else:
		var has_tex := not known_cell.find_children("*", "TextureRect", true, false).is_empty()
		if not has_tex:
			fails += 1
			print("CODEXTEST FAIL 已收录的格子没显示图标")

	# 8) 分类筛选生效
	codex_ui._cat = "equip"
	codex_ui.refresh()
	for id in codex_ui.shown_ids():
		if ItemMeta.category_of(String(id)) != "equip":
			fails += 1
			print("CODEXTEST FAIL 装备分类混进别的物品 ", id)
	if codex_ui.shown_ids().is_empty():
		fails += 1
		print("CODEXTEST FAIL 装备分类是空的")
	codex_ui.close()

	# 9) 右侧三块木牌不重叠、不出屏
	var bag_plate: Control = bag_btn.get_child(0).get_child(0)
	var quest_plate: Control = quest_btn.get_child(0).get_child(0)
	var codex_plate: Control = codex_btn.get_child(0).get_child(0)
	if bag_plate.get_global_rect().intersects(quest_plate.get_global_rect()) \
			or quest_plate.get_global_rect().intersects(codex_plate.get_global_rect()):
		fails += 1
		print("CODEXTEST FAIL 右侧木牌重叠")
	if codex_plate.get_global_rect().end.y > 400.0:
		fails += 1
		print("CODEXTEST FAIL 图鉴木牌超出屏幕 ", codex_plate.get_global_rect().end.y)

	print("CODEXTEST fails=", fails)
	get_tree().quit()

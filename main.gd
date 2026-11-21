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
# 只用 0 基的第 7/8/9 行（素材说明里的第 8/9/10 行）= 正面 / 侧面 / 背面的 6 帧行走循环；
# 侧面那一行画的是「朝左」（马尾甩向右、脸与脚尖朝左），向右走才靠 flip_h 镜像。
const PLAYER_SHEET := "res://assets/player_wuxia05.png"
const PLAYER_FRAME := 64                              # 单帧边长（px）
const PLAYER_ROWS := {"down": 7, "left": 8, "up": 9}  # 0 基行号
const PLAYER_FRAMES := 6                              # 每行 6 帧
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
var player_frames := {}       # {"down"/"left"/"up": [AtlasTexture ×6]}，来自 64×64 动作表
var player_facing := "down"   # 当前朝向；等距 8 向只落三套：正面 / 侧面（左右靠 flip）/ 背面
var player_flip := false      # 侧面向右走时要镜像（素材侧面画的是朝左）
var cam: Camera2D
var play_zoom := CAM_ZOOM   # 跟随视角当前缩放（滚轮调整；Tab 全景退出后恢复成这个值）
var overview := false     # false=启动即跟随角色（1:1 原始视角）；Tab 切「整张地图」全景
var show_footprints := false   # 调试：是否画物件的红色占格框（游戏里默认关闭）
var show_blocked := false      # 调试：是否把"不可走"的格子染红（--blocked，排查走不动）
var blocked_src := {}          # {Vector2i: String} 每格是被谁挡住的（地表字符 / 物件名）
var show_grid := true          # 白色等距格线（--nogrid 可临时关掉，用来出对比图）
var hud: Label
var toast: Label                  # 屏幕中上的短提示（切全屏时告诉你"现在几倍"）
var toast_tw: Tween               # 上一条提示的淡出动画，连按时先杀掉再重播
var debug_grid: Node2D            # 常驻网格层（白色瓦片格线，z=-10，被房子/角色遮住）
var footprint_grid: Node2D        # 红色占格框层（调试用，z=1000 盖在最上面）
var inventory: Inventory
var inv_ui                      # inventory_ui 场景实例（CanvasLayer，动态调用）
var interact_target: IsoProp = null   # 当前可交互目标（最近的 interact 物件）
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
	_build_player()
	_load_view_pref()   # 上次是"跟随"还是"整张地图"、缩放多少（存 user://view.cfg）
	_build_camera()
	_build_hud()
	_build_inventory()
	# 截图辅助：--shot-pick 先拾取最近的可交互物再截图（验证消失后红线也消失）
	if "--shot-pick" in OS.get_cmdline_user_args():
		for p in props.duplicate():
			if String(p.data.get("interact", "")) == "pickup":
				_pick_up(p)
				break
	for a in OS.get_cmdline_user_args():
		if a == "--shot" or a.begins_with("--shot="):
			_capture()
	if "--shot-absorb" in OS.get_cmdline_user_args():
		_capture_absorb()
	if "--test" in OS.get_cmdline_user_args():
		_self_test()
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
	for t in GRASS_TILES + STONE_TILES + DIRT_TILES + FIELD_TILES + SAND_TILES + SLAB_TILES + TUFT_TILES:
		src.create_tile(t)
	ts.add_source(src, 0)

	ground_layer = TileMapLayer.new()
	ground_layer.name = "GroundTiles"
	ground_layer.tile_set = ts
	# Godot 等距 tile 的 map 原点在图集中心，偏移半个瓦片使其与 iso_x/iso_y 对齐
	ground_layer.position = Vector2(-HW, -HH)
	ground_layer.z_index = -20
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
		for i in PLAYER_FRAMES:
			var at := AtlasTexture.new()
			at.atlas = sheet
			at.region = Rect2(
				i * PLAYER_FRAME,
				int(PLAYER_ROWS[dir_name]) * PLAYER_FRAME,
				PLAYER_FRAME, PLAYER_FRAME
			)
			arr.append(at)
		player_frames[dir_name] = arr


## 换帧（只改 region，不换节点）
func _set_player_frame(idx: int) -> void:
	var arr: Array = player_frames.get(player_facing, [])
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
	_set_player_frame(0)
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
	hud = Label.new()
	hud.text = "WASD / ↑↓←→ 移动    左键点地寻路    滚轮 / - = 缩放    Tab 整张地图    B 行囊    F 拾取    F11 / Alt+Enter 全屏   ｜ 地图：%s %d×%d" % [map_name, MAPW, MAPH]
	hud.position = Vector2(6, 2)
	hud.add_theme_font_size_override("font_size", 9)
	hud.add_theme_color_override("font_color", Color("f2e6c8"))
	hud.add_theme_color_override("font_outline_color", Color("181a12"))
	hud.add_theme_constant_override("outline_size", 3)
	cl.add_child(hud)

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


# ---------------- 输入与移动 ----------------
## 行囊：数据在 Inventory，界面是独立场景（scenes/ui/inventory_ui.tscn）
##   原型阶段的起始物品，用来验证格子布局、堆叠数字与点击说明
func _build_inventory() -> void:
	inventory = Inventory.new(20)
	inventory.add("stone_piece", 3)
	inventory.add("herb", 2)
	inventory.add("dry_ration", 1)
	inventory.add("copper_coin", 5)
	inventory.add("old_letter", 1)
	inv_ui = INV_UI_SCENE.instantiate()
	inv_ui.inventory = inventory
	add_child(inv_ui)
	# --bag：开局即打开（截图验证界面用）
	if "--bag" in OS.get_cmdline_user_args():
		inv_ui.set_open(true)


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
		if event.keycode == KEY_B:
			if inv_ui != null:
				inv_ui.toggle()
				path.clear()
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
		# F：拾取当前交互目标
		if event.keycode == KEY_F and interact_target != null:
			_pick_up(interact_target)
			get_viewport().set_input_as_handled()
			return
	if inv_ui != null and inv_ui.is_open():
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
		mt += delta / STEP
		if mt >= 1.0:
			mt = 0.0
			moving = false
			px = to_tile.x
			py = to_tile.y
			from_tile = to_tile
			_update_player_pos(0.0)
			_set_player_frame(0)
		else:
			_update_player_pos(mt)
			# 一格走完 = 一轮 6 帧行走循环，脚落地正好对上格子，不会滑步
			_set_player_frame(int(mt * float(PLAYER_FRAMES)))
	else:
		# 行囊打开时冻结移动输入（正在走的那一步会走完，不会卡在半格）
		if inv_ui != null and inv_ui.is_open():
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


## 交互目标：距角色最近、在触发距离内的 interact 物件；切换时更新泛光与提示显隐
func _update_interact() -> void:
	var best: IsoProp = null
	var best_d := 1e9
	for p in props:
		if not p.data.has("interact"):
			continue
		var dist: float = p.position.distance_to(player.position)
		if dist <= INTERACT_RANGE and dist < best_d:
			best_d = dist
			best = p
	if best == interact_target:
		return
	if interact_target != null:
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


## 拾取：物品入背包，物件从场景移除
func _pick_up(p: IsoProp) -> void:
	var item := String(p.data.get("item", ""))
	if item != "":
		inventory.add(item, 1)
	var fw: int = int(p.data.get("fw", 1))
	var fh: int = int(p.data.get("fh", 1))
	var ax: int = int(p.data.get("x", -1))
	var ay: int = int(p.data.get("y", -1))
	if interact_target == p:
		interact_target = null
	props.erase(p)           # 先从列表移除，重算占格时不再计入被拾取的物件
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


## 某格是否应阻挡：地表字符(tr/v) 或任一剩余 block 物件的 footprint 覆盖此格
func _cell_has_blocker(tx: int, ty: int) -> bool:
	if "trv".contains(ROWS[ty].substr(tx, 1)):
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
func _play_absorb(p: IsoProp) -> void:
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
	player.z_index = 1 if front else 0


func _update_player_pos(t: float) -> void:
	var gx := lerpf(float(from_tile.x), float(to_tile.x), t)
	var gy := lerpf(float(from_tile.y), float(to_tile.y), t)
	player.position = Vector2(iso_x(gx, gy), iso_y(gx, gy))


# ---------------- 截图 ----------------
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
	var err := img.save_png("res://render/game.png")
	print("CAPTURE err=", err, " size=", img.get_width(), "x", img.get_height())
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

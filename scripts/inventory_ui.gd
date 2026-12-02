extends CanvasLayer
## 行囊界面（参考武侠 RPG 的四栏布局）：
##   顶部页签（角色 / 物品 / 武学 / …，目前"物品"和"角色"两页做了）
##   · 物品页：左侧角色卡 + 中间分类页签 + 物品格 + 右侧详情
##   · 角色页：六维属性加点 + 人物介绍 + 天赋（文案在 scripts/profile.gd）
##   底部状态条两页共用
##
## 物品数据来自 Inventory；六维来自 Attributes（main 注入）；界面监听两者 changed 刷新。
## 本期角色页只做展示与加点：加一点数字涨、点数减、存档记住，不接任何玩法效果。

## 格子密度：参考武侠 RPG 的行囊，一行六个小图标。
## 38px 格 + 24px 图标（8×8 字符画 ×3，整数倍不糊），6 列总宽 6×40+5×4=260（含每格 1px 边框）。
const SLOT_SIZE := 38.0
const ICON_SIZE := 32.0
const GRID_COLS := 6
## 每格 PanelContainer 的 1px 边框左右各占 1px：38 的内容宽实际变成 40，
## 所以六列真实宽度是 6×40 + 5×4 = 260。滚动区按 248 分配会裁掉最后一列。
const SLOT_OUTER := SLOT_SIZE + 2.0
const GRID_W := GRID_COLS * SLOT_OUTER + (GRID_COLS - 1) * 4
## 内容区固定高度（面板 352 - 上下 margin16 - 页签28 - 底部20 - 两处separation12 = 276，留 4px 余量）。
## 左栏常驻 + 右侧模块都锁这个高，切页时外框纹丝不动。
const PAGE_H := 268.0

const PORTRAIT_SHEET := "res://assets/player_wuxia05.png"
const PORTRAIT_ROW := 7
const PORTRAIT_FRAME := 64
## 角色页立绘：优先用专门的半身像（想换图只要把 PNG 丢进这个路径，不用改代码）；
## 没有就退回对话头像，再没有才退回行走表那一帧。
## 显示尺寸不写死 —— _fit_bust 按卡片实际空间取"能装下的最大整数倍"，
## 非整数倍会让像素大小不均，整数倍才干净。
const BUST_PATH := "res://assets/portraits/hero_bust.png"
const BUST_FALLBACK := "res://assets/portraits/hero.png"
## 「像素小人」版立绘：直接取行走图里的正面站立帧，但**必须裁到不透明像素的包围盒**。
## 整帧 64×64 里人物只占 16×36，周围全是透明边 —— 不裁的话整数倍只能到 2 倍，
## 小人只剩 32px 高，站在 230 高的框里像颗豆子。
## 包围盒是量出来的（tools/_bbox.gd 逐行扫 alpha）：第 7 行第 0 帧 x=25..40 / y=27..62。
const PIXEL_BUST_ROW := 7
const PIXEL_BUST_CROP := Rect2(25, 27, 16, 36)
## 立绘显示高度上限。这个数必须按"内容区逻辑高度"算，不能按屏幕像素估：
##   内容区只有 PAGE_H - 28 = 240 逻辑像素，卡片上下内边距各 4 + 边框 1，
##   所以 240 - 2*(4+1) = 230 是这张卡片能给立绘的极限。
## 2026-11-26：名字从"立绘下面单独一行"改成"压在右上角的便签"，省下来的那一行
## （约 18px 字高 + 3px 间距）全部还给了立绘，208 → 230。
const BUST_MAX_H := 230.0
## 姓名便签挂在方框**外侧的右上方**（用户 2026-11-26 第二次校准：框外右侧、紧靠边框线、
## 不许高出框顶）。这个数 = 纸片与方框线之间的缝，横竖都用它：
##   横向 = 离方框右边框线 2px；纵向 = 顶边在方框上沿往下 2px（不进框、也不出头）。
const NAME_TAG_GAP := 2.0
## 想画得更细，不能靠放大倍数，要靠提高素材分辨率：144×176 的图 1 倍显示就是 144×176，
## 颗粒 1 逻辑像素，比 72×88 的图放大 2 倍细腻一倍。

## 像素小人脚下的「地台」（用户 2026-11-26：小人只有 96 宽、两侧空一大片，
## 看着像站在大厅里，给它加个台子托住）。只在小人模式显示 —— 厚涂立绘是 3:4 竖图，
## 本来就塞满整框，再加台子反而多余。
## 总高 26（用户从四版对比里挑的"5 倍 + 厚台"）：
##   230 = 头顶留白 20 + 小人 180(5倍) + 台子 26 + 图片底那行透明补的 6
## 台子占的高度会反过来限制小人倍率（见 _fit_bust 的 while 循环）：
## 26 → 只剩 204 可用 → 6 倍(216)装不下 → 自动降到 5 倍。改这个数会连带改倍率，别随便动。
## 为什么自绘而不是贴图：项目里没有台子素材，框宽又是运行时算出来的（190），
## 画几个整数像素的矩形比切九宫格省事，也不会引入新的画风。
const STAGE_H := 26.0
## 台面要比"地平线"再高这么多。原因：包围盒最底下那一行是极淡的落地阴影（alpha 很低，
## 但 >0，所以算进了包围盒），肉眼看到的鞋底比图片底边高约 6px。台面不补这段，
## 小人就像浮在台子上方一格（第一版就是这样，截图一眼能看出来）。
const STAGE_LIFT := 6.0
const STAGE_WALL := Color("171a1d")     # 背景板：冷灰，和卡片的暖棕拉开，红衣小人才跳得出来
const STAGE_GROUND := Color("26211a")   # 台前地面（比卡片底色暖一档，像被灯照着）
const STAGE_TOP := Color("847a66")      # 台面（受光）
const STAGE_FACE := Color("564d3f")     # 台身正面（背光）
const STAGE_EDGE := Color("2f2921")     # 台底一道暗边，让台子"落"在地上而不是浮着

## 装备栏槽位定义（14 格，左 7 右 7，两列等高）。
## slot 对应 Equipment.SLOT_IDS；穿上的物品从背包移进该槽，点槽卸下退回背包。
## 配饰两格（acc1/acc2）以前叫「戒指」×2：项目从没有戒指类道具，两格永远空。
## 改成配饰后口径宽得多（挂件、玉佩、香囊、腰坠都算），以后加配饰道具只需在
## equipment.gd 的 ITEM_SLOT 里补一行指向 acc1/acc2，界面这边不用改。
## 秘宝放右列末尾，唯一可穿的是「古铜镜」——护身法器，不另造新道具。
## 槽位语义以 equipment.gd 的 ITEM_SLOT 为准（这里每行的 items 只是给人看的备忘）：
##   内甲 = 穿在衣服里面的内衬（项目暂时没有这类道具，所以空着）；
##   外甲 = 外面的衣服/披挂（粗布上衣、蓑衣）；
##   副手 = 随手拿的照明杂件（火折子、马灯），匕首归武器。
## 角色立绘不随装备变化（沿用约定：不做纸娃娃），变的只是槽位图标和被动效果。
const EQUIP_SLOTS_LEFT := [
	{"label": "头冠", "slot": "head", "items": ["bamboo_hat"]},
	{"label": "项链", "slot": "necklace", "items": ["jade", "jade_pendant"]},
	{"label": "内甲", "slot": "inner", "items": []},
	{"label": "外甲", "slot": "outer", "items": ["cloth_shirt", "straw_cape"]},
	# 腰间配饰：目前没有真正的腰饰（布钱袋/铜钱串是消耗品，2026-11-27 已从槽位表摘掉）
	{"label": "腰间配饰", "slot": "waist", "items": []},
	{"label": "裤子", "slot": "pants", "items": ["cloth_pants"]},
	{"label": "鞋子", "slot": "shoes", "items": ["straw_shoes"]},
]
const EQUIP_SLOTS_RIGHT := [
	{"label": "武器", "slot": "weapon", "items": ["wooden_sword", "woodcutter_knife", "oil_paper_umbrella", "folding_fan", "dagger"]},
	{"label": "副手", "slot": "offhand", "items": ["firestarter", "oil_lamp"]},
	{"label": "护手", "slot": "gloves", "items": ["cloth_gloves", "wooden_gloves"]},
	{"label": "配饰", "slot": "acc1", "items": []},
	{"label": "配饰", "slot": "acc2", "items": []},
	{"label": "背包", "slot": "bag", "items": ["basket", "bamboo_basket", "pouch_space"]},
	{"label": "秘宝", "slot": "relic", "items": ["bronze_mirror"]},
]

## 用户 2026-11-27 定：地图/材料/其他不写属性，详情卡整块属性区不显示，介绍直接顶上来。
const NO_STAT_CATEGORIES := ["map", "material", "other"]

const ITEM_STATS := preload("res://scripts/item_stats.gd")
const ATTRIBUTES_SCRIPT := preload("res://scripts/attributes.gd")
## 二级属性：按战斗数值文档 §3 从六维派生，角色页第二屏展示。
const DERIVED_SCRIPT := preload("res://scripts/derived_stats.gd")
## 兵器熟练度：8 类 0~100，和二级属性并进同一张表（用户 2026-11-27 定）。
const MASTERY_SCRIPT := preload("res://scripts/weapon_mastery.gd")
## 武学：已习得四门 + 技能槽装配状态，由 main 注入（和六维/装备同一套路）。
const MARTIAL_SCRIPT := preload("res://scripts/martial.gd")
const WUDAO_SCRIPT := preload("res://scripts/wudao.gd")
## 生活技能（能力页）：9 项展示 + 技能点升级，数据由 main 注入（和六维/武道同一套路）。
const LIFE_SKILLS_SCRIPT := preload("res://scripts/life_skills.gd")
## 风派行迹节点树：自绘底图 + 前置连线 + 可点节点，数据仍走 wudao.gd。
const WUDAO_TREE_SCRIPT := preload("res://scripts/wudao_tree.gd")
## 角色页右栏的文案（来处/年岁/性格/小传/天赋）都在这里，改字只动那一个文件。
const PROFILE_SCRIPT := preload("res://scripts/profile.gd")
## 关系页（人物好感）：独立控件，数据由 main 注入 relationship（好感度全局唯一）。
const RELATION_UI_SCRIPT := preload("res://scripts/relation_ui.gd")
## 江湖事页（任务/见闻/线索）：独立控件，数据由 main 注入 journal.gd。
const JOURNAL_UI_SCRIPT := preload("res://scripts/journal_ui.gd")

const BG := Color("171512", 0.98)
const INNER := Color("201d18")
const SLOT_BG := Color("14130f")
const SLOT_BORDER := Color("4b4438")
## 穿着凡品装备时槽位的边框：比空槽的暗棕亮一档，又不抢品质色。
## 凡品不单独染色（和物品页、商店同一条规则：凡品保持默认边），
## 但空槽要能一眼区分，否则光看边框会以为「这格还空着」。
const WORN_PLAIN_BORDER := Color("8a7f68")
const SEL_BORDER := Color("d8bb78")
const GOLD := Color("d8bb78")
const TEXT := Color("ece2c8")
const DIM := Color("9a9280")

## 六个大分类：装备 / 秘籍 / 消耗品 / 材料 / 地图 / 其他。
## 「任务」已降级成「其他」下面的小分类，不再单独占页签；
## 副手（火折子 / 马灯）2026-11-26 从「其他→特殊」提到「装备」下面单独成一类。
## 分类表挪到 ItemMeta，和图鉴共用一份，免得两边加物品时漏改一边。
const CATEGORIES := ItemMeta.CATEGORIES
const CATEGORY_OF := ItemMeta.CATEGORY_OF
const CATEGORY_COLOR := ItemMeta.CATEGORY_COLOR

## 旧操作反馈的转发代理：底栏现在常驻五项数值，不能再被「「角色」页」之类的文字覆盖。
## 保留 `_status.text = "..."` 的旧写法不改（十几处），由这个代理把文字转给地图 toast。
class StatusProxy extends RefCounted:
	var target: Object
	var text: String:
		get:
			return ""
		set(value):
			if target != null and not String(value).is_empty() and target.has_method("_forward_feedback"):
				target.call("_forward_feedback", String(value))


var inventory: Inventory      # 由 main 在 add_child 之前注入（RefCounted 无法 export）
var attributes: RefCounted    # 六维属性，由 main 注入；不注入则自建一份（自检/独立预览）
var level: RefCounted         # 等级/经验，由 main 注入；不注入则自建 L1（只读，不改它）
var derived: RefCounted       # 二级属性，由 attributes 派生（20 项，只按六维公式算）
var mastery                   # 兵器熟练度（8 类），由 main 注入；不注入则自建一份
var _derived_rows: Array = [] # 二级属性表每行：{"id","value","source"}（derived 或 mastery）
var martial                   # 武学 + 装配状态，由 main 注入；不注入则自建一份
var wudao                     # 武道路线选择（风山火林雷阴六选一），由 main 注入；不注入则自建一份
var life_skills               # 生活技能 9 项 + 技能点，由 main 注入；不注入则自建一份
var relationship              # 人物好感度（好感全局唯一），由 main 注入；不注入则自建一份

## 关系页控件
var _relation_page: Control    # 关系页：独立控件，树/人物列表/详情三栏都在里面
var _relation_gift_callback: Callable   # main 注入：送礼（扣物品+加好感+存档）
var _relation_talk_callback: Callable   # main 注入：交谈/切磋/邀请

## 江湖事页：任务/见闻/线索，数据由 main 注入 journal.gd。
var journal                            # 江湖事数据层（发现 + 追踪上限 3）
var _journal_page: Control
var _journal_open_relation_callback: Callable  # main 注入：详情关联人物点击 → 跳关系页
var _journal_name_callback: Callable           # main 注入：npc id → 人名

## 能力页控件
var _ability_page: Control
var _ability_points: Label     # 顶栏「可分配 N 点」
var _ability_cards: Array = []  # 每格：{"id","card","name","state","desc","up"}
var _ability_sel := ""         # 最后操作的技能 id（截图参数 / 状态栏用）

var _open := false
var _page := "物品"           # 当前页签："角色" / "物品"，其余点了只给提示
var _selected := -1
## 选中格里的物品 id。背包自动整理会把物品往前挪，光记下标会让"选中的"跳到别的物品上，
## 所以另存一份 id，刷新前按 id 把下标找回来（见 _resync_selected）。
var _selected_id := ""
var _cat := "equip"
## 大分类下面的小分类（"全部" + ItemMeta.SUBGROUPS）。切大分类时自动回到"全部"，
## 否则从「装备·武器」切到「消耗品」会继续按"武器"过滤，格子一片空，像坏了。
var _sub := "all"
var _sub_bar: HBoxContainer
var _sub_buttons: Array = []
var _slots: Array = []          # 每格：{"panel": PanelContainer, "icon": TextureRect, "count": Label}
var _cat_buttons: Array = []
var _status: StatusProxy        # 旧反馈的转发代理（写 text 即转地图 toast，不占底栏）
var _status_labels: Array = []  # 底栏五段 Label：铜钱/心情/体力/声望/灵石，常驻
var _age_label: Label           # 角色页「年岁」，由 main 的 age_provider 按天数动态注入
var status_provider: Callable   # main 注入：返回五段 [{text, color}]
var toast_callback: Callable    # main 注入：地图上的短提示
var age_provider: Callable      # main 注入：当前年龄

var _d_name: Label
var _d_quality: Label           # 名字行右侧的品质签（带品质色）
var _d_meta: Label              # 名字下面那行小字：只写分类
var _d_stats: VBoxContainer     # 「主要属性」条目区（读 item_stats 显示装备/消耗品数值）
var _d_stat_title: Label        # 「主要属性」标题：地图/材料/其他整块隐藏
var _d_stat_divider: ColorRect  # 属性区与介绍之间的细线：跟着标题一起隐藏
var _d_desc: Label
var _d_learn: Button            # 详情卡底部「学习武功」（只对秘籍显形，用户 2026-11-28 要求）
var _d_use: Button              # 详情卡底部「使用」（只对消耗品显形，用户 2026-12-01 要求）
var _use_callback: Callable     # main 注入：使用消耗品（结算 + 扣件 + 存档都在 main）

# 武学页控件（参考图：中间两列武功格 + 右侧竖条圆形槽）
var _selected_martial := ""     # 当前选中的已习得武学 id（用于装配）
var _m_rows: Array = []         # 武功格：{"id","panel","name","level","up","forget","icon"}
var _m_grid_ids: Array = []     # 当前网格里实际建过格的武学 id（顺序敏感，用于判断要不要重建）
var _m_grid: GridContainer      # 武功格网格（构建时直接存引用：构建阶段页面还没入树，find_child 找不到）
var _m_exp_label: Label         # 右上"江湖历练：N"
var _m_slot_cells: Array = []   # 6 个圆槽：{"slot","button","name","icon","ring"}
var _m_hint: Label              # 底部状态/提示行（页内，替代原详情文本）

## 悬停介绍（武学格 + 行囊装备格共用同一块弹窗）：自绘 tooltip，复用行囊详情卡的深底/金边/米色字。
## 引擎默认 tooltip 是半透明黑气泡 + 大白字，和整个行囊画风不搭（用户 2026-11-27 指出）。
## 必须挂在 root（MainPanel 外层）：module.clip_contents=true 会把弹窗裁掉。
var _tip_panel: Panel           # 用普通 Panel 而不是 PanelContainer：后者每帧自动布局，会把弹窗拉成离谱高度
var _tip_label: Label
var _tip_token := 0             # 鼠标快速划过多格时，旧的延迟显示不得覆盖新的

# 角色页控件
var _item_page: Control
var _char_page: Control
var _martial_page: Control
var _wudao_page: Control        # 武道页：整块六扇竖门，点门=选路线
var _wudao_buttons: Array = []  # 六扇门：{"id":..,"button":Button,"status":Label}
var _wudao_gates: Control       # 六扇门那一行：未选路线/进页默认态时显示
var _wudao_tree: Control        # 选中路线后显示的行迹节点树
var _wudao_gates_first := true  # 用户 11-30：进武道页默认先看六门，点门才进树（不改 wudao.path）
var _char_stats: Control        # 角色页内的"属性/履历"子视图
var _char_equip: Control        # 角色页内的"装备栏"子视图
var _char_tab_buttons: Array = []  # 模块顶部常驻分类栏：{"id":..,"button":Button}
var _equip_cells: Array = []    # 每格：{"label","slot","items","panel","icon","item"}
var _wear_grid: GridContainer    # 行囊装备列表（点格穿上）
var equipment                   # 装备状态，由 main 注入（RefCounted）
signal wear_requested(action: String, id_or_slot: String)  # "equip"/"unequip" → main 统一结算
## 穿戴/卸下确认层：点装备槽或行囊装备格先问一句，确认后才真正改状态（防误触）。
var _confirm_root: Control
var _confirm_title: Label
var _confirm_text: Label
var _confirm_yes: Button
var _confirm_action := ""        # "equip" / "unequip"，空串表示当前没有待确认的操作
var _confirm_target := ""        # equip 时是物品 id，unequip 时是槽位 id
var _attr_rows: Array = []      # 每维：{"id":.., "value":Label, "add":Button}（来自雷达图标签）
var _stat_radar: Control       # 六维雷达图，加点后要重绘多边形
var _points_label: Label
var _level_label: Label        # 角色页「Lv.X · 经验 A / B」，升级/读档后刷新
var _tab_buttons: Array = []    # 顶部页签按钮，切页时同步高亮


func _ready() -> void:
	visible = false
	if inventory == null:
		inventory = Inventory.new()
	if not inventory.changed.is_connected(_refresh):
		inventory.changed.connect(_refresh)
	if attributes == null:
		attributes = ATTRIBUTES_SCRIPT.new()
	if not attributes.changed.is_connected(_refresh):
		attributes.changed.connect(_refresh)
	if derived == null:
		derived = DERIVED_SCRIPT.new()
	derived.setup(attributes)   # 六维变化 → _refresh → _refresh_derived 重算
	if level == null:
		level = preload("res://scripts/level.gd").new()
	if not level.changed.is_connected(_refresh):
		level.changed.connect(_refresh)
	# 等级自动成长并进二级属性：气血/真气/攻/防 每级各 +30/+6/+5/+3，升级 → changed → 重算
	derived.setup_level(level)
	if mastery == null:
		mastery = MASTERY_SCRIPT.new()
	if not mastery.changed.is_connected(_refresh):
		mastery.changed.connect(_refresh)
	if equipment == null:
		equipment = preload("res://scripts/equipment.gd").new()
	if not equipment.changed.is_connected(_refresh):
		equipment.changed.connect(_refresh)
	# 装备加成并进二级属性总和：derived 直接读装备槽，穿脱 → changed → _refresh → _refresh_derived
	derived.setup_equipment(equipment)
	if martial == null:
		martial = MARTIAL_SCRIPT.new()
	if not martial.changed.is_connected(_refresh):
		martial.changed.connect(_refresh)
	# 武学被动并进二级属性总和：derived 只读 martial.learned，学/遗忘 → changed → _refresh → _refresh_derived
	derived.setup_martial(martial)
	if wudao == null:
		wudao = WUDAO_SCRIPT.new()
	if not wudao.changed.is_connected(_refresh_wudao):
		wudao.changed.connect(_refresh_wudao)
	# 武道节点加成也要并进二级属性：加点 → changed → _refresh → _refresh_derived
	if not wudao.changed.is_connected(_refresh):
		wudao.changed.connect(_refresh)
	derived.setup_wudao(wudao)
	if life_skills == null:
		life_skills = LIFE_SKILLS_SCRIPT.new()
	if not life_skills.changed.is_connected(_refresh):
		life_skills.changed.connect(_refresh)
	_build_ui()
	_refresh()


func is_open() -> bool:
	return _open


func set_open(v: bool) -> void:
	_open = v
	visible = v
	# 关面板时把确认层、悬停介绍卡（武学/行囊装备共用）一起收掉，否则下次打开还挂着上次的内容。
	close_wear_confirm()
	_hide_tip()
	if v:
		# 用户 11-30：点开物品页默认就有第一个物品的介绍，不是空态。
		if _page == "物品":
			_select_first_item()
		# 武道页同理：每次打开都先回六门，点门才进路线树（进度不动）。
		if _page == "武道":
			_wudao_gates_first = true
			_refresh_wudao()
		_refresh()


func toggle() -> void:
	set_open(not _open)


# ---------------- 界面搭建 ----------------
func _build_ui() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.04, 0.05, 0.68)
	root.add_child(shade)

	# 面板几乎铺满视口（旧的 610×352 居中浪费大量空间、四周露出游戏场景）。
	# 直接挂 root 用 anchors 铺满，留 6px 窄边当"视口边框"；内部高度不再锁死，
	# 由 body/stack 的 EXPAND_FILL 吃满剩余空间 —— 视口变大时内容区同步变大。
	var panel := PanelContainer.new()
	panel.name = "MainPanel"
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 6
	panel.offset_top = 6
	panel.offset_right = -6
	panel.offset_bottom = -6
	panel.add_theme_stylebox_override("panel", _box(BG, GOLD, 2, 4))
	root.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_right", 9)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)

	col.add_child(_build_top_tabs())

	# 参考图结构：左侧六格侠客栏常驻不动，右侧一整块固定大小的模块承载各页内容。
	# 切页只切右侧模块里的 visible，外框与左栏都不动 —— 用户明确要求"框大小不变"。
	var body := HBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 8)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.custom_minimum_size = Vector2(0, PAGE_H)   # 锁死内容区高度，内容再多也不撑大外框
	col.add_child(body)

	body.add_child(_build_party_column())           # 常驻左栏：当前侠客 + 5 个空位

	var module := PanelContainer.new()             # 右侧统一模块底板，两页共用同一块
	module.name = "Module"
	module.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	module.clip_contents = true                    # 兜底：任何内容都不许画到模块框外
	module.add_theme_stylebox_override("panel", _box(INNER, Color("4b4438"), 1, 3))
	body.add_child(module)
	var mm := MarginContainer.new()
	mm.add_theme_constant_override("margin_left", 6)
	mm.add_theme_constant_override("margin_right", 6)
	mm.add_theme_constant_override("margin_top", 2)
	mm.add_theme_constant_override("margin_bottom", 2)
	module.add_child(mm)
	# 关键：用普通 Control 而不是 Container。Container 会按"当前可见子页"的 minimum
	# 重算自身尺寸，两页内容 minimum 不同时切页就会缩小/放大。普通 Control 不聚合子级
	# 尺寸，配下面两页 FULL_RECT 铺满，切页时区域恒定 = 用户要的"统一按角色页大小"。
	var stack := Control.new()
	stack.name = "PageStack"
	stack.custom_minimum_size = Vector2(0, PAGE_H)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mm.add_child(stack)

	_item_page = _build_item_page()                # 物品页：分类格 + 详情（角色卡已移到常驻左栏）
	_item_page.name = "ItemPage"
	_item_page.set_anchors_preset(Control.PRESET_FULL_RECT)   # 铺满 stack，尺寸与角色页完全一致
	stack.add_child(_item_page)

	_char_page = _build_char_page()                # 角色页：六维加点 + 履历（身份已移到常驻左栏）
	_char_page.name = "CharPage"
	_char_page.set_anchors_preset(Control.PRESET_FULL_RECT)   # 铺满 stack，尺寸与物品页完全一致
	_char_page.visible = false
	stack.add_child(_char_page)

	_martial_page = _build_martial_page()          # 武学页：已习得四门 + 技能槽装配
	_martial_page.name = "MartialPage"
	_martial_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_martial_page.visible = false
	stack.add_child(_martial_page)

	_wudao_page = _build_wudao_page()              # 武道页：六格选路线 + 路线图占位
	_wudao_page.name = "WudaoPage"
	_wudao_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_wudao_page.visible = false
	stack.add_child(_wudao_page)

	_ability_page = _build_ability_page()          # 能力页：9 行生活技能 + 右详情
	_ability_page.name = "AbilityPage"
	_ability_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ability_page.visible = false
	stack.add_child(_ability_page)

	_relation_page = RELATION_UI_SCRIPT.new()      # 关系页：树/人物列表/详情三栏
	_relation_page.name = "RelationPage"
	_relation_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_relation_page.visible = false
	stack.add_child(_relation_page)
	# 数据由 main 在 add_child 前注入到本控件；此处转交给关系页（还没注入就用自建的一份，
	# 后面 refresh 会再同步一次）。同时把送礼/交谈请求转发给 main/tost。
	_relation_page.setup(relationship, inventory, toast_callback)
	_relation_page.gift_requested.connect(_on_relation_gift)
	_relation_page.talk_requested.connect(_on_relation_talk)

	_journal_page = JOURNAL_UI_SCRIPT.new()          # 江湖事页：任务/见闻/线索
	_journal_page.name = "JournalPage"
	_journal_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_journal_page.visible = false
	_journal_page.journal = journal                  # _ready 里就能拿到正确数据源
	stack.add_child(_journal_page)
	_journal_page.setup(journal, toast_callback, _on_journal_open_relation, _journal_npc_name)

	col.add_child(_build_bottom())
	# 确认层挂 root 最上层：盖住整个行囊面板、居中弹卡片，切页/切分类都不会把它挤走。
	_confirm_root = _build_wear_confirm()
	root.add_child(_confirm_root)
	_build_custom_tip(root)   # 悬停介绍卡（武学格 / 行囊装备格共用）：和行囊同画风，挂 root 最上层
	_apply_page_visibility()


func _build_top_tabs() -> Control:
	var bar := HBoxContainer.new()
	bar.custom_minimum_size = Vector2(0, 28)
	bar.add_theme_constant_override("separation", 4)
	var names := ["角色", "物品", "武学", "武道", "能力", "关系", "记事"]
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.custom_minimum_size = Vector2(62, 26)
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_stylebox_override("normal", _box(Color("24211b"), Color("4b4438"), 1, 3))
		b.add_theme_stylebox_override("hover", _box(Color("4a4030"), Color("9d8a61"), 1, 3))
		b.add_theme_stylebox_override("pressed", _box(Color("594933"), GOLD, 1, 3))
		b.add_theme_color_override("font_color", DIM)
		b.add_theme_color_override("font_hover_color", TEXT)
		# 七个页签都能点：角色/物品切页，其余给"还没做"提示。
		# 旧版把当前页 disabled 会被误认为按钮坏了 —— 现在统一可点、只变高亮。
		b.pressed.connect(_on_tab_pressed.bind(names[i]))
		bar.add_child(b)
		_tab_buttons.append({"id": names[i], "button": b})
	return bar


# ---------------- 物品页 ----------------
## 物品页：顶部分类行横跨整块模块，下面一行放物品格 + 物品介绍。
## 这样八个 42px 原尺寸按钮放得下，详情卡也从分类行下面开始，不再和按钮并排。
func _build_item_page() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 4)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# 两页统一最小尺寸：切页时右模块/外框不会被内容撑成不同高度 —— 用户核心诉求。
	page.custom_minimum_size = Vector2(0, PAGE_H)

	var cat_bar := _build_category_bar()
	cat_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(cat_bar)

	# 小分类行常驻：哪怕是某个小类暂时没货，也留一行「全部」，
	# 否则切分类时上面多一行、下面少一行，格子区会上下跳。
	var sub_bar := _build_sub_bar()
	sub_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(sub_bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(_build_center())
	row.add_child(_build_detail())
	page.add_child(row)
	return page


# ---------------- 角色页 ----------------
## 角色页是普通 Control（和 PageStack 同套路）：顶部一条**常驻**分类栏（属性 / 装备栏），
## 下方一个内容区叠两个 FULL_RECT 子视图。切子视图只改 content 里那层的 visible，
## 顶部栏始终在、外框尺寸恒定 —— 和用户要的"模块顶部就是属性和装备栏"一致。
func _build_char_page() -> Control:
	var page := Control.new()
	page.custom_minimum_size = Vector2(0, PAGE_H)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL

	# 顶部常驻分类栏：和物品页分类同款按钮，两个模块共用一条
	var tabs := HBoxContainer.new()
	tabs.name = "CharModuleTabs"
	tabs.add_theme_constant_override("separation", 3)
	tabs.set_anchors_preset(Control.PRESET_TOP_WIDE)
	tabs.offset_top = 0
	tabs.offset_bottom = 24
	var attr_tab := _char_tab_button("属性", true)
	attr_tab.name = "CharTabAttr"
	attr_tab.pressed.connect(_on_char_tab.bind("属性"))
	tabs.add_child(attr_tab)
	var equip_tab := _char_tab_button("装备栏", false)
	equip_tab.name = "EquipOpen"
	equip_tab.pressed.connect(_on_char_tab.bind("装备栏"))
	tabs.add_child(equip_tab)
	_char_tab_buttons = [{"id": "属性", "button": attr_tab}, {"id": "装备栏", "button": equip_tab}]
	page.add_child(tabs)

	var rule := ColorRect.new()
	rule.color = Color("4b4438")
	rule.set_anchors_preset(Control.PRESET_TOP_WIDE)
	rule.offset_top = 25
	rule.offset_bottom = 26
	page.add_child(rule)

	# 内容区：躲开顶部栏（上边距 28），两个子视图在它里面铺满、只切 visible
	var content := Control.new()
	content.name = "CharModuleContent"
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.offset_top = 28
	page.add_child(content)

	_char_stats = _build_char_stats()
	_char_stats.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.add_child(_char_stats)

	_char_equip = _build_char_equip()
	_char_equip.set_anchors_preset(Control.PRESET_FULL_RECT)
	_char_equip.visible = false
	content.add_child(_char_equip)
	return page


# ---------------- 武学页 ----------------
## 武学页（按用户给的参考图重排，2026-11-27）：
##   中间左侧 = 已学习武功（两列格子，每格：空圆图标 + 名字/第几重 + ＋升级 + 遗忘 + 内/外标记）；
##   中间下方 = 已领悟绝招（本期空区，留标题+分隔线）；
##   右侧竖条 = 6 个圆形大槽（技能×3 / 绝招×1 / 公共×2）；
##   右上 = 江湖历练点数。
## 外框仍是普通 Control 锁 PAGE_H，切页不改模块尺寸。
const CIRCLE_SCRIPT := preload("res://scripts/circle_icon.gd")

# ---------------- 武道页 ----------------
## 整块内容区 = 六扇并排的竖长门（风/山/火/林/雷/阴），点门 = 进入对应路线。
## 门上写流派名 + 定位小字 + 状态；选中门高亮。路线图另做（用户还要找排列图），
## 本期只定"选哪条"，顶部一行提示 + 门内状态都留了占位，以后直接替换即可。
func _build_wudao_page() -> Control:
	var page := VBoxContainer.new()
	page.custom_minimum_size = Vector2(0, PAGE_H)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 5)

	# 六门页不再要标题行和提示行：两块都删掉，让六道门直接顶到内容区上边框。
	# （领悟点与「重修」早就在节点树的属性说明框内，页级不需要额外顶部空间。）
	# 六扇竖门：一字排开、均分整块宽度；每扇门本身是 Button，点击走真实信号。
	var row := HBoxContainer.new()
	row.name = "WudaoGates"
	row.add_theme_constant_override("separation", 7)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(row)
	_wudao_gates = row

	for id in WUDAO_SCRIPT.PATHS:
		var gate := Button.new()
		gate.name = "Wudao_%s" % id
		gate.custom_minimum_size = Vector2(0, 210)
		gate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gate.size_flags_vertical = Control.SIZE_EXPAND_FILL
		gate.clip_text = false
		# 四态样式统一在 _refresh_wudao 里按选中状态刷，避免 disabled 之类回落默认主题
		gate.pressed.connect(_on_wudao_select.bind(id))

		# 门内竖排内容用 Control 子节点手摆（Button 不是 Container，要设 anchors）
		# 门内内容用 MarginContainer 包一层，四周留白：顶对齐 + 内容压紧，
		# 避免门变矮时底部状态文字被挤出可视区（居中布局+大字号是上一版被裁的根因）。
		var margin := MarginContainer.new()
		margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 4)
		margin.add_theme_constant_override("margin_right", 4)
		margin.add_theme_constant_override("margin_top", 12)
		margin.add_theme_constant_override("margin_bottom", 14)
		gate.add_child(margin)

		var inner := VBoxContainer.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_theme_constant_override("separation", 4)
		inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
		margin.add_child(inner)

		var name_lbl := _label(id, 26, GOLD)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		inner.add_child(name_lbl)

		var line := _label("━━━━", 9, Color("4b4438"))
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		inner.add_child(line)

		# 手工换行：避免长描述把门撑宽、把第六扇挤出面板（Label 最小宽度按未换行文本算）
		var style_text: String = String(wudao.style_of(id)).replace(" / ", "\n").replace(" · ", "\n")
		var desc := _label(style_text, 10, DIM)
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.add_child(desc)

		# 顶部弹簧：把状态文字压到门底、但被 margin_bottom 兜住，不会被裁
		var spring := Control.new()
		spring.custom_minimum_size = Vector2(0, 0)
		spring.size_flags_vertical = Control.SIZE_EXPAND_FILL
		spring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(spring)

		var status := _label("", 10, GOLD)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner.add_child(status)

		row.add_child(gate)
		_wudao_buttons.append({"id": id, "button": gate, "status": status})

	# 节点树：选中路线后铺满整块内容区；未选时隐藏，六门照旧显示。
	_wudao_tree = WUDAO_TREE_SCRIPT.new()
	_wudao_tree.name = "WudaoTree"
	_wudao_tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wudao_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wudao_tree.setup(wudao)
	_wudao_tree.node_pressed.connect(_on_wudao_node_pressed)
	_wudao_tree.allocate_pressed.connect(_on_wudao_allocate)
	_wudao_tree.respec_pressed.connect(_on_wudao_respec)
	page.add_child(_wudao_tree)

	_refresh_wudao()
	return page


func _refresh_wudao() -> void:
	if _wudao_page == null or wudao == null:
		return
	# 用户 11-30：进页默认先六门；点门后 `_wudao_gates_first=false` 才进树。
	# 关键：`_wudao_gates_first` 与 wudao.path 无关——即使存档已选风，默认仍看六门，
	# 数据层 path/节点等级一律不动，避免默认呈现把玩家进度清掉。
	var on_tree: bool = not _wudao_gates_first and not wudao.path.is_empty()
	if _wudao_gates != null:
		_wudao_gates.visible = not on_tree
	if _wudao_tree != null:
		_wudao_tree.visible = on_tree
		_wudao_tree.set_path(wudao.path)
	for item in _wudao_buttons:
		var b: Button = item["button"]
		var status: Label = item["status"]
		# 用户 11-30：六门完全平等，不因 wudao.path 给任何门加高亮/「已选定」标记。
		# 门只靠 hover/pressed 反馈可点击；当前路线信息进树后自见，六门页不再泄露。
		b.add_theme_stylebox_override("normal", _box(Color("24211b"), Color("4b4438"), 1, 3))
		b.add_theme_stylebox_override("hover", _box(Color("4a4030"), Color("9d8a61"), 1, 3))
		b.add_theme_stylebox_override("pressed", _box(Color("594933"), GOLD, 2, 3))
		b.add_theme_color_override("font_color", TEXT)
		b.add_theme_color_override("font_hover_color", GOLD)
		status.text = "点击进入\n行迹"
		status.modulate = DIM


func _on_wudao_select(id: String) -> void:
	if wudao == null:
		return
	# 点门就把门收起、进对应路线的行迹树（哪怕点的是已选路线也一样进）。
	_wudao_gates_first = false
	if wudao.select(id):
		_status.text = "已选择「%s」路线" % id
	else:
		_status.text = "进入「%s」行迹" % id
	_refresh_wudao()


func _on_wudao_respec() -> void:
	if wudao == null:
		return
	var refund := int(wudao.respec())
	_status.text = ("重修完成 · 返还 %d 点领悟点，已回六门" % refund) if refund > 0 \
		else "当前路线无已点节点 · 已回六门"
	_wudao_gates_first = true   # 重修回六门
	_refresh_wudao()


func _on_wudao_node_pressed(id: String) -> void:
	# 点节点只负责选中，加点交给说明框里的「领悟」按钮
	if wudao == null:
		return
	_status.text = "已选中「%s」· 点右侧「领悟」加点" % id


func _on_wudao_allocate(id: String) -> void:
	if wudao == null or id.is_empty():
		return
	var reason: String = String(wudao.allocate_block_reason(id))
	if reason.is_empty():
		wudao.allocate(id)
		_status.text = "「%s」已加到 %d 级，剩余领悟点 %d" % [id, wudao.level(id), wudao.points]
	else:
		_status.text = reason
	_refresh_wudao()


# ---------------- 能力页（生活技能） ----------------
## 3×3 网格：每格三行 = [图标] 名字 / Lv·可{动词}·品阶 / 作用描述，右上角「+」升级。
## 本期只展示 + 技能点升级，体力只印数字、不扣减，玩法效果全部后续开放。
func _build_ability_page() -> Control:
	var page := VBoxContainer.new()
	page.custom_minimum_size = Vector2(0, PAGE_H)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 5)

	# 顶栏：可分配技能点（与武道领悟点、角色六维点数都分开，互不混用）
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	head.add_child(_label("生活技能", 13, GOLD))
	var hint := _label("等级只决定能处理的品阶 · 产出玩法后续开放", 9, Color("6f6858"))
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hint)
	_ability_points = _label("可分配 12 点", 10, Color("9fd18a"))
	_ability_points.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_ability_points)
	page.add_child(head)

	var rule := ColorRect.new()
	rule.color = Color("4b4438")
	rule.custom_minimum_size = Vector2(0, 1)
	page.add_child(rule)

	page.add_child(_build_ability_grid())
	return page


## 九张卡按 life_skills.ORDER 顺序铺成 3 列（采集 → 鉴定，从左到右、从上到下）。
## 「+」放在名字行的最右端，不占文字行，卡片正文严格保持用户给的三行规格。
func _build_ability_grid() -> Control:
	var grid := GridContainer.new()
	grid.name = "AbilityGrid"
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 5)
	_ability_cards.clear()
	for id in life_skills.ORDER:
		var def: Dictionary = life_skills.DEFS[id]
		var card := PanelContainer.new()
		card.name = "Ability_%s" % id
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _box(INNER, Color("4b4438"), 1, 3))
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 7)
		m.add_theme_constant_override("margin_right", 6)
		m.add_theme_constant_override("margin_top", 5)
		m.add_theme_constant_override("margin_bottom", 5)
		card.add_child(m)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		m.add_child(v)

		# 第一行：[图标] 名字 ········ 「+」
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 5)
		var icon := TextureRect.new()
		icon.texture = _ability_icon(String(def.get("icon", "")))
		icon.custom_minimum_size = Vector2(24, 24)
		icon.expand_mode = 2  # EXPAND_FIT_SIZE：等比缩进 24×24
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(icon)
		var name_l := _label(String(def["name"]), 12, GOLD)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		top.add_child(name_l)
		var up := Button.new()
		up.name = "Raise_%s" % id
		up.text = "+"
		up.custom_minimum_size = Vector2(22, 22)
		up.add_theme_font_size_override("font_size", 13)
		up.add_theme_stylebox_override("normal", _box(Color("3a3327"), GOLD, 1, 3))
		up.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
		up.add_theme_stylebox_override("pressed", _box(Color("594933"), GOLD, 1, 3))
		up.pressed.connect(_on_ability_raise.bind(id))
		top.add_child(up)
		v.add_child(top)

		# 第二行：Lv5 · 可打造 优品（品阶用 QualityDB 同款颜色）
		var state_l := _label("", 10, TEXT)
		v.add_child(state_l)
		# 第三行：作用描述
		var desc_l := _label(String(def["desc"]), 9, DIM)
		desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(desc_l)

		grid.add_child(card)
		_ability_cards.append({"id": id, "card": card, "name": name_l,
			"state": state_l, "desc": desc_l, "up": up})
	return grid


## 借 assets/icons/ 里现成的 32×32 物品图，语义贴近即可（没有专属技能图标）。
func _ability_icon(icon_name: String) -> Texture2D:
	if icon_name.is_empty():
		return null
	var path := "res://assets/icons/%s.png" % icon_name
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _refresh_ability() -> void:
	if life_skills == null or _ability_page == null:
		return
	if _ability_points != null:
		_ability_points.text = "可分配 %d 点" % life_skills.points
		_ability_points.add_theme_color_override("font_color",
			Color("9fd18a") if life_skills.points > 0 else DIM)
	for e in _ability_cards:
		var id := String(e["id"])
		var def: Dictionary = life_skills.DEFS[id]
		var lv: int = life_skills.level(id)
		var col: Color = life_skills.tier_color(id)
		e["state"].text = "Lv%d · 可%s %s" % [lv, String(def.get("verb", "制作")),
			life_skills.tier_name(id)]
		e["state"].add_theme_color_override("font_color", col)
		e["card"].add_theme_stylebox_override("panel", _box(INNER, col, 1, 3))
		var up: Button = e["up"]
		var reason := String(life_skills.raise_block_reason(id))
		# 「+」只在真能升级时出现：满级 / 技能点不足都整个隐藏（用户 11-29 定的口径，
		# 和武学页的灰「+」不同）。顶栏的「可分配 N 点」负责告知还有没有点。
		up.visible = reason.is_empty()
		up.tooltip_text = "消耗 %d 技能点升到 Lv%d" % [life_skills.COST_PER_LEVEL, lv + 1]


func _on_ability_select(id: String) -> void:
	if life_skills == null or not life_skills.has_id(id):
		return
	_ability_sel = id
	_status.text = "「%s」Lv%d · 可%s %s" % [
		String(life_skills.DEFS[id]["name"]), life_skills.level(id),
		String(life_skills.DEFS[id]["verb"]), life_skills.tier_name(id)]


func _on_ability_raise(id: String = "") -> void:
	if life_skills == null:
		return
	if id.is_empty() or not life_skills.has_id(id):
		id = _ability_sel
	if id.is_empty() or not life_skills.has_id(id):
		return
	_ability_sel = id
	var reason := String(life_skills.raise_block_reason(id))
	if reason.is_empty():
		life_skills.raise(id)
		_status.text = "「%s」升到 Lv%d · 可%s %s · 剩余技能点 %d" % [
			String(life_skills.DEFS[id]["name"]), life_skills.level(id),
			String(life_skills.DEFS[id]["verb"]), life_skills.tier_name(id), life_skills.points]
	else:
		_status.text = reason
	_refresh_ability()


func _build_martial_page() -> Control:
	var page := VBoxContainer.new()
	page.custom_minimum_size = Vector2(0, PAGE_H)
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 3)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(row)

	# ---- 中间左大块：已学习武功 + 已领悟绝招 ----
	var left := PanelContainer.new()
	left.name = "MartialLeft"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_stylebox_override("panel", _box(INNER, Color("4b4438"), 1, 3))
	var lm := MarginContainer.new()
	lm.add_theme_constant_override("margin_left", 7)
	lm.add_theme_constant_override("margin_right", 7)
	lm.add_theme_constant_override("margin_top", 4)
	lm.add_theme_constant_override("margin_bottom", 4)
	left.add_child(lm)
	var lcol := VBoxContainer.new()
	lcol.add_theme_constant_override("separation", 3)
	lm.add_child(lcol)

	# 标题行：已学习武功 + 江湖历练
	var head := HBoxContainer.new()
	head.custom_minimum_size = Vector2(0, 20)
	head.add_child(_label("已学习武功", 12, GOLD))
	_m_exp_label = _label("江湖历练：0", 11, Color("cfc09a"))
	_m_exp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_m_exp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_m_exp_label)
	lcol.add_child(head)

	# 两列武功格（GridContainer 2 列，格子高 44）。铺满 MARTIAL_SLOTS 个位，
	# 没学到的位置放空槽（空圆、无字、无＋），和参考图一致。
	var grid := GridContainer.new()
	grid.name = "MartialGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 3)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lcol.add_child(grid)
	_m_grid = grid
	# 格子按"当前已习得的武学"建，学一门/忘一门都会重建（见 _sync_martial_grid）。
	_sync_martial_grid()

	# 已领悟绝招（本期空区）
	var sep := ColorRect.new()
	sep.color = Color("4b4438")
	sep.custom_minimum_size = Vector2(0, 1)
	lcol.add_child(sep)
	lcol.add_child(_label("已领悟绝招", 12, GOLD))
	var empty := _label("（本期暂无绝招武学，绝招槽留空）", 10, DIM)
	empty.custom_minimum_size = Vector2(0, 20)
	lcol.add_child(empty)
	row.add_child(left)

	# ---- 右侧竖条：6 个圆形大槽 + 分组标题 ----
	var right := PanelContainer.new()
	right.name = "MartialSlots"
	right.custom_minimum_size = Vector2(176, 0)
	right.add_theme_stylebox_override("panel", _box(INNER, Color("4b4438"), 1, 3))
	var rm := MarginContainer.new()
	rm.add_theme_constant_override("margin_left", 6)
	rm.add_theme_constant_override("margin_right", 6)
	rm.add_theme_constant_override("margin_top", 4)
	rm.add_theme_constant_override("margin_bottom", 4)
	right.add_child(rm)
	var rcol := VBoxContainer.new()
	rcol.add_theme_constant_override("separation", 3)
	rm.add_child(rcol)
	# 三组：技能 / 绝招 / 公共，每组标题下一行圆槽
	var groups := [
		{"title": "出战技能", "slots": ["skill1", "skill2", "skill3"]},
		{"title": "绝招", "slots": ["ultimate"]},
		{"title": "公共（心法·轻功）", "slots": ["common1", "common2"]},
	]
	for g in groups:
		rcol.add_child(_label(String(g["title"]), 11, GOLD))
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 4)
		bar.custom_minimum_size = Vector2(0, 52)
		for sid in g["slots"]:
			bar.add_child(_build_martial_slot(String(sid)))
		rcol.add_child(bar)
	row.add_child(right)

	_m_hint = _label("点选武学后在右侧装配；悬停武功格看详情；＋升级、遗忘后可重学", 10, DIM)
	_m_hint.custom_minimum_size = Vector2(0, 16)
	page.add_child(_m_hint)
	return page


## 一个武功格：空圆图标 + 名字/第几重 + ＋升级 + 遗忘 + 内/外标记。
## 悬停 tooltip 显示完整招式数值（用户要求"武学介绍通过悬停展现"）。
## 武功格的固定方框：高固定、宽由两列均分，升级/遗忘改文案时方框不许跟着变（用户 11/28 要求）。
## 边框用**页面木框色**（用户 11/28 给出参考图：暖褐细线 + 深底），不走品质色——
## 品质色只留在圆形图标的环上，一处说一遍，框不随品质/遗忘跳色。
const M_CELL_H := 44
## 左栏"已学习武功"的武学位总数（2 列 × 5 行，和参考图一致）。
## 学到的按 learned 顺序从第一格开始占位，剩下的位置画空槽。
const MARTIAL_SLOTS := 10
const M_CELL_BORDER_EMPTY := Color("3b3224")   # 空位框线：比正常木框暗一档，不抢眼
const M_CELL_BG := Color("211d19")
const M_CELL_BORDER := Color("5f533a")

## 一格的外框样式：木框色描边 1px、圆角 3，和行囊装备格/商店卡片同一套语言。
## 内边距 3：StyleBoxFlat 默认按描边宽（1px）算，图标会贴着框线。
func _martial_cell_box(border := M_CELL_BORDER) -> StyleBoxFlat:
	var sb := _box(M_CELL_BG, border, 1, 3)
	sb.set_content_margin_all(3)
	return sb


func _build_martial_cell(id: String) -> Control:
	var panel := PanelContainer.new()
	panel.name = "MartialCell_%s" % id
	panel.custom_minimum_size = Vector2(0, M_CELL_H)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # 两列等宽，不被文字撑歪
	panel.clip_contents = true                               # 文案超宽直接裁，不撑方框
	panel.add_theme_stylebox_override("panel", _martial_cell_box())
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_entered.connect(_on_martial_hover.bind(id))
	panel.mouse_exited.connect(_on_martial_hover_exit)
	# 整格点击 = 选中（供装配用）；子按钮各自 STOP 处理自己的动作
	panel.gui_input.connect(_on_martial_cell_input.bind(id))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 3)
	panel.add_child(hb)

	var icon: Control = CIRCLE_SCRIPT.new()
	# 36 而不是 34：图标是 32×32、内容最长边 28，34 的环半径只有 15，香炉的青烟会贴住环；
	# 36 给到 16，留 2px 呼吸。格子高 44（= 36 + 上下内边距 4×2），刚好裹住图标。
	icon.custom_minimum_size = Vector2(36, 36)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# ring 用品质色、中间不画＋；有 assets/icons_skill/<id>.png 就直接贴上（没有则保持空圈）
	icon.ring_color = martial.quality_color(id)
	icon.plus_color = Color(0, 0, 0, 0)
	icon.texture = _skill_icon(id)
	hb.add_child(icon)

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(info)

	# 第一行：名字（撑开）+ 内/外角标（贴右）
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 2)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(name_row)
	var name_lb := _label(martial.name_of(id), 12, martial.quality_color(id))
	# clip_text：文字再长（"未习得 · 碎石剑法"）也只裁不撑，方框宽度恒定
	name_lb.clip_text = true
	name_lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(name_lb)
	# 内/外角标（参考图右上的"外"字）：心法/轻功算内功，拳掌/剑法等招式算外功。
	var side := _label("内" if martial.kind_of(id) == "passive" else "外", 9,
		Color("9fb8d0") if martial.kind_of(id) == "passive" else Color("d0a07a"))
	side.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.add_theme_constant_override("outline_size", 0)
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(side)

	# 第二行：重数 + ＋ + 遗忘（横排）。＋ 在遗忘左边，整格高度由图标决定，只有 44。
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 2)
	act_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(act_row)
	var level_lb := _label(martial.level_text(id), 10, DIM)
	level_lb.clip_text = true
	level_lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_lb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act_row.add_child(level_lb)
	var up := _mini_button("＋", 11, Vector2(18, 15))
	up.name = "Upgrade_%s" % id
	up.pressed.connect(_on_martial_upgrade.bind(id))
	act_row.add_child(up)
	var forget := _mini_button("遗忘", 9, Vector2(28, 15))
	forget.name = "Forget_%s" % id
	forget.pressed.connect(_on_martial_forget.bind(id))
	act_row.add_child(forget)

	_m_rows.append({"id": id, "panel": panel, "name": name_lb, "level": level_lb,
		"up": up, "forget": forget, "icon": icon})
	return panel


## 网格里的格子必须和 `martial.learned` 一一对应：学会一门就多一格，遗忘就少一格
## （用户 2026-11-28 定：遗忘的武学在武学页直接消失，不留"未习得"残格）。
## 只在 id 序列真的变了才重建 —— 每次 _refresh 都拆一遍节点会白闪。
func _sync_martial_grid() -> void:
	var grid: GridContainer = _m_grid
	if grid == null:
		grid = find_child("MartialGrid", true, false) as GridContainer
	if grid == null:
		return
	if _m_grid_ids == martial.learned and _m_rows.size() == martial.learned.size() \
			and grid.get_child_count() == maxi(martial.learned.size(), MARTIAL_SLOTS):
		return
	# remove_child 再 queue_free：只 queue_free 的话本帧还挂在树上，
	# 下面立刻 add_child 会短暂出现两套格子、布局抖一下。
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	_m_rows.clear()
	_m_grid_ids = martial.learned.duplicate()
	for id in martial.learned:
		grid.add_child(_build_martial_cell(String(id)))
	for i in maxi(0, MARTIAL_SLOTS - martial.learned.size()):
		grid.add_child(_build_empty_martial_cell())


## 一个"还没学到"的武学位：同样的方框、同样的圆，圆里空着（不画＋、不写字）。
## 参考图里左栏是 2×5 铺满的，空位就长这样——有位置感，但不催人点。
## 鼠标穿透（IGNORE）：空位没有交互，别抢悬停。
func _build_empty_martial_cell() -> Control:
	var panel := PanelContainer.new()
	panel.name = "MartialCell_Empty"
	panel.custom_minimum_size = Vector2(0, M_CELL_H)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _martial_cell_box(M_CELL_BORDER_EMPTY))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 3)
	panel.add_child(hb)

	var icon: Control = CIRCLE_SCRIPT.new()
	icon.custom_minimum_size = Vector2(36, 36)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.ring_color = Color("3f392e")     # 环比已学的暗：空位不该抢眼
	icon.plus_color = Color(0, 0, 0, 0)   # 空位不画＋（参考图就是不画）
	hb.add_child(icon)
	return panel


func _mini_button(text: String, size: int, box_size := Vector2(30, 16)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = box_size
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", size)
	# 四种状态全部挂同一尺寸的 stylebox。
	# 只给 normal/hover 的话，升到满级后 ＋ 变 disabled 会回落到 Godot 默认按钮主题，
	# 默认框的内边距比这里大 → 按钮突然长高，把整个格子顶高（用户 11/28 反馈的现象）。
	var normal := _box(Color("2a241b"), SLOT_BORDER, 1, 2)
	var hover := _box(Color("3a3327"), GOLD, 1, 2)
	var pressed := _box(Color("1f1b14"), GOLD, 1, 2)
	var disabled := _box(Color("241f18"), Color("3a3427"), 1, 2)
	for sb in [normal, hover, pressed, disabled]:
		sb.set_content_margin_all(1)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.add_theme_color_override("font_pressed_color", GOLD)
	b.add_theme_color_override("font_disabled_color", DIM)
	return b


## 一个圆形大槽：外圈装饰 + 中间空圆图标（＋或已装武学名）。
func _build_martial_slot(slot_id: String) -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 0)
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	var b := Button.new()
	b.name = "Slot_%s" % slot_id
	b.custom_minimum_size = Vector2(48, 48)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP   # 必须 STOP，透明 Control 会吞点击
	b.pressed.connect(_on_martial_slot.bind(slot_id))
	var ic: Control = CIRCLE_SCRIPT.new()
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.plus_color = Color("d8bb78")
	b.add_child(ic)
	wrap.add_child(b)
	var name_lb := _label("-- 空 --", 9, DIM)
	name_lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wrap.add_child(name_lb)
	_m_slot_cells.append({"slot": slot_id, "button": b, "icon": ic, "name": name_lb})
	return wrap


# ---------------- 武学页交互 ----------------

func _on_martial_selected(id: String) -> void:
	_selected_martial = id
	_refresh_martial()
	_m_hint.text = "已选「%s」· 点右侧圆槽装配（悬停武学格看详情）" % martial.name_of(id)


func _on_martial_cell_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# 格子只对"已习得"的武学存在（遗忘即消失），点一下永远是"选中"
		_on_martial_selected(id)


## 悬停武功格：自绘 tooltip 显示完整招式数值 + 介绍（画风与行囊详情卡一致）。
func _on_martial_hover(id: String) -> void:
	if not martial.learned.has(id):
		return   # 未习得的武学在武学页没有格子，不会走到这儿
	_tip_token += 1
	var token: int = _tip_token
	_show_tip_later(_martial_tip_text(id), token)


## 悬停文案抽成独立函数：界面、自检、调试开关共用同一份，不许各处另拼。
func _martial_tip_text(id: String) -> String:
	var tip := "%s · %s\n%s　%s\n" % [
		martial.name_of(id), martial.quality_label(id), martial.level_text(id), martial.kind_label_of(id)]
	if martial.mul_of(id) > 0:
		tip += "倍率 ×%.2f　真气 %d　冷却 %d 次行动\n" % [
			martial.mul_of(id), martial.mp_of(id), martial.cd_of(id)]
	else:
		# 被动两门的具体数值（真气上限+20 / 移动力+1）来自 item_stats，经 martial 拼文案
		var passive: String = martial.passive_text_of(id)
		tip += ("被动效果：" + passive if not passive.is_empty() else "被动武学（无倍率/真气/冷却）") + "\n"
	tip += "门槛：%s　修习 %d 时辰\n%s" % [
		martial.require_of(id), martial.time_of(id), martial.effect_of(id)]
	return tip


## 稍延迟再弹：鼠标快速划过时不会闪一片，也不抢格子的点击。
func _show_tip_later(text: String, token: int) -> void:
	await get_tree().create_timer(0.28).timeout
	if token != _tip_token or not visible or _tip_panel == null:
		return
	_tip_label.text = text
	_sync_tip_size()
	_tip_panel.visible = true
	call_deferred("_place_tip")


func _on_martial_hover_exit() -> void:
	_hide_tip()


## 悬停行囊装备格：弹出这件东西的完整介绍（名字/品质/分类/主要属性/介绍）。
## 和武学共用一个 Panel —— 画风、避让、延迟显示都只维护一份。
func _on_item_hover(id: String) -> void:
	if id.is_empty() or equipment == null:
		return
	_tip_token += 1
	_show_tip_later(_item_tip_text(id), _tip_token)


## 物品悬停文案：只在这里拼，截图调试与自检都读这一份，不许各处另凑。
## 行囊装备格点下去只弹"是否穿戴"确认层（名字就到那儿为止），数值和介绍全靠这张卡兜住。
func _item_tip_text(id: String) -> String:
	var head := ItemDB.display_name(id)
	var qfull := QualityDB.full_label(id)
	if qfull != "":
		head += " · " + qfull
	# 分类行：大分类 · 小分类（武器/副手/衣甲…），口径和物品页详情卡一致
	var cat := String(CATEGORY_OF.get(id, "other"))
	var cat_label := cat
	for c in CATEGORIES:
		if String(c["id"]) == cat:
			cat_label = String(c["label"])
			break
	var meta := cat_label
	var sub_label := ItemMeta.sub_label_of(cat, ItemMeta.sub_of(id))
	if sub_label != "" and sub_label != "全部" and sub_label != cat_label:
		meta += " · " + sub_label
	# 能穿的再补一句去向：行囊装备那栏最想知道的正是"穿上会占哪一格"
	var slot_id := String(equipment.slot_of(id)) if equipment != null else ""
	if slot_id != "":
		meta += "　→ " + _slot_label(slot_id)
	var lines: Array = [head, meta]
	# 主要属性与详情卡同源：秘籍走 martial.detail_rows，其余走 item_stats.display_rows
	var rows: Array = ITEM_STATS.display_rows(id)
	if martial != null and MARTIAL_SCRIPT.has_martial(id):
		rows = martial.detail_rows(id)
	if not rows.is_empty():
		var parts: Array = []
		for r in rows:
			parts.append("%s %s" % [String(r["label"]), String(r["value"])])
		lines.append("　".join(parts))
	# 介绍正文：和物品页右侧详情同一份 desc，不另写一份文案
	var desc := ItemDB.description(id)
	if not desc.is_empty():
		lines.append("")
		lines.append(desc)
	return "\n".join(lines)


## 槽位 id → 中文名（"inner" → "内甲"）。装备栏那两张表的 label 是唯一来源，别另抄一份。
func _slot_label(slot_id: String) -> String:
	for e in EQUIP_SLOTS_LEFT + EQUIP_SLOTS_RIGHT:
		if String(e["slot"]) == slot_id:
			return String(e["label"])
	return slot_id


## 收掉弹窗：鼠标离开格子、格子被重建、点了格子都走这里。
## token 自增同时让"还在等 0.28 秒"的那次延迟显示作废。
func _hide_tip() -> void:
	_tip_token += 1
	if _tip_panel != null:
		_tip_panel.visible = false


## 弹窗跟随鼠标，自动避让视口右/下边界。
func _place_tip() -> void:
	if _tip_panel == null or not _tip_panel.visible:
		return
	var sz: Vector2 = _tip_panel.size   # 尺寸由 _sync_tip_size 定死，普通 Panel 不会被自动拉伸
	# 本脚本挂在 CanvasLayer 上，没有 Control 的 get_global_mouse_position/get_viewport_rect，
	# 走 Viewport 接口拿（坐标同样是视口全局坐标）。
	var mp: Vector2 = get_viewport().get_mouse_position()
	var vp: Rect2 = get_viewport().get_visible_rect()
	var x: float = mp.x + 18.0
	var y: float = mp.y + 18.0
	if x + sz.x > vp.end.x - 8.0:
		x = mp.x - sz.x - 18.0
	if y + sz.y > vp.end.y - 8.0:
		y = mp.y - sz.y - 18.0
	x = clampf(x, 8.0, maxf(8.0, vp.end.x - sz.x - 8.0))
	y = clampf(y, 8.0, maxf(8.0, vp.end.y - sz.y - 8.0))
	_tip_panel.global_position = Vector2(x, y)


## 构建行囊同画风的悬停弹窗（武学格、行囊装备格共用）。配色/字号直接抄详情卡那套常量，不另起一套。
func _build_custom_tip(root: Control) -> void:
	_tip_panel = Panel.new()
	_tip_panel.name = "HoverTip"
	_tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE   # 绝不吞鼠标，否则遮住的格子点不动
	_tip_panel.z_index = 100
	_tip_panel.add_theme_stylebox_override("panel", _box(SLOT_BG, SEL_BORDER, 1, 3))
	_tip_label = Label.new()
	_tip_label.position = Vector2(10, 7)
	_tip_label.custom_minimum_size = Vector2(340, 0)   # 锁宽换行，长行不冲出视口
	_tip_label.add_theme_font_size_override("font_size", 12)
	_tip_label.add_theme_color_override("font_color", TEXT)
	_tip_label.add_theme_constant_override("outline_size", 0)   # 和详情卡一样不描边，字才不糊
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_panel.add_child(_tip_label)
	_tip_panel.visible = false
	root.add_child(_tip_panel)


## 文案变了就重算尺寸：Label 在 340 宽下量高度，Panel 按内容 + 上下边距定死。
func _sync_tip_size() -> void:
	var h: float = _tip_label.get_combined_minimum_size().y
	_tip_label.size = Vector2(340.0, h)
	_tip_panel.size = Vector2(360.0, h + 14.0)


## 截图/自检用：不依赖鼠标事件，直接把某门武学的介绍弹到固定位置。
func debug_show_tip(id: String) -> void:
	if _tip_panel == null:
		return
	_tip_label.text = _martial_tip_text(id)
	_sync_tip_size()
	_tip_panel.visible = true
	_tip_panel.global_position = Vector2(120, 100)   # 逻辑视口只有 640×400，放中间偏左才不出屏


## 截图/自检用：把某件装备的悬停介绍卡摆到固定位置（行囊装备那栏在右侧，
## 弹窗往左放才不盖住格子本身）。
func debug_show_item_tip(id: String) -> void:
	if _tip_panel == null:
		return
	_tip_label.text = _item_tip_text(id)
	_sync_tip_size()
	_tip_panel.visible = true
	_tip_panel.global_position = Vector2(104, 196)


func _on_martial_upgrade(id: String) -> void:
	var cost: int = martial.upgrade_cost(id)
	if cost < 0:
		_m_hint.text = "%s 已到最高重" % martial.name_of(id)
		return
	if martial.exp < cost:
		_m_hint.text = "江湖历练不足（需 %d，现有 %d）" % [cost, martial.exp]
		return
	martial.upgrade(id)
	_m_hint.text = "%s 升至 %s，倍率 ×%.2f（耗江湖历练 %d）" % [
		martial.name_of(id), martial.level_text(id), martial.mul_of(id), cost]


func _on_martial_forget(id: String) -> void:
	var mname: String = martial.name_of(id)
	if not martial.forget(id):
		return
	if _selected_martial == id:
		_selected_martial = ""
	# 遗忘：格子消失、装着的槽被卸下、被动加成同时失效（derived 只算 learned）
	_m_hint.text = "已遗忘「%s」· 武学页已移除；去物品页对秘籍点「学习武功」可重学" % mname


## 点圆槽：有装东西就卸下；空槽且有选中武学就装配（失败给原因）。
func _on_martial_slot(slot_id: String) -> void:
	var cur: String = martial.skill_at(slot_id)
	if not cur.is_empty():
		martial.unequip(slot_id)
		_m_hint.text = "「%s」已卸下 %s" % [martial.slot_label(slot_id), martial.name_of(cur)]
		return
	if _selected_martial.is_empty():
		_m_hint.text = "先点一门武学，再点圆槽装配"
		return
	var hint: String = martial.equip_hint(slot_id, _selected_martial)
	if hint != "":
		_m_hint.text = hint
		return
	martial.equip(slot_id, _selected_martial)
	_m_hint.text = "%s 装入「%s」" % [martial.name_of(_selected_martial), martial.slot_label(slot_id)]


## 学习武学（物品页「学习武功」按钮的唯一入口）。
## 口径（用户 2026-11-28 定）：**不消耗秘籍**——学完书还在包里，遗忘后可以再学；
## 主动武学不带被动数值，学了只出现在武学页、不加属性；被动两门会加真气/移动力。
## 返回是否真的学会了（给按钮/自检/调试用）。
func _learn_martial(id: String) -> bool:
	if martial == null or not MARTIAL_SCRIPT.has_martial(id):
		return false
	if martial.learned.has(id):
		_hint("已习得《%s》，无需再学" % ItemDB.display_name(id))
		return false
	if inventory != null and inventory.count_of(id) <= 0:
		_hint("背包里没有《%s》" % ItemDB.display_name(id))
		return false
	if not martial.relearn(id):
		return false
	var passive: String = martial.passive_text_of(id)
	_hint("习得「%s」%s%s" % [
		martial.name_of(id),
		"· " if not passive.is_empty() else "",
		passive if not passive.is_empty() else "（主动武学，不加属性）"])
	return true


## 武学页刷新：江湖历练、武功格、圆槽占用。
## 变化由 martial.changed / inventory.changed 触发。
func _refresh_martial() -> void:
	if _martial_page == null:
		return
	if _m_exp_label != null:
		_m_exp_label.text = "江湖历练：%d" % martial.exp

	# 格子和 learned 对齐（学会多一格、遗忘少一格 —— 遗忘的武学不再留残格）
	_sync_martial_grid()

	# 武功格：这里每一格都对应一门已习得的武学，没有"未习得"态了
	for e in _m_rows:
		var id := String(e["id"])
		var cell_icon: Control = e["icon"]
		e["name"].text = martial.name_of(id)
		e["name"].add_theme_color_override("font_color", martial.quality_color(id))
		e["level"].text = martial.level_text(id)
		e["up"].visible = true
		e["forget"].visible = true
		var can_up: bool = martial.can_upgrade(id)
		e["up"].disabled = not can_up
		e["up"].add_theme_color_override("font_color", GOLD if can_up else DIM)
		cell_icon.modulate = Color(1, 1, 1, 1)
		cell_icon.ring_color = martial.quality_color(id)
		cell_icon.queue_redraw()
		e["panel"].add_theme_stylebox_override("panel", _martial_cell_box())

	# 圆槽：装了就贴那门武学的图标 + 名字，空槽画＋
	for e in _m_slot_cells:
		var slot_id := String(e["slot"])
		var b: Button = e["button"]
		var name_lb: Label = e["name"]
		var ic: Control = e["icon"]
		var mid: String = martial.skill_at(slot_id)
		if mid.is_empty():
			name_lb.text = "-- 空 --"
			name_lb.add_theme_color_override("font_color", DIM)
			ic.texture = null
			ic.plus_color = Color("d8bb78")
			ic.ring_color = SLOT_BORDER
		else:
			name_lb.text = martial.name_of(mid)
			name_lb.add_theme_color_override("font_color", martial.quality_color(mid))
			ic.texture = _skill_icon(mid)
			# 没图的老武学仍退回"无＋的空圈"，别把＋画到图标边上
			ic.plus_color = Color(0, 0, 0, 0)
			ic.ring_color = _quality_border(mid, SLOT_BORDER)
		ic.queue_redraw()


## 角色页·属性视图：可垂直滚动的属性分组列表。
## 第一屏是基础属性（六维雷达 + 人物介绍 / 天赋），往下滑是"其他属性"预留区。
## 六维只是基础属性，之后加别的属性分组就往 AttrSections 里 add_child，
## 外框高度由上层普通 Control 锁死，内容超出只在滚动区内部滚，不改外框。
func _build_char_stats() -> Control:
	var scroll := preload("res://scripts/page_scroll.gd").new()
	scroll.name = "AttrScroll"
	# 自身 minimum 给小值，别让内容把外框撑高；真实高度由 FULL_RECT 铺进 content 决定。
	scroll.custom_minimum_size = Vector2(0, 120)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_hide_scrollbar(scroll)

	var sections := VBoxContainer.new()
	sections.name = "AttrSections"
	sections.add_theme_constant_override("separation", 8)
	sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 不展开：高度取子级 minimum 之和，ScrollContainer 才算得出滚动范围
	# （之前垫一层展开的普通 Control 导致滚动范围为 0，滚轮完全没反应）。
	sections.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	scroll.add_child(sections)

	# 第一屏：基础属性（六维雷达）+ 人物介绍 / 天赋。高度不写死 —— 下面用 resized 同步成
	# 视口高，面板放大到全屏后仍是"一屏一节"，翻页才不会露出上一屏的边。
	var base_row := HBoxContainer.new()
	base_row.name = "BaseAttrRow"
	base_row.add_theme_constant_override("separation", 8)
	base_row.custom_minimum_size = Vector2(0, PAGE_H - 28)
	base_row.add_child(_build_ch_attributes())
	base_row.add_child(_build_ch_record())
	sections.add_child(base_row)

	# 第二屏：其他属性预留区。之后往 sections 继续 add_child 加别的属性分组即可。
	var other := _build_other_attributes()
	sections.add_child(other)

	# 面板全屏化后视口高度会变（旧值 240 已不适用）。视口尺寸确定后把每个分屏卡片
	# 拉到一屏高：page_scroll 按 custom_minimum_size.y 累加算翻页目标，卡片高=视口高
	# 时翻页目标正好落在滚动上限，翻到底干净对齐、不露边。
	scroll.resized.connect(_on_attr_viewport_resized.bind(scroll, base_row, other))
	call_deferred("_on_attr_viewport_resized", scroll, base_row, other)
	return scroll


## 视口尺寸变化后，把每个属性分屏卡片的高度同步为视口高（一屏一节）。
func _on_attr_viewport_resized(scroll: Control, base_row: Control, other: Control) -> void:
	if scroll == null or base_row == null or other == null:
		return
	var h := scroll.size.y
	if h <= 0.0:
		return
	base_row.custom_minimum_size.y = h
	other.custom_minimum_size.y = h


## 二级属性卡：20 项六维派生 + 8 项兵器熟练度 = 28 项，并进同一张两列表。
## 仍是"一屏一节"的第二屏（外框高度由 _on_attr_viewport_resized 锁死），滚动结构不变；
## 28 项比原来多 4 行，行距压到 0、字号各降 1 号，仍塞得进一屏。
## 口径：派生项 = 六维公式 + 已穿装备加成（总和显示）；武学倍率待接，
## 熟练度只展示+存档（战斗累积还没做）。
func _build_other_attributes() -> Control:
	var card := PanelContainer.new()
	card.name = "OtherAttrsCard"
	card.custom_minimum_size = Vector2(0, PAGE_H - 28)
	card.add_theme_stylebox_override("panel", _box(INNER, Color("4b4438"), 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 9)
	m.add_theme_constant_override("margin_right", 9)
	m.add_theme_constant_override("margin_top", 7)
	m.add_theme_constant_override("margin_bottom", 7)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	m.add_child(v)
	v.add_child(_label("二级属性", 13, GOLD))
	var line := ColorRect.new()
	line.color = Color("4b4438")
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)
	v.add_child(_label("六维派生 + 等级成长 + 装备 / 武学 / 武道加成", 9, DIM))

	var grid := GridContainer.new()
	grid.name = "DerivedGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 48)   # 两列铺满后拉开中缝，免得左列数值贴上右列名
	grid.add_theme_constant_override("v_separation", 0)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(grid)
	_derived_rows.clear()
	# 前 20 项：六维公式派生
	for id in derived.ORDER:
		_append_derived_row(grid, String(id), String(derived.LABELS[id]), "derived")
	# 后 8 项：兵器熟练度（独立养成轴，不走六维公式）
	if mastery != null:
		for id in mastery.ORDER:
			_append_derived_row(grid, String(id), String(mastery.LABELS[id]), "mastery")
	_refresh_derived()
	return card


func _append_derived_row(grid: GridContainer, id: String, label: String, source: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	# 关键：行必须横向填充，否则 GridContainer 按内容最小宽算列宽（实测每列仅 80），
	# 两列挤在卡片左半边、右边空一大片。EXPAND_FILL 让每列平分卡片宽度。
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_l := _label(label, 9, DIM)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var val_l := _label("—", 10, TEXT)
	val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_l.custom_minimum_size = Vector2(40, 0)
	row.add_child(name_l)
	row.add_child(val_l)
	grid.add_child(row)
	_derived_rows.append({"id": id, "value": val_l, "source": source})


## 等级/经验行：只读 level，不在这里改它（升级结算、发加点都在 main）。
func _refresh_level() -> void:
	if _level_label == null:
		return
	if level == null:
		_level_label.text = "Lv.1"
		return
	var need: int = int(level.need_exp())
	if need <= 0:
		_level_label.text = "Lv.%d · 已满级" % int(level.level)
		return
	_level_label.text = "Lv.%d · 经验 %d / %d" % [int(level.level), int(level.exp), need]


## 六维加点 / 穿脱装备 / 熟练度变化后重画（对应 changed → _refresh → 这里）。
## 装备加成已并进 derived.value()，所以这里照旧读 display() 即可，不分段显示。
func _refresh_derived() -> void:
	if derived == null:
		return
	for e in _derived_rows:
		var id := String(e["id"])
		var val: Label = e["value"]
		if String(e.get("source", "derived")) == "mastery":
			val.text = mastery.display(id) if mastery != null else "—"
		else:
			val.text = derived.display(id)


## 角色页·装备栏视图：人物立绘居中，左 7 右 7 共 14 槽，最右一列"行囊里的装备"可点穿上。
## 顶部切换交给模块常驻分类栏，这里不再放标题和返回按钮。
## 真穿脱：点右侧装备穿上（背包→槽位），点槽位卸下（槽位→背包）；不改立绘（不做纸娃娃）。
## 装备栏顶部不再有待机提示/反馈条（用户要求删掉），整块区域只留给槽位和行囊列表。
func _build_char_equip() -> Control:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 5)
	page.custom_minimum_size = Vector2(0, PAGE_H - 28)

	# 人物 + 左槽位 + 右槽位 + 行囊装备列表。
	# 立绘卡片吃掉中间的大块空间、两列按 1:3:1 分剩余宽度；左列方框贴列左、右列贴列右，
	# 所以列一变宽，两列装备就被推到左右两侧（用户："把立绘增宽，让两边的装备往左右移动"）。
	# 行囊列表宽固定，不参与拉伸；最外层加 10px 边距，免得方框贴死面板边框。
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left_col := _build_equip_column(EQUIP_SLOTS_LEFT, "左上", false)
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.0
	var hero := _build_equip_hero()
	hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero.size_flags_stretch_ratio = 3.0
	var right_col := _build_equip_column(EQUIP_SLOTS_RIGHT, "右上", true)
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.0
	row.add_child(left_col)
	row.add_child(hero)
	row.add_child(right_col)
	row.add_child(_build_equip_wet_list())
	pad.add_child(row)
	page.add_child(pad)
	return page


## 右侧"行囊里的装备"：把背包中可穿的物品列成小格，点一下穿到对应槽位。
## 用 ScrollContainer 兜底：装备一多也不会挤出外框。
## 格子在卡片里居中（CenterContainer）：两个 38px 格子加 4px 间隙只有 80 宽，
## 卡片却比它宽，直接塞进 ScrollContainer 会一律贴左上，看着整块偏左（用户反馈）。
func _build_equip_wet_list() -> Control:
	var card := PanelContainer.new()
	card.name = "EquipWearList"
	card.custom_minimum_size = Vector2(96, 0)
	card.add_theme_stylebox_override("panel", _box(INNER, Color("4b4438"), 1, 3))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	card.add_child(v)

	var head := _label("行囊装备", 10, GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)

	var scroll := ScrollContainer.new()
	scroll.name = "WearScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# 只有纵向滚动，横向彻底关掉，否则 ScrollContainer 会把子节点按内容最小宽靠左上摆。
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_hide_scrollbar(scroll)
	v.add_child(scroll)
	# 居中层夹在滚动容器和格子之间：横向撑满卡片，格子在其中左右对称留白。
	var center := CenterContainer.new()
	center.name = "WearCenter"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var grid := GridContainer.new()
	grid.name = "WearGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	center.add_child(grid)
	_wear_grid = grid
	return card


## 立绘纹理：独立半身像 → 对话头像 → 行走表第 7 行那一帧（老行为）。
## 三张图构图画风都不同，但显示逻辑一样，所以换立绘不用动界面代码。
func _bust_texture() -> Texture2D:
	for p in [BUST_PATH, BUST_FALLBACK]:
		if ResourceLoader.exists(String(p)):
			return load(String(p)) as Texture2D
	var sheet: Texture2D = load(PORTRAIT_SHEET)
	if sheet == null:
		return null
	var at := AtlasTexture.new()
	at.atlas = sheet
	at.region = Rect2(0, PORTRAIT_ROW * PORTRAIT_FRAME, PORTRAIT_FRAME, PORTRAIT_FRAME)
	return at


## 行走图里的像素小人（正面站立帧），裁掉透明边。只建一次，之后复用。
## 点姓名便签在「厚涂立绘 / 像素小人」之间切换时用它（见 _toggle_bust）。
var _pixel_bust: Texture2D = null
var _bust_pixel_mode := false
## 地台相关：小人显示宽度（台子按它算宽，换素材不用改代码）、背景板开关。
## 背景板默认关（用户从四版对比里选的"无背景"）：留空时露出卡片底色，
## 和小人、台子同属暖色调，不会像冷灰幕布那样跟整页割裂。
## `--bust-stage=wall` 可以临时打开看效果。
var _stage_pic_w := 0.0
var _stage_wall := false
## 地台高度（地面带 + 台子占的高度，从框底往上算）。**默认 0 = 不加台子**
## （用户 2026-11-26 看完四版对比后决定放弃）。
## 代码全保留：`--bust-h=26` 就能把厚台开回来，26 时小人自动降到 5 倍、头顶留白。
var _stage_h := 0.0
## 像素小人的倍率上限（0 = 自动取能装下的最大整数倍）。一般不用它 ——
## 想改大小改 _stage_h 更自然（台子厚了人自然小一圈）。
var _bust_scale_cap := 0

func _pixel_bust_texture() -> Texture2D:
	if _pixel_bust != null:
		return _pixel_bust
	var sheet: Texture2D = load(PORTRAIT_SHEET)
	if sheet == null:
		return null
	var at := AtlasTexture.new()
	at.atlas = sheet
	at.region = Rect2(PIXEL_BUST_CROP.position.x,
		PIXEL_BUST_ROW * PORTRAIT_FRAME + PIXEL_BUST_CROP.position.y,
		PIXEL_BUST_CROP.size.x, PIXEL_BUST_CROP.size.y)
	_pixel_bust = at
	return at


## 当前该显示哪张：切换过就是像素小人，否则厚涂立绘（含两级回退）。
func _current_bust_texture() -> Texture2D:
	return _pixel_bust_texture() if _bust_pixel_mode else _bust_texture()


## 画像素小人脚下的地台（+ 背景板）。stage 是 BustBox 的第一个孩子，
## 排在 BustPic 之前 → 天然画在小人后面，不用调 z_index。
## 所有坐标都取整：这个项目按 2 倍整数缩放显示，半像素会让色块宽窄不一。
## `_stage_h == 0`（默认）时整段空转 —— 不加台子就是留白，露出卡片底色。
func _draw_pixel_stage(stage: Control, box: Control) -> void:
	# 用 floorf() 不用 floor()：后者在 Godot 4 里是 Variant 泛型版本，
	# 拿它给 `:=` 推断类型会被当成 Variant（本项目把该警告当错误）。
	var w := floorf(box.size.x)
	if w < 8.0 or _stage_h <= 0.5:
		return
	var floor_y := BUST_MAX_H - _stage_h
	# 背景板：从框顶铺到地平线。关掉时什么都不画，露出卡片底色（暖棕黑）。
	if _stage_wall:
		stage.draw_rect(Rect2(0.0, 0.0, w, floor_y), STAGE_WALL)
	# 台前地面：一条横向色带，比台子低一档，让台子看起来是"立在"地上
	stage.draw_rect(Rect2(0.0, floor_y, w, _stage_h), STAGE_GROUND)
	# 台子：宽度跟着小人走（两侧各收 8），居中。小人 96 → 台子 80，
	# 脚落在台面上、左右各剩一段台沿；换更宽/更窄的小人素材会自动适配。
	var tw := clampf(_stage_pic_w - 16.0, 48.0, maxf(48.0, w - 12.0))
	var tx := floorf((w - tw) * 0.5)
	# 台面顶到"地平线"之上 STAGE_LIFT：包围盒最底下那行是极淡的落地阴影，
	# 肉眼看到的鞋底比图片底边高约 6px，台面不补这段，小人就像浮在台子上方一格。
	var top_y := floor_y - STAGE_LIFT
	var total := BUST_MAX_H - top_y
	# 台子必须是**落在地上**的：底边一路到框底，悬在半空会立刻穿帮。
	stage.draw_rect(Rect2(tx, top_y, tw, 6.0), STAGE_TOP)                        # 台面（受光）
	stage.draw_rect(Rect2(tx, top_y + 6.0, tw, total - 9.0), STAGE_FACE)         # 台身（背光）
	stage.draw_rect(Rect2(tx, top_y + total - 3.0, tw, 3.0), STAGE_EDGE)         # 台底暗边
	# 脚下的影子：画在台面最上面 2px。中间那段被小人自己的脚盖住，
	# 两侧各露出一点 —— 就是"脚踩在地上"的样子，比给人物单独加投影省事。
	stage.draw_rect(Rect2(floorf(w * 0.5) - 22.0, top_y, 44.0, 2.0), Color(0, 0, 0, 0.32))


## 背景板开关（`--bust-stage=wall` 用，也可以在别处调）。默认关：留空露出卡片底色。
func set_stage_wall(on: bool) -> void:
	_stage_wall = on
	var stage := find_child("PixelStage", true, false) as Control
	if stage != null:
		stage.queue_redraw()


## 立绘有两种素材来源，缩放规则必须分开：
##   像素素材（短边 < 256）：只按**整数倍**放大，配 NEAREST —— 非整数倍会让像素宽窄不一。
##   绘制素材（短边 ≥ 256，比如国风厚涂立绘）：按**比例**缩到框内，配 LINEAR ——
##     一张 768×1024 的画强行走整数倍只会剩 1 倍、两侧被裁；平滑缩一半反而不糊。
## 判定只看尺寸，不看文件名：以后换成大图不用回来改代码。
const BUST_PAINTED_MIN := 256

func _is_painted_bust(tex: Texture2D) -> bool:
	return tex != null and mini(tex.get_width(), tex.get_height()) >= BUST_PAINTED_MIN


## 立绘显示：像素图按"装得下的最大整数倍"，绘制图按比例（只缩不放，放大只会糊）。
## 高度上限 BUST_MAX_H，别让立绘把卡片撑得比两侧装备列高太多。
## 关键：算完把盒子最小高度设成图片高度 —— 卡片高度就贴着图片走，
## 不会像之前那样撑满整行、图片上下各留一大片空白。
func _fit_bust(pic: TextureRect, box: Control, tag: Control = null, card: Control = null) -> void:
	var tex := pic.texture
	if tex == null or box.size.x < 2.0:
		return
	var tw := float(tex.get_width())
	var th := float(tex.get_height())
	var s := 1.0
	if _is_painted_bust(tex):
		s = minf(minf(box.size.x / tw, BUST_MAX_H / th), 1.0)
		if s <= 0.0:
			return
	else:
		s = float(maxi(1, int(floor(box.size.x / tw))))
		# 高度上限要扣掉地台：小人站在台子上，台子也占 BUST_MAX_H 里的空间。
		while s > 1.0 and th * s > BUST_MAX_H - _stage_h:
			s -= 1.0
		if _bust_scale_cap > 0:
			s = minf(s, float(_bust_scale_cap))
	var sz := Vector2(maxf(1.0, floor(tw * s)), maxf(1.0, floor(th * s)))
	pic.size = sz
	# 纵向：厚涂立绘本身就是 3:4 竖图，直接顶到框顶；像素小人只有 16×36，
	# 放大后矮一截 —— 有地台就站在台面上，没地台就贴底留 3px，别浮在框中间。
	var py := 0.0
	if not _is_painted_bust(tex):
		py = maxf(0.0, BUST_MAX_H - sz.y - maxf(_stage_h, 3.0))
	_stage_pic_w = sz.x
	pic.position = Vector2(floor((box.size.x - sz.x) * 0.5), floor(py))
	# 卡片高度**始终**按 BUST_MAX_H 收口，不跟着图片走：
	# 否则点一下切到像素小人，卡片会从 240 缩到 216，整页跟着抖一下。
	if absf(box.custom_minimum_size.y - BUST_MAX_H) > 0.5:
		box.custom_minimum_size.y = BUST_MAX_H
	# 地台：只在像素小人模式、且台高 > 0 时显示（默认 0 = 不加台子，整块留空）。
	# 每次 _fit_bust 都重设 —— 切模式、改窗口、换素材三种情况都要重新画。
	var stage := box.get_node_or_null("PixelStage") as Control
	if stage != null:
		stage.visible = (not _is_painted_bust(tex)) and _stage_h > 0.5
		stage.size = Vector2(box.size.x, BUST_MAX_H)
		stage.queue_redraw()
	if tag != null:
		# 便签挂在方框外侧的**右上方**（用户 2026-11-26 第二次校准）：
		#   ① 在框外右侧、紧靠边框线，不压线；
		#   ② 顶边对齐方框上沿（进框 2px，保证纸片不高出框顶）；
		#   ③ 整张纸片都在框高之内，不会从上面探出去。
		# 右侧正好有 46px 空档（立绘框右沿 433 → 右侧槽位方框左沿 479），
		# 34px 的纸片塞得下，碰不到装备格；再宽就得缩字号了。
		var msz := tag.get_combined_minimum_size()
		tag.size = msz
		# 方框（卡片面板）比立绘盒子大一圈：横向是左右内边距，纵向是上下内边距。
		# 盒子在卡片内容区里是撑满的，所以"卡片尺寸 − 盒子尺寸"的一半就是单侧内边距，
		# 以后改卡片 margin/边框也不用回来改这里。
		var pad := 0.0
		var off_y := 0.0
		if card != null:
			pad = maxf(0.0, card.size.x - box.size.x) * 0.5
			off_y = maxf(0.0, card.size.y - box.size.y) * 0.5
		# 纵向必须用 off_y 抵消：tag 挂在 box 下，"方框上沿"是卡片的上沿，
		# 在 box 坐标系里还要往上退一个内边距，否则顶边会掉到图片里面。
		tag.position = Vector2(box.size.x + pad + NAME_TAG_GAP, NAME_TAG_GAP - off_y)
		# 绕左上角微微歪一点，像随手贴上去的纸片；角度很小，免得文字发虚、也别翘出框顶
		tag.pivot_offset = Vector2(0.0, 0.0)
		tag.rotation = -0.02


## 装备栏人物卡：主角立绘居中，名字做成搭在方框上沿外侧的便签（2026-11-26 起不再单独占一行）。
## 这里不再强制撑满整行高度 —— 卡片高度跟着立绘走（见 _fit_bust），
## 立绘只有半身时不会在上下留出两大片空。
func _build_equip_hero() -> Control:
	var card := PanelContainer.new()
	card.name = "HeroCard"
	# 卡片宽由 _build_char_equip 的 stretch_ratio 决定（占中间大块），这里只给个下限。
	card.custom_minimum_size = Vector2(140, 0)
	# 垂直方向不拉伸：高度由立绘 + 名字决定，再在行内居中（拉伸会上下留大片空白）
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.add_theme_stylebox_override("panel", _box(INNER, Color("4b4438"), 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 4)
	m.add_theme_constant_override("margin_right", 4)
	m.add_theme_constant_override("margin_top", 4)
	m.add_theme_constant_override("margin_bottom", 4)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	m.add_child(v)

	var pic := TextureRect.new()
	pic.name = "BustPic"
	# 图片尺寸交给 _fit_bust 按整数倍算，这里不写死 minimum，
	# 否则换一张尺寸不同的立绘就要回来改代码。
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.texture = _current_bust_texture()
	# 像素素材必须 NEAREST（否则色块糊边），绘制素材必须 LINEAR（否则缩小后锯齿闪烁）
	if _is_painted_bust(pic.texture):
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# 用普通 Control 当立绘容器，而不是 CenterContainer：
	# CenterContainer 的最小尺寸来自子节点，子节点尺寸又要看容器大小，会互相撑到振荡。
	var box := Control.new()
	box.name = "BustBox"
	box.custom_minimum_size = Vector2(96, 96)
	# 地台/背景板：必须第一个进 box，才能画在立绘**后面**（Control 按 add_child 顺序绘制）。
	# mouse_filter 设 IGNORE —— 它铺满整个立绘盒，设成 STOP 会把便签和图片的点击全吃掉。
	var stage := Control.new()
	stage.name = "PixelStage"
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.visible = _bust_pixel_mode
	stage.size = Vector2(96, BUST_MAX_H)
	stage.draw.connect(_draw_pixel_stage.bind(stage, box))
	box.add_child(stage)
	box.add_child(pic)
	v.add_child(box)
	# 名字做成"便签"：米黄纸片 + 深棕字 + 一道投影，搭在方框上沿外侧（不压人物）。
	# 它不再单独占一行 —— 省下来的那一行高度全还给立绘（BUST_MAX_H 208→230）。
	# 名字仍与左栏侠客格、右栏介绍卡同源（profile.gd::NAME），改名字只改那一处。
	var tag := PanelContainer.new()
	tag.name = "NameTag"
	# 便签也是"切换立绘 / 像素小人"的按钮（用户 2026-11-26 定的交互）：
	# 这里用 PanelContainer + gui_input 而不是 Button —— 按钮的 normal/hover/pressed 三态
	# 各要一套纸片样式，还要自己处理按下位移，倒不如只接鼠标输入、光标换成手形说明可点。
	tag.mouse_filter = Control.MOUSE_FILTER_STOP
	# 只保留手形光标当"这里能点"的暗示，**不加 tooltip 气泡**
	# （用户 2026-11-26：不要"点击切换：立绘 / 像素小人"这个提醒，新手引导以后自己做）。
	tag.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tag.gui_input.connect(_on_name_tag_input)
	var sb := _box(Color("ddcda4"), Color("8d7b52"), 1, 2)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 3.0
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 2
	sb.shadow_offset = Vector2(1, 2)
	tag.add_theme_stylebox_override("panel", sb)
	# 名字用 _label 会带上 2px 深色描边（那是给暗底上的字保清晰用的），
	# 但便签是米黄纸底，深描边等于给每个笔画加粗一圈 —— 用户反馈"朱瑶太粗"就是这个。
	# 纸片上不需要描边，字重自然就回到文楷 Regular 的细楷味。
	var nm := _label(String(PROFILE_SCRIPT.NAME), 12, Color("3a2b17"))
	nm.add_theme_constant_override("outline_size", 0)
	tag.add_child(nm)
	box.add_child(tag)
	# 位置由 _fit_bust 统一摆（它知道立绘最后多大、box 最终多宽）
	box.resized.connect(_fit_bust.bind(pic, box, tag, card))
	call_deferred("_fit_bust", pic, box, tag, card)
	return card


## 点姓名便签：在「厚涂立绘」和「行走图里的像素小人」之间来回切。
## 只影响角色页这一张图 —— 不改地图上的主角贴图，也不写存档（重进游戏还是厚涂立绘）。
## 想让它记住，就在存档里加一个字段，在 main 的开档/存盘两处各读一次。
func _on_name_tag_input(ev: InputEvent) -> void:
	var mb := ev as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_toggle_bust()
		get_viewport().set_input_as_handled()


func _toggle_bust() -> void:
	_bust_pixel_mode = not _bust_pixel_mode
	var pic := find_child("BustPic", true, false) as TextureRect
	if pic == null:
		return
	pic.texture = _current_bust_texture()
	# 过滤方式必须跟着素材走：像素图 NEAREST（否则整数倍放大后色块糊边），
	# 厚涂图 LINEAR（否则缩小后锯齿）。换图不换过滤 = 一眼糊或一眼毛刺。
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if _is_painted_bust(pic.texture) \
		else CanvasItem.TEXTURE_FILTER_NEAREST
	refresh_bust()


## 按当前素材/倍率上限重算一次尺寸。切模式、改倍率、改地台样式都走这里，
## 免得每种改动各写一遍"找节点再调 _fit_bust"。
func refresh_bust() -> void:
	var pic := find_child("BustPic", true, false) as TextureRect
	var box := find_child("BustBox", true, false) as Control
	var tag := find_child("NameTag", true, false) as Control
	var card := find_child("HeroCard", true, false) as Control
	if pic != null and box != null:
		_fit_bust(pic, box, tag, card)


## 像素小人倍率上限（0 = 自动）。见 _bust_scale_cap 的注释。
func set_bust_scale_cap(n: int) -> void:
	_bust_scale_cap = maxi(0, n)
	refresh_bust()


## 地台高度（0 = 不加台子，默认；14 = 薄台；26 = 厚台，小人被顶上去、头顶留白）。
## 改完必须 refresh_bust —— 小人的站立高度跟着台面走，不重算就会穿进台子里。
func set_stage_h(h: float) -> void:
	_stage_h = clampf(h, 0.0, 60.0)
	refresh_bust()


## 装备栏一侧的列：每格只有一个方形图标框，框外不再写位置名（用户要求去掉文字）。
## 空槽用"品类占位标识"（assets/icons_slots/<slot>.png，目前只做了 head）填形；
## 槽位名称改走悬停提示 tooltip —— 鼠标停上去才显示"头冠"。
func _build_equip_column(defs: Array, prefix: String, align_end := false) -> Control:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(44, 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	# **列容器本身必须放过鼠标**（不用 STOP）。它是在 HBox 里排在立绘卡片之后 add_child 的，
	# 绘制和拾取都压在上层；而姓名便签是故意探出卡片右边框的（用户要求"放在框外"），
	# 探出去那一段正好落进这一列的空白里 —— 容器若吃鼠标，点击就被它吞掉，
	# 表现就是"点朱瑶没反应"（实测 hovered 命中的是这列，不是便签）。
	# 设 IGNORE 只关掉"容器自身"这层，里面的槽位按钮照样能点（拾取先查子节点）。
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 删掉顶部反馈条后，槽位列只剩 200px 高而列容器被拉满，内容会全部顶在上半截。
	# 让内容在可用高度里垂直居中，左右两列和中间立绘看起来才平衡。
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in defs.size():
		var def: Dictionary = defs[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		# 行里只剩方框一个孩子：靠行的 alignment 贴边 —— 左列贴左、右列贴右。
		# 列被 stretch 拉宽时，方框就跟着往两侧走；BoxContainer 对单子项的
		# SHRINK_CENTER 不生效（实测会贴左），所以必须用 alignment。
		row.alignment = BoxContainer.ALIGNMENT_END if align_end else BoxContainer.ALIGNMENT_BEGIN
		# 行高由 26px 方框决定：左列 7×26 + 6×3 间距 = 200，整页约 262 < 内容区 268；
		# 右列加了「秘宝」后也是 7 格 = 200，两列底边齐平，不再左长右短。
		# 方框再大（30px 起）总高就超过 277，会把返回按钮挤出视图。
		row.custom_minimum_size = Vector2(0, 26)

		var box := Button.new()
		box.name = "EquipSlot_%s%d" % [prefix, i]
		box.custom_minimum_size = Vector2(26, 26)
		# 没有左侧文字后，方框交给 row.alignment 居中，左右两列看起来才对称。
		box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		box.focus_mode = Control.FOCUS_NONE
		box.add_theme_stylebox_override("normal", _box(SLOT_BG, SLOT_BORDER, 1, 2))
		box.add_theme_stylebox_override("hover", _box(Color("242017"), GOLD, 1, 2))
		box.add_theme_stylebox_override("pressed", _box(Color("2e281d"), GOLD, 1, 2))
		# 位置名不再画在框外，改成悬停提示：空槽提示"头冠"，穿着时提示"头冠 · 草帽"。
		box.tooltip_text = String(def["label"])
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)   # 必须铺满按钮，否则贴左上角导致图标偏左上
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(center)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(22, 22)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center.add_child(icon)
		row.add_child(box)

		var slot_id := String(def["slot"])
		box.pressed.connect(_on_equip_slot_pressed.bind(slot_id))
		# 悬停：空槽仍弹引擎小气泡写槽位名（那里没别的东西可介绍）；
		# 穿着东西时改弹和行囊装备同一张介绍卡（用户 2026-11-27 定）。
		box.mouse_entered.connect(_on_equip_slot_hover.bind(slot_id))
		box.mouse_exited.connect(_hide_tip)
		col.add_child(row)
		_equip_cells.append({"label": String(def["label"]), "slot": slot_id,
			"items": def["items"], "panel": box, "icon": icon, "item": ""})
	return col


## 点已穿的槽 = 问一句"是否卸下"，确认后才退回背包；空槽点了没反应。
func _on_equip_slot_pressed(slot_id: String) -> void:
	ask_wear("unequip", slot_id)


## 悬停已穿的槽：弹和行囊装备格同一张介绍卡（名字/品质/分类去向/主要属性/介绍）。
## 空槽不弹卡 —— 没东西可讲，槽位名交给引擎那个小气泡（tooltip_text）。
func _on_equip_slot_hover(slot_id: String) -> void:
	if equipment == null:
		return
	var worn := String(equipment.item_at(slot_id))
	if worn.is_empty():
		return
	_tip_token += 1
	_show_tip_later(_item_tip_text(worn), _tip_token)


## 点行囊里的装备格 = 问一句"是否穿戴"，确认后才交给 main 结算（背包 → 槽位）。
func _on_wear_item_pressed(item_id: String) -> void:
	ask_wear("equip", item_id)


# ---------------- 穿戴/卸下确认层 ----------------
## 独立的提醒面板：半透明遮罩 + 居中卡片，标题「穿戴装备 / 卸下装备」，
## 正文「是否穿戴「木剑」？」，两个按钮（穿戴/卸下 + 取消）。
## 挂 root 最上层，全屏遮住行囊面板，点遮罩空白也等于取消。
func _build_wear_confirm() -> Control:
	var layer := Control.new()
	layer.name = "WearConfirm"
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.visible = false

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.03, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_confirm_dim_input)
	layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)

	var card := PanelContainer.new()
	card.name = "WearConfirmCard"
	card.custom_minimum_size = Vector2(250, 0)
	card.add_theme_stylebox_override("panel", _box(Color("241f18"), GOLD, 2, 4))
	center.add_child(card)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 12)
	m.add_theme_constant_override("margin_right", 12)
	m.add_theme_constant_override("margin_top", 9)
	m.add_theme_constant_override("margin_bottom", 9)
	card.add_child(m)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	m.add_child(v)

	_confirm_title = _label("穿戴装备", 12, GOLD)
	_confirm_title.name = "WearConfirmTitle"
	_confirm_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_confirm_title)

	_confirm_text = _label("", 11, TEXT)
	_confirm_text.name = "WearConfirmText"
	_confirm_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_text.custom_minimum_size = Vector2(0, 16)
	v.add_child(_confirm_text)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 10)
	v.add_child(btns)

	_confirm_yes = _confirm_button("穿戴", true)
	_confirm_yes.name = "WearConfirmYes"
	_confirm_yes.pressed.connect(_on_confirm_yes)
	btns.add_child(_confirm_yes)

	var no := _confirm_button("取消", false)
	no.name = "WearConfirmNo"
	no.pressed.connect(close_wear_confirm)
	btns.add_child(no)
	return layer


## 确认层的按钮样式：确认键描金边，取消键用灰棕边，尺寸统一 74×24。
func _confirm_button(text: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(74, 24)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_stylebox_override("normal", _box(
		Color("3a3327") if primary else Color("24211b"),
		GOLD if primary else Color("4b4438"), 1, 3))
	b.add_theme_stylebox_override("hover", _box(Color("4a4030"), GOLD, 1, 3))
	b.add_theme_stylebox_override("pressed", _box(Color("54452d"), GOLD, 1, 3))
	b.add_theme_color_override("font_color", GOLD if primary else DIM)
	return b


## 弹确认框。action="equip" 时 id_or_slot 是物品 id；"unequip" 时是槽位 id。
## 空槽 / 槽位没东西时不弹（点了等于没点）。
func ask_wear(action: String, id_or_slot: String) -> void:
	if _confirm_root == null or equipment == null:
		return
	# 点格子时先把悬停介绍卡收掉：接着弹的是确认层，两层叠在一起像卡住了。
	_hide_tip()
	var item_id := id_or_slot
	if action == "unequip":
		item_id = equipment.item_at(id_or_slot)
		if item_id.is_empty():
			return
	elif inventory != null and inventory.count_of(item_id) <= 0:
		return
	var wear := action == "equip"
	_confirm_action = action
	_confirm_target = id_or_slot
	_confirm_title.text = "穿戴装备" if wear else "卸下装备"
	_confirm_yes.text = "穿戴" if wear else "卸下"
	# 文案统一写成问句，玩家一眼知道点下去会发生什么。
	_confirm_text.text = "是否%s「%s」？" % ["穿戴" if wear else "卸下", ItemDB.display_name(item_id)]
	_confirm_root.visible = true


## 关掉确认层并清掉待确认的操作（取消 / 点遮罩 / 切面板都用它）。
func close_wear_confirm() -> void:
	_confirm_action = ""
	_confirm_target = ""
	if _confirm_root != null:
		_confirm_root.visible = false


func _on_confirm_yes() -> void:
	var action := _confirm_action
	var target := _confirm_target
	close_wear_confirm()
	if not action.is_empty():
		wear_requested.emit(action, target)


## 点遮罩空白 = 取消（和"取消"按钮等价，避免误点后必须找按钮）。
func _on_confirm_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close_wear_confirm()


## 背包里所有能穿进槽位的物品（按槽位候选表判定，同 id 只出一格）。
##
## 这里**不能**按"槽位已穿着同 id 就跳过"过滤：槽位只存 id 不存实例，
## 玩家完全可能穿一把木剑、包里再放两把（买多了/打怪掉的）。旧写法用
## `equipment.has_equipped(id)` 排除，会把背包里真正多余的同类一起吃掉，
## 表现就是"物品页装备分类里明明有木剑×2，装备栏的行囊装备却是空的"。
## 穿上时 main 会先把槽位旧物退回背包再扣掉新物（数量守恒），所以背包里的
## 每一件都是真实存在、没在身上的，全部列出来才对。
func _wearable_in_bag() -> Array:
	var ids := []
	for s in inventory.slots:
		if s.is_empty() or int(s["count"]) <= 0:
			continue
		var id := String(s["id"])
		if equipment == null:
			continue
		if equipment.slot_of(id).is_empty():
			continue
		if not ids.has(id):
			ids.append(id)
	return ids


## 模块顶部常驻分类按钮（和物品页 Category 栏同款样式）。
func _char_tab_button(text: String, active: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(42, 22)
	b.add_theme_font_size_override("font_size", 10)
	b.add_theme_stylebox_override("normal", _box(Color("3a3327") if active else Color("24211b"),
		GOLD if active else Color("4b4438"), 1, 2))
	b.add_theme_stylebox_override("hover", _box(Color("3d3629"), Color("9d8a61"), 1, 2))
	b.add_theme_stylebox_override("pressed", _box(Color("4d3f2a"), GOLD, 1, 2))
	b.add_theme_color_override("font_color", GOLD if active else DIM)
	return b


## 点顶部栏切下方内容：两个按钮永远可见，选中项高亮，内容区只切 visible。
func _on_char_tab(which: String) -> void:
	close_wear_confirm()   # 切子视图时把未确认的对话框收掉，别让它跨页挡着
	_hide_tip()            # 悬停介绍卡同理：切走时鼠标不会发 mouse_exited，得手动收
	var equip: bool = which == "装备栏"
	_char_stats.visible = not equip
	_char_equip.visible = equip
	for e in _char_tab_buttons:
		var on: bool = String(e["id"]) == which
		var b: Button = e["button"]
		b.add_theme_stylebox_override("normal", _box(Color("3a3327") if on else Color("24211b"),
			GOLD if on else Color("4b4438"), 1, 2))
		b.add_theme_color_override("font_color", GOLD if on else DIM)
	if equip:
		_refresh_equip()


## 兼容旧调用（调试开关/自检里用了这两个名字），现在都走顶部栏切换。
func _on_equip_open() -> void:
	_on_char_tab("装备栏")


func _on_equip_back() -> void:
	_on_char_tab("属性")


## 常驻左栏·我的侠客：六个同款方框，左边头像位留空，右边只写姓名。
## 第一格是朱瑶，其余五格空位写"暂无侠客"；两页共用，切页不动它。
func _build_party_column() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(120, PAGE_H)
	card.add_theme_stylebox_override("panel", _box(INNER, Color("4b4438"), 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 6)
	m.add_theme_constant_override("margin_right", 6)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	m.add_child(v)

	var title := _label("我的侠客", 11, GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	v.add_child(_build_party_row(String(PROFILE_SCRIPT.NAME), false))
	for i in 5:
		v.add_child(_build_party_row("暂无侠客", true))
	return card


## 一格侠客：左框留空（暂不接头像），右侧只有姓名一行。
func _build_party_row(who: String, empty: bool) -> Control:
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(0, 32)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_stylebox_override("panel", _box(
		Color("2b2820") if not empty else Color("1a1814"),
		GOLD if not empty else Color("363129"), 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 4)
	m.add_theme_constant_override("margin_right", 4)
	m.add_theme_constant_override("margin_top", 3)
	m.add_theme_constant_override("margin_bottom", 3)
	row.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	m.add_child(h)

	# 头像位只留一个空方框，不塞 TextureRect / 占位图
	var face := PanelContainer.new()
	face.custom_minimum_size = Vector2(26, 26)
	face.add_theme_stylebox_override("panel", _box(SLOT_BG, Color("4b4438"), 1, 2))
	h.add_child(face)

	var nm := _label(who, 11, GOLD if not empty else Color("6f6858"))
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(nm)
	return row


## 中栏：六维属性雷达图。六行列表换成六边形雷达图，六个顶点外侧各挂一个
## "属性名 + 数值 + 加号"按钮，点一下加一点（和旧版整行按钮同一套交互）。
## radar.rows 兼容 _attr_rows 结构，自检与刷新逻辑照旧。
func _build_ch_attributes() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(244, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box(INNER, Color("4b4438"), 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 9)
	m.add_theme_constant_override("margin_right", 9)
	m.add_theme_constant_override("margin_top", 7)
	m.add_theme_constant_override("margin_bottom", 7)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	m.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	head.add_child(_label("六维属性", 13, GOLD))
	_points_label = _label("可分配 6 点", 10, Color("9fd18a"))
	_points_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_points_label)
	v.add_child(head)

	# 分类栏已提到模块顶部常驻；本卡只放属性内容。
	# 原来这行是"加点只作记录，暂不影响玩法"；现在等级自动成长已并进二级属性，
	# 直接把位置让给等级/经验，残缺点数看右上角"可分配"就够。
	_level_label = _label("Lv.1 · 经验 0 / 100", 9, Color("9fd18a"))
	v.add_child(_level_label)

	var line := ColorRect.new()
	line.color = Color("4b4438")
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)

	# 雷达图吃满剩余高度：标题/提示/分隔线在上，下面整块画六边形。
	var radar := preload("res://scripts/stat_radar.gd").new()
	radar.name = "StatRadar"
	radar.custom_minimum_size = Vector2(220, 176)
	radar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	radar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	radar.add_requested.connect(_on_attr_add)
	v.add_child(radar)
	# 先入树再 setup：_place_labels 要读到容器分配后的 size
	radar.setup(attributes, ATTRIBUTES_SCRIPT.ORDER, ATTRIBUTES_SCRIPT.NAMES)
	_stat_radar = radar
	_attr_rows = radar.rows
	return card


## 右栏：人物介绍（来处 / 年岁 / 性格 + 小传）+ 天赋。
## 原来的「江湖履历」（铜钱/行囊/任务/图鉴）与「行头」（身上穿着的装备名）都删了：
## 那几个数字在物品页、任务页、图鉴里各有一份，放这里既重复又不回答"我是谁"。
## 文案全部在 scripts/profile.gd，这一层只管排版。
func _build_ch_record() -> Control:
	var col := VBoxContainer.new()
	col.name = "ProfileColumn"
	col.custom_minimum_size = Vector2(184, 0)
	col.add_theme_constant_override("separation", 6)
	col.add_child(_build_profile_intro())
	col.add_child(_build_talent_card())
	return col


## 介绍卡：三行字段 + 一段小传。小传用固定小 minimum 的 View 包住再 FULL_RECT + autowrap，
## 否则无宽度时 Label 的 minimum 会算成整段文字宽，把六维雷达挤窄（上次行头就踩过这个坑）。
func _build_profile_intro() -> Control:
	var card := PanelContainer.new()
	card.name = "ProfileCard"
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box(INNER, Color("4b4438"), 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	m.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	head.add_child(_label("人物介绍", 12, GOLD))
	var who := _label(String(PROFILE_SCRIPT.NAME), 10, Color("9fd18a"))
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(who)
	v.add_child(head)

	var line := ColorRect.new()
	line.color = Color("4b4438")
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)

	# 字段两列：左列二字标签（灰）、右列内容（正文色）。GridContainer 让三行自动对齐。
	var grid := GridContainer.new()
	grid.name = "ProfileFields"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 3)
	for f in PROFILE_SCRIPT.FIELDS:
		var k := _label(String(f["label"]), 9, Color("8d8676"))
		k.custom_minimum_size = Vector2(26, 0)
		grid.add_child(k)
		var value_lb := _label(String(f["value"]), 10, TEXT)
		if String(f["label"]) == "年岁":
			_age_label = value_lb   # 静态文案仍在 profile.gd，这里只覆盖显示值
		grid.add_child(value_lb)
	v.add_child(grid)

	var gap := ColorRect.new()
	gap.color = Color("4b4438")
	gap.custom_minimum_size = Vector2(0, 1)
	v.add_child(gap)

	var bio_view := Control.new()
	bio_view.name = "ProfileBio"
	bio_view.custom_minimum_size = Vector2(0, 40)   # 约三行：小传再长就多占，天赋卡会被挤出面板
	bio_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bio_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(bio_view)
	var bio := _label(String(PROFILE_SCRIPT.BIO), 10, Color("c9c0aa"))
	bio.name = "ProfileBioText"
	bio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bio.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	bio.set_anchors_preset(Control.PRESET_FULL_RECT)   # 铺满才有正确宽度折行，且不撑大上层
	bio_view.add_child(bio)
	return card


## 天赋卡：一行一条（小方块 + 名 + 一句短说明）。
## 竖向两行排不下 —— 右栏可用高度只够"介绍三行字段 + 一段小传 + 三条天赋"，
## 每条天赋按两行算会多出 40 多像素，最后一条会被面板底部切掉（实测过）。
## 底部脚注照六维那句的口径写"暂未接入玩法"，不能让人以为已经有加成。
func _build_talent_card() -> Control:
	var card := PanelContainer.new()
	card.name = "TalentCard"
	card.add_theme_stylebox_override("panel", _box(INNER, Color("4b4438"), 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_right", 8)
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 6)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	m.add_child(v)

	var head := HBoxContainer.new()
	head.add_child(_label("天赋", 12, GOLD))
	var n := _label("%d 项" % PROFILE_SCRIPT.TALENTS.size(), 9, Color("8d8676"))
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(n)
	v.add_child(head)

	for t in PROFILE_SCRIPT.TALENTS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		# 小方块当项目符号：比"◆"稳，不受字体缺字影响
		var dot := ColorRect.new()
		dot.color = GOLD
		dot.custom_minimum_size = Vector2(3, 3)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(dot)
		# 名字锁 44px 一列，三条说明左端对齐；说明超长直接裁，不撑宽卡片
		var nm := _label(String(t["name"]), 10, TEXT)
		nm.custom_minimum_size = Vector2(44, 0)
		row.add_child(nm)
		var desc := _label(String(t["desc"]), 9, Color("8d8676"))
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc.clip_text = true
		row.add_child(desc)
		v.add_child(row)

	v.add_child(_label(String(PROFILE_SCRIPT.TALENT_NOTE), 9, Color("6f6858")))
	return card


## 顶部分类行：八个按钮恢复原来的 42px 宽；横跨整块模块所以放得下。
func _build_category_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 2)
	bar.custom_minimum_size = Vector2(0, 24)
	for c in CATEGORIES:
		var b := Button.new()
		b.text = String(c["label"])
		b.custom_minimum_size = Vector2(42, 22)
		# 通栏后不要被空余宽度拉宽，保持和原来一样的 42px 按钮
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.add_theme_font_size_override("font_size", 10)
		var active: bool = c["id"] == _cat
		b.add_theme_stylebox_override("normal", _box(Color("3a3327") if active else Color("24211b"),
			GOLD if active else Color("4b4438"), 1, 2))
		b.add_theme_stylebox_override("hover", _box(Color("3d3629"), Color("9d8a61"), 1, 2))
		b.add_theme_stylebox_override("pressed", _box(Color("4d3f2a"), GOLD, 1, 2))
		b.add_theme_color_override("font_color", GOLD if active else DIM)
		b.pressed.connect(_on_category.bind(String(c["id"])))
		bar.add_child(b)
		_cat_buttons.append({"id": c["id"], "button": b})
	return bar


## 小分类行：大分类下面一排更小的标签（全部 / 武器 / 衣甲 …）。
## 内容跟着大分类变，所以按钮直接重建（每类最多 5 个，比"预先建满再藏一半"省心）。
## 高度只有 18 —— 物品页内容区高度固定，这一行是从格子区里让出来的，不能占太多。
func _build_sub_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.name = "SubCatBar"
	bar.add_theme_constant_override("separation", 2)
	bar.custom_minimum_size = Vector2(0, 18)
	_sub_bar = bar
	_rebuild_sub_bar()
	return bar


func _rebuild_sub_bar() -> void:
	if _sub_bar == null:
		return
	for ch in _sub_bar.get_children():
		_sub_bar.remove_child(ch)
		ch.call_deferred("free")
	_sub_buttons.clear()
	# 「全部」由界面补，不写进 ItemMeta.SUBGROUPS（否则每类都要抄一遍）
	var defs: Array = [{"id": "all", "label": "全部"}]
	defs.append_array(ItemMeta.subgroups_of(_cat))
	# 秘籍这一排有 10 个标签（全部 + 内功 + 八门武功），统一 34px 会顶到页面右边界。
	# 按标签数反算宽度：整排控制在 ~300px 内，34 是上限（两个字放得下），24 是下限。
	var chip_w := clampi(int(floor(300.0 / float(defs.size()))) - 2, 24, 34)
	for d in defs:
		var b := Button.new()
		b.text = String(d["label"])
		b.custom_minimum_size = Vector2(chip_w, 18)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 9)
		b.pressed.connect(_on_sub_category.bind(String(d["id"])))
		_sub_bar.add_child(b)
		_sub_buttons.append({"id": String(d["id"]), "button": b})
	_refresh_sub_bar()


## 小标签样式比大分类更"轻"：暗底、细边、字号 9，选中才描金。
## 宽度由 _rebuild_sub_bar 按标签数反算（都两个字，等宽才整齐）。
func _sub_chip(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := _box(bg, border, 1, 2)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	return sb


func _refresh_sub_bar() -> void:
	for e in _sub_buttons:
		var b: Button = e["button"]
		var on := String(e["id"]) == _sub
		b.add_theme_color_override("font_color", GOLD if on else Color("8a8271"))
		b.add_theme_stylebox_override("normal",
			_sub_chip(Color("332d23") if on else Color("1d1b16"), GOLD if on else Color("3a352c")))
		b.add_theme_stylebox_override("hover", _sub_chip(Color("3d3629"), Color("9d8a61")))
		b.add_theme_stylebox_override("pressed", _sub_chip(Color("4d3f2a"), GOLD))


func _on_sub_category(id: String) -> void:
	var same := id == _sub
	_sub = id
	_selected = -1
	_refresh()
	# 换小分类也默认选中该分类下第一个物品，详情卡不空着
	_select_first_item()
	# _refresh 会清空状态条，反馈必须放在它之后（同 _on_category）
	if same:
		_status.text = "「%s」已是当前小分类" % ItemMeta.sub_label_of(_cat, id)


func _build_center() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	# 显式锁住六列格子的宽度：分类行独占顶部后，详情卡在下面一行占右列，
	# 这里不锁的话中间栏会被压窄，第 6 列会被详情卡盖住。
	v.custom_minimum_size = Vector2(GRID_W, 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL

	# 容量做大以后格子数会超过面板高度，套一层 ScrollContainer 让它能上下翻。
	# 横向滚动关掉：列数固定 6，宽度交给容器算，免得左右也能拖。
	var scroll := ScrollContainer.new()
	scroll.name = "BagScroll"
	# grid 直接当 scroll 的子级：ScrollContainer 的滚动范围取决于直接子级的 size。
	# 旧版中间垫了个 minimum 只有 40 的普通 Control 当 viewport，scroll 误以为内容
	# 只有 40 高 → v_scroll_range=0 → 鼠标滚轮/拖动完全没反应。去掉垫层后 grid 的
	# 真实高度(10 行≈436)被 scroll 看到，滚动恢复。外框由上层普通 Control 的 stack
	# 锁死高度，grid 撑大的是 scroll 内部内容，不会撑大模块外框。
	scroll.custom_minimum_size = Vector2(0, 120)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_hide_scrollbar(scroll)

	var grid := GridContainer.new()
	grid.name = "Grid"
	grid.columns = GRID_COLS
	grid.custom_minimum_size = Vector2(GRID_W, 0)
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(grid)
	_build_slots(grid)
	return v


func _build_slots(grid: GridContainer) -> void:
	for c in grid.get_children():
		c.queue_free()
	_slots.clear()
	for i in inventory.cat_cap:
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		panel.add_theme_stylebox_override("panel", _box(SLOT_BG, SLOT_BORDER, 1, 2))
		panel.gui_input.connect(_on_slot_input.bind(i))

		var body := Control.new()
		body.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(body)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# 图标是 32×32 的像素画，**必须 1:1 直显**（ICON_SIZE=32，格子 38 左右各留 3px）。
		# 2026-11-27 之前是 24px（0.75 倍最近邻缩放），会把 1px 描边打碎成断点、
		# 让 青布软甲 / 安绳佩链 这类细描边的图看着"像没抠干净"。像素画只用整数倍。
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = (Vector2(SLOT_SIZE, SLOT_SIZE) - Vector2(ICON_SIZE, ICON_SIZE)) * 0.5
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(icon)

		var count := _label("", 10, Color("f2e6c8"))
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		count.add_theme_color_override("font_outline_color", Color("12140f"))
		count.add_theme_constant_override("outline_size", 3)
		count.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		count.offset_left = -22
		count.offset_top = -13
		count.offset_right = -3
		count.offset_bottom = -2
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(count)

		grid.add_child(panel)
		_slots.append({"panel": panel, "icon": icon, "count": count})


func _build_detail() -> Control:
	var card := PanelContainer.new()
	card.name = "ItemDetail"   # 测试按名字找它，确认卡里没再长出按钮
	# 分类行已经独占最上面一排，详情卡在下面那一行里恢复撑满高度；
	# 宽度仍只取右列，minimum 150 保证分类行以下不会被挤出框外。
	card.custom_minimum_size = Vector2(150, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box(INNER, Color("4b4438"), 1, 3))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 10)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_right", 10)
	m.add_theme_constant_override("margin_bottom", 8)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	m.add_child(v)

	# 名字行：左名字、右品质签（同一行）。用户 2026-11-26 要求品质从下面那行挪到名字右侧，
	# 并带上对应品质色。原名行是"包一层 Control 切断 minimum"的写法，这里保留这层、
	# 里面换成 HBox —— 名字最多 4 字、品质签最多 6 字，加起来不会超过详情栏 150 的下限；
	# 万一以后有长名字，名字侧 clip_text + 省略号兜住，不会把详情栏撑宽。
	var name_view := Control.new()
	name_view.custom_minimum_size = Vector2(0, 20)
	name_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(name_view)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	name_view.add_child(name_row)
	_d_name = _label("物品", 15, TEXT)
	_d_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_d_name.clip_text = true
	_d_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_row.add_child(_d_name)
	_d_quality = _label("", 10, DIM)
	_d_quality.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_d_quality.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_row.add_child(_d_quality)

	# 名字下面**只剩分类**：持有数量、买卖价一律不写（用户 2026-11-26）。
	# 还留着这一行是因为"这是装备还是材料"仍然是有用信息，而且它用的是小字暗色，
	# 不抢名字和品质的视线。
	var meta_view := Control.new()
	meta_view.custom_minimum_size = Vector2(0, 14)
	meta_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(meta_view)
	_d_meta = _label("", 10, DIM)
	_d_meta.set_anchors_preset(Control.PRESET_FULL_RECT)
	meta_view.add_child(_d_meta)

	var line := ColorRect.new()
	line.color = Color("4b4438")
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)

	_d_stat_title = _label("主要属性", 10, GOLD)
	v.add_child(_d_stat_title)
	# 「主要属性」下面这块是**留给属性条目**的（用户："中间留着写属性的空间"）。
	# 眼下 ItemDB 还没有攻击/防御这类字段，所以它是空的 —— 空着也要占住位置，
	# 介绍才会被压到下面去。以后有数据，直接
	#   _d_stats.add_child(_label("攻击 +2", 10, TEXT))
	# 就行，布局不用再改。
	_d_stats = VBoxContainer.new()
	_d_stats.name = "DetailStats"
	_d_stats.add_theme_constant_override("separation", 2)
	_d_stats.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_d_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_d_stats)

	# 属性区和介绍之间再拉一条**更暗**的细线：没有它，属性区那几十像素空白会像"排版漏空"，
	# 有线才读得出一上一下是两个模块。比主分隔线暗一档，不跟标题抢。
	_d_stat_divider = ColorRect.new()
	_d_stat_divider.color = Color("3a3529")
	_d_stat_divider.custom_minimum_size = Vector2(0, 1)
	v.add_child(_d_stat_divider)

	# 介绍放在属性模块**下面**（用户 2026-11-26 定）。原来它紧跟着「主要属性」标题，
	# 那块位置现在归属性条目了。固定下限 + 超出滚动：长介绍不会把详情栏撑出外框。
	var desc_scroll := ScrollContainer.new()
	desc_scroll.custom_minimum_size = Vector2(0, 52)
	desc_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(desc_scroll)
	_hide_scrollbar(desc_scroll)
	var desc_view := Control.new()
	desc_view.custom_minimum_size = Vector2(0, 40)
	desc_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_scroll.add_child(desc_view)
	_d_desc = _label("", 11, TEXT)
	_d_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_desc.custom_minimum_size = Vector2(0, 40)
	_d_desc.set_anchors_preset(Control.PRESET_FULL_RECT)   # 铺满 desc_view 才有正确宽度做 autowrap
	desc_view.add_child(_d_desc)

	# 详情卡底部：只对秘籍显形的「学习武功」（用户 2026-11-28 要求）。
	# 四种状态样式全自绘、尺寸一致，避免禁用态回落默认主题把卡片撑高。
	_d_learn = _detail_action_button("学习武功", _on_learn_pressed)
	_d_learn.name = "LearnMartial"
	v.add_child(_d_learn)

	# 详情卡底部：只对消耗品显形的「使用」（用户 2026-12-01 要求）。
	# 和「学习武功」同一套样式同一位置 —— 一个属于秘籍、一个属于消耗品，不会同时出现。
	_d_use = _detail_action_button("使用", _on_use_pressed)
	_d_use.name = "UseItem"
	v.add_child(_d_use)

	# 详情卡底部的「收起行囊」按钮已删（用户 2026-11-26）。
	# 关行囊走键盘：B 开/关，Esc 关。介绍区上面带 EXPAND，按钮腾出来的 26+6px
	# 会直接补给介绍，长文案不用再滚那么早。
	return card


## 详情卡底部的动作按钮（学习武功 / 使用）：四种状态样式全自绘、尺寸一致，
## 免得禁用态回落到默认主题把卡片撑高（这条是 2026-11-28 踩过的）。
func _detail_action_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 24)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_stylebox_override("normal", _box(Color("2a241b"), GOLD, 1, 3))
	b.add_theme_stylebox_override("hover", _box(Color("3a3327"), GOLD, 1, 3))
	b.add_theme_stylebox_override("pressed", _box(Color("1f1b14"), GOLD, 1, 3))
	b.add_theme_stylebox_override("disabled", _box(Color("241f18"), Color("4b4438"), 1, 3))
	b.add_theme_color_override("font_color", GOLD)
	b.add_theme_color_override("font_hover_color", TEXT)
	b.add_theme_color_override("font_pressed_color", TEXT)
	b.add_theme_color_override("font_disabled_color", DIM)
	b.text = text
	b.visible = false
	b.pressed.connect(cb)
	return b


func _build_bottom() -> Control:
	var bar := HBoxContainer.new()
	bar.custom_minimum_size = Vector2(0, 20)
	bar.add_theme_constant_override("separation", 4)
	# 五段常驻数值：铜钱 / 心情 / 体力 / 声望 / 灵石（用户 17:53 + 17:59 指定）
	for i in range(5):
		if i > 0:
			bar.add_child(_label("·", 9, DIM))
		var lb := _label("", 10, TEXT)
		_status_labels.append(lb)
		bar.add_child(lb)
	_status = StatusProxy.new()
	_status.target = self
	refresh_status_values()
	return bar


## 底栏五段刷新：数据由 main 的 status_provider 给，界面只负责画。
func refresh_status_values() -> void:
	if _status_labels.is_empty() or not status_provider.is_valid():
		return
	var segs: Array = status_provider.call()
	for i in range(_status_labels.size()):
		var lb: Label = _status_labels[i]
		if i >= segs.size():
			lb.text = ""
			continue
		var d: Dictionary = segs[i]
		lb.text = String(d.get("text", ""))
		lb.add_theme_color_override("font_color", d.get("color", TEXT))


## 原 _status.text = ... 的反馈不再占底栏，统一转地图提示。
func _forward_feedback(text: String) -> void:
	if toast_callback.is_valid():
		toast_callback.call(text)


## 年龄：开场 18 岁，每 365 游戏日 +1。中文数字读起来像「十八」。
func _refresh_age() -> void:
	if _age_label == null or not age_provider.is_valid():
		return
	_age_label.text = _chinese_number(int(age_provider.call()))


func _chinese_number(n: int) -> String:
	if n <= 0:
		return "零"
	if n > 99:
		return str(n)
	const DIGITS := ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
	if n < 10:
		return DIGITS[n]
	var tens := n / 10
	var ones := n % 10
	return ("十" if tens == 1 else DIGITS[tens] + "十") + (DIGITS[ones] if ones > 0 else "")


func _label(text: String, size: int, color: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	lb.add_theme_color_override("font_outline_color", Color("100f0c"))
	lb.add_theme_constant_override("outline_size", 2)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lb


func _box(bg: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	return sb


## 侧边滚动条隐藏，但保留滚轮/拖动滚动能力（SHOW_NEVER 不是 DISABLED）。
## 不用 sb.visible=false —— ScrollContainer 布局时会按 scroll_mode 把它重新显示出来。
func _hide_scrollbar(scroll: ScrollContainer) -> void:
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER


# ---------------- 刷新 ----------------
func _refresh() -> void:
	# 等级行放在最前：下面有 _slots 为空就 return 的早退分支，别让它把等级刷新漏掉
	_refresh_level()
	# 买了背篓（或读档还原了更大的包）后格数会变，格子数量不能跟着变就得重搭
	if _slots.size() != inventory.cat_cap:
		var grid: GridContainer = find_child("Grid", true, false)
		if grid != null:
			_build_slots(grid)
	if _slots.is_empty():
		return

	# 背包自动整理会把物品往前挪，先按 id 把选中项找回来再画高亮和详情
	_resync_selected()

	var rng := inventory.cat_range(_cat)
	for i in _slots.size():
		var s: Dictionary = _slots[i]
		var gidx := rng.x + i
		var item: Dictionary = inventory.slots[gidx] if gidx < inventory.slots.size() else {}
		var icon: TextureRect = s["icon"]
		var count: Label = s["count"]
		var panel: PanelContainer = s["panel"]
		var visible_slot := true
		var qcolor := SLOT_BORDER
		if item.is_empty():
			icon.texture = null
			count.text = ""
		else:
			var id := String(item["id"])
			icon.texture = ItemDB.icon(id)
			var n := int(item["count"])
			count.text = str(n) if n > 1 else ""
			# 大分类 + 小分类两级过滤。小分类为"全部"时只看大分类。
			visible_slot = String(CATEGORY_OF.get(id, "other")) == _cat \
				and (_sub == "all" or ItemMeta.sub_of(id) == _sub)
			# 有物品：边框用品质色；凡品/武学保持默认棕边，不额外染色
			if QualityDB.has_quality(id) and QualityDB.tier_of(id) != QualityDB.DEFAULT_TIER:
				qcolor = QualityDB.color_of(id)
		panel.visible = visible_slot
		# 选中只换边框颜色，不改宽度/缩放 —— 用户要求选中时图标不要"变大"
		var selected := gidx == _selected and not item.is_empty()
		# 宽度恒为 1：选中只换颜色，不变粗（用户要求 + shop-test 断言）
		panel.add_theme_stylebox_override("panel", _box(SLOT_BG, SEL_BORDER if selected else qcolor, 1, 2))

	for e in _cat_buttons:
		var b: Button = e["button"]
		var on: bool = e["id"] == _cat
		# 不能 disabled：当前分类的按钮也要能点（点了给一句反馈），
		# 否则用户以为按钮坏了 —— 之前设 disabled 就是这个问题
		b.add_theme_color_override("font_color", GOLD if on else DIM)
		# 底色高亮也要跟着 _cat 走 —— 构建后靠调试开关切分类时不能只换字色
		b.add_theme_stylebox_override("normal", _box(Color("3a3327") if on else Color("24211b"),
			GOLD if on else Color("4b4438"), 1, 2))

	# 小分类高亮跟着 _sub 走（构建后靠调试开关切分类时也要对）
	_refresh_sub_bar()

	# 底部是常驻五数值，不再留空给反馈（反馈走地图 toast）
	refresh_status_values()
	_refresh_age()
	_refresh_detail()
	_refresh_char_page()
	_refresh_derived()
	_refresh_martial()
	_refresh_equip()
	_refresh_ability()
	_refresh_relation()
	_refresh_journal()
	_refresh_tabs()


## 江湖事页刷新：journal 由 main 注入，UI 只画；进页/追踪/存档变化都会重画。
func _refresh_journal() -> void:
	if _journal_page == null:
		return
	if journal != null and _journal_page.get("journal") != journal:
		_journal_page.call("setup", journal, toast_callback,
			_on_journal_open_relation, _journal_npc_name)
	if _page == "记事" and _journal_page.has_method("refresh"):
		_journal_page.call("refresh")


## 详情关联人物点击：转发给 main（关系页跳转或"还没结识"提示都归 main）。
func _on_journal_open_relation(npc_id: String) -> void:
	if _journal_open_relation_callback.is_valid():
		_journal_open_relation_callback.call(npc_id)
	else:
		_status.text = "关系页跳转由游戏主逻辑处理（本次未接）"


func _journal_npc_name(npc_id: String) -> String:
	if _journal_name_callback.is_valid():
		return String(_journal_name_callback.call(npc_id))
	return npc_id


## 关系页刷新：数据由 main 注入 relationship，控件自己按发现制画树/列表/详情。
## 只在关系页可见时重画（其它页的操作不牵动它，进页时 _on_tab_pressed 会再刷一次）。
func _refresh_relation() -> void:
	if _relation_page == null:
		return
	# main 可能在 _build_ui 之后才注入 relationship（注入时序取决于调用方），此处同步一次
	if relationship != null and _relation_page.get("rel") != relationship:
		_relation_page.call("setup", relationship, inventory, toast_callback)
	if _page == "关系" and _relation_page.has_method("refresh"):
		_relation_page.call("refresh")


## 关系页送礼请求：转发给 main（扣物品 + 加好感 + 存档都在 main）。
func _on_relation_gift(npc_id: String, item_id: String) -> void:
	# main 注入的回调优先；没注入就给一句实话，不静默吃掉
	if _relation_gift_callback.is_valid():
		_relation_gift_callback.call(npc_id, item_id)
	else:
		_status.text = "送礼功能由游戏主逻辑处理（本次未接）"


## 关系页交谈/切磋/邀请请求：本期转发给 main 给占位反馈，后续接对话/战斗。
func _on_relation_talk(npc_id: String, action: String) -> void:
	if _relation_talk_callback.is_valid():
		_relation_talk_callback.call(npc_id, action)
	else:
		_status.text = "「%s」%s" % [npc_id, action]


## 角色页刷新：六维数值 / 剩余点数 + 雷达重绘。
## 右栏的人物介绍与天赋是静态文案（scripts/profile.gd），没有要刷的实时数据 ——
## 原来的铜钱/行囊/任务/图鉴计数已随"江湖履历"一起删掉。
## 注意：加号显隐不在这个循环里做。`_stat_radar.refresh()` 会走
## `stat_radar.gd::_refresh_values()`，由那里统一按 `can_allocate()` 决定
## "禁用按钮 + 藏加号"，避免两处各写一套判断日后漂移。
func _refresh_char_page() -> void:
	if attributes == null:
		return
	for e in _attr_rows:
		var id := String(e["id"])
		var val: Label = e["value"]
		var add: Button = e["add"]
		val.text = str(attributes.value(id))
		add.disabled = not attributes.can_allocate(id)
	_points_label.text = "可分配 %d 点" % attributes.points
	# 雷达多边形跟着数值重绘（标签文字/disabled 上面已由同一份 rows 更新）
	if _stat_radar != null and _stat_radar.has_method("refresh"):
		_stat_radar.refresh()


## 空槽的品类占位标识：assets/icons_slots/<slot_id>.png（32×32 像素图，与实物图标同画风）。
## 做一张放一张 —— 没有图的槽返回 null、保持空框，不会报错，后续补齐直接生效。
func _slot_placeholder(slot_id: String) -> Texture2D:
	var path := "res://assets/icons_slots/%s.png" % slot_id
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## 武学技能图标：assets/icons_skill/<武学 id>.png（32×32，圆形槽专用）。
## 与 assets/icons/ 里的秘籍书封面分开存 —— 行囊/详情卡露的是"书"，武学页露的是"招式"。
## 没有图就返回 null，circle_icon 退回画空圈，不会报错；补齐直接生效。
const SKILL_ICON_DIR := "res://assets/icons_skill/"

func _skill_icon(id: String) -> Texture2D:
	var path := SKILL_ICON_DIR + id + ".png"
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


## 装备栏刷新：槽位图标直接读 Equipment 的真实穿着状态（不再靠 count_of 猜）。
## 右侧列表重建为"背包里可穿、且没穿着"的物品，点一下发穿上请求。
## 品质边框色：良品及以上返回档位色；凡品/武学不染色，退回调用方给的默认边。
## 物品页、商店、装备槽、行囊装备共用这一处判断，免得四处各抄一份 if 后改漏。
func _quality_border(id: String, plain := SLOT_BORDER) -> Color:
	if QualityDB.has_quality(id) and QualityDB.tier_of(id) != QualityDB.DEFAULT_TIER:
		return QualityDB.color_of(id)
	return plain


func _refresh_equip() -> void:
	# 行囊装备格等下会被整批重建：旧格子不会发 mouse_exited，弹窗得先收掉，
	# 否则穿脱/整理一次就留一张介绍卡浮在那儿。
	_hide_tip()
	for c in _equip_cells:
		var icon: TextureRect = c["icon"]
		var panel: Button = c["panel"]
		var worn: String = equipment.item_at(String(c["slot"])) if equipment != null else ""
		c["item"] = worn
		if worn.is_empty():
			# 空槽放该槽位的品类占位标识（assets/icons_slots/<slot_id>.png，14 格全有图）。
			# 缺图的槽仍退回空框（ResourceLoader.exists 探测），不会报错。
			# 占位图再压一点透明度，和"真穿上了"的实物图标区分开。
			icon.texture = _slot_placeholder(String(c["slot"]))
			icon.modulate = Color(1, 1, 1, 0.62)
			panel.add_theme_stylebox_override("normal", _box(SLOT_BG, SLOT_BORDER, 1, 2))
			panel.tooltip_text = String(c["label"])
		else:
			icon.texture = ItemDB.icon(worn)
			icon.modulate = Color(1, 1, 1, 1)
			# 穿上后边框跟着物品品质走（良品绿、优品蓝……），不再一律描金：
			# 金边只能表达"这格有东西"，品质色还能顺手说明是什么档次。
			# 凡品不染品质色（规则和物品页一致），改用比空槽亮一档的棕，靠深浅区分空/满。
			panel.add_theme_stylebox_override("normal", _box(SLOT_BG, _quality_border(worn, WORN_PLAIN_BORDER), 1, 2))
			# 穿着东西时不再挂引擎小气泡：悬停改弹同一张介绍卡（见 _on_equip_slot_hover），
			# 两个一起弹会一个压一个。
			panel.tooltip_text = ""

	if _wear_grid == null:
		return
	for ch in _wear_grid.get_children():
		_wear_grid.remove_child(ch)
		# 不能在按钮 pressed 信号里同步 free 它自己（会报 locked object）；延迟释放。
		ch.call_deferred("free")
	for id in _wearable_in_bag():
		var b := Button.new()
		b.name = "WearItem_%s" % id
		b.custom_minimum_size = Vector2(38, 38)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", _box(SLOT_BG, _quality_border(id), 1, 2))
		b.add_theme_stylebox_override("hover", _box(Color("242017"), GOLD, 1, 2))
		b.add_theme_stylebox_override("pressed", _box(Color("2e281d"), GOLD, 1, 2))
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)   # 铺满按钮，图标才在格子里居中
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(center)
		var icon := TextureRect.new()
		# 同上：像素画只做 1:1（按钮 38×38，图标 32 左右各留 3px）。原来 26px 是 0.8125 倍缩放。
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = ItemDB.icon(id)
		center.add_child(icon)
		# 背包里有同款多件时右下角标数量，否则玩家看到一格会以为只有一把。
		var n: int = inventory.count_of(String(id))
		if n > 1:
			var cnt := _label(str(n), 9, Color("f2e6c8"))
			cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			cnt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			cnt.add_theme_color_override("font_outline_color", Color("12140f"))
			cnt.add_theme_constant_override("outline_size", 3)
			cnt.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
			cnt.offset_left = -22
			cnt.offset_top = -13
			cnt.offset_right = -3
			cnt.offset_bottom = -2
			b.add_child(cnt)
		# 悬停走自绘介绍卡（用户 2026-11-27 要求"行囊装备也加介绍"）：
		# 名字/品质/数值/介绍全在一张卡里，引擎默认 tooltip 那截黑气泡不用了。
		b.mouse_entered.connect(_on_item_hover.bind(id))
		b.mouse_exited.connect(_hide_tip)
		b.pressed.connect(_on_wear_item_pressed.bind(id))
		_wear_grid.add_child(b)


func _refresh_tabs() -> void:
	for e in _tab_buttons:
		var id := String(e["id"])
		var b: Button = e["button"]
		var on: bool = id == _page
		b.add_theme_color_override("font_color", GOLD if on else DIM)
		b.add_theme_stylebox_override("normal", _box(Color("3a3327") if on else Color("24211b"),
			GOLD if on else Color("4b4438"), 1, 3))


func _apply_page_visibility() -> void:
	if _item_page != null:
		_item_page.visible = _page == "物品"
	if _char_page != null:
		_char_page.visible = _page == "角色"
	if _martial_page != null:
		_martial_page.visible = _page == "武学"
	if _wudao_page != null:
		_wudao_page.visible = _page == "武道"
	if _ability_page != null:
		_ability_page.visible = _page == "能力"
	if _relation_page != null:
		_relation_page.visible = _page == "关系"
	if _journal_page != null:
		_journal_page.visible = _page == "记事"


func _refresh_detail() -> void:
	if _selected < 0 or _selected >= inventory.slots.size():
		_fill_detail_empty()
		return
	var sel: Dictionary = inventory.slots[_selected]
	if sel.is_empty():
		_fill_detail_empty()
		return
	var id := String(sel["id"])
	var cat := String(CATEGORY_OF.get(id, "other"))
	var label := "其他"
	for c in CATEGORIES:
		if c["id"] == cat:
			label = String(c["label"])
	# 名字按品质着色（武学/凡品走默认字色）
	_d_name.text = ItemDB.display_name(id)
	_d_name.add_theme_color_override("font_color", QualityDB.color_of(id))
	# 品质签挪到名字行右侧，并跟名字同色（用户 2026-11-26）。
	# 没有品质的（武学/秘籍）留空，右边就不占位。
	var qfull := QualityDB.full_label(id)
	if qfull == "":
		_d_quality.text = ""
	else:
		_d_quality.text = "[%s]" % qfull
		_d_quality.add_theme_color_override("font_color", QualityDB.color_of(id))
	# 分类行：大分类 + 小分类（武器/副手/衣甲…）—— 打哪来的、能不能穿，看这一行就知道。
	# 持有数量、买卖价一律不写（用户 2026-11-26：那些不用放在详情上）。
	var sub_label := ItemMeta.sub_label_of(cat, ItemMeta.sub_of(id))
	var meta := label
	if sub_label != "" and sub_label != "全部" and sub_label != label:
		meta += " · " + sub_label
	_d_meta.text = meta
	_d_desc.text = ItemDB.description(id)
	if cat == "wear":
		_d_desc.text += "\n\n（已在身上，铺子里那件就是这一件。）" if inventory.count_of(id) > 0 else ""
	_set_stat_block_visible(stat_block_visible_for(cat))
	_fill_detail_stats(id)
	# 秘籍才显示「学习武功」：没学 → 可点；已学 → 灰掉写"已习得"；其它物品整颗藏掉
	var is_book: bool = martial != null and MARTIAL_SCRIPT.has_martial(id)
	if _d_learn != null:
		_d_learn.visible = is_book
		if is_book:
			var known: bool = martial.learned.has(id)
			_d_learn.text = "已习得" if known else "学习武功"
			_d_learn.disabled = known
	# 消耗品才显示「使用」：干粮/水壶/酒/药酒/佳酿/钱袋/钱串当场结算；
	# 金疮药、回气丹这类要气血/真气的，按钮照样可点，由 main 给「暂不需用」的提示。
	if _d_use != null:
		_d_use.visible = cat == "consum"


## 点「使用」：用的永远是**当前选中的那件**（和学习武功一样不绑死 id）。
## 结算和扣件都在 main（读 item_stats、改体力/心情/铜钱、存档），UI 只负责转达和刷新。
func _on_use_pressed() -> void:
	if _selected < 0 or _selected >= inventory.slots.size():
		return
	var sel: Dictionary = inventory.slots[_selected]
	if sel.is_empty():
		return
	var res: Dictionary = {}
	if _use_callback.is_valid():
		res = _use_callback.call(String(sel["id"]))
	_refresh()   # 先刷（会重画底部状态条），再写本次提示，免得被覆盖
	if not res.is_empty():
		var msg := String(res.get("msg", ""))
		if msg != "":
			_hint(msg)


## 点「学习武功」：学的是**当前选中的那本秘籍**（按钮不绑死 id，选中变了就跟着变）。
func _on_learn_pressed() -> void:
	if _selected < 0 or _selected >= inventory.slots.size():
		return
	var sel: Dictionary = inventory.slots[_selected]
	if sel.is_empty():
		return
	_learn_martial(String(sel["id"]))
	_refresh_detail()


## 反馈文案：武学页写页内提示行，其它页写面板底部状态条。
## （学习按钮在物品页点，反馈得出现在物品页，不能一律写 _m_hint。）
func _hint(text: String) -> void:
	if _page == "武学" and _m_hint != null:
		_m_hint.text = text
	elif _status != null:
		_status.text = text
	elif _m_hint != null:
		_m_hint.text = text


## 哪些大类要显示属性区（地图/材料/其他不显示，其余照常）。
func stat_block_visible_for(cat: String) -> bool:
	return not NO_STAT_CATEGORIES.has(cat)


## 地图/材料/其他：属性区整块不显示（标题、条目、下方细线一起藏），介绍直接顶上来。
func _set_stat_block_visible(show: bool) -> void:
	if _d_stat_title != null:
		_d_stat_title.visible = show
	if _d_stats != null:
		_d_stats.visible = show
	if _d_stat_divider != null:
		_d_stat_divider.visible = show


## 详情卡「主要属性」：读 item_stats 的数值行填进去。
## 数值/文字分两列排（名字左、值右），和二级属性表同一套画风。
## 秘籍走 martial.detail_rows()（倍率/真气/冷却或被动数值）；工具等无字段物品仍留空。
func _fill_detail_stats(id: String) -> void:
	if _d_stats == null:
		return
	for ch in _d_stats.get_children():
		ch.queue_free()
	var rows: Array = ITEM_STATS.display_rows(id)
	# 秘籍的数值在 martial.gd（品质区间推算倍率、被动字段），item_stats 里没有对应显示字段。
	# 不在 item_stats.display_rows 里抄一份，避免和武学页弹窗两份数据漂移。
	if martial != null and MARTIAL_SCRIPT.has_martial(id):
		rows = martial.detail_rows(id)
	for r in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_l := _label(String(r["label"]), 10, DIM)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var val_l := _label(String(r["value"]), 10, TEXT)
		val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_l.custom_minimum_size = Vector2(96, 0)
		row.add_child(name_l)
		row.add_child(val_l)
		_d_stats.add_child(row)


## 没选中东西时的空态：名字回默认色、品质签清空、属性区清空、介绍给一句提示。
func _fill_detail_empty() -> void:
	_d_name.text = "物品"
	_d_name.add_theme_color_override("font_color", TEXT)
	_d_quality.text = ""
	_d_meta.text = ""
	_set_stat_block_visible(true)
	if _d_stats != null:
		for ch in _d_stats.get_children():
			ch.queue_free()
	_d_desc.text = "点左边的格子，看看带了些什么。"
	if _d_learn != null:
		_d_learn.visible = false
	if _d_use != null:
		_d_use.visible = false


func _on_slot_input(event: InputEvent, idx: int) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var gidx := inventory.cat_range(_cat).x + idx
	if gidx >= inventory.slots.size() or inventory.slots[gidx].is_empty():
		_selected = -1
		_selected_id = ""
	else:
		_selected = gidx
		_selected_id = String(inventory.slots[gidx]["id"])
	_refresh()


## 背包自动整理（Inventory.compact）会把物品往前挪，只记下标的话
## 详情栏会突然介绍起另一件东西。这里按 id 把下标找回来；找不到（整件卖光/穿上）就取消选中。
func _resync_selected() -> void:
	if _selected < 0:
		_selected_id = ""
		return
	if _selected < inventory.slots.size():
		var cur: Dictionary = inventory.slots[_selected]
		if not cur.is_empty() and String(cur["id"]) == _selected_id:
			return
	if _selected_id != "":
		for i in inventory.slots.size():
			var s: Dictionary = inventory.slots[i]
			if not s.is_empty() and String(s["id"]) == _selected_id:
				_selected = i
				return
	_selected = -1
	_selected_id = ""


## 用户 11-30：进物品页默认选中当前大分类+小分类过滤下的第一个物品，直接显示介绍。
## 空分类不动（_selected 保持 -1，空态提示照旧）。放在 _resync_selected 旁边便于对照。
func _select_first_item() -> void:
	if inventory == null:
		return
	var rng := inventory.cat_range(_cat)
	for i in _slots.size():
		var gidx := rng.x + i
		if gidx >= inventory.slots.size():
			break
		var s: Dictionary = inventory.slots[gidx]
		if s.is_empty():
			continue
		var id := String(s["id"])
		# 与 _refresh 同样的两级过滤，避免默认选中一个当前看不见的格子
		if String(CATEGORY_OF.get(id, "other")) != _cat:
			continue
		if _sub != "all" and ItemMeta.sub_of(id) != _sub:
			continue
		_selected = gidx
		_selected_id = id
		_refresh()   # 连格子高亮一起刷（边框在 _refresh 里画）
		return


func _on_category(id: String) -> void:
	var same := id == _cat
	_cat = id
	# 换大分类一律回「全部」：上一类的小分类在这一类里根本不存在，
	# 留着会让格子一片空（比如「装备·武器」切到「消耗品」）。
	_sub = "all"
	_selected = -1
	_rebuild_sub_bar()
	_refresh()
	# 换大分类也默认选中该分类下第一个物品，详情卡不空着
	_select_first_item()
	# 点当前分类也要有反应，不能像按钮坏了 —— _refresh 会重置状态条，反馈要放在它之后
	if same:
		var label := id
		for c in CATEGORIES:
			if c["id"] == id:
				label = String(c["label"])
		_status.text = "「%s」已是当前分类" % label


func _on_tab_pressed(name: String) -> void:
	close_wear_confirm()
	if name == "角色" or name == "物品" or name == "武学" or name == "武道" or name == "能力" or name == "关系" or name == "记事":
		_page = name
		_selected = -1
		# 每次进角色页都回到属性视图，顶部栏高亮也跟着复位
		if name == "角色":
			_on_char_tab("属性")
		# 进能力页复位到第一项「采集」（同角色页回属性视图）
		if name == "能力":
			_ability_sel = String(life_skills.ORDER[0]) if life_skills != null else ""
		# 进武道页默认先看六门（用户 11-30），点门才进树；存档路线/节点照旧保留。
		if name == "武道":
			_wudao_gates_first = true
		_apply_page_visibility()
		_refresh()
		if name == "物品":
			_select_first_item()   # 用户 11-30：默认显示第一个物品的介绍
		if name == "武道":
			_refresh_wudao()   # 存档读入的路线在打开页时才刷一次，避免误刷新物品详情
		if name == "关系" and _relation_page != null and _relation_page.has_method("refresh"):
			_relation_page.call("refresh")   # 每次进关系页都按最新好感重画
		if name == "记事" and _journal_page != null and _journal_page.has_method("refresh"):
			_journal_page.call("refresh")   # 每次进记事页都按最新任务/追踪状态重画
		_status.text = "「%s」页" % name
	else:
		_status.text = "「%s」这一页还没做。" % name


## 加点：只改属性数值与剩余点数，触发 attributes.changed → _refresh 自动刷新。
## 本期刻意不接玩法效果（不改负重/移速），提示语如实说明。
func _on_attr_add(id: String) -> void:
	if attributes == null:
		return
	if attributes.allocate(id):
		_status.text = "%s +1（当前 %d）· 效果后续开放" % [
			String(ATTRIBUTES_SCRIPT.NAMES[id]), attributes.value(id)]
	else:
		_status.text = "没有可分配点数了" if attributes.points <= 0 else "已达到上限"

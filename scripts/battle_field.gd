extends Node2D
## 独立演武场 —— 真实等距瓦片地图上的战棋战斗（大侠立志传式）。
##
## 和上一版 battle_test.tscn 的本质区别：地面是真正的 TileMapLayer（和青石镇
## 同一张 tiles_ground.png、同为 64×32 DIAMOND_DOWN），角色是站在瓦片格心上的
## Sprite2D，按 y-sort 前后遮挡。不是 CanvasLayer 自绘棋盘，不是 HTML 页面。
##
## 规格来源：《战斗系统实现计划书.md》§3/§5/§8（2026-12-04）。
## 本轮：进战斗 / 逐格走路动画 / 集气行动 / 攻击+技能 / 三档人偶 / 胜负 / 退出。
## 命中/会心/闪避保留；招架/破防/状态按计划书 §2 暂缓。
## 用户 12-04 追加拍板：要走路效果（不能瞬移）、要攻击和技能按键；技能**真做**并接武学槽，
## 这一条覆盖了计划书 §2 的「招式先别碰」。逻辑层仍走 battle_core.gd，这里只管表现与输入。
## 用户 12-04 晚追加三点：①视角要能缩放（滚轮/±/右栏按钮）；②点人偶身体也能选中并出招
## （旧版只按脚下格判定，精灵画在格心上方约 126px，点身体必然落空）；③HUD 照《大侠立志传》
## 截图重排：顶部行动条、左侧头像血条、右侧竖排功能键、底部一排攻击/技能圆钮。

signal closed

const CORE := preload("res://scripts/battle_core.gd")
const TIERS := preload("res://scripts/battle_tiers.gd")
const ENEMY_DB := preload("res://scripts/enemy_db.gd")   # 2026-12-12 真敌人（后山蛇）
const STATUS := preload("res://scripts/status_effects.gd")
const ENEMY_AI := preload("res://scripts/enemy_ai.gd")  # 2026-12-12 真敌人战斗 AI（HANDOFF 早就写好的接线）
const RANGE := preload("res://scripts/skill_range.gd")
const ITEM_STATS := preload("res://scripts/item_stats.gd")
const ITEM_META := preload("res://scripts/item_meta.gd")
const MARTIAL_DB := preload("res://scripts/martial.gd")
const TALENT := preload("res://scripts/talent_db.gd")

# 高亮配色（用户 2026-12-06 拍板）：移动范围=白，攻击覆盖=黄；
# 敌人踩在攻击覆盖里时，身上叠一层淡淡黄色。黄色只归攻击用，别再给移动/脚下框。
const MOVE_FILL := Color(1.0, 1.0, 1.0, 0.18)
const MOVE_EDGE_OUT := Color(0.08, 0.08, 0.06, 0.55)
const MOVE_EDGE := Color(1.0, 1.0, 1.0, 0.95)
const ATTACK_FILL := Color(1.0, 0.80, 0.16, 0.42)
const ATTACK_EDGE_OUT := Color(0.30, 0.18, 0.02, 0.60)
const ATTACK_EDGE := Color(1.0, 0.92, 0.30, 0.95)
const TARGET_GLOW := Color(1.0, 0.84, 0.26, 0.30)
# 2026-12-23 点击选中高亮：脚下格淡黄 + 人物泛淡黄（与攻击覆盖的 TARGET_GLOW 区分）
const SELECT_FILL := Color(1.0, 0.94, 0.55, 0.42)
const SELECT_EDGE := Color(1.0, 0.92, 0.48, 0.85)
const SELECT_GLOW := Color(1.0, 0.94, 0.58, 0.38)
const ALLY_BAR_FILL := Color("6fbf5a")

# 伤害飘字（用户 2026-12-12 拍板）：普通=白字黑边、会心=金、招架=灰、MISS=灰白；
# 属性额外伤害按属性色另飘一行，状态掉血按状态色。字号按屏幕像素补偿，缩放后大小不变。
const FLOAT_NORMAL := Color("ffffff")
const FLOAT_CRIT := Color("f2cf6a")
const FLOAT_PARRY := Color("b9b4a6")
const FLOAT_MISS := Color("d8d2c0")
const FLOAT_OUTLINE := Color(0.04, 0.03, 0.02, 0.95)
const FLOAT_ELEMENT_COLORS := {
	"metal": Color("e8d9a0"), "wood": Color("8fbf6a"), "water": Color("6fb8e8"),
	"fire": Color("ff8a4c"), "earth": Color("c2a068"), "ice": Color("a5e4ff"),
	"thunder": Color("c6a0ff"), "wind": Color("9fe0c8"),
	"poison": Color("9ed44c"), "blood": Color("d95757"),
}
const FLOAT_STATUS_COLORS := {
	"poison": Color("9ed44c"), "burn": Color("ff8a4c"), "bleed": Color("d95757"),
	"internal": Color("c6a0ff"),
}
const FLOAT_LIFE := 1.0
const FLOAT_POP_TIME := 0.13   # 前 0.13 秒弹大再回落
const FLOAT_RISE := 24.0       # 屏幕像素/秒，上飘速度不随缩放变

# 命中顿帧（2026-12-14 试做最小版，只冻表现不冻数值）：
#   命中瞬间把交给「走路 / 飘字」的 delta 冻结几十毫秒，让这一下打得更"实"。
#   数值在 CORE.attack 里早已结算完，敌人回合的 create_timer 也照走，绝不卡流程。
#   命令行 --hitstop=秒 可注入时长；--hitstop=0 关掉做 A/B 手感对照。
const HITSTOP_DEFAULT := 0.08
var _hitstop_sec := HITSTOP_DEFAULT
var _hitstop_left := 0.0

# 命中像素爆点（2026-12-14 用户要「看得见的反馈」）：中心亮块 + 几粒确定性飞散像素，
# 约 0.14 秒淡出。会心用金色、普通用土黄白。画在 _impact_fx(z=45)，单位之上、飘字之下。
const IMPACT_LIFE := 0.14
const IMPACT_COLORS := {
	"normal": Color("e8d9a8"), "crit": Color("f2cf6a"), "parry": Color("b9b4a6"),
}
# 8 粒飞散像素的固定方向（单位向量），确定性、每次命中一致，不引入随机。
const IMPACT_SPARK_DIRS := [
	Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1),
	Vector2(0.7, 0.7), Vector2(-0.7, 0.7), Vector2(0.7, -0.7), Vector2(-0.7, -0.7),
]

# 与青石镇完全一致的瓦片/等距规格
const TW := 64
const TH := 32
const HW := 32.0
const HH := 16.0
# 2026-12-29 用户定「扩大战斗场地」：14×12 → 18×16 → 22×20 格，走位与射程空间更大
const MAPW := 22
const MAPH := 20
const FRAME := 64
const FEET_Y := 63.0
const SCALE := 2.0
# 真敌人（后山蛇）贴图整张 64×64 几乎全是蛇身，沿用人物 2x 会横跨两三格，
# 看起来巨大且明显偏离脚下格；真敌人统一 1x（约一格大小）。
const REAL_ENEMY_SCALE := 1.0
# 2026-12-23：人形敌人（山贼/黑大风/漕帮/石大夯）与主角同为 64×64、人物本体约 38px 高，
# 统一用 2x 与主角等高、脚底贴格心；蛇/狼仍是满格贴图保持 1x。
# 山贼/黑大风已改为从各自 384×832 动作表重出 64×64 单帧与 384×192 跑步表，
# 不再用 1.65x 拉花旧 46px 素材（与头像、世界动作表也不一致）。
const FULL_FRAME_ENEMIES := ["bandit", "heidadafeng",
	"caobang_thug", "caobang_boatman", "caobang_helmsman", "quarry_foreman"]

# 开局站位：都在战场中央（偏左下 vs 偏右下），曼哈顿距离 4 格。
# 少侠移动力 4（派生 3 + 敏捷/10），必须保证**一个回合内能走到出招距离**，
# 否则「移动 + 攻击」这条规则等于摆设：原来 (8,5) 距 (5,8) 曼哈顿 6，
# 走满 4 格最近仍差 2 格 → 第一回合必定打不到，金格又走完就没了（2026-12-04 用户报）。
# 也不能站到 (3,8)/(9,3) 那种边缘格：0.75 缩放下正好被左右 HUD 面板压住。
const HERO_START := [9, 13]
const ENEMY_START := [12, 12]
const ALLY_START := [10, 13]   # 助战伙伴起点：主角右侧一格，同排

# 可控缩放：档位和青石镇探索一致（0.35~2.0），默认档按棋盘投影尺寸自适应，
# 让整块台地完整落在 640×400 视口内、边角不被右侧 HUD 与底部技能栏裁掉。
# 缩放套在 _world 上，HUD 是 CanvasLayer 不受影响，鼠标逆投影用 _world.to_local()。
# 缩放轴固定为「少侠/对手初始站位的中点」而不是战场几何中心，这样放大时两人都在画面里。
const ZOOM_STEPS := [0.35, 0.5, 0.65, 0.75, 0.9, 1.0, 1.25, 1.5, 2.0]
static func _auto_default_zoom_idx() -> int:
	var proj_w := float(MAPW + MAPH) * HW
	var proj_h := float(MAPW + MAPH) * HH
	var want := minf(624.0 / proj_w, 392.0 / proj_h)
	var best := 0
	var best_diff := INF
	for i in ZOOM_STEPS.size():
		var d := absf(float(ZOOM_STEPS[i]) - want)
		if d < best_diff:
			best_diff = d
			best = i
	return best
const DEFAULT_ZOOM_IDX := 1   # 22×20 棋盘自适应结果 0.50（与 _auto_default_zoom_idx 一致）
var zoom_idx := DEFAULT_ZOOM_IDX
# 2026-12-29：按 G 隐藏/显示场地黑线（地面菱形格线 + 台地侧面横纹），
# 不影响移动范围/攻击覆盖等战斗高亮。
var hide_grid_lines := false

class DrawLayer extends Node2D:
	var host: Node
	var method: String = ""
	func _draw() -> void:
		host.call(method, self)


class GaugeLayer extends Control:
	var host: Node
	var method: String = ""
	func _draw() -> void:
		host.call(method, self)


var hero_provider: Callable   # main 注入：返回主角战斗单位 Dictionary
var party_provider: Callable  # main 注入：返回已入队伙伴单位数组（多英雄助战，2026-12-14）
var player_texture: Texture2D # main 注入：主角当前待机帧（AtlasTexture）
var player_walk_frames: Dictionary = {}  # main 注入：{"down"/"left"/"up": [AtlasTexture ×6]}
var player_attack_frames: Array = []  # main 注入：攻击帧（动作表行1 ×6），主角出手时播
# 2026-12-29：左右对称两套独立挥拳帧（重心/脚底已对齐格心），按目标方位选用
var player_attack_left_frames: Array = []
var player_attack_sym_frames: Array = []
var _hero_attack_frames: Array = []
var _hero_attack_flip_before := false
var martial_ref                 # main 注入：martial 实例，读 skill1/2/3/ultimate 已装技能
# 主角攻击动画（tick 驱动，非阻塞，绝不碰回合链 serial）：
# 出手时触发 → _process 逐帧切 texture → 播完恢复待机帧。
var _hero_attack_playing := false
var _hero_attack_t := 0.0
var _hero_attack_idx := 0
const ATTACK_FRAME_TIME := 0.07  # 攻击一帧秒数（6 帧≈0.42 秒）
const DETAIL_PANEL_SCRIPT := preload("res://scripts/battle_detail_panel.gd")
const UNIT_INFO_SCRIPT := preload("res://scripts/battle_unit_info.gd")
const ITEM_TIP_CARD_SCRIPT := preload("res://scripts/item_tip_card.gd")
var _skill_tip: Node
var detail_provider: Callable   # main 注入：uid -> 补充展示资料（主角/伙伴的装备/天赋/武学）
var _detail_panel: Control      # 战斗属性查看浮层（点击血条/名字条/立绘弹出）
var _detail_uid := ""
var state: Dictionary = {}
var tier_id := "beast"
var _open := false
var _auto_close_guard := 0   # 真敌人胜利后延迟自动退场；重开一场就作废旧计时，避免串场
# 全自动开关（2026-12-15）：开=我方（主角+队友）都交给 AI；关=我方回合全由玩家接管。
# 每场 open() 都重置为关；_auto_guard 用来作废切开关/重开前排队的托管计时。
var auto_battle := false
var _auto_guard := 0
var _turn_serial := 0        # 回合链代次：嵌套链接管后旧链立即停手，防重复出手
# 2026-12-12 真敌人（后山蛇）：open_enemy() 设置这两个，open() 据此走 enemy_db 而非训练档位。
var pending_enemy_id := ""             # enemy_db.DEFS 的 id（如 "snake"）
var pending_enemy_level := -1          # -1 = 用 DEFS 自己的 level
var last_enemy_reward: Dictionary = {} # 本场真敌人的奖励（main 在 closed 后读它结算）
var enemy_texture_override: Texture2D = null  # 真敌人战场贴图（蛇=S形纯色）
# 2026-12-24 多敌波次：open_encounter() 设这些；单敌路径仍只设 pending_enemy_id 保持兼容。
var pending_encounter_id := ""         # ENEMY_DB.ENCOUNTERS 的 id
var pending_encounter_level := -1      # -1 用遭遇表自己的 level
var pending_encounter_waves: Array = [] # ENEMY_DB.encounter() 生成的各波单位
var pending_enemy_ids: Array = []      # 所有波的敌人 id 列表（>1 = 同场多敌）
var pending_enemy_tex: Dictionary = {} # eid -> Texture2D（战斗场贴图覆盖）
var last_encounter_reward: Dictionary = {}  # 多波次累计结算（main 在 closed 后读）
var _wave_index := 0                   # 当前波次（0 起）
var _wave_total := 1
var _wave_banner: Label = null         # 「第 N / M 波」中央提示
# 2026-12-23 敌人机制补全：招式冷却（以敌人行动次数计）与头目阶段记录，每场/每波 open() 重置。
# 多敌后按 uid 隔离：{uid: {skill_id: cd}} / {uid: phase}。
var _enemy_skill_cd: Dictionary = {}
var _enemy_phase: Dictionary = {}

# 走路动画：逻辑层一步到位，表现层沿路径逐格补间并切行走帧。
# 2026-12-19：战斗移速不再全员一刀切，也与敏捷无关——以 0.16 秒/格为基准，
# 按各单位敏捷小幅差速（越高越快），AI 走位也改逐格播帧，不再 0.25s 滑完整条路径。
const WALK_STEP_TIME := 0.16    # 基准每格耗时（秒）
const WALK_FRAME_TIME := 0.09   # 兼容保留：实际帧间隔按「每格耗时 / 当格帧数」均分
const WALK_AGI_BASE := 5.0      # 差速基准敏捷（乐绾宁=5 → 正好 0.16 秒/格）
const WALK_AGI_STEP := 0.02     # 每差 1 点敏捷，每格耗时 ±2%（高敏更快）
const BANDIT_WALK_SHEETS := {
	"bandit": "res://assets/enemy_bandit_walk.png",
	"heidadafeng": "res://assets/enemy_heidadafeng_walk.png",
}
var _walking := false
var _walk_sprite: Sprite2D
var _walk_frames: Dictionary = {}
var _walk_path: Array = []
var _walk_step := 0
var _walk_from := Vector2.ZERO
var _walk_to := Vector2.ZERO
var _walk_t := 0.0
var _walk_frame_t := 0.0
var _walk_dir := "down"
var _walk_frame_idx := 0
var _walk_uid := ""
var _walk_step_time := WALK_STEP_TIME  # 当前走位单位每格耗时（按敏捷派生）
var _walk_paused := false   # 仅 --battle-walk 截图用：把动画定格在中途
var _enemy_idle_texture: Texture2D   # 2026-12-12：改成 Texture2D 以兼容真敌人的普通 PNG（蛇）
var _ally_idle_texture: Texture2D    # 助战伙伴待机帧（走完路恢复用）

# 方向攻击：选招 → 亮方向格 → 点方向 → 弹「使用/取消」→ 结算（决策记录 Q6）。
var _pending_skill: Dictionary = {}
var _pending_dir := Vector2i.ZERO
var _dir_cells: Array = []       # 当前可选的 4/8 个方向格
var _aim_cells: Array = []       # 选中方向后实际覆盖的格
var _confirm_panel: Panel
var _use_btn: Button
var _cancel_aim_btn: Button
var _skill_list: Array = []
var _hero_skill_list: Array = []   # 开战时锁定的主角招式表，切回主角时原样恢复
var _skill_menu_uid := ""          # 当前技能栏属于哪个我方单位（主角/伙伴）
var _skill_menu: Panel
var _attack_btn: Button
var _skill_btn: Button
var _enemy_walk_frames: Dictionary = {}
var _enemy_has_walk_anim := false   # 黑大风/山贼有与单帧同规格的跑步表；蛇/狼无表保留滑动

var _world: Node2D  # 缩放容器：瓦片/高亮/单位/飘字都挂它下面；HUD 是 CanvasLayer 不跟着缩放
var _ground: TileMapLayer
var _plateau: DrawLayer
var _grid_fx: DrawLayer
var _float_fx: DrawLayer
var _impact_fx: DrawLayer    # 命中像素爆点层（z=45，单位之上、飘字之下）
var _hp_fx: DrawLayer        # 头顶血条层（z=40，压在单位之上、飘字之下）
var _unit_root: Node2D
var _hero_sprite: Sprite2D
var _enemy_sprite: Sprite2D
var _ally_sprite: Sprite2D   # 助战伙伴（乐绾宁）——入队出战时显示，AI 自动控制
var _glow_sprite: Sprite2D   # 敌人进入攻击范围时的淡黄叠层（敌人精灵子节点，随它移动）
# 2026-12-24 同场多敌：uid -> 精灵 / 待机贴图 / 跑步帧 / 攻击范围泛光。
# _enemy_sprite 与 _glow_sprite 仍指向第一只敌人，旧单敌代码与自检全部保持有效。
var _enemy_sprites: Dictionary = {}
var _enemy_idle_textures: Dictionary = {}
var _enemy_walk_frames_by_uid: Dictionary = {}
var _enemy_has_walk_by_uid: Dictionary = {}
var _target_glows: Dictionary = {}

## 多英雄助战（2026-12-14）+ 多敌（2026-12-24）：按单位 uid 找对应精灵。
func _sprite_for(uid: String) -> Sprite2D:
	if _enemy_sprites.has(uid):
		var es: Sprite2D = _enemy_sprites[uid] as Sprite2D
		if is_instance_valid(es):
			return es
	if uid == String(state.get("hero_id", "")):
		return _hero_sprite
	if _ally_sprite != null and uid == String(state.get("ally_id", "")):
		return _ally_sprite
	return _enemy_sprite


## 所有可点/可显示的单位精灵配对（敌人优先，兼容旧单敌的命中顺序）。
func _all_sprite_pairs() -> Array:
	var out: Array = []
	if state.is_empty():
		return out
	for raw in state.get("enemies", []):
		var u: Dictionary = raw
		var uid := String(u.get("id", ""))
		var sp: Sprite2D = _enemy_sprites.get(uid) as Sprite2D
		if not uid.is_empty() and sp != null and is_instance_valid(sp):
			out.append([uid, sp])
	var hid := String(state.get("hero_id", ""))
	if not hid.is_empty() and _hero_sprite != null:
		out.append([hid, _hero_sprite])
	var aid := String(state.get("ally_id", ""))
	if not aid.is_empty() and _ally_sprite != null:
		out.append([aid, _ally_sprite])
	return out


## 新建/复用敌人精灵：第一只沿用 _enemy_sprite，其余新建同规格精灵挂到 _unit_root。
func _make_enemy_glow(sp: Sprite2D) -> Sprite2D:
	var g := Sprite2D.new()
	g.name = "TargetGlow"
	g.centered = false
	g.texture = sp.texture
	g.modulate = TARGET_GLOW
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	g.material = mat
	g.visible = false
	sp.add_child(g)
	return g


func _reset_enemy_sprites(uids: Array) -> void:
	var keep: Dictionary = {}
	for uid in uids:
		var key := String(uid)
		if key.is_empty():
			continue
		if _enemy_sprites.has(key) and is_instance_valid(_enemy_sprites[key]):
			keep[key] = true
			continue
		var sp: Sprite2D
		if _enemy_sprite != null and is_instance_valid(_enemy_sprite) and _enemy_sprites.is_empty():
			sp = _enemy_sprite
			_glow_sprite = sp.get_node_or_null("TargetGlow") as Sprite2D
			if _glow_sprite == null:
				_glow_sprite = _make_enemy_glow(sp)
			_target_glows[key] = _glow_sprite
		else:
			sp = _make_sprite(_enemy_sprite.texture, "EnemySprite_%s" % key)
			_unit_root.add_child(sp)
			sp.scale = _enemy_sprite.scale
		_enemy_sprites[key] = sp
		_target_glows[key] = _make_enemy_glow(sp)
		if key == uids[0]:
			_glow_sprite = _target_glows[key]
		keep[key] = true
	for key in _enemy_sprites.keys():
		if not keep.has(key):
			var sp: Sprite2D = _enemy_sprites[key] as Sprite2D
			if sp != null and is_instance_valid(sp) and sp != _enemy_sprite:
				sp.queue_free()
			_enemy_sprites.erase(key)
			var g: Sprite2D = _target_glows.get(key) as Sprite2D
			if g != null and is_instance_valid(g):
				g.queue_free()
			_target_glows.erase(key)
			_enemy_idle_textures.erase(key)
			_enemy_walk_frames_by_uid.erase(key)
			_enemy_has_walk_by_uid.erase(key)

var _hud: CanvasLayer
var _hud_root: Control   # CanvasLayer 不跟父节点 visible，必须单独开关
var _title: Label
var _turn_lb: Label
var _zoom_lb: Label
var _gauge_layer: GaugeLayer
## 2026-12-23 左侧在场全员头像卡：主角 / 助战伙伴 / 敌人各一行，
## 头像右侧只显示姓名（气血/真气改由点人物弹出的动态信息板显示）。
var _roster: Array = []
var _hero_portrait: TextureRect
var _enemy_portrait: TextureRect
var _hero_card: Panel                     # 左侧头像卡（兼容旧引用 = 主角行）
var _enemy_card: Panel                    # 兼容旧引用 = 敌人行
var _hero_name_lb: Label
var _enemy_name_lb: Label
## 2026-12-23 点击场上人物弹出的动态信息板 + 淡黄选中状态
var _info_panel: Control
var _selected_uid := ""
var _selection_glows: Dictionary = {}     # uid -> Sprite2D（加色淡黄叠层，挂在各自精灵下）
var _status_icon_slots: Dictionary = {}  # hero/ally/enemy -> 8 组 {icon, num}
var _status_tex: Dictionary = {}          # status id -> Texture2D，避免每帧 load
## 2026-12-23 全员统一「向右看的头肩像」：左侧头像卡 / 顶部集气条 / 动态信息板共用。
## 素材在 assets/portraits_battle/<key>_right.png，均取自各自动作表侧面帧镜像朝右。
var _right_portraits: Dictionary = {}     # key -> Texture2D 缓存
## 战斗日志提示：左下角日志圆钮正上方，与场景 toast 同款（最多三条、渐隐、过滤走位提示）。
const TOAST_MAX := 3
const TOAST_HOLD := 2.5
const TOAST_FADE := 0.45
const TOAST_STEP := 1.0
var _toast_box: VBoxContainer
var _toast_queue: Array[String] = []
var _toast_entries: Array = []
var _toast_playing := false
var _toast_step_tw: Tween
var _last_log_msg := ""
var _result_lb: Label
var _victory_banner: Label = null   # 真敌人胜利中央大字（用户 12-12 拍板）
var _skill_buttons: Array = []
# 背包（2026-12-29）：main 注入「消耗品·药物 / 消耗品·其他」快照 {item_id: count}，
# 使用时回调真扣件；其中 thrown=true 的走投掷（点敌人），药物直接回气血/真气。
var consumables_provider: Callable
var on_consumable_used: Callable
var _bag_items: Array = []          # 本次开战可用的 [{id, name, count}]
var _pending_throw: Dictionary = {}   # 非空 = 正在等玩家点目标投掷
var _bag_panel: Panel = null
var _bag_btn: Button = null
var _bag_tip: Node = null
var _retreat_btn: Button = null
var _auto_btn: Button = null       # 右上角「自动：关/开」
var _reach: Dictionary = {}
var _floats: Array = []
var _impacts: Array = []     # 命中爆点：[{pos, color, age, life}]
var _event_cursor := 0   # battle_core 事件队列的消费游标（开战时归零）
# 鼠标指向的格：四角白框指示器。用户 2026-12-05 要「鼠标指到哪一格一眼能看出来」，
# 因为等距格在屏幕上只有 48×24，光看鼠标尖端分不清落在哪块菱形里。
var _hover_cell: Vector2i = Vector2i(-1, -1)
var _hover_fx: DrawLayer


# ---------------- 建场 ----------------

func _ready() -> void:
	# 顿帧时长可注入：--hitstop=0 关闭对照，默认 0.08 秒。
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--hitstop="):
			_hitstop_sec = clampf(float(String(a).substr("--hitstop=".length())), 0.0, 0.3)
	_world = Node2D.new()
	_world.name = "BattleWorld"
	add_child(_world)
	_build_map()
	_build_units()
	_build_hud()
	_apply_zoom()
	visible = false
	_hud_root.visible = false


func _center(gx: float, gy: float) -> Vector2:
	return Vector2((gx - gy) * HW, (gx + gy) * HH)


## Godot 等距瓦片的 map_to_local 给的是格心，且 map_to_local(0,0) = (HW, HH)；
## 瓦片层整体左移 (HW, HH)，格 (0,0) 的格心才和 _center(0,0) 重合。
## 格线、可达高亮、角色站位全都用 _center，所以这行一改就会整片错位半格。
static func ground_offset() -> Vector2:
	return Vector2(-HW, -HH)


# ---------------- 可控缩放 ----------------
# 以「少侠/对手初始站位中点」为轴缩放：两人开局都在画面中央，放大也不会跑出去。
static func _world_pivot() -> Vector2:
	var h := Vector2((HERO_START[0] - HERO_START[1]) * HW, (HERO_START[0] + HERO_START[1]) * HH)
	var e := Vector2((ENEMY_START[0] - ENEMY_START[1]) * HW, (ENEMY_START[0] + ENEMY_START[1]) * HH)
	return (h + e) * 0.5


## 给 main 定位战场用：战场该把哪个世界坐标摆到相机中心。
## 必须和 _world_pivot() 同一口径，否则改了开局站位 main 里还按旧坐标摆，构图就跑偏。
func field_center() -> Vector2:
	return _world_pivot()


func _apply_zoom() -> void:
	if _world == null:
		return
	zoom_idx = clampi(zoom_idx, 0, ZOOM_STEPS.size() - 1)
	var z := float(ZOOM_STEPS[zoom_idx])
	var pivot := _world_pivot()
	_world.scale = Vector2(z, z)
	_world.position = pivot - pivot * z
	# 格线是「屏幕像素宽度」而不是世界单位：缩放后必须重画，线宽才会按新 zoom 重新补偿。
	if _grid_fx != null and is_instance_valid(_grid_fx):
		_grid_fx.queue_redraw()
	if _hover_fx != null and is_instance_valid(_hover_fx):
		_hover_fx.queue_redraw()


## 屏幕像素 → 世界单位。线和字画在 _world 里，会被 _world.scale 缩放；
## 想要「屏幕上恒定 N 像素」，就得除以当前 zoom 再画。缩放手感只改格子大小，不改线的粗细。
func _screen_px(px: float) -> float:
	var z := float(ZOOM_STEPS[clampi(zoom_idx, 0, ZOOM_STEPS.size() - 1)])
	return px / maxf(0.05, z)


## 给自检用：补偿后的世界线宽 × 缩放，应恒等于标称屏幕像素。
static func screen_px_of(px: float, idx: int) -> float:
	var z := float(ZOOM_STEPS[clampi(idx, 0, ZOOM_STEPS.size() - 1)])
	return px / maxf(0.05, z) * z


## G 键切换场地黑线：只影响台地侧面横纹与地面菱形格线，
## 移动/攻击高亮、鼠标指示框照常显示。
func _toggle_grid_lines() -> void:
	hide_grid_lines = not hide_grid_lines
	if _plateau != null and is_instance_valid(_plateau):
		_plateau.queue_redraw()
	if _grid_fx != null and is_instance_valid(_grid_fx):
		_grid_fx.queue_redraw()


func _zoom_by(delta: int) -> void:
	var before := zoom_idx
	zoom_idx = clampi(zoom_idx + delta, 0, ZOOM_STEPS.size() - 1)
	if zoom_idx == before:
		return
	_apply_zoom()


func _build_map() -> void:
	# 台地侧面（和青石镇同款悬浮感），垫在瓦片下方
	_plateau = DrawLayer.new()
	_plateau.name = "Plateau"
	_plateau.host = self
	_plateau.method = "_draw_plateau"
	_plateau.z_index = -30
	_world.add_child(_plateau)

	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = Vector2i(TW, TH)
	var src := TileSetAtlasSource.new()
	src.texture = load("res://assets/tiles_ground.png")
	src.texture_region_size = Vector2i(TW, TH)
	# 草地 7 变体 + 石板 2 变体，都是青石镇在用的图集格
	var used: Array = [Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3),
		Vector2i(4, 3), Vector2i(5, 3), Vector2i(6, 3), Vector2i(6, 0), Vector2i(7, 0)]
	for t in used:
		src.create_tile(t)
	ts.add_source(src, 0)

	_ground = TileMapLayer.new()
	_ground.name = "GroundTiles"
	_ground.tile_set = ts
	_ground.position = ground_offset()
	_ground.z_index = -20
	_world.add_child(_ground)
	# 外圈石板 = 演武场边界，中间草地 = 比武空地
	for y in MAPH:
		for x in MAPW:
			var atlas: Vector2i
			if x == 0 or y == 0 or x == MAPW - 1 or y == MAPH - 1:
				atlas = Vector2i(6 + (x + y) % 2, 0)
			else:
				atlas = Vector2i((x * 3 + y * 5) % 7, 3)
			_ground.set_cell(Vector2i(x, y), 0, atlas)

	# 格子高亮：叠在瓦片上层、人物下层的场景节点（不是 UI）
	_grid_fx = DrawLayer.new()
	_grid_fx.name = "GridFX"
	_grid_fx.host = self
	_grid_fx.method = "_draw_grid_fx"
	_grid_fx.z_index = -10
	_world.add_child(_grid_fx)

	# 鼠标指示器：四角白框。z=-2 —— 压在地表(-20)/格线(-10)之上，
	# 沉到单位层(z=0：两个立绘)之下，和青石镇主场景同一口径。
	# 指到人偶脚下格时，框的四角在立绘两侧露出，中间被身体压住（正常遮挡）。
	_hover_fx = DrawLayer.new()
	_hover_fx.name = "HoverFX"
	_hover_fx.host = self
	_hover_fx.method = "_draw_hover_fx"
	_hover_fx.z_index = -2
	_world.add_child(_hover_fx)

	_float_fx = DrawLayer.new()
	_float_fx.name = "FloatFX"
	_float_fx.host = self
	_float_fx.method = "_draw_floats"
	_float_fx.z_index = 50
	_world.add_child(_float_fx)

	_impact_fx = DrawLayer.new()
	_impact_fx.name = "ImpactFX"
	_impact_fx.host = self
	_impact_fx.method = "_draw_impacts"
	_impact_fx.z_index = 45
	_world.add_child(_impact_fx)

	# 头顶血条：用户 2026-12-06 参考图第 4 点 —— 血条跟着立绘走，不占左侧面板。
	# 画在 _world 里（跟着缩放走），但线宽/长度按屏幕像素除以 zoom 补偿，
	# 缩放时血条大小恒定，放大缩小都看得清。
	_hp_fx = DrawLayer.new()
	_hp_fx.name = "UnitBars"
	_hp_fx.host = self
	_hp_fx.method = "_draw_unit_bars"
	_hp_fx.z_index = 40
	_world.add_child(_hp_fx)


func _draw_plateau(ci: CanvasItem) -> void:
	var deep := 86.0
	var a := Vector2(_center(0, MAPH - 1).x - HW, _center(0, MAPH - 1).y)
	var b := Vector2(_center(MAPW - 1, MAPH - 1).x, _center(MAPW - 1, MAPH - 1).y + HH)
	var e := Vector2(_center(MAPW - 1, 0).x + HW, _center(MAPW - 1, 0).y)
	ci.draw_colored_polygon(PackedVector2Array([a, b, b + Vector2(0, deep), a + Vector2(0, deep)]), Color("4a3c28"))
	ci.draw_colored_polygon(PackedVector2Array([b, e, e + Vector2(0, deep), b + Vector2(0, deep)]), Color("6b5638"))
	if not hide_grid_lines:
		for i in range(1, 5):
			var yoff := deep * float(i) / 5.0
			ci.draw_line(a + Vector2(0, yoff), b + Vector2(0, yoff), Color(0, 0, 0, 0.16), 1.0)
			ci.draw_line(b + Vector2(0, yoff), e + Vector2(0, yoff), Color(0, 0, 0, 0.12), 1.0)
	ci.draw_colored_polygon(PackedVector2Array([a, b, b + Vector2(0, 6), a + Vector2(0, 6)]), Color("4c672d"))
	ci.draw_colored_polygon(PackedVector2Array([b, e, e + Vector2(0, 6), b + Vector2(0, 6)]), Color("587a37"))


func _build_units() -> void:
	_unit_root = Node2D.new()
	_unit_root.name = "Units"
	# 2026-12-14 修「人站青蛇前面却被蛇挡住」：y-sort 按精灵 origin（贴图左上角）的 y
	# 排序，而主角 SCALE=2、真敌人蛇 REAL_ENEMY_SCALE=1，origin 离脚底的高度差不同，
	# 导致脚底明明更靠前的人反而排序键更小、被判成在后面。改为关掉 y-sort，由
	# _sync_unit_z() 按「贴图不透明内容底边中点=脚底格心」算出的实际前后设 z_index。
	_unit_root.y_sort_enabled = false
	_world.add_child(_unit_root)

	_hero_sprite = _make_sprite(player_texture, "HeroSprite")
	# 人偶用同规格素材包里的武夫帧（正面待机 = 第 10 行第 0 帧）
	var base: Texture2D = load("res://assets/npc_wufu.png")
	var at := AtlasTexture.new()
	at.atlas = base
	at.region = Rect2(0, 10 * FRAME, FRAME, FRAME)
	_enemy_idle_texture = at
	_enemy_sprite = _make_sprite(at, "DummySprite")
	_enemy_walk_frames = _slice_walk_frames(base)
	# 淡黄泛光：同帧贴图 + 加色混合，挂在敌人精灵下面，跟随位置/缩放，不需要单独对帧。
	# 只在敌人踩进攻击覆盖时可见，平时不参与渲染。
	_glow_sprite = Sprite2D.new()
	_glow_sprite.name = "TargetGlow"
	_glow_sprite.centered = false
	_glow_sprite.texture = _enemy_sprite.texture
	_glow_sprite.modulate = TARGET_GLOW
	var glow_mat := CanvasItemMaterial.new()
	glow_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow_sprite.material = glow_mat
	_glow_sprite.visible = false
	_enemy_sprite.add_child(_glow_sprite)
	_unit_root.add_child(_hero_sprite)
	_unit_root.add_child(_enemy_sprite)
	# 助战伙伴：乐绾宁立绘（和主角同规格 64px 帧），默认隐藏，出战才显示。
	var ally_base: Texture2D = load("res://assets/npc_leinning.png")
	var ally_at := AtlasTexture.new()
	if ally_base != null:
		ally_at.atlas = ally_base
		ally_at.region = Rect2(0, 7 * FRAME, FRAME, FRAME)   # 第 7 行正面待机
	_ally_sprite = _make_sprite(ally_at, "AllySprite")
	_ally_idle_texture = ally_at
	_ally_sprite.visible = false
	_unit_root.add_child(_ally_sprite)


## 同包 64px 动作表：第 7/8/9 行 = 正面/侧面/背面 6 帧行走，和青石镇主角同规格。
## side_order：侧面行走要切的列号；敌人/伙伴素材第 1、4 帧是收腿站姿（夹在奔跑里会卡），
## 传 [0,2,3,5] 只切 4 帧纯奔跑。主角走独立注入的 player_walk_frames（站姿帧是 4），
## 若走这条 fallback 则传 [0,1,2,3,5]，别把主角的第 1 帧也跳掉。
static func _slice_walk_frames(base: Texture2D, side_order: Array = [0, 2, 3, 5],
		rows: Dictionary = {"down": 7, "left": 8, "up": 9}) -> Dictionary:
	var out := {}
	if base == null:
		return out
	for dir_name in rows:
		var arr: Array = []
		var cols: Array = side_order if dir_name == "left" else [0, 1, 2, 3, 4, 5]
		for col in cols:
			var at := AtlasTexture.new()
			at.atlas = base
			at.region = Rect2(int(col) * FRAME, int(rows[dir_name]) * FRAME, FRAME, FRAME)
			arr.append(at)
		out[dir_name] = arr
	return out


## 等距屏幕方向 → 素材朝向：横向移动用侧面帧，纵向朝镜头/背镜头用正面/背面帧。
static func _dir_of(from: Array, to: Array) -> String:
	var dx := int(to[0]) - int(from[0])
	var dy := int(to[1]) - int(from[1])
	if absi(dx) >= absi(dy):
		return "left"
	return "down" if dy > 0 else "up"


## 走位朝向（2026-12-19）：侧面帧素材画的是「朝左」，向右走要靠 flip_h 镜像才朝右
## （和探索态 _face_from_step 的 player_flip 同口径）。只处理主角与助战伙伴，
## 敌人沿用自身贴图不镜像。待机帧沿用走位后的 flip_h、不单独重置 —— 停下即保持最后朝向。
func _apply_face_flip(uid: String, from: Array, to: Array) -> void:
	if from.size() < 2 or to.size() < 2:
		return
	var aid := String(state.get("ally_id", ""))
	var is_player := uid == String(state.get("hero_id", "")) \
		or (not aid.is_empty() and uid == aid)
	if not is_player:
		return
	var sp := _sprite_for(uid)
	if sp == null or not is_instance_valid(sp):
		return
	var dx := int(to[0]) - int(from[0])
	var dy := int(to[1]) - int(from[1])
	if absi(dx) >= absi(dy):
		sp.flip_h = dx > 0   # 向右走镜像成朝右；向左走用原图朝左


func _walk_frames_of(uid: String) -> Dictionary:
	if uid == String(state.get("hero_id", "")):
		if not player_walk_frames.is_empty():
			return player_walk_frames
		var tex := _hero_sprite.texture
		if tex is AtlasTexture:
			return _slice_walk_frames((tex as AtlasTexture).atlas, [0, 1, 2, 3, 5])
		return {}
	# 助战伙伴走自己的图集（乐绾宁 = npc_leinning.png），不再借敌人的行走帧。
	var aid := String(state.get("ally_id", ""))
	if not aid.is_empty() and uid == aid and _ally_sprite != null:
		var atex := _ally_sprite.texture
		if atex is AtlasTexture and (atex as AtlasTexture).atlas != null:
			return _slice_walk_frames((atex as AtlasTexture).atlas)
	return _enemy_walk_frames_by_uid.get(uid, _enemy_walk_frames)


## 2026-12-19：战斗走位按敏捷小幅差速（越高越快），替代原来全员固定 0.16 秒/格、
## AI 更是一步滑完 0.25~0.30 秒的「瞬移」。基准 5 点敏捷 = 0.16 秒/格（乐绾宁），
## 每差 1 点敏捷 ±2%，夹在 [0.80, 1.24] 倍，不改变回合移动力格数。
func _step_time_of(uid: String) -> float:
	var u := CORE.unit_of(state, uid)
	var agi := WALK_AGI_BASE
	if not u.is_empty():
		# 主角/伙伴战斗单位把六维放在 six.agility；敌人也可能直接带 agi
		var six: Dictionary = u.get("six", {})
		if six.has("agility"):
			agi = float(six["agility"])
		elif u.has("agi"):
			agi = float(u["agi"])
		elif u.has("agility"):
			agi = float(u["agility"])
	var mult := clampf(1.0 + (WALK_AGI_BASE - agi) * WALK_AGI_STEP, 0.80, 1.24)
	return WALK_STEP_TIME * mult


## 每格耗时均分给这一格要播的帧，走完一格恰好一轮，不因跨格重置而卡顿。
func _walk_frame_dt(frame_count: int) -> float:
	return maxf(0.04, _walk_step_time / float(maxi(1, frame_count)))


## 哪些单位有逐格跑步帧：主角/助战伙伴有；真敌人仅黑大风/山贼有（蛇/狼只有单帧静态图）。
func _can_anim_walk(uid: String) -> bool:
	if uid == String(state.get("hero_id", "")):
		return true
	var aid := String(state.get("ally_id", ""))
	if not aid.is_empty() and uid == aid:
		return true
	return bool(_enemy_has_walk_by_uid.get(uid, false))


func _make_sprite(tex: Texture2D, nm: String) -> Sprite2D:
	var s := Sprite2D.new()
	s.name = nm
	s.centered = false
	s.scale = Vector2(SCALE, SCALE)
	if tex != null:
		s.texture = tex
	return s


## 精灵站位：让「贴图里实际不透明内容的底边中点」落在格心，而不是让整张帧的底边
## 落在格心。人物帧脚底几乎贴帧底（y≈62/64），两种算法只差 2px；但蛇贴图下方有
## 16px 留白，用旧算法会让可见蛇身整体上移一整格 —— 就是「点脚下格打不到、点旁边
## 格却能打到」的根因（2026-12-12 用户报）。
func _sprite_pos(sp: Sprite2D, pos_arr: Array) -> Vector2:
	if pos_arr.size() < 2:
		return Vector2.ZERO
	var c := _center(int(pos_arr[0]), int(pos_arr[1]))
	var sc := SCALE
	if sp != null:
		sc = sp.scale.x
	# 主角始终以待机帧的包围盒定位：攻击帧伸手/抬腿会改变不透明区域，
	# 若按当前帧算居中，挥拳途中任意一次 _refresh_positions 都会把整个人推出格心
	# （2026-12-29「挥拳后停到格子外」的根因）。
	var tex: Texture2D = sp.texture
	if sp == _hero_sprite and player_texture != null:
		tex = player_texture
	var ob := _opaque_bounds_of(tex)
	# ob 是「纹理像素」坐标；乘缩放后把它的底边中点挪到格心。
	return c - Vector2((ob.position.x + ob.size.x * 0.5) * sc,
			(ob.position.y + ob.size.y) * sc)


func _place_sprite(s: Sprite2D, pos_arr: Array) -> void:
	if pos_arr.size() < 2:
		return
	s.position = _sprite_pos(s, pos_arr)


## 2026-12-14 单位前后排序键 = 脚底所在的格心 y（不是贴图左上角 position.y）。
## 由精灵当前 position 反推它脚底压在哪个格心：position + 不透明内容底边中点*scale = 格心。
## 这样主角(2x)和蛇(1x)虽然贴图高度不同，排序键都统一回到「脚下格」的 y。
func _foot_y(s: Sprite2D) -> float:
	if s == null:
		return 0.0
	var ob := _opaque_bounds(s)
	var sc := s.scale.x
	return s.position.y + (ob.position.y + ob.size.y) * sc


## 每帧把各单位按脚底前后分层：脚底格心 y 更大（更靠近镜头）的画在上层。
## 多英雄助战后参与的主角/伙伴/敌人三个都排；z 值压在 0/1/2，不碰血条(40)/飘字(50)。
func _sync_unit_z() -> void:
	if _hero_sprite == null or _enemy_sprite == null:
		return
	# 用脚底 y 作排序键，逐个比较（不依赖精灵数组顺序）；同场多敌全部参与。
	var order: Array = [_hero_sprite]
	for sp in _enemy_sprites.values():
		order.append(sp)
	if _ally_sprite != null and _ally_sprite.visible:
		order.append(_ally_sprite)
	order.sort_custom(func(a, b): return _foot_y(a as Sprite2D) < _foot_y(b as Sprite2D))
	for i in order.size():
		var sp: Sprite2D = order[i]
		if is_instance_valid(sp):
			sp.z_index = i   # 越靠后（脚底 y 越大）z 越大、画在上层


# ---------------- 战斗 HUD ----------------

func _mk_label(parent: Control, text: String, x: float, y: float, w: float, h: float,
		size: int = 13, color: Color = Color(0.93, 0.90, 0.82)) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.position = Vector2(x, y)
	lb.size = Vector2(w, h)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	parent.add_child(lb)
	return lb


## 装饰底板一律不吃鼠标：Panel 默认 MOUSE_FILTER_STOP，压在图上会把
## 「点金色格走位」的点击整个吞掉（看起来就是"点了金格没反应"）。
func _mk_panel(parent: Control, x: float, y: float, w: float, h: float) -> Panel:
	var p := Panel.new()
	p.position = Vector2(x, y)
	p.size = Vector2(w, h)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


func _mk_button(parent: Control, text: String, x: float, y: float, w: float, h: float,
		cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = Vector2(x, y)
	b.size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", 10)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


## 功能键木牌样式：与地图/行囊统一（深棕底 + 细金边 + 悬停提亮）。
static func _wood_box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	return sb


func _style_action_btn(b: Button) -> void:
	b.add_theme_stylebox_override("normal", _wood_box(Color("241f18"), Color("8d7850")))
	b.add_theme_stylebox_override("hover", _wood_box(Color("3c3223"), Color("d8bb78")))
	b.add_theme_stylebox_override("pressed", _wood_box(Color("17130f"), Color("d8bb78")))
	b.add_theme_stylebox_override("disabled", _wood_box(Color("1b1814"), Color("5a4f3c")))
	b.add_theme_color_override("font_color", Color("ece2c8"))
	b.add_theme_color_override("font_disabled_color", Color("8d8574"))
	b.add_theme_font_size_override("font_size", 10)


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "BattleHUD"
	_hud.layer = 20
	add_child(_hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(root)
	_hud_root = root

	# ★视口 640×400（截图 2×）。布局照《大侠立志传》：
	#   顶部行动条 / 左侧头像血条 / 右侧竖排功能键 / 底部攻击技能圆钮。
	# 顶栏：标题 + 行动文字 + 缩放档位
	_mk_panel(root, 6, 4, 628, 24)
	_title = _mk_label(root, "演武场", 14, 8, 180, 17, 12, Color("f2cf6a"))
	_turn_lb = _mk_label(root, "", 202, 9, 300, 15, 10)
	# 顶栏右侧两枚木牌缩放键（+/-），不再显示「缩放 0.75」这类调试读数
	_zoom_lb = _mk_label(root, "", 512, 9, 116, 15, 10, Color("cfc9b6"))
	var zi_btn := _mk_button(root, "＋", 516, 5, 22, 20, func(): _zoom_by(1))
	zi_btn.name = "ZoomInBtn"
	zi_btn.tooltip_text = "放大（+）"
	_style_action_btn(zi_btn)
	var zo_btn := _mk_button(root, "－", 542, 5, 22, 20, func(): _zoom_by(-1))
	zo_btn.name = "ZoomOutBtn"
	zo_btn.tooltip_text = "缩小（-）"
	_style_action_btn(zo_btn)
	# 全自动开关（用户 2026-12-15 指定放右上角）：在缩放键下方、右侧功能键列上方，
	# 不压顶栏、不压集气条（集气条到 x=490 为止）。开=我方全员托管，关=我方全员手操。
	_auto_btn = _mk_button(root, "自动：关", 560, 32, 74, 22, _on_auto_btn)
	_auto_btn.name = "AutoToggle"
	_style_action_btn(_auto_btn)
	_refresh_auto_btn()

	# 顶部横向集气/行动条：0~1000，头像圆圈按当前集气停位，当前行动者高亮
	_gauge_layer = GaugeLayer.new()
	_gauge_layer.host = self
	_gauge_layer.method = "_draw_gauge"
	_gauge_layer.position = Vector2(150, 30)
	_gauge_layer.size = Vector2(340, 32)
	_gauge_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_gauge_layer)

	# 左侧在场全员头像卡（2026-12-23 用户定）：主角 / 助战伙伴 / 敌人各一行，
	# 头像右侧只留姓名；气血/真气改由点击场上人物的动态信息板显示。
	_build_roster(root)
	_zoom_lb.name = "ZoomLabel"

	# 状态牌：跟随三行头像卡，各 8 格（图标 + 剩余行动数）。
	_build_status_panel(root)

	# 右侧竖排功能键（木牌统一样式）：缩放已并入顶栏，这里只留背包 / 调息 / 待机。
	# 2026-12-29：三块木牌之间留 8px 间隙、上下也离外框 4px，不再贴成一整条。
	# 「撤退」按参考图单独放到右下角（第 2 点），不跟功能键挤在一起。
	# 注意：Button 默认最小高度 28，设 size.y=22 会被撑回 28 导致木牌互相压边；
	# 这里按实际 28 高排 y=70/106/142，真实间隙 8px。
	_mk_panel(root, 586, 66, 50, 108)
	_bag_btn = _mk_button(root, "背包", 590, 70, 42, 28, _on_bag_btn)
	_bag_btn.name = "BagBtn"
	_style_action_btn(_bag_btn)
	var rest_btn := _mk_button(root, "调息", 590, 106, 42, 28, _on_rest)
	rest_btn.name = "RestBtn"
	_style_action_btn(rest_btn)
	var wait_btn := _mk_button(root, "待机", 590, 142, 42, 28, _wait)
	wait_btn.name = "WaitBtn"
	wait_btn.tooltip_text = "待机（空格）"
	_style_action_btn(wait_btn)
	_retreat_btn = _mk_button(root, "撤退", 586, 338, 50, 26, close)
	_retreat_btn.add_theme_font_size_override("font_size", 12)
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color("5e2a26")
	rsb.set_corner_radius_all(3)
	rsb.set_border_width_all(1)
	rsb.border_color = Color("c98d78")
	_retreat_btn.add_theme_stylebox_override("normal", rsb)
	var rsb_h := rsb.duplicate() as StyleBoxFlat
	rsb_h.bg_color = Color("7a352f")
	_retreat_btn.add_theme_stylebox_override("hover", rsb_h)
	_retreat_btn.add_theme_stylebox_override("pressed", rsb_h)
	_mk_label(root, "Esc", 592, 366, 38, 12, 9, Color("cfc9b6"))
	# 背包面板：点「背包」弹出，只列「消耗品·药物」与「消耗品·其他」。
	_bag_panel = _mk_panel(root, 400, 72, 184, 236)
	var bag_sb := StyleBoxFlat.new()
	bag_sb.bg_color = Color("171512", 0.97)
	bag_sb.set_corner_radius_all(3)
	bag_sb.set_border_width_all(1)
	bag_sb.border_color = Color("8d7850")
	_bag_panel.add_theme_stylebox_override("panel", bag_sb)
	_bag_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_bag_panel.visible = false

	# 底部技能栏（参考图第 3 点）：只留 图标 + 名字 + 按键，不画底板、不画方框。
	# 图标直接浮在场景上（和参考图一样），选中的反馈靠图标亮度与名字颜色。
	_skill_menu = Panel.new()
	_skill_menu.position = Vector2(140, 328)
	_skill_menu.size = Vector2(360, 64)
	_skill_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skill_menu.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	root.add_child(_skill_menu)
	_result_lb = _mk_label(root, "", 140, 312, 360, 12, 10, Color("f2cf6a"))
	_result_lb.visible = false
	# 胜利中央大字：盖在场景正中的一行金字，带描边保证草地背景上看得清。
	# 默认隐藏，只在真敌人胜利时亮 2 秒，然后自动 close()。不吃鼠标。
	_victory_banner = _mk_label(root, "战斗胜利", 120, 150, 400, 100, 44, Color("f7d774"))
	_victory_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_victory_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_victory_banner.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.02, 0.95))
	_victory_banner.add_theme_constant_override("outline_size", 6)
	_victory_banner.z_index = 200
	_victory_banner.visible = false
	# 波次过场大字：一波清空后亮 1.2 秒，再自动开下一波。
	_wave_banner = _mk_label(root, "第 2 波", 140, 140, 360, 60, 28, Color("f7d774"))
	_wave_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_wave_banner.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.02, 0.95))
	_wave_banner.add_theme_constant_override("outline_size", 5)
	_wave_banner.z_index = 200
	_wave_banner.visible = false
	# 方向确认弹条：选中方向后才出现，不挡技能栏。
	_confirm_panel = _mk_panel(root, 248, 230, 192, 34)
	_confirm_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_use_btn = _mk_button(_confirm_panel, "使用", 10, 6, 76, 22, _confirm_aim)
	_cancel_aim_btn = _mk_button(_confirm_panel, "取消", 106, 6, 76, 22, _cancel_aim)
	_confirm_panel.visible = false
	_rebuild_skill_menu()
	# 战斗属性查看浮层（2026-12-19）：血条/名字条/立绘点击弹出，盖在最上层。
	_detail_panel = DETAIL_PANEL_SCRIPT.new()
	_detail_panel.name = "BattleDetailPanel"
	_detail_panel.z_index = 300
	# 必须铺满整个视口：否则面板内部的全屏遮罩尺寸是 0×0，点得到底下的 HUD 按钮。
	_detail_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_detail_panel)

	# 点击场上人物弹出的动态信息板（参考图改版）：浮在人物旁，点空地/再点关闭。
	_info_panel = UNIT_INFO_SCRIPT.new()
	_info_panel.name = "BattleUnitInfo"
	_info_panel.z_index = 180
	root.add_child(_info_panel)

	# 战斗日志提示：左下角圆形日志图标正上方，与探索场景 toast 同款（无底板、三条、渐隐）。
	# 2026-12-23 用户删掉原左下角日志板与「点金格走位…」操作提示条。
	_toast_box = VBoxContainer.new()
	_toast_box.name = "BattleToastBox"
	_toast_box.alignment = BoxContainer.ALIGNMENT_END
	_toast_box.anchor_left = 0.0
	_toast_box.anchor_right = 1.0
	_toast_box.anchor_top = 1.0
	_toast_box.anchor_bottom = 1.0
	_toast_box.offset_left = 12
	_toast_box.offset_right = -12
	_toast_box.offset_top = -124
	_toast_box.offset_bottom = -52
	_toast_box.add_theme_constant_override("separation", 4)
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_toast_box)

	# 技能悬停提示卡：复用全库同款 ItemTipCard（耗气 / 射程 / 威力 / 冷却 / 附带效果）
	_skill_tip = ITEM_TIP_CARD_SCRIPT.new()
	_skill_tip.name = "SkillHoverTip"
	_skill_tip.set("anchor_left_x", 140.0)
	_skill_tip.set("anchor_bottom_y", 316.0)   # 底边贴技能栏上方 8px，不盖圆钮、不压战报
	root.add_child(_skill_tip)
	# 背包物品悬停提示卡：同一张 ItemTipCard，锚点靠左（x=16..376），
	# 与右侧背包面板完全错开，也不压底部技能圆钮。
	_bag_tip = ITEM_TIP_CARD_SCRIPT.new()
	_bag_tip.name = "BagHoverTip"
	_bag_tip.set("anchor_left_x", 16.0)
	_bag_tip.set("anchor_bottom_y", 316.0)
	root.add_child(_bag_tip)


func _make_portrait(parent: Control, tex: Texture2D, x: float, y: float, w: float, h: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.position = Vector2(x, y)
	tr.size = Vector2(w, h)
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # 像素头像不要被插值糊掉
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = tex
	parent.add_child(tr)
	return tr


## 左侧头像卡底板：深色 + 1px 细边，当前行动者由 _refresh_hud 换成金边。
func _mk_card(parent: Control, x: float, y: float, w: float, h: float) -> Panel:
	var p := _mk_panel(parent, x, y, w, h)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.08, 0.10, 0.88)
	sb.set_corner_radius_all(3)
	sb.set_border_width_all(1)
	sb.border_color = Color(0.36, 0.31, 0.24, 0.95)
	p.add_theme_stylebox_override("panel", sb)
	return p


## 当前行动者的头像卡描金边（参考图里正在行动的那个人头像有高亮）。
func _set_card_active(card: Panel, on: bool) -> void:
	if card == null:
		return
	var sb := card.get_theme_stylebox("panel")
	if sb is StyleBoxFlat:
		var f := sb as StyleBoxFlat
		f.border_color = Color("f2cf6a") if on else Color(0.36, 0.31, 0.24, 0.95)
		f.set_border_width_all(2 if on else 1)


## 左侧在场全员三行头像卡：头像 + 姓名，行距 58。
## 气血/真气不再写在这里，点场上人物看动态信息板（2026-12-23 用户定）。
func _build_roster(root: Control) -> void:
	_roster.clear()
	var defaults := [
		{"name": "少侠", "color": "a8d8a0"},
		{"name": "伙伴", "color": "a8d8a0"},
		{"name": "普通野兽", "color": "e8a49a"},
	]
	for i in defaults.size():
		var y := 60.0 + float(i) * 58.0
		var d: Dictionary = defaults[i]
		var card := _mk_card(root, 6, y, 48, 48)
		var portrait := _make_portrait(root, null, 8, y + 2, 44, 44)
		var name_lb := _mk_label(root, String(d["name"]), 60, y + 16, 132, 14,
			11, Color(String(d["color"])))
		# 文字右侧会压到草地，统一加深色描边保证可读
		name_lb.add_theme_color_override("font_outline_color", Color("181a12"))
		name_lb.add_theme_constant_override("outline_size", 3)
		_roster.append({"card": card, "portrait": portrait, "name": name_lb})
	# 兼容旧引用（自检/点击命中沿用 _hero_card / _enemy_card 等名称）
	_hero_card = _roster[0]["card"]
	_hero_portrait = _roster[0]["portrait"]
	_hero_name_lb = _roster[0]["name"]
	_enemy_card = _roster[2]["card"]
	_enemy_portrait = _roster[2]["portrait"]
	_enemy_name_lb = _roster[2]["name"]


## 左侧头像卡行按在场人数动态扩容（单敌仍 3 行，索引 0/1/2 与旧口径一致）。
func _ensure_roster_rows(n: int) -> void:
	var root := _hud_root
	if root == null:
		return
	var colors := ["a8d8a0", "a8d8a0", "e8a49a"]
	while _roster.size() < n:
		var i := _roster.size()
		var y := 60.0 + float(i) * 58.0
		var col: String = String(colors[mini(i, colors.size() - 1)])
		var card := _mk_card(root, 6, y, 48, 48)
		var portrait := _make_portrait(root, null, 8, y + 2, 44, 44)
		var name_lb := _mk_label(root, "", 60, y + 16, 132, 14, 11, Color(col))
		name_lb.add_theme_color_override("font_outline_color", Color("181a12"))
		name_lb.add_theme_constant_override("outline_size", 3)
		_roster.append({"card": card, "portrait": portrait, "name": name_lb})


func _roster_uids() -> Array:
	var out: Array = [String(state.get("hero_id", "")), String(state.get("ally_id", ""))]
	for raw in state.get("enemies", []):
		out.append(String((raw as Dictionary).get("id", "")))
	return out


func _refresh_roster() -> void:
	if state.is_empty():
		return
	var hero_uid := String(state.get("hero_id", ""))
	var ally_uid := String(state.get("ally_id", ""))
	var active := String(state.get("active", ""))
	var defs: Array = [
		{"uid": hero_uid, "tex": player_texture, "color": "a8d8a0", "fallback": "少侠", "always": true},
		{"uid": ally_uid, "tex": _ally_idle_texture, "color": "a8d8a0", "fallback": "伙伴", "always": false},
	]
	for raw in state.get("enemies", []):
		var eu: Dictionary = raw
		var euid := String(eu.get("id", ""))
		defs.append({"uid": euid, "tex": _enemy_idle_textures.get(euid, _enemy_idle_texture),
			"color": "e8a49a", "fallback": "对手", "always": true})
	_ensure_roster_rows(defs.size())
	for i in defs.size():
		var row: Dictionary = _roster[i]
		var d: Dictionary = defs[i]
		var uid := String(d["uid"])
		var shown := bool(d["always"]) or not uid.is_empty()
		for key in ["card", "portrait", "name"]:
			(row[key] as Control).visible = shown
		if not shown:
			continue
		var u := CORE.unit_of(state, uid)
		var nm := String(u.get("name", d["fallback"])) if not u.is_empty() else String(d["fallback"])
		if i >= 2 and String(state.get("real_enemy_id", "")).is_empty():
			nm = TIERS.label(tier_id)
		var name_lb := row["name"] as Label
		name_lb.text = nm
		name_lb.add_theme_color_override("font_color", Color(String(d["color"])))
		var portrait := _battle_portrait(uid)
		if portrait == null:
			var tex: Texture2D = d["tex"] as Texture2D
			if tex != null:
				portrait = _head_tex(tex)
		(row["portrait"] as TextureRect).texture = portrait
		_set_card_active(row["card"] as Panel, not active.is_empty() and active == uid)
	for j in range(defs.size(), _roster.size()):
		var row: Dictionary = _roster[j]
		for key in ["card", "portrait", "name"]:
			(row[key] as Control).visible = false
	# 同场多敌：按实际可见行紧凑上排，不留隐藏伙伴的空行，免得底部头像卡压住战斗日志；
	# 单敌仍保持原三行固定位置（已验收口径不动）。
	if state.get("enemies", []).size() > 1:
		var y := 60.0
		var step := 46.0
		for i in _roster.size():
			var row: Dictionary = _roster[i]
			if not (row["card"] as Control).visible:
				continue
			(row["card"] as Control).position.y = y
			(row["portrait"] as Control).position.y = y + 2.0
			(row["name"] as Control).position.y = y + 16.0
			y += step
		var eslots: Array = _status_icon_slots.get("enemy", [])
		var sy := 60.0 + step * 2.0 + 42.0
		for slot in eslots:
			var sd: Dictionary = slot
			(sd["icon"] as Control).position.y = sy
			(sd["num"] as Control).position.y = sy + 7.0


## 战斗日志接成场景同款 toast：无底板、左对齐、12px 金字黑描边、最多三条、停留后渐隐。
## 「移动到 (x,y)」这类走位提示不显示（仍留在 state["log"] 供战斗履历）。
func _is_move_log(msg: String) -> bool:
	return msg.contains("移动到") or msg.contains("游走到") or msg.contains("回撤到")


func _sync_log_toasts() -> void:
	if state.is_empty() or _toast_box == null:
		return
	var lines: Array = state.get("log", [])
	var start := 0
	if not _last_log_msg.is_empty():
		var found := -1
		for i in range(lines.size() - 1, -1, -1):
			if String(lines[i]) == _last_log_msg:
				found = i
				break
		start = found + 1 if found >= 0 else 0
	for i in range(start, lines.size()):
		var msg := String(lines[i])
		if not _is_move_log(msg):
			_battle_toast_push(msg)
	if not lines.is_empty():
		_last_log_msg = String(lines.back())


func _battle_toast_push(msg: String) -> void:
	_toast_queue.append(msg)
	if not _toast_playing:
		_toast_playing = true
		_battle_toast_next()


func _battle_toast_next() -> void:
	if _toast_queue.is_empty():
		_toast_playing = false
		return
	while _toast_entries.size() >= TOAST_MAX:
		_battle_toast_drop(_toast_entries[0])
	var msg: String = _toast_queue.pop_front()
	var lb := Label.new()
	lb.text = msg
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lb.custom_minimum_size = Vector2(0, 18)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lb.add_theme_font_size_override("font_size", 12)
	lb.add_theme_color_override("font_color", Color("ffe9b0"))
	lb.add_theme_color_override("font_outline_color", Color("181a12"))
	lb.add_theme_constant_override("outline_size", 4)
	_toast_box.add_child(lb)
	var entry := {"label": lb, "tw": null}
	_toast_entries.append(entry)
	var tw := create_tween()
	entry["tw"] = tw
	tw.tween_interval(TOAST_HOLD)
	tw.tween_property(lb, "modulate:a", 0.0, TOAST_FADE)
	tw.tween_callback(_battle_toast_drop.bind(entry))
	_toast_step_tw = create_tween()
	_toast_step_tw.tween_interval(TOAST_STEP)
	_toast_step_tw.tween_callback(_battle_toast_next)


func _battle_toast_drop(entry: Dictionary) -> void:
	if not _toast_entries.has(entry):
		return
	_toast_entries.erase(entry)
	var tw: Tween = entry.get("tw")
	if tw != null and tw.is_valid():
		tw.kill()
	var lb: Label = entry.get("label")
	if lb != null and is_instance_valid(lb):
		lb.queue_free()


func _clear_battle_toasts() -> void:
	if _toast_step_tw != null and _toast_step_tw.is_valid():
		_toast_step_tw.kill()
	_toast_step_tw = null
	for e in _toast_entries.duplicate():
		var tw: Tween = e.get("tw")
		if tw != null and tw.is_valid():
			tw.kill()
		var lb: Label = e.get("label")
		if lb != null and is_instance_valid(lb):
			lb.queue_free()
	_toast_entries.clear()
	_toast_queue.clear()
	_toast_playing = false
	_last_log_msg = ""


# ---------------- 全自动开关 / 我方单位泛化（2026-12-15） ----------------

## 我方单位 = 主角或已入队伙伴；敌人的回合永远走 AI，不归这个开关管。
func _is_player_uid(uid: String) -> bool:
	if uid.is_empty() or state.is_empty():
		return false
	if uid == String(state.get("hero_id", "")):
		return true
	var aid := String(state.get("ally_id", ""))
	return not aid.is_empty() and uid == aid


## 左侧头像卡/技能栏/状态牌跟着「当前可控单位」走；敌人回合时回落到主角。
func _controlled_uid() -> String:
	var uid := String(state.get("active", ""))
	return uid if _is_player_uid(uid) else String(state.get("hero_id", ""))


func _refresh_auto_btn() -> void:
	if _auto_btn == null:
		return
	_auto_btn.text = "自动：开" if auto_battle else "自动：关"
	_auto_btn.modulate = Color(1.35, 1.28, 0.92) if auto_battle else Color(1, 1, 1)


func _on_auto_btn() -> void:
	_set_auto(not auto_battle)


## 开关只作用于当前这一场：open() 里会重置为关；中途切换作废已排队的托管。
func _set_auto(on: bool) -> void:
	if not _open or auto_battle == on:
		return
	auto_battle = on
	_auto_guard += 1
	_cancel_target()
	_refresh_auto_btn()
	_log_line("全自动：%s · 我方全员%s" % [
		"开" if on else "关", "由 AI 出手" if on else "由玩家操控"])
	_refresh_positions()
	_refresh_hud()
	if on and _is_player_uid(String(state.get("active", ""))):
		_run_auto_player_turn_if_needed()


## 招式表按当前可控单位重建：主角沿用开战锁定的表（含调试覆盖），
## 伙伴读角色页武学页的实际装配（2026-12-15：不能再写死青石拳）。
func _skill_list_for(uid: String) -> Array:
	if uid == String(state.get("hero_id", "")):
		return _hero_skill_list.duplicate(true)
	var u := CORE.unit_of(state, uid)
	var mref = u.get("martial_ref", null)
	if mref != null:
		return build_skill_list(mref)
	var out: Array = [{
		"id": "punch", "name": "直拳", "kind": "普攻", "power": 25.0, "mp": 0,
		"range": RANGE.max_range("punch"), "effect": "", "chance": 0.0, "pierce": false,
	}]
	var sk: Dictionary = u.get("skill", {})
	if not sk.is_empty():
		var s := sk.duplicate(true)
		s["kind"] = "技能"
		if not s.has("range"):
			s["range"] = RANGE.max_range(String(s.get("id", "")))
		out.append(s)
	return out


func _sync_skill_menu() -> void:
	var uid := _controlled_uid()
	if uid == _skill_menu_uid:
		return
	_skill_menu_uid = uid
	_skill_list = _skill_list_for(uid)
	_cancel_target()
	_rebuild_skill_menu()


## 头像取「头 + 肩」：动作表单帧 64×64，人物实占 x23..40 / y25..62（实测），
## 所以裁 (22,23,20,20)。AtlasTexture 再套一层 AtlasTexture，region 仍用图集绝对坐标。
static func _head_tex(src: Texture2D) -> Texture2D:
	if src is AtlasTexture:
		var at := src as AtlasTexture
		var out := AtlasTexture.new()
		out.atlas = at.atlas
		out.region = Rect2(at.region.position + Vector2(22, 23), Vector2(20, 20))
		return out
	return src


static func _portrait_file_exists(key: String) -> bool:
	return FileAccess.file_exists(
		ProjectSettings.globalize_path("res://assets/portraits_battle/%s_right.png" % key))


## 统一头像：按 uid 取该人物「向右看」的头肩像（侧面帧镜像朝右）。
## 主角=hero、伙伴=leinning、对手=real_enemy_id（训练武夫=wufu）。
## 找不到对应素材时返回 null，由调用方回退到旧裁头图。
func _battle_portrait(uid: String) -> Texture2D:
	if uid.is_empty() or state.is_empty():
		return null
	var key := ""
	if uid == String(state.get("hero_id", "")):
		key = "hero"
	elif uid == String(state.get("ally_id", "")):
		key = String(uid)
	else:
		# 多敌 uid 带 #波_序 后缀，真实敌人 id 存在单位的 enemy_id 字段里。
		var eu := CORE.unit_of(state, uid)
		key = String(eu.get("enemy_id", ""))
		if key.is_empty():
			key = String(state.get("real_enemy_id", ""))
		# 漕帮打手/船手共用同一张向右看头像（004 形象）；石大夯用 008 形象头像。
		# 2026-12-28：沈观澜与敌人录统一用现有向右看人形头像，避免战斗回退到「武夫」脸。
		if key == "caobang_thug" or key == "caobang_boatman":
			key = "caobang"
		elif key == "quarry_foreman":
			key = "shidahang"
		elif key == "caobang_helmsman":
			key = "heidadafeng"
		elif key.is_empty() or not _portrait_file_exists(key):
			key = "wufu"
	if key.is_empty():
		return null
	if not _right_portraits.has(key):
		var p := "res://assets/portraits_battle/%s_right.png" % key
		# 新加的 PNG 未走编辑器导入（没有 .import/.ctex），游戏模式直接用 Image 读盘，
		# 避免 ResourceLoader.exists 返回 false；小图仅加载一次并缓存。
		var tex: Texture2D = null
		if ResourceLoader.exists(p):
			tex = load(p) as Texture2D
		elif _portrait_file_exists(key):
			var img := Image.load_from_file(ProjectSettings.globalize_path(p))
			if not img.is_empty():
				tex = ImageTexture.create_from_image(img)
		_right_portraits[key] = tex
	return _right_portraits[key] as Texture2D


## 状态牌：跟在各自头像卡右边（参考图：左侧一列人物卡），不单独占一块面板。
## 图标来自 assets/icons_status/<status_id>.png，顺序与 status_effects.ORDER 一致。
func _build_status_panel(root: Control) -> void:
	var row_y := {"hero": 102.0, "ally": 160.0, "enemy": 218.0}
	for row in ["hero", "ally", "enemy"]:
		var y := float(row_y[row])
		var slots: Array = []
		for i in STATUS.ORDER.size():
			var x := 60.0 + i * 15.0
			var tr := TextureRect.new()
			tr.position = Vector2(x, y)
			tr.size = Vector2(14, 14)
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tr.visible = false
			root.add_child(tr)
			var num := _mk_label(root, "", x + 4.0, y + 7.0, 10, 7, 8, Color("f2cf6a"))
			num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			num.visible = false
			num.add_theme_constant_override("outline_size", 3)
			num.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.04, 0.95))
			slots.append({"icon": tr, "num": num})
		_status_icon_slots[row] = slots


func _status_texture(sid: String) -> Texture2D:
	if _status_tex.has(sid):
		return _status_tex[sid] as Texture2D
	var p := "res://assets/icons_status/%s.png" % sid
	var tex: Texture2D = null
	if ResourceLoader.exists(p):
		tex = load(p) as Texture2D
	_status_tex[sid] = tex
	return tex


func _refresh_status_hud(uid: String, row: String) -> void:
	if not _status_icon_slots.has(row):
		return
	var slots: Array = _status_icon_slots[row]
	var u := CORE.unit_of(state, uid)
	var list: Array = []
	if not u.is_empty():
		list = u.get("statuses", []) as Array
	# 按 ORDER 紧凑排列：只把**有状态**的依次放进槽位，不留固定空位。
	# 状态消失时后面的会自动前移，这是常见的 debuff 栏表现。
	var slot_idx := 0
	for sid in STATUS.ORDER:
		var ent := STATUS.find(list, String(sid))
		if ent.is_empty():
			continue
		if slot_idx >= slots.size():
			break
		var slot: Dictionary = slots[slot_idx]
		var tr: TextureRect = slot["icon"] as TextureRect
		var num: Label = slot["num"] as Label
		tr.texture = _status_texture(String(sid))
		tr.visible = tr.texture != null
		num.text = str(maxi(1, int(ent.get("dur", 0))))
		num.visible = tr.visible
		slot_idx += 1
	# 剩余空槽全部隐藏（上一手有状态、这一手没了，必须清掉）
	for i in range(slot_idx, slots.size()):
		var slot: Dictionary = slots[i]
		(slot["icon"] as TextureRect).visible = false
		(slot["num"] as Label).visible = false


## 顶部行动条：紫色→橙色刻度 + 少侠/对手头像按集气停位，当前行动者加金框。
func _draw_gauge(ci: Control) -> void:
	if state.is_empty():
		return
	var w := ci.size.x
	var h := ci.size.y
	var track_y := 15.0
	var track_h := 10.0
	var stops := [Color("7a5796"), Color("5b76a8"), Color("b68847"), Color("c25e4e")]
	for i in stops.size():
		var seg_w := w / float(stops.size())
		ci.draw_rect(Rect2(seg_w * i, track_y, seg_w, track_h), stops[i])
	ci.draw_rect(Rect2(0, track_y, w, track_h), Color(1, 1, 1, 0.22), false, 1.0)
	for i in range(5):
		var tx := w * float(i) / 4.0
		ci.draw_line(Vector2(tx, track_y + track_h), Vector2(tx, track_y + track_h + 3), Color("d8d2c0"), 1.0)
	var font: Font = ThemeDB.fallback_font
	ci.draw_string(font, Vector2(0, 2), "-500", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("bdb7a6"))
	ci.draw_string(font, Vector2(w * 0.5, 2), "0", HORIZONTAL_ALIGNMENT_CENTER, -1, 8, Color("bdb7a6"))
	ci.draw_string(font, Vector2(w, 2), "1000", HORIZONTAL_ALIGNMENT_RIGHT, -1, 8, Color("bdb7a6"))
	# 头像压在色条上（和参考图一样），不占刻度文字那一行。
	var active := String(state.get("active", ""))
	var gauge_uids := [String(state.get("hero_id", "")), String(state.get("dummy_id", ""))]
	var aid0 := String(state.get("ally_id", ""))
	if not aid0.is_empty() and not CORE.unit_of(state, aid0).is_empty():
		gauge_uids.append(aid0)
	for uid in gauge_uids:
		if uid.is_empty():
			continue
		var g := clampf(float((state.get("gauge", {}) as Dictionary).get(uid, 0.0)) / CORE.GAUGE_MAX, 0.0, 1.0)
		var cx := w * g
		# 2026-12-23 全员统一「向右看」头肩像：方形 20px，等比居中，当前行动者金框。
		var tex := _battle_portrait(uid)
		if tex != null:
			var tw := float(tex.get_width())
			var th := float(tex.get_height())
			var s := minf(20.0 / tw, 20.0 / th)
			var dw := tw * s
			var dh := th * s
			ci.draw_texture_rect(tex, Rect2(cx - dw * 0.5, track_y - 3 + (20.0 - dh) * 0.5, dw, dh), false)
		if uid == active:
			ci.draw_rect(Rect2(cx - 11, track_y - 4, 22, 22), Color("f2cf6a"), false, 2.0)


## 底部一排攻击/技能圆钮（参考「武学列表」的圆形图标设计）：
##   圆环底盘 + 圆形裁剪的武功图 + 左上角快捷键数字 + 图标下方只写技能名。
## 选中项加金边。
func _rebuild_skill_menu() -> void:
	if _skill_menu == null:
		return
	_hide_skill_tip()
	for c in _skill_menu.get_children():
		c.queue_free()
	_skill_buttons.clear()
	var total := mini(_skill_list.size(), 5)
	# 3 个以内用大图标（44px），学满 skill1/2/3 变 4 个（含普攻）时自动缩到 32px。
	var big := total <= 3
	var dia := 44.0 if big else 32.0
	# 按钮宽度只比图标宽 8px（用户 12-07：三个技能太分散）。
	# 之前 bw=92 而图标只有 44，左右各空 24px，相邻图标边缘隔了 52px。
	var bw := dia + 8.0
	var bh := 64.0 if big else 48.0
	var gap := 8.0 if big else 6.0
	var start_x := (360.0 - (total * bw + (total - 1) * gap)) * 0.5
	for i in total:
		var sk: Dictionary = _skill_list[i]
		var b := Button.new()
		b.text = ""          # 文字全部由子节点画
		# flat = 不画按钮底板 —— 参考图第 3 点：只要图标/名字/按键，不要外面的方框。
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.position = Vector2(start_x + i * (bw + gap), 0)
		b.size = Vector2(bw, bh)
		b.pressed.connect(_choose_skill.bind(i))
		b.mouse_entered.connect(func(): _show_skill_tip(i))
		b.mouse_exited.connect(_hide_skill_tip)
		_skill_menu.add_child(b)
		_skill_buttons.append(b)

		var cx := (bw - dia) * 0.5
		# 圆框（用户 12-07 定）：按钮底板不要，但图标**自己**要一圈圆框 ——
		# 深色圆底 + 2px 浅米色圆环，就是参考图那种「圆头像」。
		# 环先加（下层），图标再盖在上面内缩 2px，环正好包在图标外沿，不糊住图案。
		var ring := Panel.new()
		ring.position = Vector2(cx, 0.0)
		ring.size = Vector2(dia, dia)
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rsb := StyleBoxFlat.new()
		rsb.bg_color = Color("241d2c")
		rsb.set_corner_radius_all(int(dia * 0.5))
		rsb.set_border_width_all(2)
		rsb.border_color = Color("ded7c4")
		ring.add_theme_stylebox_override("panel", rsb)
		b.add_child(ring)

		# 图标：裁成圆形塞进环内；普攻也有专属图（icons_skill/punch.png）。
		# 2026-12-15 修「图标歪+超框」：原实现把 32×32 源图用 KEEP_ASPECT_CENTERED
		# 塞进 inner 方块——源图有透明留白、图案偏心（青石拳/毒砂掌的拳掌顶边），
		# 再加 shaders 按整块 UV 裁圆，视觉上就歪且越环。改为先 AtlasTexture 裁掉
		# 源图留白取「图案外接正方形」，再铺满 inner，shader 用 UV 内切圆收边。
		var inner := dia - 4.0
		var ip := skill_icon_path(String(sk.get("id", "")))
		if ip != "":
			var src_tex := load(ip) as Texture2D
			var tr := TextureRect.new()
			if src_tex != null:
				var crop := _skill_icon_crop(src_tex)
				var atlas := AtlasTexture.new()
				atlas.atlas = src_tex
				atlas.region = crop
				tr.texture = atlas
			tr.position = Vector2(cx + 2.0, 2.0)
			tr.size = Vector2(inner, inner)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_SCALE
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tr.material = _circle_mask_material()
			b.add_child(tr)
		else:
			## 占位圆点也按 80% 缩（和 shader 圆一致），避免没有图标的招式顶环。
			var dot_side := inner * 0.8
			var dot_off := (inner - dot_side) * 0.5
			var dot := Panel.new()
			dot.position = Vector2(cx + 2.0 + dot_off, 2.0 + dot_off)
			dot.size = Vector2(dot_side, dot_side)
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var dsb := StyleBoxFlat.new()
			dsb.bg_color = Color("a08a63")   # 纯色占位（等普攻有专属图再换）
			dsb.set_corner_radius_all(int(dot_side * 0.5))
			dot.add_theme_stylebox_override("panel", dsb)
			b.add_child(dot)

		# 按键（1/2/3）：压在图标左上角，带深色描边，浮在草地上也看得清。
		if i < 3:
			var num := _mk_label(b, str(i + 1), cx - 7.0, -4.0, 14, 12, 9, Color("f2cf6a"))
			num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			num.add_theme_constant_override("outline_size", 3)
			num.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.04, 0.95))

		# 名字：图标正下方（没有底板，靠描边压住底下的草地/瓦片）。
		# 按钮收窄后 4 字技能名会顶到边，Label 左右各放宽 10px 让它居中溢出。
		var nm := _mk_label(b, String(sk.get("name", "")), -10.0, dia + 1.0, bw + 20.0, 14,
			10 if big else 9)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_constant_override("outline_size", 3)
		nm.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.04, 0.95))


## 技能悬停提示：复用全库 ItemTipCard，显示耗气 / 射程 / 威力 / 冷却 / 附带状态。
func _skill_tip_text(idx: int) -> String:
	if idx < 0 or idx >= _skill_list.size():
		return ""
	var sk: Dictionary = _skill_list[idx]
	var lines: Array[String] = []
	lines.append("%s · %s" % [String(sk.get("name", "—")), String(sk.get("kind", "技能"))])
	var parts: Array[String] = ["真气 %d" % int(sk.get("mp", 0)),
		"射程 %d" % int(sk.get("range", 1))]
	if float(sk.get("power", 0.0)) > 0.0:
		parts.append("威力 %d" % int(roundf(float(sk.get("power", 0.0)))))
	lines.append("　".join(parts))
	var sid := String(sk.get("id", ""))
	if martial_ref != null and martial_ref.has_method("cd_of") and not sid.is_empty():
		var cd := int(martial_ref.call("cd_of", sid))
		if cd > 0:
			lines.append("冷却 %d 手" % cd)
	var eff := String(sk.get("effect", ""))
	if not eff.is_empty():
		var eff_cn := {"poison": "中毒", "bleed": "流血", "burn": "灼烧", "slow": "减速",
			"stun": "眩晕", "charm": "定身", "armor_break": "破甲", "internal": "内伤"}
		var eff_line := "附带：" + String(eff_cn.get(eff, eff))
		var chance := float(sk.get("chance", 0.0))
		if chance > 0.0:
			eff_line += "（%d%%）" % int(roundf(chance * 100.0))
		lines.append(eff_line)
	return "\n".join(lines)


func _show_skill_tip(idx: int) -> void:
	if _skill_tip == null:
		return
	var txt := _skill_tip_text(idx)
	if not txt.is_empty():
		_skill_tip.call("show_text", txt)


func _hide_skill_tip() -> void:
	if _skill_tip != null:
		_skill_tip.call("hide")


## 圆形遮罩材质：把方形贴图裁成圆（技能图标按参考图做成圆形）。
## 缓存一份，重建技能栏时不重复编译 shader。
## 半径收一点（0.23 而非 0.25）：裁切圆内切于 inner 方块后再留 1px 边，
## 图案不会再顶到米色环、更不会越环。
static var _circle_mat: ShaderMaterial
static func _circle_mask_material() -> ShaderMaterial:
	if _circle_mat == null:
		var sh := Shader.new()
		## 半径平方 0.10 → 圆半径≈0.316（直径=方块的 63%）。
		## 之前 0.23≈方块内切圆 0.25，圆几乎占满方块 → 图案外接框铺满后顶到米色环，
		## 看着就是「超出圆框」。收到 0.10 后图案圆明显缩小、四周留深色边，稳稳在环内。
		## 0.16 实测仍偏大顶环、0.06 偏小，0.10 是放大截图反复比对后的折中。
		sh.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec2 p = UV - vec2(0.5);\n\tif (dot(p, p) > 0.10) {\n\t\tCOLOR.a = 0.0;\n\t}\n}"
		_circle_mat = ShaderMaterial.new()
		_circle_mat.shader = sh
	return _circle_mat


## 取技能图标「图案外接正方形」：扫描 alpha，找非透明像素的包围盒，
## 再以中心为基准扩成正方形（避免椭圆图案被拉变形），略留 1px 余量。
## 这样铺满 inner 后图案居中、不顶环；结果按纹理路径缓存，避免每帧重扫。
static var _icon_crop_cache := {}
static func _skill_icon_crop(tex: Texture2D) -> Rect2:
	var key := tex.get_path()
	if _icon_crop_cache.has(key):
		return _icon_crop_cache[key] as Rect2
	var img: Image = tex.get_image()
	var w := img.get_width()
	var h := img.get_height()
	var min_x := w
	var min_y := h
	var max_x := -1
	var max_y := -1
	for y in range(h):
		for x in range(w):
			## Godot 4 的 Color.a 是 0~1 浮点（不是 0~255）！
			## 原先写 `a > 8` 恒为假 → 外接框永远算不出 → 回退整张 32×32，
			## 图案留白没被裁掉、铺满 inner 顶到圆环，看起来就是「图标没修/超框」。
			## 阈值 0.031 ≈ 8/255，和原意一致。
			if img.get_pixel(x, y).a > 0.031:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
	var crop := Rect2(0, 0, w, h)
	if max_x >= min_x and max_y >= min_y:
		## 外接正方形留 1px 余量再铺满 inner：像素图放大后边缘不至于紧贴米色环。
		var side := mini(maxi(max_x - min_x + 1, max_y - min_y + 1) + 2, mini(w, h))
		var cx := float(min_x + max_x) * 0.5
		var cy := float(min_y + max_y) * 0.5
		var x0 := clampi(int(roundf(cx - float(side) * 0.5)), 0, maxi(0, w - side))
		var y0 := clampi(int(roundf(cy - float(side) * 0.5)), 0, maxi(0, h - side))
		crop = Rect2(float(x0), float(y0), float(side), float(side))
	_icon_crop_cache[key] = crop
	return crop


## 技能 id → 图标路径。
##
## 技能 id 虽然等于秘籍**物品** id（manual / external_manual / internal_manual /
## yellow_scroll），但图标**不能**用物品图 —— `assets/icons/` 里那是书本、卷轴、羊皮纸，
## 是「秘籍长什么样」，不是「这招打出来什么样」。用户 12-05 明确纠正过这一点。
##
## 技能图在 `assets/icons_skill/`（武学列表用的是同一套）：
##   external_manual 青石拳 → 握拳 · yellow_scroll 碎石剑法 → 石中剑
##   manual 养元诀 → 香炉 · internal_manual 踏草步 → 布鞋
##
## 保底冲拳（chongquan）没有自己的技能图，借青石拳的握拳。
## 普攻（punch）：2026-12-13 用户给定 pugong1.png，缩放存为 icons_skill/punch.png，
## 按同名规则自动命中，不再走纯色圆占位。
## 技能图缺失时才退回物品图（总比空着强）；都找不到返回空串，调用方画纯色圆。
static func skill_icon_path(sid: String) -> String:
	var real := "external_manual" if sid == "chongquan" else sid
	if real.is_empty():
		return ""
	for p in ["res://assets/icons_skill/%s.png" % real,
			"res://assets/icons/%s.png" % real]:
		if ResourceLoader.exists(p):
			return p
	return ""


# ---------------- 开 / 关 ----------------

func open(tier: String = "beast", seed: int = 0) -> void:
	if _open:
		return
	if pending_encounter_id.is_empty():
		pending_encounter_waves = []
		_wave_total = 1
	_enemy_skill_cd.clear()
	_enemy_phase = {}
	_close_unit_info()
	_clear_battle_toasts()
	tier_id = tier if TIERS.DEFS.has(tier) else "beast"
	var hero: Dictionary = _fallback_hero()
	if hero_provider.is_valid():
		var from_main: Dictionary = hero_provider.call()
		if not from_main.is_empty():
			hero = from_main
	# 装备加成/熟练度仍不进伤害（计划书 §2 收窄）；用户 12-04 追加的「技能」真做并接武学槽。
	hero["knowledge"] = 0.0
	hero["mastery"] = 0.0
	_skill_list = build_skill_list(martial_ref)
	hero["skill"] = (_skill_list[0] as Dictionary).duplicate()   # 默认普攻
	# 真气：低六维主角 mp_max 可能是 0，演武场给保底，保证技能按键真能放出来。
	var mmax := maxf(60.0, float(hero.get("mp_max", 0.0)))
	hero["mp_max"] = mmax
	# 2026-12-15 探索态气血/真气双向同步：
	#   真敌人战（open_enemy 设了 pending_enemy_id）→ 用 main 传来的探索态当前血量起算，
	#     战斗结束由 main 把剩余写回探索态；演武场（训练人偶）仍每次满血满气，不落盘。
	#   hero_provider 传来的 hp/mp 若 <=0 视为满（防御性：读档前/未初始化时不让玩家空血开战）。
	var is_encounter := not pending_encounter_waves.is_empty()
	var real_fight := is_encounter or (not pending_enemy_id.is_empty() and ENEMY_DB.has_enemy(pending_enemy_id))
	if real_fight:
		var carry_hp := float(hero.get("hp", -1.0))
		var carry_mp := float(hero.get("mp", -1.0))
		hero["hp"] = carry_hp if carry_hp > 0.0 else float(hero.get("hp_max", 220.0))
		hero["mp"] = clampf(carry_mp, 0.0, mmax) if carry_mp >= 0.0 else mmax
	else:
		hero["mp"] = mmax
	hero["pos"] = HERO_START.duplicate()
	hero["facing"] = "E"
	hero["statuses"] = []
	hero["alive"] = true
	if not real_fight:   # 真敌人战血量已在上面按探索态当前值设好，别覆盖；演武场满血
		hero["hp"] = float(hero.get("hp_max", 220.0))

	var enemy: Dictionary
	var enemies: Array = []
	var is_real_enemy := is_encounter or (not pending_enemy_id.is_empty() and ENEMY_DB.has_enemy(pending_enemy_id))
	if is_encounter:
		# 多敌波次：当前波全部同场，状态由 CORE.new_battle 后统一挂入。
		enemies = _wave_units(_wave_index)
		last_enemy_reward = {}
	else:
		if is_real_enemy:
			# 真敌人（enemy_db）：完整数值/招式/掉落；位置沿用演武场敌人起点。
			enemy = ENEMY_DB.make(pending_enemy_id, pending_enemy_level)
			enemy["pos"] = ENEMY_START.duplicate()
			enemy["facing"] = "W"
			last_enemy_reward = ENEMY_DB.reward_of(enemy)
		else:
			enemy = TIERS.make(tier_id, ENEMY_START.duplicate())
			last_enemy_reward = {}
		enemies = [enemy]
	# 多英雄助战（2026-12-14）：party_provider 返回已入队伙伴单位；
	# 最多只带 1 个（目前只有乐绾宁），摆到 ally 起点。没入队/没注入 → 空数组，1v1 不变。
	var allies: Array = []
	state = {"ally_id": ""}   # 占位，下面 new_battle 后覆盖
	if party_provider.is_valid():
		var from_party: Array = party_provider.call()
		for raw in from_party:
			if raw is Dictionary and not (raw as Dictionary).is_empty():
				var au: Dictionary = raw
				au["pos"] = ALLY_START.duplicate()
				au["facing"] = "E"
				au["statuses"] = []
				au["alive"] = true
				allies.append(au)
				break   # 目前只带一个伙伴
	state = CORE.new_battle(hero, enemies[0], seed, allies)
	if enemies.size() > 1:
		state["enemies"] = enemies
		for e in enemies:
			state["gauge"][String(e.get("id", ""))] = 0.0
		state["dummy_id"] = String(enemies[0].get("id", ""))
	if not allies.is_empty():
		state["ally_id"] = String((allies[0] as Dictionary).get("id", ""))
	# 真敌人不带 training 标记 → settle_growth 会产修为/熟练度；训练人偶有 training=true。
	state["real_enemy_id"] = pending_enemy_id if is_real_enemy else ""
	if is_encounter:
		state["encounter_id"] = pending_encounter_id
		state["wave_index"] = _wave_index
		state["wave_total"] = _wave_total
		# 仅首波重置累计奖励；后续波次保留前面累计（main 在整场结束后统一结算）。
		if _wave_index == 0:
			last_encounter_reward = {"exp": 0, "loot": [], "enemy_ids": []}
	# 战场从默认 8×6 换成演武场 14×12，和瓦片地图同尺寸。
	state["grid"]["w"] = MAPW
	state["grid"]["h"] = MAPH
	state["grid"]["blocked"] = []
	# new_battle 里按默认 8×6 算过一次；换成演武场 14×12 后必须重算固定可达域。
	CORE.refresh_move_cells(state, String(state.get("active", "")))
	# CORE 的开场日志是旧口径（不还手），换成三档口径。
	if is_encounter:
		var enc: Dictionary = ENEMY_DB.ENCOUNTERS.get(pending_encounter_id, {})
		state["log"] = ["%s · 第 %d/%d 波" % [String(enc.get("name", pending_encounter_id)),
			_wave_index + 1, _wave_total]]
	elif is_real_enemy:
		var rd: Dictionary = ENEMY_DB.DEFS.get(pending_enemy_id, {})
		var rn := String(rd.get("name", pending_enemy_id))
		var rid := String(rd.get("region", ""))
		var rname := String((ENEMY_DB.REGIONS.get(rid, {}) as Dictionary).get("name", "后山"))
		state["log"] = ["%s遭遇：%s · 打赢有经验和掉落" % [rname, rn]]
	else:
		state["log"] = ["对手：%s（无经验、无掉落）" % TIERS.label(tier_id)]

	_open = true
	_auto_close_guard += 1   # 上一场若留着延迟退场计时，到这里作废
	# 全自动：每场开局一律关；上一场排队的托管计时/回合链全部作废。
	auto_battle = false
	_auto_guard += 1
	_turn_serial += 1
	_refresh_auto_btn()
	visible = true
	_hud_root.visible = true
	_result_lb.visible = false
	if _victory_banner != null:
		_victory_banner.visible = false
	if _wave_banner != null:
		_wave_banner.visible = false
	_pending_throw.clear()
	if _bag_panel != null:
		_bag_panel.visible = false
	_hide_bag_tip()
	_collect_bag_items()
	_pending_skill = {}
	_walking = false
	_hero_attack_playing = false   # 开新场清掉上一场可能没播完的攻击动画
	_floats.clear()
	_impacts.clear()
	_event_cursor = 0
	# 上一场留下的鼠标框不能带进来（进战斗时鼠标可能停在屏幕任意位置）。
	_hover_cell = Vector2i(-1, -1)
	zoom_idx = _auto_default_zoom_idx()
	_apply_zoom()
	# 2026-12-12 真敌人贴图覆盖 + 2026-12-24 多敌逐只装配。
	_apply_enemy_textures(enemies, is_real_enemy)
	# 在场全员头像卡的贴图/姓名由 _refresh_roster 统一刷新
	_rebuild_skill_menu()
	# --battle-3skills：固定成「直拳 + 青石拳 + 碎石剑法」三槽，专供图标/排版截图验收。
	# 不复用存档的已学列表 —— 否则学没学满、学了哪几门都会让截图变样。
	# 三个 id 都取真实的，图标才落得到 assets/icons_skill/ 对应那张
	# （external_manual=握拳、yellow_scroll=石中剑）。
	if OS.get_cmdline_user_args().has("--battle-3skills"):
		var head: Array = []
		if not _skill_list.is_empty():
			head.append(_skill_list[0])          # 保留普攻（直拳）
		_skill_list = head
		_skill_list.append({"id": "external_manual", "name": "青石拳", "kind": "技能",
			"power": 30.0, "mp": 10, "range": RANGE.max_range("external_manual"),
			"effect": "", "chance": 0.0, "pierce": false})
		_skill_list.append({"id": "yellow_scroll", "name": "碎石剑法", "kind": "技能",
			"power": 40.0, "mp": 20, "range": RANGE.max_range("yellow_scroll"),
			"effect": "", "chance": 0.0, "pierce": false})
		_rebuild_skill_menu()
	# --battle-status：给双方塞状态，专供状态 HUD 截图验收（不写存档）。
	# 2026-12-10：改成两边合起来覆盖全部 11 种（此前漏了 burn / chill / root，
	# 而这三张正是新加/占位过的图标，截图验收根本看不到）。
	if OS.get_cmdline_user_args().has("--battle-status"):
		var hu := CORE.unit_of(state, String(state.get("hero_id", "")))
		var eu := CORE.unit_of(state, String(state.get("dummy_id", "")))
		hu["statuses"] = [
			{"id": "poison", "dur": 3, "src_atk": 40.0},
			{"id": "bleed", "dur": 2, "src_atk": 42.0},
			{"id": "burn", "dur": 3, "src_atk": 40.0},
			{"id": "chill", "dur": 2, "src_atk": 0.0},
			{"id": "root", "dur": 1, "src_atk": 0.0},
		]
		eu["statuses"] = [
			{"id": "internal", "dur": 3, "src_atk": 0.0},
			{"id": "slow", "dur": 2, "src_atk": 0.0},
			{"id": "stun", "dur": 1, "src_atk": 0.0},
			{"id": "charm", "dur": 2, "src_atk": 0.0},
			{"id": "fear", "dur": 3, "src_atk": 0.0},
			{"id": "armor_break", "dur": 2, "src_atk": 0.0},
		]
	# 锁定主角招式表（含 --battle-3skills 等调试覆盖）；之后切到伙伴、再切回来都恢复这份。
	_hero_skill_list = _skill_list.duplicate(true)
	_skill_menu_uid = String(state.get("hero_id", ""))
	_refresh_positions()
	_refresh_hud()
	# 2026-12-11 修：开战若敌人集气先满（没学武学的主角集气慢），自动推进敌人回合，
	# 否则敌人卡在行动位、主角拿不到白格。主角先手时本函数内部直接返回，无副作用。
	var active_at_open := String(state.get("active", ""))
	var is_enemy_active := false
	for raw in state.get("enemies", []):
		if String((raw as Dictionary).get("id", "")) == active_at_open:
			is_enemy_active = true
			break
	if is_enemy_active:
		_run_enemy_turn_if_needed()


## 当前波单位：uid 唯一化 + 站位错开，避免同波同 id 敌人重叠。
func _wave_units(idx: int) -> Array:
	var raws: Array = pending_encounter_waves[idx] if idx >= 0 and idx < pending_encounter_waves.size() else []
	# 避开我方起点 HERO_START(5,8) / ALLY_START(6,8)，彼此也不重叠。
	var offsets := [[0, 0], [2, 0], [1, 2], [-1, -1], [3, 1], [0, 2]]
	var out: Array = []
	for i in raws.size():
		var e: Dictionary = (raws[i] as Dictionary).duplicate(true)
		var eid := String(e.get("id", ""))
		e["enemy_id"] = eid
		if raws.size() > 1 or pending_encounter_waves.size() > 1:
			e["id"] = "%s#%d_%d" % [eid, idx, i]
		var off: Array = offsets[mini(i, offsets.size() - 1)]
		e["pos"] = [ENEMY_START[0] + int(off[0]), ENEMY_START[1] + int(off[1])]
		e["facing"] = "W"
		out.append(e)
	return out


## 给同场每只敌人装配精灵缩放/贴图/跑步帧；_enemy_sprite 等旧引用仍指向第一只。
func _apply_enemy_textures(enemies: Array, is_real_enemy: bool) -> void:
	var uids: Array = []
	for e in enemies:
		uids.append(String((e as Dictionary).get("id", "")))
	_reset_enemy_sprites(uids)
	for i in enemies.size():
		var e: Dictionary = enemies[i]
		var uid := String(e.get("id", ""))
		var eid := String(e.get("enemy_id", pending_enemy_id))
		var sp: Sprite2D = _enemy_sprites.get(uid) as Sprite2D
		if sp == null:
			continue
		# 真敌人整张贴图都是身子（蛇/狼），1x 就够一格；人形敌人统一 2x 与主角等高。
		var es := REAL_ENEMY_SCALE if is_real_enemy else SCALE
		if is_real_enemy and eid in FULL_FRAME_ENEMIES:
			es = SCALE
		sp.scale = Vector2(es, es)
		var tex: Texture2D = pending_enemy_tex.get(eid, null) as Texture2D
		if tex == null and i == 0:
			tex = enemy_texture_override
		if tex != null:
			sp.texture = tex
			_enemy_idle_textures[uid] = tex
		else:
			var base: Texture2D = load("res://assets/npc_wufu.png")
			var at := AtlasTexture.new()
			at.atlas = base
			at.region = Rect2(0, 10 * FRAME, FRAME, FRAME)
			sp.texture = at
			_enemy_idle_textures[uid] = at
		var ws_path := String(BANDIT_WALK_SHEETS.get(eid, "")) if is_real_enemy else ""
		var frames: Dictionary = {}
		var has_anim := false
		if not ws_path.is_empty() and ResourceLoader.exists(ws_path):
			var ws := load(ws_path) as Texture2D
			frames = _slice_walk_frames(ws, [0, 2, 3, 5],
				{"down": 0, "left": 1, "up": 2})
			has_anim = not frames.is_empty()
		else:
			var wufu_base: Texture2D = load("res://assets/npc_wufu.png")
			frames = _slice_walk_frames(wufu_base)
		_enemy_walk_frames_by_uid[uid] = frames
		_enemy_has_walk_by_uid[uid] = has_anim
		if i == 0:
			_enemy_sprite = sp
			_enemy_idle_texture = _enemy_idle_textures[uid]
			_enemy_walk_frames = frames
			_enemy_has_walk_anim = has_anim
	for uid in _target_glows.keys():
		var g: Sprite2D = _target_glows[uid] as Sprite2D
		var sp: Sprite2D = _enemy_sprites.get(uid) as Sprite2D
		if g != null and is_instance_valid(g) and sp != null:
			g.texture = sp.texture


## 多波次遭遇入口（2026-12-24）：按 ENEMY_DB.encounter() 的 waves 开战，
## 同波敌人一起上场，清完自动进下一波，全部清完才走结算链。
func open_encounter(enc_id: String, player_level: int = 1, seed: int = 0,
		tex_map: Dictionary = {}) -> void:
	if not ENEMY_DB.ENCOUNTERS.has(enc_id):
		return
	var enc: Dictionary = ENEMY_DB.encounter(enc_id, player_level)
	pending_encounter_id = enc_id
	pending_encounter_waves = enc.get("waves", [])
	pending_encounter_level = int(enc.get("level", -1))
	pending_enemy_ids = []
	for w in pending_encounter_waves:
		for u in w:
			var eid := String((u as Dictionary).get("id", ""))
			if not pending_enemy_ids.has(eid):
				pending_enemy_ids.append(eid)
	pending_enemy_tex = tex_map.duplicate()
	var first := ""
	if not pending_encounter_waves.is_empty():
		var w0: Array = pending_encounter_waves[0]
		if not w0.is_empty():
			first = String((w0[0] as Dictionary).get("id", ""))
	pending_enemy_id = first
	pending_enemy_level = -1
	enemy_texture_override = tex_map.get(first, null)
	_wave_index = 0
	_wave_total = maxi(1, pending_encounter_waves.size())
	open("beast", seed)   # tier 无意义（真敌人走 enemy_db），传默认即可


## 真敌人入口（2026-12-12 后山蛇）：按 enemy_db 的敌人 id 开战，接经验/掉落/成长。
## 贴图可按 enemy id 覆盖（蛇=S形纯色）；不传则用默认武夫帧。
func open_enemy(id: String, level: int = -1, seed: int = 0, tex: Texture2D = null) -> void:
	pending_encounter_id = ""
	pending_encounter_waves = []
	pending_enemy_ids = []
	pending_enemy_tex = {}
	_wave_index = 0
	_wave_total = 1
	pending_enemy_id = id
	pending_enemy_level = level
	enemy_texture_override = tex
	open("beast", seed)   # tier 无意义（真敌人走 enemy_db），传默认即可


## 招式表：普攻 + 武学页已装配的外功槽（skill1/2/3），威力/耗气读 martial 唯一口径。
## 威力按《属性关联表》§0：普攻 25；技能取 martial.power_of()。
## 2026-12-09：绝招槽作废（一个武学=一个招式），主内功是被动、不进招式表。
## 2026-12-11：去掉「没学武学时塞保底冲拳」的历史兜底 —— 没学就该只有直拳，
## 否则玩家会看到自己没学的招式图标（用户报 BUG）。技能栏空着是正常的，普攻永远可用。
static func build_skill_list(martial_ref) -> Array:
	var out: Array = [{
		"id": "punch", "name": "直拳", "kind": "普攻",
		"power": 25.0, "mp": 0,   # §0 普攻固定威力 25
		"range": RANGE.max_range("punch"), "effect": "", "chance": 0.0, "pierce": false,
	}]
	if martial_ref != null:
		for slot in ["skill1", "skill2", "skill3"]:
			var sid := String(martial_ref.skill_at(slot))
			if sid.is_empty():
				continue
			var power := float(martial_ref.power_of(sid))
			if power <= 0.0:
				continue
			# 附加状态（good9 批甲中武学，2026-12-11）：从 martial.MARTIALS[sid] 读
			# status/chance，交给战斗核心按状态抗性掷概率施加（毒砂掌/缠丝手/破甲击）。
			var mdef: Dictionary = MARTIAL_DB.MARTIALS.get(sid, {}) as Dictionary
			var eff := String(mdef.get("status", ""))
			var eff_chance := float(mdef.get("chance", 0.0))
			out.append({
				"id": sid, "name": String(martial_ref.name_of(sid)),
				"kind": "技能",
				# 真气按武学 id 查（此前误传 slot 名，永远查到 0 耗气，已修）。
				"power": power, "mp": int(martial_ref.mp_of(sid)), "range": RANGE.max_range(sid),
				"effect": eff, "chance": eff_chance, "pierce": false,
			})
	# 2026-12-11：不再塞保底冲拳。没学武学 → 招式表只有直拳一列，符合「没学就没有」。
	return out


func _fallback_hero() -> Dictionary:
	# §5 给的基准：六维 10 开局 = 气血220/攻40/防19/集气180/移动4
	return {
		"id": "hero", "name": "少侠", "hp": 220.0, "hp_max": 220.0,
		"mp": 60.0, "mp_max": 60.0, "atk": 40.0, "def": 19.0,
		"qi_speed": 180.0, "move": 4, "crit": 5.0, "crit_damage": 150.0,
		"hit": 90.0, "dodge": 5.0, "parry": 0.0, "damage_reduce": 0.0,
		"crit_res": 0.0, "status_res": 0.0, "knowledge": 0.0, "mastery": 0.0,
		"pos": HERO_START.duplicate(), "facing": "E", "qi": 0.0,
		"statuses": [], "alive": true,
	}


func close() -> void:
	if not _open:
		return
	_open = false
	_auto_guard += 1      # 关场后任何排队的托管都不许再出手
	_turn_serial += 1
	_walking = false
	_hero_attack_playing = false
	_walk_paused = false
	_cancel_target()
	_cancel_throw()
	_close_unit_info()
	_clear_battle_toasts()
	if _bag_panel != null:
		_bag_panel.visible = false
	_hide_bag_tip()
	visible = false
	_hud_root.visible = false
	_hover_cell = Vector2i(-1, -1)
	if _victory_banner != null:
		_victory_banner.visible = false
	if _wave_banner != null:
		_wave_banner.visible = false
	# ★2026-12-12 回归修复：state 必须在 closed.emit() 之后才清！
	# main 的 _on_battle_closed 靠 state 判「真敌人 / 胜负 / 成长」，之前在这里
	# 先清成 {} → 回调全读到空 → 打赢也不结算、蛇不消失、随即又触碰开战，
	# 表现就是「撤退/胜利都退不出战斗」。关闭信号走完再清，结算链才拿得到数据。
	closed.emit()
	state = {}


func is_open() -> bool:
	return _open


## 本场是否为真敌人战斗（main 据此结算经验/掉落；训练人偶返回 false）。
func is_real_battle() -> bool:
	return not String(state.get("real_enemy_id", "")).is_empty()


## 本场战斗结果与敌人信息（main 结算用）。
func battle_result() -> Dictionary:
	var hero_u := CORE.unit_of(state, String(state.get("hero_id", "")))
	var reward: Dictionary = last_enemy_reward.duplicate(true)
	var ids: Array = []
	if not pending_encounter_id.is_empty():
		reward = last_encounter_reward.duplicate(true)
		ids = (last_encounter_reward.get("enemy_ids", []) as Array).duplicate()
		if not reward.has("drops") and reward.has("loot"):
			reward["drops"] = (reward["loot"] as Array).duplicate()
	return {
		"phase": String(state.get("phase", "")),
		"enemy_id": String(state.get("real_enemy_id", "")),
		"reward": reward,
		"enemy_ids": ids,
		"encounter_id": pending_encounter_id,
		# 2026-12-15：带出主角战斗结束时的剩余气血/真气，供 main 写回探索态（双向同步）。
		"hero_hp": float(hero_u.get("hp", 0.0)),
		"hero_mp": float(hero_u.get("mp", 0.0)),
	}


func handle_key(event: InputEvent) -> void:
	if not _open or not (event is InputEventKey):
		return
	# 属性浮层打开时完全接管按键：Esc 只关面板，其它键一律不给战斗/镇上。
	# 之前漏在这里（_unhandled_input 虽 return，但 main.gd 会直接调本函数），
	# 导致面板开着按 A/空格/数字仍会出招，Esc 甚至直接退出战斗。
	if _detail_panel != null and _detail_panel.visible:
		if (event as InputEventKey).pressed \
				and (event as InputEventKey).keycode == KEY_ESCAPE:
			_detail_panel.hide_panel()
		return
	# 动态信息板开着时 Esc 只关信息板，不直接退出战斗
	if _info_panel != null and _info_panel.visible and (event as InputEventKey).pressed \
			and (event as InputEventKey).keycode == KEY_ESCAPE:
		_close_unit_info()
		return
	# G 切黑线：走位动画中也能切，不影响任何回合操作
	if (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_G:
		_toggle_grid_lines()
		return
	if _walking:
		return
	match event.keycode:
		KEY_ESCAPE:
			if not _pending_throw.is_empty():
				_cancel_throw()
			elif _bag_panel != null and _bag_panel.visible:
				_bag_panel.visible = false
				_hide_bag_tip()
			elif _pending_dir != Vector2i.ZERO:
				_cancel_aim()
			elif not _pending_skill.is_empty():
				_cancel_target()
			else:
				close()
		KEY_ENTER, KEY_KP_ENTER:
			if _pending_dir != Vector2i.ZERO:
				_confirm_aim()
		KEY_SPACE:
			_wait()
		KEY_A:
			_on_attack_btn()
		KEY_S:
			_on_skill_btn()
		# 1/2/3 = 技能栏前三招（普攻 + 两个外功）快速释放
		KEY_1, KEY_KP_1:
			_quick_skill(0)
		KEY_2, KEY_KP_2:
			_quick_skill(1)
		KEY_3, KEY_KP_3:
			_quick_skill(2)
		KEY_EQUAL, KEY_KP_ADD:
			_zoom_by(1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			_zoom_by(-1)


# ---------------- 输入与回合 ----------------

func _can_act() -> bool:
	# 关闭自动时，主角与队友都归玩家；开启时我方回合锁住输入，由 AI 托管。
	return _open and not _walking and not auto_battle \
		and String(state.get("phase", "")) == "ongoing" \
		and _is_player_uid(String(state.get("active", "")))


## 鼠标指示器只跟鼠标移动走，用 _input 而不是 _unhandled_input：
## 后者会被 HUD 按钮吃掉（Button 的 mouse_filter = STOP），
## 鼠标一滑到右侧按钮上，指示框就卡在上一格不动了。
func _input(event: InputEvent) -> void:
	if not _open:
		return
	# 面板开着时连鼠标悬停指示框都不更新，避免从模糊层底下透出来。
	if _detail_panel != null and _detail_panel.visible:
		if event is InputEventMouseMotion:
			_set_hover_cell(Vector2i(-1, -1))
		return
	if event is InputEventMouseMotion:
		var sp := (event as InputEventMouseMotion).position
		# 鼠标压在 HUD 上时不画框：HUD 底板是半透明的，白框会从面板底下透出来，
		# 看着像穿模。玩家把鼠标移到按钮上时本来也不需要确认格子。
		if _mouse_on_hud(sp):
			_set_hover_cell(Vector2i(-1, -1))
		else:
			_set_hover_cell(_cell_at(_event_local(sp)))


## 只认「有底板」的控件（Button / Panel / 行动条），不认散落的 Label ——
## Label 的 rect 只是文字框，拿它判会误伤一大片地面。
func _mouse_on_hud(p: Vector2) -> bool:
	if _hud_root == null or not _hud_root.visible:
		return false
	return _hud_hit(_hud_root, p)


func _hud_hit(node: Node, p: Vector2) -> bool:
	for ch in node.get_children():
		if ch is Button or ch is Panel or ch is GaugeLayer:
			var c := ch as Control
			if c.visible and c.get_global_rect().has_point(p):
				return true
		if ch.get_child_count() > 0 and _hud_hit(ch, p):
			return true
	return false


func _set_hover_cell(cell: Vector2i) -> void:
	if cell == _hover_cell:
		return
	_hover_cell = cell
	if _hover_fx != null and is_instance_valid(_hover_fx):
		_hover_fx.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	# 属性浮层打开期间吞掉全部输入（键盘已由 handle_key 接管，这里再兜底标记 handled）
	if _detail_panel != null and _detail_panel.visible:
		get_viewport().set_input_as_handled()
		return
	if _walking:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(1)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(-1)
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			var local := _event_local(event.position)
			# ① 左侧头像卡 / 头顶血条仍弹完整属性浮层（老入口，不冲突）
			var info_uid := _detail_uid_at(event.position, local)
			if not info_uid.is_empty():
				_open_detail(info_uid)
				return
			var cell := _cell_at(local)
			# ② 选招方向 / 暗器投掷阶段：按脚下格处理，别被动态信息板抢走
			if not _pending_skill.is_empty() or not _pending_throw.is_empty():
				if cell.x >= 0:
					_on_cell_clicked(cell.x, cell.y)
				return
			# ③ 2026-12-23 用户定：点场上人物 = 选中（淡黄格 + 泛黄）+ 弹动态信息板，
			#    不再直接出招；出招走「底部选招 → 点方向格 → 使用」。再点同一人关闭。
			var tapped := _field_unit_at(local)
			if not tapped.is_empty():
				_select_unit(tapped)
				return
			# ④ 点空地先关信息板，不连带触发走位
			if _info_panel != null and _info_panel.visible:
				_close_unit_info()
				return
			if cell.x >= 0:
				_on_cell_clicked(cell.x, cell.y)


## 血条 / 头像卡 / 名字条命中 → 对应单位 uid（同时供自检调用）。
func _detail_uid_at(screen_pos: Vector2, local: Vector2) -> String:
	if state.is_empty():
		return ""
	var roster_uids := _roster_uids()
	for i in _roster.size():
		var uid: String = String(roster_uids[i]) if i < roster_uids.size() else ""
		if uid.is_empty():
			continue
		var row: Dictionary = _roster[i]
		for key in ["card", "name", "portrait"]:
			var ctrl := row[key] as Control
			if ctrl != null and ctrl.visible:
				var r: Rect2 = ctrl.get_global_rect().grow(2.0)
				if r.has_point(screen_pos):
					return uid
	# 头顶血条：与 _draw_unit_bars 共用同一矩形计算，避免点击与绘制漂移
	var bars: Array = []
	for pair in _all_sprite_pairs():
		bars.append(pair)
	for b in bars:
		var uid := String(b[0])
		var sp: Sprite2D = b[1]
		if uid.is_empty() or sp == null or not is_instance_valid(sp) or not sp.visible:
			continue
		if _bar_rect(sp).grow(3.0).has_point(local):
			return uid
	return ""


func _bar_rect(sp: Sprite2D) -> Rect2:
	var k := 1.0 / maxf(0.05, _world.scale.x)
	var ob := _opaque_bounds(sp)
	var sc := sp.scale.x
	var w := 36.0 * k
	var h := 5.0 * k
	var x0 := sp.position.x + (ob.position.x + ob.size.x * 0.5) * sc - w * 0.5
	var y0 := sp.position.y + ob.position.y * sc - h - 3.0 * k
	return Rect2(x0, y0, w, h)


func _open_detail(uid: String) -> void:
	if _detail_panel == null or state.is_empty():
		return
	var u := CORE.unit_of(state, uid)
	if u.is_empty():
		return
	var extra := {}
	if detail_provider.is_valid():
		extra = detail_provider.call(uid)
	var portrait: Texture2D = _battle_portrait(uid)
	if portrait == null:
		var sp := _sprite_for(uid)
		if sp != null:
			portrait = sp.texture
	_detail_uid = uid
	_detail_panel.show_panel(u, extra, portrait)


## 这一格现在是不是「能走的金格」（不含起点 0 步）。
func _is_reach_cell(cell: Vector2i) -> bool:
	var k := "%d,%d" % [cell.x, cell.y]
	return _reach.has(k) and int(_reach[k]) > 0


## 事件坐标（视口坐标）→ 战场局部坐标。
## 用 _world 在画布上的完整变换求逆，一次性吃掉「相机 + 视口拉伸 + _world 自身的 scale/position」。
## 不要手搓 canvas 逆变换：canvas_items 拉伸下 canvas_transform 是否含 2× 取决于获取时机，
## 手算很容易在真机点击和脚本模拟点击之间差一个缩放系数（2026-12-04 的教训）。
func _event_local(screen_pos: Vector2) -> Vector2:
	return _world.get_global_transform_with_canvas().affine_inverse() * screen_pos


## 反过来：战场局部坐标 → 视口坐标（模拟点击、调试用）。
func _world_to_screen(local: Vector2) -> Vector2:
	return _world.get_global_transform_with_canvas() * local


## 屏幕鼠标 → 缩放后的世界局部坐标 → 再逆投影成演武场格坐标。
func _mouse_cell() -> Vector2i:
	return _cell_at(_event_local(get_global_mouse_position()))


## 世界局部坐标 → 格坐标。加 1e-4 的容差：点格心时反算结果会是 5.9999999 这种，
## 直接 floor 会掉到前一格（点格子正中却判定成隔壁格，最难查的一类 bug）。
static func _cell_at(local: Vector2) -> Vector2i:
	var gx := (local.x / HW + local.y / HH) / 2.0
	var gy := (local.y / HH - local.x / HW) / 2.0
	# 与主场景同口径：格心反算是整数，格覆盖 [i-0.5, i+0.5)，必须 round。
	# 以前用 floor+1e-4 只够救格心，点在格子**上半部分**会掉到左上那一格
	# （用户：「鼠标指着这格却选中旁边格」，主场景和训练场都有）。
	var c := Vector2i(roundi(gx), roundi(gy))
	if c.x < 0 or c.y < 0 or c.x >= MAPW or c.y >= MAPH:
		return Vector2i(-1, -1)
	return c


## 精灵命中框：立绘是 64×64 × SCALE=2（128×128），但人物只占中间窄窄一条，
## 两侧全是透明边。按整张贴图做矩形，会把旁边三四格地面一起圈进去
## （2026-12-04：点敌人立绘左边缘那条金格，被当成点敌人 → 提示「够不着」）。
## 这里先用一个窄矩形粗筛，再用贴图 alpha 精判，只有真的压在人物像素上才算命中。
const BODY_W_RATIO := 0.62      # 粗筛框宽（alpha 会再精筛一次）
const ALPHA_HIT := 0.35

static func _body_rect(sprite_top: Vector2) -> Rect2:
	var w := FRAME * SCALE
	var bw := w * BODY_W_RATIO
	return Rect2(sprite_top.x + (w - bw) * 0.5, sprite_top.y + 2.0, bw, w - 2.0)


## 贴图 → 单帧 Image（AtlasTexture 按 region 自己裁，不依赖版本差异）。
var _alpha_cache: Dictionary = {}
## 贴图 → 不透明像素包围盒（纹理像素坐标）。人物帧贴着底边，蛇贴图下方留白 16px，
## 必须按真实内容对齐格心，否则「看到的蛇」和「逻辑上的蛇」差一整格。
var _bounds_cache: Dictionary = {}


func _mask_of(tex: Texture2D) -> Image:
	if tex == null:
		return null
	if _alpha_cache.has(tex):
		return _alpha_cache[tex]
	var img: Image = null
	if tex is AtlasTexture:
		var at := tex as AtlasTexture
		if at.atlas != null:
			var base_img := at.atlas.get_image()
			if base_img != null:
				var r := at.region
				img = base_img.get_region(Rect2i(int(r.position.x), int(r.position.y),
					int(r.size.x), int(r.size.y)))
	else:
		img = tex.get_image()
	if img != null and img.is_compressed():
		img.decompress()
	_alpha_cache[tex] = img
	return img


## 像素级命中：world 坐标 → 贴图像素 → 看 alpha。透明边一律不算。
static func alpha_hit_img(img: Image, sprite_top: Vector2, local: Vector2, sc: float) -> bool:
	if img == null:
		return false
	var rel := (local - sprite_top) / sc
	var px := int(floor(rel.x))
	var py := int(floor(rel.y))
	if px < 0 or py < 0 or px >= img.get_width() or py >= img.get_height():
		return false
	return img.get_pixel(px, py).a > ALPHA_HIT


## 贴图不透明内容的包围盒（纹理像素坐标，带 1px 余量）。按 2px 步进扫描，
## 只算一次并缓存 —— 对齐站位和点选都用它，避免「帧底对齐」被留白带偏一整格。
func _opaque_bounds(sp: Sprite2D) -> Rect2:
	return _opaque_bounds_of(sp.texture if sp != null else null)


func _opaque_bounds_of(tex: Texture2D) -> Rect2:
	if tex == null:
		return Rect2(0, 0, FRAME, FRAME)
	if _bounds_cache.has(tex):
		return _bounds_cache[tex]
	var fallback := Rect2(0, 0, tex.get_width(), tex.get_height())
	var img := _mask_of(tex)
	if img == null:
		_bounds_cache[tex] = fallback
		return fallback
	var min_x := img.get_width()
	var min_y := img.get_height()
	var max_x := -1
	var max_y := -1
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			if img.get_pixel(x, y).a > ALPHA_HIT:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
	if max_x < 0:
		_bounds_cache[tex] = fallback
		return fallback
	var b := Rect2(min_x - 1, min_y - 1, max_x - min_x + 3, max_y - min_y + 3)
	_bounds_cache[tex] = b
	return b


## 精灵的贴图命中框（世界坐标）：直接用不透明内容包围盒，不再用固定宽度粗筛。
## 这样人物窄身不会被透明边抢格，蛇整条身子也都能点中。
func _sprite_hit_rect(sp: Sprite2D) -> Rect2:
	if sp == null:
		return Rect2()
	var ob := _opaque_bounds(sp)
	var sc := sp.scale.x
	return Rect2(sp.position.x + ob.position.x * sc, sp.position.y + ob.position.y * sc,
			ob.size.x * sc, ob.size.y * sc)


func _alpha_hit(sp: Sprite2D, local: Vector2) -> bool:
	var img := _mask_of(sp.texture)
	if img == null:
		return true   # 取不到图就退回矩形粗筛的结果
	return alpha_hit_img(img, sp.position, local, sp.scale.x)


func _unit_at(local: Vector2) -> String:
	if state.is_empty():
		return ""
	# 只有「点击反算出来的格 == 这个单位站的格」时才认它。
	# 立绘 128px 高，等距视角下会把上方两格也盖住；不加这条限制，
	# 点上面那些空地格会先被 alpha 命中抢走（用户：「指着这格却选中旁边格」，12-05）。
	# 脚下格一定走 _on_cell_clicked 里的「点脚下格 = 点人偶」分支，攻击不会丢。
	var cell := _cell_at(local)
	if cell.x < 0:
		return ""
	var click_pairs := _all_sprite_pairs()
	for pair in click_pairs:
		var uid := String(pair[0])
		var sp: Sprite2D = pair[1]
		if uid.is_empty() or sp == null or not sp.visible:
			continue
		var up: Array = CORE.unit_of(state, uid).get("pos", [])
		if up.size() != 2 or int(up[0]) != cell.x or int(up[1]) != cell.y:
			continue
		if not _sprite_hit_rect(sp).has_point(local):
			continue
		if not _alpha_hit(sp, local):
			continue
		return uid
	return ""


## 场上人物精灵命中：扫三个人的身体 alpha，取最靠前（y 最大）的那个。
## 与 _unit_at 不同，不要求点击格 == 脚下格——等距立绘高出两格，点身体必须能选中。
func _field_unit_at(local: Vector2) -> String:
	if state.is_empty():
		return ""
	var pairs := _all_sprite_pairs()
	var best := ""
	var best_y := -1e9
	for pair in pairs:
		var uid := String(pair[0])
		var sp: Sprite2D = pair[1]
		if uid.is_empty() or sp == null or not is_instance_valid(sp) or not sp.visible:
			continue
		if _sprite_hit_rect(sp).has_point(local) and _alpha_hit(sp, local):
			if sp.position.y > best_y:
				best = uid
				best_y = sp.position.y
	return best


## 选中场上人物：脚下格淡黄 + 人物泛淡黄 + 弹动态信息板；再点同一人/点空地关闭。
func _select_unit(uid: String) -> void:
	if uid.is_empty() or state.is_empty():
		return
	if _selected_uid == uid and _info_panel != null and _info_panel.visible:
		_close_unit_info()
		return
	_selected_uid = uid
	_refresh_unit_info(true)
	if _grid_fx != null:
		_grid_fx.queue_redraw()
	_refresh_selection_glow()


func _close_unit_info() -> void:
	_selected_uid = ""
	if _info_panel != null:
		_info_panel.visible = false
	if _grid_fx != null:
		_grid_fx.queue_redraw()
	_refresh_selection_glow()


func _unit_info_center(uid: String) -> Vector2:
	var sp := _sprite_for(uid)
	if sp == null or not is_instance_valid(sp):
		return Vector2(320, 180)
	return _world_to_screen(sp.position + Vector2(FRAME * 0.5, FRAME * 0.5))


## 血量/真气/状态/站位变化后同步信息板（动态刷新）。
func _refresh_unit_info(place: bool = false) -> void:
	if _info_panel == null or _selected_uid.is_empty() or state.is_empty():
		return
	var u := CORE.unit_of(state, _selected_uid)
	if u.is_empty():
		_close_unit_info()
		return
	var portrait: Texture2D = _battle_portrait(_selected_uid)
	if portrait == null:
		var sp := _sprite_for(_selected_uid)
		portrait = sp.texture if sp != null and is_instance_valid(sp) else null
	var center := _unit_info_center(_selected_uid)
	var avoid: Array = [center]   # 也别盖住被选中人物自己
	for uid in _roster_uids():
		if uid.is_empty() or uid == _selected_uid:
			continue
		avoid.append(_unit_info_center(uid))
	if place:
		_info_panel.call("show_for", _selected_uid, u, portrait, center, avoid)
	else:
		_info_panel.call("refresh", u, portrait)
		if _info_panel.visible:
			_info_panel.call("place_near", center, avoid)


func _ensure_selection_glow(uid: String, sp: Sprite2D) -> Sprite2D:
	if _selection_glows.has(uid) and is_instance_valid(_selection_glows[uid]):
		return _selection_glows[uid]
	var g := Sprite2D.new()
	g.name = "SelectionGlow"
	g.centered = false
	g.texture = sp.texture
	g.modulate = SELECT_GLOW
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	g.material = mat
	g.visible = false
	sp.add_child(g)
	_selection_glows[uid] = g
	return g


func _refresh_selection_glow() -> void:
	for pair in _all_sprite_pairs():
		var uid := String(pair[0])
		var sp: Sprite2D = pair[1]
		if uid.is_empty() or sp == null or not is_instance_valid(sp):
			continue
		var g := _ensure_selection_glow(uid, sp)
		g.visible = (uid == _selected_uid) and sp.visible
		if g.visible:
			g.texture = sp.texture


## 走路/攻击换帧时同步泛黄叠层贴图，保证人物始终整身泛淡黄。
func _sync_selection_glow_textures() -> void:
	if _selected_uid.is_empty():
		return
	var g: Sprite2D = _selection_glows.get(_selected_uid) as Sprite2D
	if g == null or not is_instance_valid(g) or not g.visible:
		return
	var sp := g.get_parent() as Sprite2D
	if sp != null and sp.texture != g.texture:
		g.texture = sp.texture


## 给 --battle-test 用：精灵命中框的纯函数版（只验粗筛矩形）。
## sprite_top = _sprite_pos(格) 是贴图左上角；点身体中心必须命中，点脚下格旁边的空地不能命中。
static func sprite_hit(sprite_top: Vector2, local: Vector2) -> bool:
	return _body_rect(sprite_top).has_point(local)


## 给 --battle-test 用：缩放围绕战场中心，中心格的屏幕位置不随档位变化。
static func zoom_offset(idx: int) -> Vector2:
	var z := float(ZOOM_STEPS[clampi(idx, 0, ZOOM_STEPS.size() - 1)])
	var pivot := _world_pivot()
	return pivot - pivot * z


## 点人偶身体：没选招 → 进入普攻的方向选择；已选方向 → 等价于确认出招。
func _on_unit_clicked(uid: String) -> void:
	if not _can_act() or not _is_enemy_uid(uid):
		return
	# 暗器模式：点人偶 = 投掷（额外攻击，不结束主行动）。
	if not _pending_throw.is_empty():
		_do_throw(uid)
		return
	if not _pending_skill.is_empty():
		var e := CORE.unit_of(state, uid)
		var ep: Array = e.get("pos", [])
		if ep.size() == 2:
			_on_cell_clicked(int(ep[0]), int(ep[1]))
		return
	_choose_skill(0)


func _on_cell_clicked(x: int, y: int) -> void:
	if not _can_act():
		return
	# 暗器模式：点任意敌人脚下那格也算投掷；点别处取消。
	if not _pending_throw.is_empty():
		for raw in state.get("enemies", []):
			var e: Dictionary = raw
			var ep: Array = e.get("pos", [])
			if bool(e.get("alive", true)) and ep.size() == 2 \
					and int(ep[0]) == x and int(ep[1]) == y:
				_do_throw(String(e.get("id", "")))
				return
		_cancel_throw()
		return
	# ① 招式已选：点方向格 → 选方向；点高亮格 → 再确认一次；点别处取消。
	if not _pending_skill.is_empty():
		var c := Vector2i(x, y)
		if _pending_dir != Vector2i.ZERO and _aim_cells.has(c):
			_confirm_aim()
			return
		if _is_dir_cell(c):
			var actor_u := CORE.unit_of(state, String(state.get("active", "")))
			var ap: Array = actor_u.get("pos", [0, 0])
			_choose_dir(c - Vector2i(int(ap[0]), int(ap[1])))
			return
		_cancel_target()
		return
	# ② 普通移动：固定格集内可反复调整。
	var uid := String(state.get("active", ""))
	var h := CORE.unit_of(state, uid)
	var old: Array = h.get("pos", []).duplicate()
	# 固定格集不会被 move_to 改写，但仍在调用前取一次，动画路径只认这一份。
	var reach_before := CORE.reachable(state, uid)
	var r := CORE.move_to(state, uid, x, y)
	if bool(r.get("ok", false)):
		_start_anim_walk(uid, old, [x, y], reach_before)
	else:
		_result_lb.text = String(r.get("msg", "走不到那一格"))
		_result_lb.visible = true
	_refresh_hud()


func _is_dir_cell(c: Vector2i) -> bool:
	for d in _dir_cells:
		if (d as Vector2i) == c:
			return true
	return false


func _on_attack_btn() -> void:
	if not _can_act():
		return
	if not _pending_skill.is_empty():
		_cancel_target()
		return
	_choose_skill(0)


func _on_skill_btn() -> void:
	if not _can_act():
		return
	if not _pending_skill.is_empty():
		_cancel_target()
		return
	if _skill_list.size() > 1:
		_choose_skill(1)
	else:
		# S = 武学键。没学任何武学时不再偷偷退回普攻（用户 12-12 报「按 s 变普攻」）：
		# 普攻有 A 键和 1 键，S 空按只给提示，避免误出招。
		_result_lb.text = "还没学武学 · 按 A 或 1 用直拳"
		_result_lb.visible = true


# ---------------- 战斗背包（消耗品·药物 / 消耗品·其他）----------------
## 开战时从 main 读背包快照：只收「消耗品·药物」与「消耗品·其他」，
## 图鉴/行囊分类改了这里自动跟着变，不再有「暗器」独立按钮或小类。
func _collect_bag_items() -> void:
	_bag_items.clear()
	if not consumables_provider.is_valid():
		return
	var bag: Dictionary = consumables_provider.call()
	for raw in bag.keys():
		var id := String(raw)
		var sub := String(ITEM_META.sub_of(id))
		if sub != "medicine" and sub != "misc":
			continue
		var n := int(bag.get(id, 0))
		if n <= 0:
			continue
		var def: Dictionary = ITEM_STATS.of(id)
		_bag_items.append({
			"id": id, "name": ItemDB.display_name(id), "count": n, "sub": sub,
			"usable": bool(def.get("thrown", false)) or float(def.get("hp_restore", 0.0)) > 0.0 \
				or float(def.get("mp_restore", 0.0)) > 0.0,
		})
	if _bag_btn != null:
		_bag_btn.disabled = _bag_items.is_empty()


func _on_bag_btn() -> void:
	if not _can_act():
		return
	if _bag_panel == null:
		return
	_hide_bag_tip()
	for c in _bag_panel.get_children():
		_bag_panel.remove_child(c)
		c.queue_free()
	_bag_panel.visible = not _bag_panel.visible
	if not _bag_panel.visible:
		_pending_throw.clear()
		return
	if _bag_items.is_empty():
		_collect_bag_items()
	var left := CORE.throws_left(state, String(state.get("active", "")))
	_mk_label(_bag_panel, "背包 · 余 %d 次" % left, 8, 4, 168, 16, 9, Color("f2cf6a"))
	# 2026-12-29：药物与「其他」合并混排，4 列图标格（图标 + 右下数量），
	# 悬停走全库同款 ItemTipCard，不再分「药物 / 其他」两栏文字列表。
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(6, 24)
	scroll.size = Vector2(172, 204)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_bag_panel.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.custom_minimum_size = Vector2(159, 0)
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	scroll.add_child(grid)
	for it in _bag_items:
		_add_bag_slot(grid, it)


func _add_bag_slot(grid: GridContainer, it: Dictionary) -> void:
	var id := String(it.get("id", ""))
	var name := String(it.get("name", ""))
	var n := int(it.get("count", 0))
	var usable := bool(it.get("usable", false))
	var b := Button.new()
	b.name = "BagItem_" + id
	b.text = ""
	b.custom_minimum_size = Vector2(36, 36)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = name
	_style_action_btn(b)
	var tex := ItemDB.icon(id)
	if tex != null:
		var ic := TextureRect.new()
		ic.texture = tex
		ic.position = Vector2(4, 2)
		ic.size = Vector2(28, 28)
		ic.custom_minimum_size = Vector2(28, 28)
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not usable:
			ic.modulate = Color(0.55, 0.55, 0.55, 0.85)
		b.add_child(ic)
	var num := Label.new()
	num.text = str(n) if n < 100 else "99+"
	num.add_theme_font_size_override("font_size", 9)
	num.add_theme_color_override("font_color", Color("f2e6c8"))
	num.add_theme_color_override("font_outline_color", Color("12100c"))
	num.add_theme_constant_override("outline_size", 2)
	num.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	num.offset_left = -24
	num.offset_top = -12
	num.offset_right = -2
	num.offset_bottom = -1
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(num)
	# 不可用物品不设 disabled（否则收不到 mouse_entered、看不到悬停提示），
	# 点下去由 _on_bag_item_pressed 给出「战斗中用不上」的提示。
	b.pressed.connect(_on_bag_item_pressed.bind(id))
	b.mouse_entered.connect(func(): _show_bag_tip(id))
	b.mouse_exited.connect(_hide_bag_tip)
	grid.add_child(b)


func _show_bag_tip(id: String) -> void:
	if _bag_tip != null:
		_bag_tip.call("show_text", String(_bag_tip.call("text_of", id)))


func _hide_bag_tip() -> void:
	if _bag_tip != null:
		_bag_tip.call("hide")


func _on_bag_item_pressed(id: String) -> void:
	if not _can_act():
		return
	var def: Dictionary = ITEM_STATS.of(id)
	var uid := String(state.get("active", ""))
	if CORE.throws_left(state, uid) <= 0:
		_result_lb.text = "本回合用物次数已用完"
		_result_lb.visible = true
		return
	if bool(def.get("thrown", false)):
		_choose_throw(id)
		return
	var hp_restore := float(def.get("hp_restore", 0.0))
	var mp_restore := float(def.get("mp_restore", 0.0))
	if hp_restore <= 0.0 and mp_restore <= 0.0:
		_result_lb.text = "「%s」战斗中用不上" % ItemDB.display_name(id)
		_result_lb.visible = true
		return
	var u := CORE.unit_of(state, uid)
	if u.is_empty():
		return
	var hp_now := float(u.get("hp", 0.0))
	var hp_max := float(u.get("hp_max", hp_now))
	var mp_now := float(u.get("mp", 0.0))
	var mp_max := float(u.get("mp_max", mp_now))
	var heal_hp := mini(hp_restore, maxf(0.0, hp_max - hp_now))
	var heal_mp := mini(mp_restore, maxf(0.0, mp_max - mp_now))
	if heal_hp <= 0.0 and heal_mp <= 0.0:
		_result_lb.text = "气血与真气已满，不必服「%s」" % ItemDB.display_name(id)
		_result_lb.visible = true
		return
	u["hp"] = hp_now + heal_hp
	if mp_max > 0.0:
		u["mp"] = mp_now + heal_mp
	if not state.has("throws_used"):
		state["throws_used"] = {}
	var used: Dictionary = state["throws_used"]
	used[uid] = int(used.get(uid, 0)) + 1
	_CORE_consume_bag_item(id)
	_bag_panel.visible = false
	_refresh_hud()
	var gain_txt := " ".join([
		"气血 +%d" % int(roundf(heal_hp)) if heal_hp > 0.0 else "",
		"真气 +%d" % int(roundf(heal_mp)) if heal_mp > 0.0 else "",
	]).strip_edges()
	_result_lb.text = "服下「%s」· %s · 余 %d 次" % [
		ItemDB.display_name(id), gain_txt, CORE.throws_left(state, uid)]
	_result_lb.visible = true
	if heal_hp > 0.0:
		_add_float(uid, "+%d" % int(roundf(heal_hp)), Color("7ee06a"))
	if heal_mp > 0.0:
		_add_float(uid, "+%d 气" % int(roundf(heal_mp)), Color("80c8f0"), 14.0, 14)


func _CORE_consume_bag_item(id: String) -> void:
	if on_consumable_used.is_valid():
		on_consumable_used.call(id)
	for it in _bag_items:
		if String(it.get("id", "")) == id:
			it["count"] = maxi(0, int(it.get("count", 0)) - 1)


func _choose_throw(id: String) -> void:
	if not _can_act():
		return
	_pending_throw = ITEM_STATS.of(id).duplicate()
	_pending_throw["id"] = id
	_pending_throw["name"] = ItemDB.display_name(id)
	_pending_skill.clear()
	_pending_dir = Vector2i.ZERO
	_aim_cells.clear()
	_dir_cells.clear()
	_bag_panel.visible = false
	_refresh_target_glow()
	_grid_fx.queue_redraw()
	_result_lb.text = "点对手投掷「%s」 · 再点按钮可取消" % String(_pending_throw.get("name", ""))
	_result_lb.visible = true


func _cancel_throw() -> void:
	if _pending_throw.is_empty():
		return
	_pending_throw.clear()
	_result_lb.visible = false
	_grid_fx.queue_redraw()


func _do_throw(target_id: String) -> void:
	if _pending_throw.is_empty() or not _can_act():
		return
	var uid := String(state.get("active", ""))
	var id := String(_pending_throw.get("id", ""))
	var kind := String(_pending_throw.get("thrown_kind", "physical"))
	var elem := String(_pending_throw.get("thrown_elem", ""))
	var r: Dictionary = CORE.throw_item(state, uid, target_id, id, _pending_throw)
	if not bool(r.get("ok", false)):
		_result_lb.text = String(r.get("msg", "投掷失败"))
		_result_lb.visible = true
		return
	# 真扣背包由 main 回调；练习模式不写存档，回调缺省时只改模拟快照。
	_CORE_consume_bag_item(id)
	var used_name := String(_pending_throw.get("name", ItemDB.display_name(id)))
	_pending_throw.clear()
	_result_lb.text = "投掷「%s」· 伤害 %d · 本回合余 %d 次" % [
		used_name, int(r.get("damage", 0)), int(r.get("throws_left", 0))]
	_result_lb.visible = true
	var td := int(roundf(float(r.get("damage", 0.0))))
	if td > 0:
		var tcol: Color = FLOAT_ELEMENT_COLORS.get(elem, FLOAT_NORMAL) if kind == "elem" else FLOAT_NORMAL
		_add_float(target_id, "-%d" % td, tcol)
	elif kind == "control":
		_add_float(target_id, "命中", FLOAT_NORMAL, 0.0, 14)
	# 额外攻击不结束行动：不调 end_action，不刷行动权，只刷数值/状态 HUD。
	_refresh_hud()
	_refresh_target_glow()


## 选招 → 亮方向格。拳掌/弓亮 8 格，其它武器亮 4 格。
func _choose_skill(idx: int) -> void:
	if not _can_act() or idx < 0 or idx >= _skill_list.size():
		return
	_pending_skill = (_skill_list[idx] as Dictionary).duplicate()
	_pending_dir = Vector2i.ZERO
	_aim_cells.clear()
	var actor_u := CORE.unit_of(state, String(state.get("active", "")))
	var ap: Array = actor_u.get("pos", [0, 0])
	var origin := Vector2i(int(ap[0]), int(ap[1]))
	_dir_cells.clear()
	for d in RANGE.dirs_of(String(_pending_skill.get("id", ""))):
		var c := origin + (d as Vector2i)
		if c.x >= 0 and c.y >= 0 and c.x < MAPW and c.y < MAPH:
			_dir_cells.append(c)
	if _confirm_panel != null:
		_confirm_panel.visible = false
	_mark_skill(idx)
	_show_target_hint()
	_grid_fx.queue_redraw()
	_refresh_target_glow()


## 数字键 1/2/3 = 快速选招（仍需选方向 + 使用，不会一键砍）。
func _quick_skill(idx: int) -> void:
	if not _can_act() or idx < 0 or idx >= _skill_list.size():
		return
	_choose_skill(idx)


## 选中一个方向：算出这一招真正覆盖的格，弹「使用/取消」。
func _choose_dir(d: Vector2i) -> void:
	if d == Vector2i.ZERO or _pending_skill.is_empty():
		return
	_pending_dir = d
	var actor_u := CORE.unit_of(state, String(state.get("active", "")))
	var ap: Array = actor_u.get("pos", [0, 0])
	var origin := Vector2i(int(ap[0]), int(ap[1]))
	_aim_cells = RANGE.cells_for(String(_pending_skill.get("id", "")), origin, d, state.get("grid", {}))
	if _aim_cells.is_empty():
		_result_lb.text = "这个方向打不到任何格，换一个方向"
		_result_lb.visible = true
		_refresh_target_glow()
		return
	_result_lb.text = "已选方向 · 点「使用」确认，或「取消」重选"
	_result_lb.visible = true
	if _confirm_panel != null:
		_confirm_panel.visible = true
	_grid_fx.queue_redraw()
	_refresh_target_glow()


func _cancel_aim() -> void:
	_pending_dir = Vector2i.ZERO
	_aim_cells.clear()
	if _confirm_panel != null:
		_confirm_panel.visible = false
	_show_target_hint()
	_grid_fx.queue_redraw()
	_refresh_target_glow()


## 使用：战场上这一招覆盖的敌人才会挨打；单体只取第一个，群攻全取。
func _confirm_aim() -> void:
	if not _can_act() or _pending_skill.is_empty() or _pending_dir == Vector2i.ZERO:
		return
	var actor_id := String(state.get("active", ""))
	var a := CORE.unit_of(state, actor_id)
	a["skill"] = _pending_skill.duplicate()
	var targets: Array = []
	for raw in state.get("enemies", []):
		var u: Dictionary = raw
		if not bool(u.get("alive", true)):
			continue
		var p: Array = u.get("pos", [])
		if p.size() == 2 and _aim_cells.has(Vector2i(int(p[0]), int(p[1]))):
			targets.append(String(u.get("id", "")))
	if RANGE.is_single(String(_pending_skill.get("id", ""))) and targets.size() > 1:
		targets = [targets[0]]
	if targets.is_empty():
		_result_lb.text = "这个方向没有目标，换一个方向（Esc 取消招式）"
		_result_lb.visible = true
		return
	var opts := {"parry": "none", "effect": "roll", "angle": "front"}
	var r: Dictionary = CORE.attack_area(state, actor_id, targets, opts)
	_cancel_target()
	_refresh_positions()
	_refresh_hud()
	if not bool(r.get("ok", false)):
		_result_lb.text = String(r.get("msg", "无法出招"))
		_result_lb.visible = true
		return
	# 主角出手播攻击动画（伙伴出手不播——那是另一张立绘）。仅主角普攻/技能触发。
	if actor_id == String(state.get("hero_id", "")):
		_play_hero_attack()
	for item in (r.get("results", []) as Array):
		var one: Dictionary = item
		_float_attack_result(String(one.get("target", "")), one)
	_after_action()


func _on_rest() -> void:
	if not _can_act():
		return
	_cancel_target()
	var uid := String(state.get("active", ""))
	CORE.rest(state, uid)
	_after_action()


func _show_target_hint() -> void:
	if _pending_skill.is_empty():
		return
	var mp := int(_pending_skill.get("mp", 0))
	var n := RANGE.dir_count(String(_pending_skill.get("id", "")))
	_result_lb.text = "已选「%s」%s · 点%d方向格选落点，Esc 取消" % [
		String(_pending_skill.get("name", "攻击")), "" if mp <= 0 else "（%d 气）" % mp, n]
	_result_lb.visible = true


func _cancel_target() -> void:
	_pending_skill = {}
	_pending_dir = Vector2i.ZERO
	_dir_cells.clear()
	_aim_cells.clear()
	_mark_skill(-1)
	if _confirm_panel != null:
		_confirm_panel.visible = false
	_result_lb.visible = false
	_grid_fx.queue_redraw()
	_refresh_target_glow()


## 选中技能的图标提亮：技能槽去掉底板之后，只能靠亮度表示「这一招已选中」。
func _mark_skill(idx: int) -> void:
	for i in _skill_buttons.size():
		var b = _skill_buttons[i]
		if b == null or not is_instance_valid(b):
			continue
		(b as Button).modulate = Color(1.0, 1.0, 1.0) if i != idx else Color(1.40, 1.30, 0.92)


func _wait() -> void:
	if not _open or String(state.get("phase", "")) != "ongoing" or _walking:
		return
	_cancel_target()
	var uid := String(state.get("active", ""))
	if uid.is_empty():
		return
	CORE.end_action(state, uid)
	_after_action()


# ---------------- 走路动画（表现层，逻辑层坐标已被 move_to 更新） ----------------

## 用 reachable 的步数倒推一条从 from 到 to 的四向路径，和 AI 的移动范围同一口径。
static func path_from_reach(reach: Dictionary, from: Array, to: Array) -> Array:
	if from.size() < 2 or to.size() < 2:
		return []
	var start := Vector2i(int(from[0]), int(from[1]))
	var goal := Vector2i(int(to[0]), int(to[1]))
	var gk := "%d,%d" % [goal.x, goal.y]
	if not reach.has(gk):
		return []
	# 固定格集里可以「走回起点 / 横着挪」，cost 不再是从起点递增的步数，
	# 所以不能靠 cost−1 倒推路径。改为在允许格里做四向 BFS。
	var queue: Array = [start]
	var prev := {}
	var sk := "%d,%d" % [start.x, start.y]
	prev[sk] = ""
	var guard := 0
	while not queue.is_empty() and guard < 256:
		guard += 1
		var cur: Vector2i = queue.pop_front()
		if cur == goal:
			break
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: Vector2i = cur + d
			var nk := "%d,%d" % [nx.x, nx.y]
			if prev.has(nk) or not reach.has(nk):
				continue
			prev[nk] = "%d,%d" % [cur.x, cur.y]
			queue.append(nx)
	if not prev.has(gk):
		return []
	var path: Array = []
	var cur := goal
	while cur != start:
		path.insert(0, [cur.x, cur.y])
		var pk: String = String(prev.get("%d,%d" % [cur.x, cur.y], ""))
		if pk.is_empty():
			return []
		var ps: PackedStringArray = pk.split(",")
		cur = Vector2i(int(ps[0]), int(ps[1]))
	path.insert(0, [start.x, start.y])
	return path


func _start_anim_walk(uid: String, from: Array, to: Array, reach_hint: Dictionary = {}) -> void:
	if from.size() < 2 or to.size() < 2:
		return
	var sprite := _sprite_for(uid)
	var frames := _walk_frames_of(uid)
	var reach := reach_hint if not reach_hint.is_empty() else CORE.reachable(state, uid)
	var path := path_from_reach(reach, from, to)
	# path 第 0 项是起点，动画只走「离开起点之后」的格，否则第一格会原地踏步。
	if not path.is_empty():
		path = path.slice(1)
	if frames.is_empty() or path.is_empty():
		_place_sprite(sprite, to)
		return
	_walking = true
	_walk_paused = false
	_walk_sprite = sprite
	_walk_uid = uid
	_walk_frames = frames
	_walk_path = path
	_walk_step = 0
	_walk_step_time = _step_time_of(uid)
	_walk_from = _sprite_pos(sprite, from)
	_walk_to = _sprite_pos(sprite, path[0])
	_walk_t = 0.0
	_walk_frame_t = 0.0
	_walk_dir = _dir_of(from, path[0])
	_walk_frame_idx = 0
	_apply_face_flip(uid, from, path[0])   # 侧面帧朝左，向右走镜像成朝右
	var arr: Array = frames.get(_walk_dir, [])
	if not arr.is_empty():
		sprite.texture = arr[0]


func _tick_walk(delta: float) -> void:
	if not _walking or _walk_paused or _walk_sprite == null:
		return
	_walk_t += delta
	_walk_frame_t += delta
	var arr: Array = _walk_frames.get(_walk_dir, [])
	var ft := _walk_frame_dt(arr.size())
	if _walk_frame_t >= ft:
		_walk_frame_t -= ft
		if not arr.is_empty():
			_walk_frame_idx = (_walk_frame_idx + 1) % arr.size()
			_walk_sprite.texture = arr[_walk_frame_idx]
	var t := clampf(_walk_t / _walk_step_time, 0.0, 1.0)
	_walk_sprite.position = _walk_from.lerp(_walk_to, t)
	if t < 1.0:
		return
	# 走到一格：吸附格心，下一格换朝向并从第 0 帧重新起步。
	var arrived: Array = _walk_path[_walk_step]
	_place_sprite(_walk_sprite, arrived)
	_walk_step += 1
	if _walk_step >= _walk_path.size():
		_walking = false
		_restore_idle()
		_refresh_positions()
		return
	_walk_dir = _dir_of(arrived, _walk_path[_walk_step])
	_apply_face_flip(_walk_uid, arrived, _walk_path[_walk_step])   # 每换格更新朝向（横向才翻）
	_walk_from = _walk_sprite.position
	_walk_to = _sprite_pos(_walk_sprite, _walk_path[_walk_step])
	_walk_t = 0.0
	_walk_frame_idx = 0
	var frames: Array = _walk_frames.get(_walk_dir, [])
	if not frames.is_empty():
		_walk_sprite.texture = frames[0]


## 主角出手时播 6 帧挥拳动画：按目标在左/右选「左拳 / 右拳」左右对称两套，
## 帧图自带朝向，播放期间不叠 flip_h；播完恢复走位朝向与待机帧、重新吸附格心。
func _play_hero_attack() -> void:
	if _hero_sprite == null:
		return
	var left_frames: Array = player_attack_left_frames if not player_attack_left_frames.is_empty() \
			else player_attack_frames
	var sym_frames: Array = player_attack_sym_frames if not player_attack_sym_frames.is_empty() \
			else left_frames
	if left_frames.is_empty():
		return
	# 找最近存活敌人相对主角的横向方位（-1 左 / +1 右）
	var h := CORE.unit_of(state, String(state.get("hero_id", "")))
	var hp: Array = h.get("pos", [])
	var target_dx := 1
	var best_d := INF
	for raw in state.get("enemies", []):
		var e: Dictionary = raw
		if not bool(e.get("alive", true)):
			continue
		var ep: Array = e.get("pos", [])
		if hp.size() < 2 or ep.size() < 2:
			continue
		var d := absi(int(ep[0]) - int(hp[0])) + absi(int(ep[1]) - int(hp[1]))
		if d < best_d:
			best_d = d
			target_dx = int(ep[0]) - int(hp[0])
	_hero_attack_frames = left_frames if target_dx < 0 else sym_frames
	_hero_attack_flip_before = _hero_sprite.flip_h
	_hero_sprite.flip_h = false
	_hero_attack_playing = true
	_hero_attack_t = 0.0
	_hero_attack_idx = 0
	_hero_sprite.texture = _hero_attack_frames[0]


func _tick_hero_attack(delta: float) -> void:
	if not _hero_attack_playing or _hero_sprite == null:
		return
	_hero_attack_t += delta
	var wanted: int = int(_hero_attack_t / ATTACK_FRAME_TIME)
	if wanted >= _hero_attack_frames.size():
		# 播完：恢复待机帧与走位朝向，并显式吸附回所在格心（防停在格子外）
		_hero_attack_playing = false
		_hero_sprite.flip_h = _hero_attack_flip_before
		if is_instance_valid(_hero_sprite) and player_texture != null:
			_hero_sprite.texture = player_texture
			var h := CORE.unit_of(state, String(state.get("hero_id", "")))
			if not h.is_empty():
				_place_sprite(_hero_sprite, h.get("pos", HERO_START))
		return
	if wanted != _hero_attack_idx:
		_hero_attack_idx = wanted
		_hero_sprite.texture = _hero_attack_frames[_hero_attack_idx]


func _restore_idle() -> void:
	if _walk_sprite == null:
		return
	if _walk_uid == String(state.get("hero_id", "")):
		if player_texture != null:
			_walk_sprite.texture = player_texture
	elif not String(state.get("ally_id", "")).is_empty() and _walk_uid == String(state.get("ally_id", "")):
		if _ally_idle_texture != null:
			_walk_sprite.texture = _ally_idle_texture
	else:
		var et: Texture2D = _enemy_idle_textures.get(_walk_uid, _enemy_idle_texture) as Texture2D
		if et != null:
			_walk_sprite.texture = et


func _after_action() -> void:
	# 嵌套链一旦接管（队友/敌人/自动托管自己调了 _after_action），旧链立刻停手。
	var serial := _turn_serial + 1
	_turn_serial = serial
	# ★回合推进后必须重算可达域（2026-12-05 用户报「第二回合金格显示不全」）。
	#   CORE.attack / end_action 内部会把 active 换成下一个单位并清零 steps_used，
	#   但这里以前只刷 HUD 不刷 _reach —— 于是第二回合的金格停在上一手「走剩几步」的
	#   小范围上（甚至为空）。敌人还手时会被 _do_attack 里的 _refresh_positions 顺带救回来，
	#   敌人够不着、原地待机时就没人刷新 → 金格一直残缺。
	_refresh_positions()
	_refresh_hud()
	if String(state.get("phase", "")) != "ongoing":
		_show_result()
		return
	# 队友回合：自动开时由 AI 出手；自动关时直接留给玩家（2026-12-15 用户要求）
	await _run_ally_turn_if_needed()
	if serial != _turn_serial:
		return
	# 敌人回合：真敌人走《敌人AI设计.md》AI-0（会靠近），训练人偶站桩还手
	await _run_enemy_turn_if_needed()
	if serial != _turn_serial:
		return
	# 敌人打完若轮到主角且已开自动，继续托管；手动时停在这里交还输入。
	if auto_battle:
		await _run_auto_player_turn_if_needed()


## 队友回合（2026-12-15 改）：自动关 → 不插手，玩家自己操作伙伴；
## 自动开 → 和主角同走 apply_auto_player_turn 的 AI 口径。
func _run_ally_turn_if_needed() -> void:
	if not auto_battle:
		return
	await _run_auto_player_turn_if_needed()


## 全自动一次行动的纯逻辑：AI 决策 → 走位 → 用当前招式出手/待机。
## 主角和伙伴共用这一条；敌人仍走原来的 apply_enemy_ai_turn。
func apply_auto_player_turn() -> Dictionary:
	var uid := String(state.get("active", ""))
	var out := {"ok": false, "uid": uid, "action": "idle", "target": "",
		"from": [], "to": [], "reason": ""}
	if not _is_player_uid(uid):
		out["reason"] = "不是我方回合"
		return out
	var u := CORE.unit_of(state, uid)
	if u.is_empty() or not bool(u.get("alive", false)):
		CORE.end_action(state, uid)
		out["ok"] = true
		out["reason"] = "单位已倒下，跳过"
		return out
	var foes: Array = []
	for raw in state.get("enemies", []):
		var eu: Dictionary = raw
		if bool(eu.get("alive", false)):
			foes.append(eu)
	if foes.is_empty():
		CORE.end_action(state, uid)
		out["ok"] = true
		return out
	var mates: Array = []
	for raw in state.get("heroes", []):
		var mu: Dictionary = raw
		if bool(mu.get("alive", false)) and String(mu.get("id", "")) != uid:
			mates.append(mu)
	var gd: Dictionary = state.get("grid", {})
	# AI 只按杂兵口径选最近的敌人、能打就打不能打就靠近；真正用哪招由我方技能栏决定。
	var ai_actor := u.duplicate(true)
	ai_actor["ai"] = 0
	ai_actor["skills"] = ["punch"]
	var ctx := {
		"actor": ai_actor,
		"enemies": foes,
		"allies": mates,
		"grid": {
			"w": int(gd.get("w", MAPW)), "h": int(gd.get("h", MAPH)),
			"blocked": (gd.get("blocked", []) as Array).duplicate(),
		},
	}
	var d: Dictionary = ENEMY_AI.decide(ctx)
	var action := String(d.get("action", "idle"))
	var reason := String(d.get("reason", ""))
	var dest: Array = d.get("move_to", [])
	var from: Array = (u.get("pos", [0, 0]) as Array).duplicate()
	var to: Array = from.duplicate()
	if dest.size() >= 2 and (int(dest[0]) != int(from[0]) or int(dest[1]) != int(from[1])):
		var mv: Dictionary = CORE.move_to(state, uid, int(dest[0]), int(dest[1]))
		if bool(mv.get("ok", false)):
			to = [int(dest[0]), int(dest[1])]
	if not reason.is_empty():
		_log_line("%s 自动：%s" % [String(u.get("name", uid)), reason])
	var sk := _auto_skill_for(u)
	if not sk.is_empty():
		u["skill"] = sk.duplicate(true)
	var target_id := String(d.get("target", ""))
	if target_id.is_empty() and not foes.is_empty():
		target_id = String((foes[0] as Dictionary).get("id", ""))
	var result: Dictionary = {}
	if action == "attack" or action == "skill":
		if not target_id.is_empty() and CORE.can_attack(state, uid, target_id):
			result = CORE.attack(state, uid, target_id,
				{"parry": "none", "effect": "roll", "angle": "front"})
		else:
			CORE.end_action(state, uid)
	else:
		CORE.end_action(state, uid)
	return {"ok": true, "uid": uid, "action": action, "target": target_id,
		"from": from, "to": to, "reason": reason, "result": result}


## 托管选招：技能栏里真气够用的招式取威力最高的一门，兜底普攻。
func _auto_skill_for(u: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_power := -1.0
	for raw in _skill_list:
		var s: Dictionary = raw
		if float(u.get("mp", 0.0)) < float(s.get("mp", 0)):
			continue
		var p := float(s.get("power", 0.0))
		if best.is_empty() or p > best_power:
			best = s
			best_power = p
	return best


## 2026-12-19 AI 走位表现：有跑步帧的单位（主角/队友/黑大风/山贼）沿路径逐格播帧，
## 不再把整条路径 0.25~0.30 秒一次性滑过去（看着像瞬移、也和敏捷无关）。
## 蛇/狼没有动作表，沿用原来的直滑，但时长按格数给足。
func _await_ai_walk(uid: String, from: Array, to: Array, reach: Dictionary) -> void:
	if from.size() < 2 or to.size() < 2 or from == to:
		return
	var sp := _sprite_for(uid)
	if sp == null or not is_instance_valid(sp):
		return
	if _can_anim_walk(uid):
		_start_anim_walk(uid, from, to, reach)
		var guard := 0
		while _walking and _open and guard < 600:
			await get_tree().process_frame
			guard += 1
		if _walking:
			_walking = false
			_place_sprite(sp, to)
			_restore_idle()
		return
	var path := path_from_reach(reach, from, to)
	var cells := maxi(1, path.size() - 1)
	var tw := create_tween()
	tw.tween_property(sp, "position", _sprite_pos(sp, to), _step_time_of(uid) * float(cells))
	await tw.finished


## 托管表现层：延迟一点让玩家看清回合，再走纯逻辑 → 飘字/动画 → 继续回合链。
func _run_auto_player_turn_if_needed() -> void:
	var g := _auto_guard
	await get_tree().create_timer(0.3).timeout
	if not _open or not auto_battle or g != _auto_guard:
		return
	if String(state.get("phase", "")) != "ongoing" or not _is_player_uid(String(state.get("active", ""))):
		return
	_cancel_target()
	var reach_before := CORE.reachable(state, String(state.get("active", "")))
	var s: Dictionary = apply_auto_player_turn()
	if not bool(s.get("ok", false)):
		return
	var uid := String(s.get("uid", ""))
	var from: Array = s.get("from", [])
	var to: Array = s.get("to", [])
	if from != to:
		await _await_ai_walk(uid, from, to, reach_before)
	_refresh_positions()
	_refresh_hud()
	var r: Dictionary = s.get("result", {})
	if not r.is_empty():
		# 托管出手：只有主角播攻击动画（伙伴是另一张立绘）
		if uid == String(state.get("hero_id", "")):
			_play_hero_attack()
		_float_attack_result(String(s.get("target", "")), r)
	_after_action()


## 推进敌人回合。2026-12-12 补上 HANDOFF 早就写好但漏接的一步：
##   真敌人（后山蛇等）→ ENEMY_AI.decide(ctx)，AI-0 杂兵「能打就打、打不到就靠近」，
##   训练人偶 → 维持原来的站桩还手（HANDOFF 说「人偶三档保留当训练模式」）。
## 2026-12-11 修：开战若敌人集气先满（没学武学的主角集气 100 < 敌人 140/150/180），
## 原来只有 _after_action 会推进敌人回合，而玩家还没行动过 → 敌人卡在行动位、
## 主角永远等不到白格，看起来像「没学武学就无法移动」。开战收尾也调一次即可解。
func _is_enemy_uid(uid: String) -> bool:
	if uid.is_empty() or state.is_empty():
		return false
	for raw in state.get("enemies", []):
		if String((raw as Dictionary).get("id", "")) == uid:
			return true
	return false


func _run_enemy_turn_if_needed() -> void:
	await get_tree().create_timer(0.4).timeout
	if not _open or String(state.get("phase", "")) != "ongoing":
		return
	var eid := String(state.get("active", ""))
	if not _is_enemy_uid(eid):
		return
	var e := CORE.unit_of(state, eid)
	if not bool(e.get("alive", false)):
		CORE.end_action(state, eid)
		_after_action()
		return
	var hero_id := String(state.get("hero_id", ""))
	if not String(state.get("real_enemy_id", "")).is_empty():
		await _run_ai_enemy_turn(eid, hero_id)
	else:
		if CORE.can_attack(state, eid, hero_id):
			var r: Dictionary = CORE.attack(state, eid, hero_id,
				{"parry": "none", "effect": "roll", "angle": "front"})
			_refresh_positions()
			_refresh_hud()
			_float_attack_result(hero_id, r)
			return
		_log_line("%s 原地待机（够不着）" % String(e.get("name", eid)))
		CORE.end_action(state, eid)
	_after_action()


## 真敌人一次行动「纯逻辑」：AI 决策 → 走位 → 出手，不碰动画。
## ctx 形状照 enemy_ai.gd 头注释；grid 用战场 14×12，单位占格由 AI 自己排除。
## 返回 {action,reason,from,to,damage,skill}，表现层拿它播滑动/飘字，自检直接调它。
func apply_enemy_ai_turn() -> Dictionary:
	var eid := String(state.get("active", ""))
	if not _is_enemy_uid(eid):
		eid = String(state.get("dummy_id", ""))
	var hero_id := String(state.get("hero_id", ""))
	var enemy: Dictionary = CORE.unit_of(state, eid)
	var hero: Dictionary = CORE.unit_of(state, hero_id)
	# 敌人招式冷却：每次行动开始递减 1，0 = 可用；出手后按技能 cd 重设（cd+1，隔 cd 次行动）。
	# 多敌按 uid 隔离，避免 A 的冷却压住 B 的同名招式。
	var cd_map: Dictionary = _enemy_skill_cd.get(eid, {})
	for sid in cd_map.keys():
		cd_map[sid] = maxi(0, int(cd_map[sid]) - 1)
	_enemy_skill_cd[eid] = cd_map
	# 头目转阶段（《敌人AI设计》§4）：血线 50% / 25%，跨线立刻清负面、回 30% 真气，本次照常出手。
	var phase_changed := false
	var ph_now := int(_enemy_phase.get(eid, 1))
	if int(enemy.get("ai", 0)) == 2:
		var ph := ENEMY_AI.phase_of(float(enemy.get("hp", 0.0)), float(enemy.get("hp_max", 1.0)))
		if ph > ph_now:
			var fx: Dictionary = ENEMY_AI.phase_change_effect()
			_enemy_phase[eid] = ph
			phase_changed = true
			if bool(fx.get("clear_debuff", false)):
				enemy["statuses"] = []
			if float(fx.get("mp_restore", 0.0)) > 0.0:
				var mmax := maxf(1.0, float(enemy.get("mp_max", 0.0)))
				enemy["mp"] = minf(mmax, float(enemy.get("mp", 0.0)) + mmax * float(fx["mp_restore"]))
			_log_line("%s 转入第 %d 阶段！清负面、真气回满三成" % [
				String(enemy.get("name", eid)), ph])
	# 多英雄助战：敌人 AI 的目标集 = 全体我方存活单位（主角 + 伙伴）
	var hero_foes: Array = []
	for raw in state.get("heroes", []):
		var hu: Dictionary = raw
		if bool(hu.get("alive", false)):
			hero_foes.append(hu)
	if hero_foes.is_empty():
		hero_foes = [hero]
	var gd: Dictionary = state.get("grid", {})
	var ctx := {
		"actor": enemy,
		"enemies": hero_foes,
		"allies": [],
		"cooldowns": cd_map.duplicate(),
		"grid": {
			"w": int(gd.get("w", MAPW)),
			"h": int(gd.get("h", MAPH)),
			"blocked": (gd.get("blocked", []) as Array).duplicate(),
		},
	}
	var d: Dictionary = ENEMY_AI.decide(ctx)
	var action := String(d.get("action", "idle"))
	var reason := String(d.get("reason", ""))
	var dest: Array = d.get("move_to", [])
	var from: Array = (enemy.get("pos", ENEMY_START) as Array).duplicate()
	var to: Array = from.duplicate()
	var damage := 0.0
	var skill_id := ""
	var attack_result: Dictionary = {}   # 出手才有；MISS 也要靠它飘字
	var target_id := hero_id             # 敌人出手目标（多英雄时可能是伙伴）
	# 走位：真的换格才动。CORE.move_to 用回合初固定可达域，AI 的 approach 也按移动力算，口径一致。
	if dest.size() >= 2 and (int(dest[0]) != int(from[0]) or int(dest[1]) != int(from[1])):
		var mv: Dictionary = CORE.move_to(state, eid, int(dest[0]), int(dest[1]))
		if bool(mv.get("ok", false)):
			to = [int(dest[0]), int(dest[1])]
			_log_line("%s %s到 (%d,%d)" % [
				String(enemy.get("name", eid)),
				"回撤" if action == "retreat" else "游走",
				int(dest[0]), int(dest[1])])
	if action == "attack" or action == "skill":
		skill_id = String(d.get("skill", ""))
		var sk: Dictionary
		if not skill_id.is_empty():
			sk = ENEMY_DB.skill(skill_id)
		else:
			# AI 真气见底/无技能可放时走普攻：按敌人 basic_attack 取招（青蛇=毒咬、野狼=扑咬，
			# 其余默认直拳），强制 0 气 0 冷却。绝不能套用带 15 气消耗的 punch 技能，
			# 否则 CORE.attack 因真气不足返回 ok=false 且不 end_action，
			# active 就卡在敌人身上，回合链无限重试、每手飘一个 MISS（用户 2026-12-19 报）。
			sk = ENEMY_DB.basic_attack_of(enemy)
		if sk.is_empty():
			sk = ENEMY_DB.basic_attack_of(enemy)
		enemy["skill"] = sk   # CORE.attack 读单位当前 skill 决定射程/威力/真气消耗
		if not reason.is_empty():
			_log_line(reason)
		# 目标取 AI 决策的 target（可能是主角或伙伴）；兜底主角。
		target_id = String(d.get("target", ""))
		if target_id.is_empty() or CORE.unit_of(state, target_id).is_empty():
			target_id = hero_id
		if CORE.can_attack(state, eid, target_id):
			var r: Dictionary = CORE.attack(state, eid, target_id,
				{"parry": "none", "effect": "roll", "angle": "front"})
			# 兜底：任何原因出手失败（真气不足/目标失效…）也必须结束行动，
			# 否则 active 停在本单位 → 回合链反复调用、卡死且狂飘 MISS。
			if not bool(r.get("ok", false)):
				CORE.end_action(state, eid)
				r = {}   # 出手没成立，不当 MISS 飘字
			damage = float(r.get("damage", 0.0))
			attack_result = r
			# 出手成立才记冷却：cd=N 表示放完这次后隔 N 次行动才能再用。
			if not skill_id.is_empty():
				var cd_turns := int((ENEMY_DB.skill(skill_id) as Dictionary).get("cd", 0))
				if cd_turns > 0:
					cd_map[skill_id] = cd_turns + 1
					_enemy_skill_cd[eid] = cd_map
		else:
			CORE.end_action(state, eid)
	else:
		if action == "rest" and int(enemy.get("ai", 0)) == 2:
			# 头目血 <20% 调息保命（BOSS_SURVIVE_AT）：回 20% 真气 + 5% 气血，花一次行动。
			CORE.rest(state, eid)
		else:
			if not reason.is_empty():
				_log_line(reason)
			CORE.end_action(state, eid)
	return {"action": action, "reason": reason, "from": from, "to": to,
		"damage": damage, "skill": skill_id, "result": attack_result,
		"target_id": target_id, "phase_changed": phase_changed}


## 表现层：调纯逻辑 → 若换格则逐格播跑步帧（黑大风/山贼）或滑过去（蛇/狼）→ 刷血条/飘字。
func _run_ai_enemy_turn(eid: String, _hero_id: String) -> void:
	var reach_before := CORE.reachable(state, eid)
	var s: Dictionary = apply_enemy_ai_turn()
	var from: Array = s.get("from", [])
	var to: Array = s.get("to", [])
	if from != to:
		await _await_ai_walk(eid, from, to, reach_before)
	var sp: Sprite2D = _sprite_for(eid)
	if sp != null:
		_place_sprite(sp, to)
	_refresh_positions()
	_refresh_hud()
	if s.has("result"):
		_float_attack_result(String(s.get("target_id", _hero_id)), s["result"] as Dictionary)


func _log_line(msg: String) -> void:
	var lines: Array = state.get("log", [])
	lines.append(msg)
	state["log"] = lines


func _show_result() -> void:
	var phase := String(state.get("phase", ""))
	var real_id := String(state.get("real_enemy_id", ""))
	var is_enc := not pending_encounter_id.is_empty()
	if is_enc:
		if phase == "victory":
			_result_lb.text = "第 %d/%d 波清空" % [_wave_index + 1, _wave_total]
		elif phase == "defeat":
			_result_lb.text = "败……力竭（按 Esc 回镇）"
		else:
			return
	elif not real_id.is_empty():
		# 真敌人：结算由 main 在 closed 后读 last_enemy_reward 完成；这里只报结果。
		var eid: Dictionary = ENEMY_DB.DEFS.get(real_id, {})
		var ename := String(eid.get("name", real_id))
		if phase == "victory":
			_result_lb.text = "胜！%s 倒下 · 结算经验与掉落" % ename
		elif phase == "defeat":
			_result_lb.text = "败……被%s击退（按 Esc 回镇）" % ename
		else:
			return
	else:
		if phase == "victory":
			_result_lb.text = "胜！%s 倒下（无经验/掉落）" % TIERS.label(tier_id)
		elif phase == "defeat":
			_result_lb.text = "败……少侠力竭（训练不惩罚）"
		else:
			return
	_result_lb.visible = true
	if phase == "victory" and not real_id.is_empty():
		# 多敌波次：每波清空都累计奖励，未到最后一波则自动开下一波（不结算、不关场）。
		if is_enc:
			_accumulate_wave_reward()
			if _wave_index + 1 < _wave_total:
				_auto_close_guard += 1
				var wg := _auto_close_guard
				if _wave_banner != null:
					_wave_banner.text = "第 %d 波" % (_wave_index + 2)
					_wave_banner.visible = true
				await get_tree().create_timer(1.2).timeout
				if wg == _auto_close_guard and _open \
						and String(state.get("phase", "")) == "victory":
					_advance_wave()
				return
		# 单敌 / 最后一波：中央大字「战斗胜利」亮 2 秒，再自动 close() 走 main 结算链。
		if _victory_banner != null:
			_victory_banner.visible = true
		_auto_close_guard += 1
		var guard := _auto_close_guard
		await get_tree().create_timer(2.0).timeout
		if guard == _auto_close_guard and _open \
				and String(state.get("phase", "")) == "victory":
			close()


## 把当前波所有敌人的经验/掉落/击杀 id 累计进 last_encounter_reward。
func _accumulate_wave_reward() -> void:
	if pending_encounter_id.is_empty():
		return
	for raw in state.get("enemies", []):
		var e: Dictionary = raw
		var eid := String(e.get("enemy_id", ""))
		if eid.is_empty() or not ENEMY_DB.has_enemy(eid):
			continue
		var rw: Dictionary = ENEMY_DB.reward_of(e)
		last_encounter_reward["exp"] = int(last_encounter_reward.get("exp", 0)) + int(rw.get("exp", 0))
		var loots: Array = last_encounter_reward.get("loot", [])
		for it in rw.get("loot", []):
			loots.append(it)
		last_encounter_reward["loot"] = loots
		var ids: Array = last_encounter_reward.get("enemy_ids", [])
		ids.append(eid)
		last_encounter_reward["enemy_ids"] = ids


## 波次推进：继承我方剩余气血/真气，重开下一波单位与精灵。
func _advance_wave() -> void:
	var vitals: Dictionary = {}
	for raw in state.get("heroes", []):
		var u: Dictionary = raw
		vitals[String(u.get("id", ""))] = {
			"hp": float(u.get("hp", 0.0)), "mp": float(u.get("mp", 0.0))}
	_wave_index += 1
	_open = false
	_auto_close_guard += 1
	open("beast", 0)
	for raw in state.get("heroes", []):
		var u: Dictionary = raw
		var v: Dictionary = vitals.get(String(u.get("id", "")), {})
		if not v.is_empty():
			u["hp"] = maxf(1.0, float(v.get("hp", 1.0)))
			u["mp"] = maxf(0.0, float(v.get("mp", 0.0)))
	_refresh_hud()
	if _wave_banner != null:
		_wave_banner.visible = false
	var active_at_open := String(state.get("active", ""))
	if _is_enemy_uid(active_at_open):
		_run_enemy_turn_if_needed()


# ---------------- 表现刷新 ----------------

func _refresh_positions() -> void:
	if state.is_empty():
		return
	var hero_id := String(state.get("hero_id", ""))
	var h := CORE.unit_of(state, hero_id)
	# 走路动画期间不抢位：sprite 由 _tick_walk 逐格补间，动画结束再回这里吸附格心。
	if not _walking and not _hero_attack_playing and not h.is_empty():
		_place_sprite(_hero_sprite, h.get("pos", HERO_START))
	for raw in state.get("enemies", []):
		var e: Dictionary = raw
		var uid := String(e.get("id", ""))
		var sp: Sprite2D = _enemy_sprites.get(uid, null) as Sprite2D
		if sp == null or not is_instance_valid(sp):
			continue
		sp.visible = bool(e.get("alive", true))
		if not _walking and sp.visible:
			_place_sprite(sp, e.get("pos", ENEMY_START))
	# 助战伙伴：有 ally_id 且有单位时显示并摆位
	var aid := String(state.get("ally_id", ""))
	if _ally_sprite != null:
		if aid.is_empty():
			_ally_sprite.visible = false
		else:
			var a := CORE.unit_of(state, aid)
			if not a.is_empty():
				_ally_sprite.visible = bool(a.get("alive", true))
				if not _walking and _ally_sprite.visible:
					_place_sprite(_ally_sprite, a.get("pos", ALLY_START))
	var active := String(state.get("active", ""))
	# 金格 = 回合初算好的固定格集，整手都保持不变；走到哪都能在这些格之间来回调整。
	# 2026-12-15：轮到任意我方单位（主角/伙伴）且非全自动时都画金格；自动托管时不画。
	var can_move := not auto_battle and _is_player_uid(active) \
		and String(state.get("phase", "")) == "ongoing"
	_reach = CORE.reachable(state, active) if can_move else {}
	_grid_fx.queue_redraw()
	_refresh_target_glow()


## 敌人是否踩在「已经选定的攻击覆盖」里。
## 用户 2026-12-06 报「取消技能释放后泛黄不消失」：以前这里把候选方向格也算进去，
## 而点「取消」只撤方向、候选格还在 → 泛光残留。现在只认实际覆盖格，
## 取消方向/取消招式后 _aim_cells 一空，泛光必须立刻灭。
static func target_in_attack(aim: Array, cell: Vector2i) -> bool:
	return not aim.is_empty() and aim.has(cell)


## 淡黄泛光开关。所有会改变「攻击范围 / 敌人位置 / 战斗开关」的地方都要调一次。
func _refresh_target_glow() -> void:
	var aiming := _open and not _pending_skill.is_empty() and not state.is_empty() \
			and String(state.get("phase", "")) == "ongoing"
	for raw in state.get("enemies", []):
		var e: Dictionary = raw
		var uid := String(e.get("id", ""))
		var g: Sprite2D = _target_glows.get(uid) as Sprite2D
		var sp: Sprite2D = _enemy_sprites.get(uid) as Sprite2D
		if g == null or not is_instance_valid(g):
			continue
		var on := false
		if aiming and bool(e.get("alive", true)):
			var p: Array = e.get("pos", [])
			if p.size() == 2:
				on = target_in_attack(_aim_cells, Vector2i(int(p[0]), int(p[1])))
		g.visible = on
		if on and sp != null:
			g.texture = sp.texture


func _refresh_hud() -> void:
	if state.is_empty():
		return
	var e := CORE.unit_of(state, String(state.get("dummy_id", "")))
	var eid_name := String(e.get("name", ""))
	var real_id := String(state.get("real_enemy_id", ""))
	if not pending_encounter_id.is_empty():
		var enc: Dictionary = ENEMY_DB.ENCOUNTERS.get(pending_encounter_id, {})
		_title.text = "%s · 第 %d/%d 波" % [String(enc.get("name", pending_encounter_id)),
			_wave_index + 1, _wave_total]
	elif not real_id.is_empty():
		_title.text = "后山 · %s" % eid_name
	else:
		_title.text = "演武场 · %s" % TIERS.label(tier_id)
	var active := String(state.get("active", ""))
	var au := CORE.unit_of(state, active)
	var aname := String(au.get("name", "—")) if not au.is_empty() else "—"
	var gauge := float(state.get("gauge", {}).get(active, 0.0))
	_turn_lb.text = "行动 %s · 第 %d 手 · 集气 %d%%" % [
		aname, int(state.get("turn", 0)), int(roundf(100.0 * gauge / CORE.GAUGE_MAX))]
	# 技能栏跟着「当前可控单位」切；主角/队友的招式表互不串台。
	_sync_skill_menu()
	# 左侧在场全员头像卡：头像 + 姓名；当前行动者描金边。
	_refresh_roster()
	_refresh_unit_info()
	_refresh_selection_glow()
	if _hp_fx != null:
		_hp_fx.queue_redraw()
	_refresh_status_hud(String(state.get("hero_id", "")), "hero")
	_refresh_status_hud(String(state.get("ally_id", "")), "ally")
	_refresh_status_hud(String(state.get("dummy_id", "")), "enemy")
	_sync_log_toasts()
	if _gauge_layer != null:
		_gauge_layer.queue_redraw()


func _sprite_of_uid(uid: String) -> Sprite2D:
	return _sprite_for(uid)


## 头顶飘字：按贴图不透明内容的顶边对齐（人物 2× 与蛇 1× 都落在正头顶），
## 比头顶血条再高一点；多条飘字用 dy（屏幕像素）错层，避免属性段盖住主数字。
func _add_float(uid: String, text: String, color: Color, dy: float = 0.0, size: int = 18) -> void:
	if state.is_empty():
		return
	var u := CORE.unit_of(state, uid)
	if u.is_empty():
		return
	var sp := _sprite_of_uid(uid)
	var pos := Vector2.ZERO
	if sp != null and is_instance_valid(sp):
		var ob := _opaque_bounds(sp)
		var sc := sp.scale.x
		pos = Vector2(sp.position.x + (ob.position.x + ob.size.x * 0.5) * sc,
			sp.position.y + ob.position.y * sc - _screen_px(16.0))
	else:
		var p: Array = u.get("pos", [0, 0])
		pos = _center(int(p[0]), int(p[1])) + Vector2(0, -FEET_Y * SCALE - 8)
	pos.y -= _screen_px(dy)
	_floats.append({"text": text, "color": color, "life": FLOAT_LIFE,
		"age": 0.0, "size": size, "pos": pos})
	if _float_fx != null and is_instance_valid(_float_fx):
		_float_fx.queue_redraw()


## 命中像素爆点：在目标「身体中心」炸一下亮块 + 飞散像素（2026-12-14 用户要可见反馈）。
## 位置取贴图不透明包围盒中心（人物窄身/蛇整条身子都对），没有精灵则退回格心上方。
func _add_impact(target_uid: String, kind: String) -> void:
	if state.is_empty():
		return
	var pos := Vector2.ZERO
	var sp := _sprite_of_uid(target_uid)
	if sp != null and is_instance_valid(sp):
		var ob := _opaque_bounds(sp)
		var sc := sp.scale.x
		pos = Vector2(sp.position.x + (ob.position.x + ob.size.x * 0.5) * sc,
			sp.position.y + (ob.position.y + ob.size.y * 0.5) * sc)
	else:
		var u := CORE.unit_of(state, target_uid)
		if u.is_empty():
			return
		var p: Array = u.get("pos", [0, 0])
		pos = _center(int(p[0]), int(p[1])) + Vector2(0, -24.0)
	_impacts.append({"pos": pos, "color": IMPACT_COLORS.get(kind, IMPACT_COLORS["normal"]),
		"age": 0.0, "life": IMPACT_LIFE})
	if _impact_fx != null and is_instance_valid(_impact_fx):
		_impact_fx.queue_redraw()


## 一次攻击结果的统一飘字：未命中 = MISS；命中 = 主数字（白/金/灰）+ 各属性段（属性色）。
## 所有攻击入口都走这里，避免"打蛇有数字、蛇咬我没数字"这种割裂。
func _float_attack_result(target_uid: String, r: Dictionary) -> void:
	# 出手根本没成立（ok=false，如真气不足）或空结果：不是 MISS，别飘字。
	# 正常战斗结果一定带 ok=true / hit 字段；只有"没打出去"才会走到这里。
	if r.is_empty() or (r.has("ok") and not bool(r.get("ok", false))):
		return
	if not bool(r.get("hit", false)):
		_add_float(target_uid, "MISS", FLOAT_MISS)
		return
	var dmg := int(roundf(float(r.get("damage", 0.0))))
	if dmg <= 0:
		return
	var det: Dictionary = r.get("detail", {})
	var text := "-%d" % dmg
	var col := FLOAT_NORMAL
	if bool(det.get("crit", false)):
		text = "会心 " + text
		col = FLOAT_CRIT
	elif bool(det.get("parry", false)):
		text = "招架 " + text
		col = FLOAT_PARRY
	# 命中顿帧：真正掉血才咬画面；会心多停半拍，层次更明显。
	# 取 max 而非覆盖，避免群攻连击把顿帧时长互相削短。
	if _hitstop_sec > 0.0:
		_hitstop_left = maxf(_hitstop_left, _hitstop_sec * (1.5 if bool(det.get("crit", false)) else 1.0))
	# 命中像素爆点：会心金色、招架灰色、普通土黄白。
	var impact_kind := "normal"
	if bool(det.get("crit", false)):
		impact_kind = "crit"
	elif bool(det.get("parry", false)):
		impact_kind = "parry"
	_add_impact(target_uid, impact_kind)
	_add_float(target_uid, text, col)
	var parts: Array = []
	if det.has("elem_parts"):
		parts = det["elem_parts"] as Array
	var row := 1
	for raw in parts:
		var ep: Dictionary = raw
		var pd := int(roundf(float(ep.get("damage", 0.0))))
		if pd <= 0:
			continue
		var eid := String(ep.get("elem", ""))
		var ename := String(TALENT.ELEMENT_NAMES.get(eid, eid))
		var ecol: Color = FLOAT_ELEMENT_COLORS.get(eid, FLOAT_NORMAL)
		_add_float(target_uid, "%s +%d" % [ename, pd], ecol, float(row) * 16.0, 14)
		row += 1


## battle_core 写事件、这里消费：行动前中毒/灼烧掉血也跳小一号的数字。
func _flush_battle_events() -> void:
	if state.is_empty():
		return
	var events: Array = state.get("events", [])
	while _event_cursor < events.size():
		var ev: Dictionary = events[_event_cursor]
		_event_cursor += 1
		if String(ev.get("type", "")) != "status_damage":
			continue
		var d := int(roundf(float(ev.get("damage", 0.0))))
		if d <= 0:
			continue
		var sid := String(ev.get("status", ""))
		var col: Color = FLOAT_STATUS_COLORS.get(sid, FLOAT_ELEMENT_COLORS.get(sid, FLOAT_NORMAL))
		_add_float(String(ev.get("uid", "")), "-%d" % d, col, 0.0, 14)


func _process(delta: float) -> void:
	# 命中顿帧：倒计时用真实 delta（保证一定会结束），但交给走路/飘字的 delta
	# 在顿帧窗口内置 0 —— 画面"咬住"几十毫秒，数值与回合计时全不受影响。
	var fx_delta := delta
	if _hitstop_left > 0.0:
		_hitstop_left = maxf(0.0, _hitstop_left - delta)
		fx_delta = 0.0
	# 血条要跟着立绘走（走路补间、缩放、改站位），每帧重画；只有两根，开销可忽略。
	if _open and _hp_fx != null:
		_hp_fx.queue_redraw()
	_sync_selection_glow_textures()
	if _walking:
		_tick_walk(fx_delta)
	# 主角攻击动画（出手时触发，播完自动回待机）；与走位互斥地切同一张 sprite.texture。
	if _open and _hero_attack_playing:
		_tick_hero_attack(fx_delta)
	# 走路/换位可能改变前后关系，每帧按脚底重排主角与敌人的 z（开销仅两次包围盒查询）。
	_sync_unit_z()
	_flush_battle_events()
	# 命中爆点生命周期：用 fx_delta，顿帧期间连爆点也一起"咬住"，与打击同步。
	if not _impacts.is_empty():
		for im in _impacts:
			im["age"] = float(im["age"]) + fx_delta
			im["life"] = float(im["life"]) - fx_delta
		_impacts = _impacts.filter(func(im): return float(im["life"]) > 0.0)
		if _impact_fx != null and is_instance_valid(_impact_fx):
			_impact_fx.queue_redraw()
	if _floats.is_empty():
		return
	for f in _floats:
		f["age"] = float(f["age"]) + fx_delta
		f["life"] = float(f["life"]) - fx_delta
		f["pos"] = (f["pos"] as Vector2) + Vector2(0, -_screen_px(FLOAT_RISE) * fx_delta)
	_floats = _floats.filter(func(f): return float(f["life"]) > 0.0)
	_float_fx.queue_redraw()


## Godot 4.7 的 draw_string 没有描边参数（签名到 oversampling 为止），
## 手画 8 个偏移的深色副本再盖正文。飘字同时最多几条，开销可忽略。
func _draw_outlined_string(ci: CanvasItem, font: Font, pos: Vector2, text: String,
		size: int, c: Color, oc: Color) -> void:
	var r := _screen_px(1.6)
	for dx in [-r, 0.0, r]:
		for dy in [-r, 0.0, r]:
			if is_zero_approx(dx) and is_zero_approx(dy):
				continue
			ci.draw_string(font, pos + Vector2(dx, dy), text,
				HORIZONTAL_ALIGNMENT_CENTER, -1, size, oc)
	ci.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, -1, size, c)


func _draw_floats(ci: CanvasItem) -> void:
	var font: Font = ThemeDB.fallback_font
	for f in _floats:
		var t := clampf(float(f["age"]) / FLOAT_POP_TIME, 0.0, 1.0)
		var pop := 1.0 + 0.42 * sin(t * PI)
		var size := maxi(8, int(roundf(float(f["size"]) * pop)))
		var a := clampf(float(f["life"]) / 0.35, 0.0, 1.0)
		var c: Color = f["color"]
		c.a = a
		var oc := FLOAT_OUTLINE
		oc.a = a
		_draw_outlined_string(ci, font, f["pos"], String(f["text"]), size, c, oc)


## 命中像素爆点：中心亮块 + 十字光芒 + 8 粒确定性飞散像素，0.14 秒淡出。
## 画在 _world 里，尺寸用 _screen_px 换算，缩放时视觉大小恒定。
func _draw_impacts(ci: CanvasItem) -> void:
	for im in _impacts:
		var t := clampf(float(im["age"]) / IMPACT_LIFE, 0.0, 1.0)
		var a := 1.0 - t
		var c: Color = im["color"]
		c.a = a
		var p: Vector2 = im["pos"]
		# 中心亮块：随时间收缩
		var hub := _screen_px(7.0) * (1.0 - 0.45 * t)
		ci.draw_rect(Rect2(p.x - hub * 0.5, p.y - hub * 0.5, hub, hub), c)
		# 十字光芒：前 60% 时间，随 t 缩短
		if t < 0.6:
			var arm := _screen_px(12.0) * (1.0 - t)
			var th := _screen_px(2.0)
			ci.draw_rect(Rect2(p.x - arm, p.y - th * 0.5, arm * 2.0, th), c)
			ci.draw_rect(Rect2(p.x - th * 0.5, p.y - arm, th, arm * 2.0), c)
		# 飞散像素：8 个固定方向匀速外扩、渐小
		var sp := _screen_px(3.0) * (1.0 - 0.6 * t)
		var radius := _screen_px(3.0 + 16.0 * t)
		for d in IMPACT_SPARK_DIRS:
			var q: Vector2 = p + (d as Vector2) * radius
			ci.draw_rect(Rect2(q.x - sp * 0.5, q.y - sp * 0.5, sp, sp), c)


## 头顶血条（用户 2026-12-06 参考图第 4 点）。
##   · 位置跟着精灵走：精灵是 centered=false，左上角在 sprite.position，
##     所以头顶中点 = position.x + FRAME*SCALE/2、头顶 = position.y + 48（贴图上方有空白）。
##   · 尺寸按「屏幕像素 / zoom」换算，缩放时大小不变（0.35 倍时也看得见）。
##   · 真气不画条，改在点击场上人物弹出的动态信息板里显示（参考图头顶只有血条）。
func _draw_unit_bars(ci: CanvasItem) -> void:
	if not _open or state.is_empty():
		return
	var k := 1.0 / maxf(0.05, _world.scale.x)
	var rows := [
		{"uid": String(state.get("hero_id", "")), "sp": _hero_sprite,
			"fill": Color("6fbf5a"), "back": Color("26331f")},
	]
	for raw in state.get("enemies", []):
		var eu: Dictionary = raw
		var uid := String(eu.get("id", ""))
		rows.append({"uid": uid, "sp": _enemy_sprites.get(uid, null),
			"fill": Color("cf5a48"), "back": Color("35201d")})
	var aid := String(state.get("ally_id", ""))
	if not aid.is_empty() and _ally_sprite != null:
		# 2026-12-23 用户定：队友血条与主角同用绿色
		rows.append({"uid": aid, "sp": _ally_sprite,
			"fill": ALLY_BAR_FILL, "back": Color("26331f")})
	for row in rows:
		var uid: String = row["uid"]
		var sp: Sprite2D = row["sp"]
		if uid.is_empty() or sp == null or not is_instance_valid(sp) or not sp.visible:
			continue
		var u := CORE.unit_of(state, uid)
		if u.is_empty() or not bool(u.get("alive", true)):
			continue
		# 血条按「不透明内容包围盒」居中：人物窄身和整条蛇身都能把条压在正头顶，
		# 与点击判定共用 _bar_rect()，保证「点哪条开谁的面板」不会漂移。
		var r := _bar_rect(sp)
		var x0 := r.position.x
		var y0 := r.position.y
		var w := r.size.x
		var h := r.size.y
		var hp := clampf(float(u.get("hp", 0.0)) / maxf(1.0, float(u.get("hp_max", 1.0))), 0.0, 1.0)
		# 深色描边 + 暗底：草地是亮绿，没有这层描边血条会糊掉。
		ci.draw_rect(Rect2(x0 - k, y0 - k, w + 2.0 * k, h + 2.0 * k), Color(0.05, 0.05, 0.04, 0.90))
		ci.draw_rect(Rect2(x0, y0, w, h), row["back"])
		if hp > 0.0:
			ci.draw_rect(Rect2(x0, y0, w * hp, h), row["fill"])
			ci.draw_rect(Rect2(x0, y0, w * hp, maxf(1.0, h * 0.34)), Color(1, 1, 1, 0.20))


func _draw_grid_fx(ci: CanvasItem) -> void:
	if not _open:
		return
	# ① 地面格线：和青石镇 DebugGrid 同款（白色 0.16），铺在地表之上、人物之下，
	#    看起来是「画在瓦片上的格线」而不是浮在画面上的 UI 线。
	#    线宽按 zoom 反比补偿 → 屏幕上恒 1px，缩放只改格子大小、不改线粗细。
	#    线色用「淡深色」而不是纯白：主场景草地是深绿，白线才成立；
	#    演武场铺的是亮绿瓦片，白线叠上去几乎看不见，深色淡线才像地上的格缝。
	if not hide_grid_lines:
		var lw := _screen_px(1.25)
		var grid_col := Color(0.10, 0.14, 0.05, 0.35)
		for y in MAPH:
			for x in MAPW:
				var c := _center(x, y)
				ci.draw_polyline(PackedVector2Array([
					c + Vector2(0, -HH), c + Vector2(HW, 0), c + Vector2(0, HH),
					c + Vector2(-HW, 0), c + Vector2(0, -HH),
				]), grid_col, lw)
	# ② 移动范围：白色半透明菱形 + 深色外圈/白色内圈（用户 2026-12-06 定色）。
	#    双描边是必须的：草地里有几块本来就偏浅黄的瓦片，单色白填会糊成一片；
	#    深色先把白从瓦片上「切」出来，再由白线勾边。
	#    起手格（cost=0）仍在固定格集里、也仍点得回去；但按用户 12-06 追加要求，
	#    **玩家当前脚下那一格不画任何高亮**（包括旧的脚下金框/白框）。
	#    只改绘制，不动格集和点击判定 —— 格子还是能点回去的。
	var active := String(state.get("active", ""))
	var u := CORE.unit_of(state, active)
	var foot := Vector2i(-1, -1)
	var fpos: Array = u.get("pos", [])
	if not u.is_empty() and fpos.size() == 2:
		foot = Vector2i(int(fpos[0]), int(fpos[1]))
	if not _pending_skill.is_empty():
		# 方向选择态：红格 = 可点方向；黄格 = 已选方向的实际覆盖范围。
		# 此时不画移动范围，避免两套高亮叠在一起看不清。
		for c in _dir_cells:
			var p: Vector2i = c
			_diamond(ci, p.x, p.y, Color(0.86, 0.30, 0.22, 0.40))
			_diamond_outline(ci, p.x, p.y, Color(0.45, 0.10, 0.06, 0.80), _screen_px(2.0))
		for c in _aim_cells:
			var p: Vector2i = c
			_diamond(ci, p.x, p.y, ATTACK_FILL)
			_diamond_outline(ci, p.x, p.y, ATTACK_EDGE_OUT, _screen_px(2.6))
			_diamond_outline(ci, p.x, p.y, ATTACK_EDGE, _screen_px(1.4))
	else:
		for k in _reach.keys():
			var parts: PackedStringArray = String(k).split(",")
			if parts.size() != 2:
				continue
			var rx := int(parts[0])
			var ry := int(parts[1])
			if Vector2i(rx, ry) == foot:
				continue   # 脚下格留白，地砖原样露出
			_diamond(ci, rx, ry, MOVE_FILL)
			_diamond_outline(ci, rx, ry, MOVE_EDGE_OUT, _screen_px(2.6))
			_diamond_outline(ci, rx, ry, MOVE_EDGE, _screen_px(1.2))
	# ③ 点击选中：脚下格淡黄（2026-12-23 用户定），压在移动范围之上，选中谁一眼可见
	if not _selected_uid.is_empty() and not state.is_empty():
		var su := CORE.unit_of(state, _selected_uid)
		var sp: Array = su.get("pos", [])
		if not su.is_empty() and sp.size() == 2:
			_diamond(ci, int(sp[0]), int(sp[1]), SELECT_FILL)
			_diamond_outline(ci, int(sp[0]), int(sp[1]), SELECT_EDGE, _screen_px(1.6))
	# ④ 诊断专用：主角格心红点 + 可达格白点（核对高亮/瓦片/精灵是否同基准，正常不出）
	if OS.get_cmdline_user_args().has("--diag-dots") and foot.x >= 0:
		ci.draw_circle(_center(foot.x, foot.y), _screen_px(3.0), Color(1, 0, 0))
		for k in _reach.keys():
			var ps: PackedStringArray = String(k).split(",")
			if ps.size() == 2:
				ci.draw_circle(_center(int(ps[0]), int(ps[1])), _screen_px(1.6),
					Color(1, 1, 1, 0.9))


## 鼠标所在格：**四角白色粗边**，不是完整菱形框。
## 为什么不做完整框：格子本身已有 1.25px 淡色格线，再加一圈闭合框就分不清
## 「这是格线」还是「这是鼠标框」；只在四个顶点各画一小段（L 形角标），
## 既像准星，又能一眼确认鼠标落在哪一格。
## 段长跟格子大小成比例（缩放时跟着格子走），但留一个屏幕像素下限，
## 缩到 0.35 档时角标仍看得出是四段短线，不会糊成四个点。
func _draw_hover_fx(ci: CanvasItem) -> void:
	if not _open:
		return
	var hx := _hover_cell.x
	var hy := _hover_cell.y
	if hx < 0 or hy < 0 or hx >= MAPW or hy >= MAPH:
		return
	var seg := hover_seg(zoom_idx)
	for s in hover_corner_segments(_hover_cell, seg):
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		# 深色底衬：白线在亮绿瓦片上本来够看，但草地边缘有几块浅黄瓦片，
		# 一层极淡的深色底能把白边从任何底色上「切」出来，不改变白是白。
		ci.draw_line(a, b, Color(0.06, 0.05, 0.02, 0.5), _screen_px(5.2))
		ci.draw_line(a, b, Color(1, 1, 1, 0.96), _screen_px(3.0))


## 鼠标框四角短线的长度（世界单位），绘制与自检共用。
## 正常按边长的 34%；低缩放下用屏幕像素下限兜底（缩到 0.35 档时 34% 只有 4px，看不清）；
## 但必须夹在边长 42% 以内 —— 两个角各伸 42% 只剩 16% 空隙，再多就首尾相接，
## 变成用户明确不要的「完整方框」（2026-12-05）。
static func hover_seg(zi: int) -> float:
	var side := sqrt(float(HW * HW + HH * HH))
	var z := float(ZOOM_STEPS[clampi(zi, 0, ZOOM_STEPS.size() - 1)])
	return clampf(maxf(side * 0.34, 4.5 / maxf(0.05, z)), 0.0, side * 0.42)


## 鼠标框的四角 8 段端点（纯函数，绘制与自检共用同一套几何）。
## 菱形四个顶点就是「四个角」，每个角沿相邻两条边各伸出一段 seg 长。
static func hover_corner_segments(cell: Vector2i, seg: float) -> Array:
	var c := Vector2((float(cell.x) - float(cell.y)) * HW, (float(cell.x) + float(cell.y)) * HH)
	var vs: Array = [
		c + Vector2(0, -HH), c + Vector2(HW, 0),
		c + Vector2(0, HH), c + Vector2(-HW, 0),
	]
	var out: Array = []
	for i in 4:
		var v: Vector2 = vs[i]
		for j in [(i + 3) % 4, (i + 1) % 4]:
			out.append([v, v + ((vs[j] as Vector2) - v).normalized() * seg])
	return out


func _diamond(ci: CanvasItem, x: int, y: int, color: Color) -> void:
	var c := _center(x, y)
	ci.draw_colored_polygon(PackedVector2Array([
		c + Vector2(0, -HH), c + Vector2(HW, 0), c + Vector2(0, HH), c + Vector2(-HW, 0),
	]), color)


func _diamond_outline(ci: CanvasItem, x: int, y: int, color: Color, width: float) -> void:
	var c := _center(x, y)
	var pts := PackedVector2Array([
		c + Vector2(0, -HH), c + Vector2(HW, 0), c + Vector2(0, HH), c + Vector2(-HW, 0), c + Vector2(0, -HH),
	])
	for i in range(4):
		ci.draw_line(pts[i], pts[i + 1], color, width)


# ---------------- 自检辅助 ----------------

## 给 --battle-auto 用：直接挪到人偶旁边 + 一记必中冲拳，专供截图验日志/血条。
func debug_scripted_turn() -> void:
	if not _open:
		return
	var uid := String(state.get("active", ""))
	if uid != String(state.get("hero_id", "")):
		return
	var eid := String(state.get("dummy_id", ""))
	var e := CORE.unit_of(state, eid)
	var ep: Array = e.get("pos", ENEMY_START)
	var h := CORE.unit_of(state, uid)
	h["pos"] = [int(ep[0]) - 1, int(ep[1])]
	h["facing"] = "E"
	_log_line("少侠 移动到 (%d,%d)，仍可攻击" % [int(ep[0]) - 1, int(ep[1])])
	_refresh_positions()
	var r := CORE.attack(state, uid, eid, {
		"hit": "hit", "parry": "none", "effect": "none", "angle": "front"})
	_refresh_positions()
	_refresh_hud()
	if bool(r.get("ok", false)):
		_play_hero_attack()   # 演示出手同样播攻击动画（与真实普攻一致）
		_float_attack_result(eid, r)


## 给 --battle-walk 用：走到两格外并把画面定在「第一格走到一半 + 抬脚帧」，专供截图验走路动画。
func debug_walk_mid() -> void:
	if not _open:
		return
	var uid := String(state.get("hero_id", ""))
	if String(state.get("active", "")) != uid:
		return
	var h := CORE.unit_of(state, uid)
	var old: Array = h.get("pos", []).duplicate()
	var reach_before := CORE.reachable(state, uid)
	var dest: Array = []
	for k in reach_before.keys():
		if int(reach_before[k]) == 2:
			var parts: PackedStringArray = String(k).split(",")
			if parts.size() == 2:
				dest = [int(parts[0]), int(parts[1])]
			break
	if dest.is_empty():
		return
	CORE.move_to(state, uid, dest[0], dest[1])
	_start_anim_walk(uid, old, dest, reach_before)
	if _walking:
		_walk_t = _walk_step_time * 0.5
		_walk_sprite.position = _walk_from.lerp(_walk_to, 0.5)
		var arr: Array = _walk_frames.get(_walk_dir, [])
		if arr.size() > 3:
			_walk_sprite.texture = arr[3]
	_walk_paused = true
	_refresh_hud()


## 给 --battle-skills 用：底部技能栏常驻，选中第一招做截图验收。
func debug_skill_menu() -> void:
	if not _open or _skill_list.is_empty():
		return
	_rebuild_skill_menu()
	_choose_skill(mini(1, _skill_list.size() - 1))
	_refresh_hud()


## 给 --battle-quick=N 用：把少侠挪到相邻格，再走真实按键链路（handle_key）
## 按数字键 N 出招，打印敌人 HP 变化 —— 验证「1/2/3 快速释放」真的接上了。
func debug_quick_key(idx: int) -> void:
	if not _open:
		return
	var eid := String(state.get("dummy_id", ""))
	var ep: Array = CORE.unit_of(state, eid).get("pos", ENEMY_START)
	var uid := String(state.get("hero_id", ""))
	CORE.unit_of(state, uid)["pos"] = [int(ep[0]) - 1, int(ep[1])]
	_refresh_positions()
	var hp_before := float(CORE.unit_of(state, eid).get("hp", 0.0))
	var keys := [KEY_1, KEY_2, KEY_3]
	var k: int = keys[clampi(idx, 0, 2)]
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = k
	handle_key(ev)
	# 数字键现在只负责选招；调试入口补完「选方向 → 使用」，仍走完整链路。
	if not _pending_skill.is_empty():
		_choose_dir(Vector2i(1, 0))
		_confirm_aim()
	var hp_after := float(CORE.unit_of(state, eid).get("hp", 0.0))
	var sk: Dictionary = _skill_list[clampi(idx, 0, _skill_list.size() - 1)]
	print("[quick] key=", idx + 1, " 招式=", String(sk.get("name", "")),
		" hp ", hp_before, " -> ", hp_after,
		" 造成伤害=", hp_before - hp_after,
		" 方向数=", RANGE.dir_count(String(sk.get("id", ""))))


## 给 --battle-click 用：模拟「点人偶身体」的完整输入链路（含缩放后的 to_local），
## 先把少侠挪到相邻格保证可攻击，专供截图验日志/血条。
func debug_click_enemy() -> void:
	if not _open:
		return
	var eid := String(state.get("dummy_id", ""))
	var e := CORE.unit_of(state, eid)
	var ep: Array = e.get("pos", ENEMY_START)
	var uid := String(state.get("hero_id", ""))
	var h := CORE.unit_of(state, uid)
	h["pos"] = [int(ep[0]) - 1, int(ep[1])]
	_refresh_positions()
	# 用精灵身体中心的「世界坐标」构造鼠标事件，走和玩家点击完全相同的入口。
	var hr := _sprite_hit_rect(_enemy_sprite)
	var local := hr.position + hr.size * 0.5
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = _world_to_screen(local)
	_unhandled_input(ev)
	# 点人偶 = 选普攻；调试入口补完方向和使用，验的是完整「选招→方向→使用」。
	if not _pending_skill.is_empty():
		_choose_dir(Vector2i(1, 0))
		_confirm_aim()


## 给 --battle-glow 用：摆到敌人旁边、选好朝向敌人的方向后停住，
## 专供截图验收「敌人在攻击范围里泛淡黄」。和正式出招无关，不写存档。
func debug_glow(off: bool = false) -> void:
	if not _open or _skill_list.is_empty():
		return
	var eid := String(state.get("dummy_id", ""))
	var ep: Array = CORE.unit_of(state, eid).get("pos", ENEMY_START)
	var uid := String(state.get("hero_id", ""))
	CORE.unit_of(state, uid)["pos"] = [int(ep[0]) - 1, int(ep[1])]
	_refresh_positions()
	_choose_skill(0)
	_choose_dir(Vector2i(0, -1) if off else Vector2i(1, 0))
	_refresh_hud()


## 给 --battle-glow=cancel 用：走真实 Esc 链路撤掉方向，验泛光是否随之熄灭。
func debug_glow_cancel() -> void:
	debug_glow()
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = KEY_ESCAPE
	handle_key(ev)


## 给 --battle-aim=dx,dy 用：停在「已选方向、待确认」状态供截图验收。
func debug_aim(d: Vector2i) -> void:
	if not _open or _skill_list.is_empty():
		return
	_choose_skill(0)
	_choose_dir(d)


## 给 --battle-zoom 用：连续放大两档，专供截图验缩放生效。
func debug_zoom() -> void:
	if not _open:
		return
	_zoom_by(1)
	_zoom_by(1)


## 给 --battle-hover[=x,y] 用：截图时鼠标指针不在画面里，
## 直接把四角白框放到指定格，用来验形状/粗细/是否与地砖对齐。
func debug_hover(cell: Vector2i) -> void:
	if not _open:
		return
	_set_hover_cell(cell)


## 给 --battle-split 用：分两段走（先 1 格、再 3 格），验证
##   ① 走一段后金格按剩余步数缩小、不会整片消失；
##   ② 走完仍能出招（MOVE_THEN_ATTACK）；
##   ③ 步数用尽后金格才空、move_to 才拒绝。
## 直接调 CORE（不走走路动画），只为把状态打印+截图，不模拟点击。
func debug_split_move() -> void:
	if not _open:
		return
	var uid := String(state.get("hero_id", ""))
	var h := CORE.unit_of(state, uid)
	var p: Array = h.get("pos", HERO_START).duplicate()
	print("[split] start=", p, " move=", h.get("move"), " reach_n=", _reach.size(),
		" left=", CORE.move_left(state, uid))
	var r1: Dictionary = CORE.move_to(state, uid, int(p[0]) + 1, int(p[1]))
	_refresh_positions()
	_refresh_hud()
	p = h.get("pos", p)
	print("[split] after1=", p, " ok=", r1.get("ok"), " used=", state.get("steps_used"),
		" left=", CORE.move_left(state, uid), " reach_n=", _reach.size(),
		" can_attack=", CORE.can_attack(state, uid, String(state.get("dummy_id", ""))))


## 给 --battle-split 的第二段用：从当前位置再走完剩下的步数，停在对手旁边。
func debug_split_finish() -> void:
	if not _open:
		return
	var uid := String(state.get("hero_id", ""))
	var h := CORE.unit_of(state, uid)
	var p: Array = h.get("pos", HERO_START).duplicate()
	var left := CORE.move_left(state, uid)
	# 目标：离对手最近、且仍在剩余步数内的那一格（就是玩家会点的「贴脸格」）
	var target: Array = p.duplicate()
	var best := 999
	for k in _reach.keys():
		if int(_reach[k]) <= 0 or int(_reach[k]) > left:
			continue
		var parts: PackedStringArray = String(k).split(",")
		if parts.size() != 2:
			continue
		var c := [int(parts[0]), int(parts[1])]
		var e := CORE.unit_of(state, String(state.get("dummy_id", "")))
		var ep: Array = e.get("pos", ENEMY_START)
		var d := absi(int(ep[0]) - int(c[0])) + absi(int(ep[1]) - int(c[1]))
		if d < best:
			best = d
			target = c
	var r: Dictionary = CORE.move_to(state, uid, int(target[0]), int(target[1]))
	_refresh_positions()
	_refresh_hud()
	print("[split] after2=", h.get("pos"), " ok=", r.get("ok"), " msg=", r.get("msg"),
		" used=", state.get("steps_used"), " left=", CORE.move_left(state, uid),
		" reach_n=", _reach.size(), " dist=", best,
		" can_attack=", CORE.can_attack(state, uid, String(state.get("dummy_id", ""))))


## 给 --battle-round2 用：走满贴脸 → 打一拳 → 等敌人回合一过 → 打印第二回合的可达域。
## 专门验「第二回合金格显示不全」（2026-12-05 用户报）。
## far=true 时改走「停在对手斜对角（距离 2，拳够不着）」那条路径：
## 敌人够不着只会原地待机，正是没有 _do_attack 顺带刷新 _reach 的那种情况。
func debug_round2(far: bool = false) -> void:
	if not _open:
		return
	var uid := String(state.get("hero_id", ""))
	var eid := String(state.get("dummy_id", ""))
	if far:
		var e := CORE.unit_of(state, eid)
		var ep: Array = e.get("pos", ENEMY_START)
		var pick: Array = []
		for k in _reach.keys():
			if int(_reach[k]) <= 0:
				continue
			var ps: PackedStringArray = String(k).split(",")
			if ps.size() != 2:
				continue
			var d := absi(int(ps[0]) - int(ep[0])) + absi(int(ps[1]) - int(ep[1]))
			if d == 2:
				pick = [int(ps[0]), int(ps[1])]
				break
		if pick.is_empty():
			print("[round2] 找不到距离 2 的可达格，跳过")
			return
		CORE.move_to(state, uid, int(pick[0]), int(pick[1]))
		_refresh_positions()
		_refresh_hud()
		print("[round2] 停在 ", pick, " dist=2 left=", CORE.move_left(state, uid),
			" reach_n=", _reach.size())
		_wait()
	else:
		debug_split_finish()
		await get_tree().create_timer(0.5).timeout
		if not _open:
			return
		print("[round2] before attack: active=", state.get("active"), " left=",
			CORE.move_left(state, uid), " reach_n=", _reach.size())
		_choose_skill(0)
		_choose_dir(Vector2i(1, 0))
		_confirm_aim()
	await get_tree().create_timer(2.0).timeout
	if not _open:
		return
	print("[round2] after enemy turn: turn=", state.get("turn"), " active=", state.get("active"),
		" left=", CORE.move_left(state, uid), " used=", state.get("steps_used"),
		" reach_n=", _reach.size(), " pos=", CORE.unit_of(state, uid).get("pos"))


## 给 --battle-reach 用：走真实 GUI 命中链（push_input）去点「画出来的每一块金色格」，
## 逐格打印 步数 / 屏幕坐标 / 命中格 / 结果。用来区分：
##   a) 坐标映射错 → 点过去落到别的格（MOVED_ELSEWHERE / hit≠cell）；
##   b) 单位命中框把金格吃掉 → BLOCKED 且 msg=够不着；
##   c) HUD 面板吃掉点击 → BLOCKED 且什么都没发生。
## 必须等到渲染/相机稳定后再跑（main 里用 await 调），否则 canvas 变换还没刷新。
func debug_reach_probe() -> void:
	if not _open:
		return
	var uid := String(state.get("hero_id", ""))
	var h := CORE.unit_of(state, uid)
	var home: Array = h.get("pos", HERO_START).duplicate()
	var vp := get_viewport()
	print("[reach] hero=", home, " move=", float(h.get("move", 0.0)),
		" zoom=", ZOOM_STEPS[zoom_idx], " reach_n=", _reach.size(),
		" vp=", vp.get_visible_rect().size, " win=", DisplayServer.window_get_size(),
		" xf=", _world.get_global_transform_with_canvas())
	var cells: Array = []
	for k in _reach.keys():
		if int(_reach[k]) <= 0:
			continue
		var parts: PackedStringArray = String(k).split(",")
		if parts.size() == 2:
			cells.append([Vector2i(int(parts[0]), int(parts[1])), int(_reach[k])])
	cells.sort_custom(func(a, b): return int(a[1]) > int(b[1]))
	var checked := 0
	var bad := 0
	for item in cells:
		var cell: Vector2i = item[0]
		var screen := _world_to_screen(_center(cell.x, cell.y))
		# 每格单独验一次：复位到出手前
		h["pos"] = home.duplicate()
		state["moved"] = false
		state["steps_used"] = 0
		_walking = false
		_walk_path.clear()
		_refresh_positions()
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		ev.position = screen
		ev.global_position = screen
		# in_local_coords=true：screen 已是视口坐标（就是 _unhandled_input 里 event.position 的口径）
		get_viewport().push_input(ev, true)
		var now: Array = CORE.unit_of(state, uid).get("pos", [])
		var moved := int(now[0]) != int(home[0]) or int(now[1]) != int(home[1])
		var ok := int(now[0]) == cell.x and int(now[1]) == cell.y
		if not ok:
			bad += 1
		print("[reach] cell=", cell, " step=", item[1], " screen=", screen.round(),
			" local=", _event_local(screen).round(),
			" hit=", _cell_at(_event_local(screen)),
			" -> ", now, " ", "OK" if ok else ("MOVED_ELSEWHERE" if moved else "BLOCKED"),
			" msg=", _result_lb.text if _result_lb != null else "")
		checked += 1
	h["pos"] = home.duplicate()
	state["moved"] = false
	state["steps_used"] = 0
	_walking = false
	_walk_path.clear()
	_refresh_positions()
	_refresh_hud()
	print("[reach] checked=", checked, "/", cells.size(), " bad=", bad)

	# ★再走一遍「真机口径」：push_input(ev, false) + 窗口像素坐标（1280×800），
	#   让视口自己做 stretch 变换 —— 这才是真实鼠标事件进来时的路径。
	#   上面那轮用的是 push_input(ev, true) + 视口坐标，两者若能命中同一格，真机才可信。
	var ratio := Vector2(DisplayServer.window_get_size()) / get_viewport().get_visible_rect().size
	print("[reach] window_ratio=", ratio)
	var bad2 := 0
	var checked2 := 0
	for i in mini(6, cells.size()):
		var cell: Vector2i = cells[i][0]
		var screen := _world_to_screen(_center(cell.x, cell.y))
		h["pos"] = home.duplicate()
		state["moved"] = false
		state["steps_used"] = 0
		_walking = false
		_walk_path.clear()
		_refresh_positions()
		var ev2 := InputEventMouseButton.new()
		ev2.button_index = MOUSE_BUTTON_LEFT
		ev2.pressed = true
		ev2.position = screen * ratio
		ev2.global_position = ev2.position
		get_viewport().push_input(ev2, false)
		var now2: Array = CORE.unit_of(state, uid).get("pos", [])
		var ok2 := int(now2[0]) == cell.x and int(now2[1]) == cell.y
		if not ok2:
			bad2 += 1
		print("[reach] real cell=", cell, " win_pos=", (screen * ratio).round(),
			" -> ", now2, " ", "OK" if ok2 else "MISS")
		checked2 += 1
	h["pos"] = home.duplicate()
	state["moved"] = false
	state["steps_used"] = 0
	_walking = false
	_walk_path.clear()
	_refresh_positions()
	_refresh_hud()
	print("[reach] real checked=", checked2, " bad=", bad2)


## 自检用：S 键（武学键）在没有已学武学时不得误选普攻。
func debug_press_skill_key() -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = KEY_S
	handle_key(ev)


## 自检用：强制轮到敌人，跑一次真敌人 AI 回合（同步，不播滑动动画）。
## 返回决策摘要 + 行动后的距离，验「够不着就靠近、靠近了就出手」。
func debug_enemy_ai_round() -> Dictionary:
	if not _open or state.is_empty():
		return {"ok": false, "msg": "战斗没开"}
	var eid := String(state.get("dummy_id", ""))
	var hero_id := String(state.get("hero_id", ""))
	state["active"] = eid   # 把行动权塞给敌人，绕开集气随机性
	var before := AI_DIST(eid, hero_id)
	var s: Dictionary = apply_enemy_ai_turn()
	return {"ok": true, "action": String(s.get("action", "")),
		"reason": String(s.get("reason", "")),
		"from": s.get("from", []), "to": s.get("to", []),
		"damage": float(s.get("damage", 0.0)), "skill": String(s.get("skill", "")),
		"phase_changed": bool(s.get("phase_changed", false)),
		"dist_before": before, "dist_after": AI_DIST(eid, hero_id)}


func AI_DIST(a: String, b: String) -> int:
	var ua := CORE.unit_of(state, a)
	var ub := CORE.unit_of(state, b)
	if ua.is_empty() or ub.is_empty():
		return 99
	var pa: Array = ua.get("pos", [0, 0])
	var pb: Array = ub.get("pos", [0, 0])
	return absi(int(pa[0]) - int(pb[0])) + absi(int(pa[1]) - int(pb[1]))


## 自检用：主角/伙伴精灵当前镜像状态（验左右走位朝向）。
func get_hero_flip() -> bool:
	return _hero_sprite != null and _hero_sprite.flip_h


func debug_pending_skill_id() -> String:
	return String(_pending_skill.get("id", ""))


func debug_skill_count() -> int:
	return _skill_list.size()


## 自检用：直接判胜，用于验「真敌人胜利自动退场」链路（不写真档）。
func debug_force_victory() -> void:
	if not _open or state.is_empty():
		return
	for raw in state.get("enemies", []):
		var e: Dictionary = raw
		e["hp"] = 0.0
		e["alive"] = false
	CORE._check_outcome(state)
	_show_result()


## 自检用：敌人精灵的「不透明内容底边中点」必须正好落在它的逻辑格心。
## 2026-12-12 蛇贴图下方留白 16px 曾让可见蛇身整体上移一格，点脚下格打不到。
func debug_alignment() -> Dictionary:
	var sp := _enemy_sprite
	var u := CORE.unit_of(state, String(state.get("dummy_id", "")))
	var p: Array = u.get("pos", ENEMY_START)
	var ob := _opaque_bounds(sp)
	var sc := sp.scale.x
	var got := sp.position + Vector2((ob.position.x + ob.size.x * 0.5) * sc,
			(ob.position.y + ob.size.y) * sc)
	var want := _center(int(p[0]), int(p[1]))
	return {
		"got": got, "want": want, "delta": got - want,
		"logical": Vector2i(int(p[0]), int(p[1])),
		"cell": _cell_at(got), "scale": sc,
	}


## 给 --battle-test 用：格心往返与越界判定，确保点击映射和瓦片同坐标系。
## 给 --battle-test 用：格心往返必须稳定回本格。直接走 _cell_at，
## 保证「自检查的」和「点格心真走的」是同一条带容差的路径，不会各算各的。
static func cell_roundtrip(cell: Vector2i) -> Vector2i:
	var wx := (float(cell.x) - float(cell.y)) * HW
	var wy := (float(cell.x) + float(cell.y)) * HH
	return _cell_at(Vector2(wx, wy))


# ---------------- 全自动开关调试口（headless 自检 / 截图用） ----------------

func debug_set_auto(on: bool) -> void:
	_set_auto(on)


## 把行动权强制交给某个我方单位，用于验「队友也能手操」。
func debug_force_active(uid: String) -> void:
	if not _open or not _is_player_uid(uid):
		return
	state["active"] = uid
	CORE.refresh_move_cells(state, uid)
	_sync_skill_menu()
	_refresh_positions()
	_refresh_hud()


func debug_auto_state() -> Dictionary:
	var skills: Array = []
	for raw in _skill_list:
		skills.append(String((raw as Dictionary).get("id", "")))
	return {
		"auto": auto_battle,
		"button": _auto_btn.text if _auto_btn != null else "",
		"active": String(state.get("active", "")),
		"controlled": _controlled_uid(),
		"can_act": _can_act(),
		"skills": skills,
		"reach": _reach.size(),
	}


func debug_apply_auto_turn() -> Dictionary:
	return apply_auto_player_turn()


## 左侧全员头像卡 + 日志 toast 自检接口（2026-12-23）。
func debug_battle_ui_state() -> Dictionary:
	var rows: Array = []
	for i in _roster.size():
		var r: Dictionary = _roster[i]
		rows.append({
			"visible": bool((r["card"] as Control).visible),
			"name": String((r["name"] as Label).text),
			"portrait_w": (r["portrait"] as TextureRect).size.x,
		})
	var hint_exists := false
	if _hud_root != null:
		for lb in _hud_root.find_children("*", "Label", true, false):
			if String((lb as Label).text).contains("点金格走位"):
				hint_exists = true
				break
	var toast_lines: Array = []
	if _toast_box != null:
		for c in _toast_box.get_children():
			toast_lines.append(String((c as Label).text))
	return {
		"roster": rows,
		"old_hint_exists": hint_exists,
		"toast_max": TOAST_MAX,
		"toast_box": {
			"left": _toast_box.offset_left if _toast_box != null else 0.0,
			"bottom": _toast_box.offset_bottom if _toast_box != null else 0.0,
			"align": int(_toast_box.alignment) if _toast_box != null else -1,
			"font_size": 12,
		},
		"toast_lines": toast_lines,
		"toast_queue": _toast_queue.duplicate(),
		"move_filtered": _is_move_log("乐绾宁 移动到 (6,11)，仍在这一手的移动范围内"),
		"ally_bar_fill": ALLY_BAR_FILL,
		"hero_bar_fill": Color("6fbf5a"),
		"selected_uid": _selected_uid,
		"info_visible": _info_panel != null and _info_panel.visible,
		"info_uid": _info_panel.call("uid") if _info_panel != null else "",
		"info": _info_panel.call("debug_texts") if _info_panel != null else {},
	}


## 模拟点击场上人物身体：返回该点命中的 uid（自检用，不依赖真实鼠标）。
func debug_field_unit_at(uid: String) -> String:
	var sp := _sprite_for(uid)
	if sp == null or not is_instance_valid(sp):
		return ""
	var rect := _sprite_hit_rect(sp)
	return _field_unit_at(rect.get_center())


## 模拟点击场上人物 / 点空地（供自检验证选中、泛黄与信息板开关）。
func debug_click_field(uid: String) -> Dictionary:
	if uid.is_empty():
		_close_unit_info()
	else:
		var hit := debug_field_unit_at(uid)
		if hit == uid:
			_select_unit(uid)
		else:
			return {"hit": hit, "ok": false}
	return {
		"hit": uid, "ok": true,
		"selected_uid": _selected_uid,
		"info_visible": _info_panel != null and _info_panel.visible,
		"glow_on": _selection_glows.has(_selected_uid)
			and is_instance_valid(_selection_glows[_selected_uid])
			and bool((_selection_glows[_selected_uid] as Sprite2D).visible),
		"info": _info_panel.call("debug_texts") if _info_panel != null else {},
	}


## 属性查看浮层自检：返回可见性 + 当前 uid + 关键标签文本（不依赖真实鼠标）。
func debug_detail_state() -> Dictionary:
	if _detail_panel == null:
		return {"exists": false}
	var lbs: Dictionary = _detail_panel.get("_labels")
	var texts := {}
	for k in lbs:
		texts[String(k)] = String((lbs[k] as Label).text)
	return {
		"exists": true,
		"visible": _detail_panel.visible,
		"uid": _detail_uid,
		"texts": texts,
		"panel_size": _detail_panel.size,
		"box_rect": _detail_panel.call("debug_box_rect"),
		"blur": _detail_panel.call("debug_blur_enabled"),
	}


## 模拟点击血条/头像/名字条处的坐标 → 命中的单位 uid。
func debug_detail_uid_at(card: String) -> String:
	var enemy_uid := String(state.get("dummy_id", ""))
	var node: Control = null
	if card == "hero_card" or card == "hero_name" or card == "ally_card" or card == "ally_name" \
			or card == "enemy_card" or card == "enemy_name":
		var key_map := {"hero_card": "card", "hero_name": "name",
			"ally_card": "card", "ally_name": "name",
			"enemy_card": "card", "enemy_name": "name"}
		var row_idx := 0
		if card.begins_with("ally"):
			row_idx = 1
		elif card.begins_with("enemy"):
			row_idx = 2
		var row: Dictionary = _roster[row_idx] if row_idx < _roster.size() else {}
		node = row.get(String(key_map[card])) as Control
	elif card == "enemy_bar" and _enemy_sprite != null:
		var r := _bar_rect(_enemy_sprite)
		# 血条判定只看 local；screen_pos 给一个绝不会命中头像卡的远点。
		return _detail_uid_at(Vector2(-999, -999), r.position + r.size * 0.5)
	if node == null:
		return ""
	var c: Vector2 = node.get_global_rect().get_center()
	return _detail_uid_at(c, c)

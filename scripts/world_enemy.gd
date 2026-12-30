class_name WorldEnemy
extends Node2D
## 世界里的活敌人：三种行为模式（2026-12-26 秘境重做扩展），三种状态：
##   mode=chase  后山原版：玩家进 AGGRO_TILES 格内逐格追击，同格触碰开战。
##   mode=guard  秘境驻守：站在路口不索敌、不移动，可绕开；贴身同格或按 F 才开战。
##   mode=patrol 秘境巡逻：沿 path 格序列往返巡逻，只在正面 vision_range 格视野内索敌，
##               背后可潜行绕过；被看见才追击，超出 lose_range 放弃并回到巡逻。
##   CHASE/CALM/HIDDEN 三态沿用：CALM 为战斗撤退后的冷静，HIDDEN 为战败跨天重生。
##
## 与静态 IsoProp 的区别：这个节点自己有格坐标 (gx,gy)，每帧由 main 调 tick()。
##
## 渲染：节点原点 = 所站格心，脚底贴原点，进 entity_layer 参与 y-sort，和玩家/物件
## 的前后关系自动正确。后山没有建筑，无需 IsoProp 那套遮挡渐隐。

signal touched(enemy_id: String)

const FRAME := 64
const SCALE := 1.2               # 单帧静态图（蛇/狼）：贴图缩到中间约 30×30，乘 1.2 约一格大小
# 2026-12-18：序列帧敌人（山贼）要和玩家/NPC 一样 76px 高，用同一个 2.0；
# 否则帧本体 38px×1.2≈46px，只有玩家 60% 高，世界上明显矮一截。
const SHEET_SCALE := 2.0
const STEP_TIME := 0.36          # 每格耗时（秒）；玩家 step_time 约 0.1~0.2，蛇略慢
const AGGRO_TILES := 3           # 索敌范围（切比雪夫格距）
const LABEL_W := 120.0
# 2026-12-17：山贼用 384×832 动作表走序列帧（像主角一样会走路/待机呼吸）。
# 只有 cfg 带 sheet 的敌人才启用；青蛇/野狼仍是单帧静态图，不受影响。
const ANIM_FRAMES := 6           # 每行 6 帧（待机呼吸用满 6 帧）
## 2026-12-19 侧面奔跑跳过站姿帧：素材第 1、4 帧是收腿直立，夹在奔跑帧里会一卡一卡。
## 只留 4 帧纯奔跑（主角素材只跳第 4 帧，山贼/武夫素材 1、4 都要跳，别混用）。
const SIDE_RUN_ORDER := [0, 2, 3, 5]
const ANIM_FPS := 9.0            # 行走播放速度（帧/秒），一格 STEP_TIME≈0.36s 走 3 帧
const ANIM_IDLE_FPS := 6.0       # 待机呼吸慢一些

## 三态（用户 12-12 拍板：撤退冷静 / 胜利隐藏跨天刷新 / 平时追击）
enum EnemyState { CHASE, CALM, HIDDEN }

var enemy_id: String = ""
var display_name: String = "青蛇"
var gx: int = 0
var gy: int = 0
var tex: Texture2D = null
var data: Dictionary = {}          # 原始 cfg（main 读取 dungeon_level 等）

# 秘境行为模式（chase=原版追击 / guard=驻守不追 / patrol=巡逻+正面视野）
var mode: String = "chase"
var vision_range: int = 3          # patrol 正面索敌格距（切比雪夫）
var lose_range: int = 5            # patrol 追击脱离距离，超出后回到巡逻
var dungeon_level: int = 0         # >0 时战斗锁在此等级（秘境定级，不随玩家等级）
var patrol_path: Array[Vector2i] = []
var _patrol_idx: int = 0
var _patrol_dir: int = 1
var _alerted: bool = false         # patrol 已发现玩家、正在追击

# 序列帧（可选）：cfg 带 sheet 时启用，否则上面 tex 单帧静态
var sheet: Texture2D = null
var walk_frames := {}          # {"down"/"left"/"up": [AtlasTexture ×6]}
var idle_frames := {}
var anim_facing := "down"      # 当前朝向：正面/侧面/背面（横移看 flip 分左右）
var anim_flip := false
var anim_t := 0.0              # 帧循环计时
var _has_anim := false

# 移动插值
var _from := Vector2i.ZERO
var _to := Vector2i.ZERO
var _t := 0.0
var _moving := false

# 状态
var _chasing := false
var _state: EnemyState = EnemyState.CHASE
var _home := Vector2i.ZERO       # 消失时的位置（跨天重生点）
var _calm_needs_leave := false   # 冷静态：必须先走远一次，回来才恢复追击

# 外部回调（main 注入）：把格坐标换算成世界坐标、判定某格能不能走
var center_fn: Callable = Callable()
var walkable_fn: Callable = Callable()

var sprite: Sprite2D
var shadow: Polygon2D
var name_label: Label


func setup(cfg: Dictionary, center: Callable, walkable: Callable) -> void:
	data = cfg.duplicate(true)
	enemy_id = String(cfg.get("enemy_id", "snake"))
	display_name = String(cfg.get("name", "青蛇"))
	gx = int(cfg.get("x", 0))
	gy = int(cfg.get("y", 0))
	_home = Vector2i(gx, gy)
	tex = load(String(cfg.get("src", "res://assets/enemy_snake.png")))
	center_fn = center
	walkable_fn = walkable
	# 行为模式：缺省 chase 保证后山 4 只活敌人行为完全不变
	mode = String(cfg.get("mode", "chase"))
	vision_range = int(cfg.get("vision_range", 3))
	lose_range = int(cfg.get("lose_range", 5))
	dungeon_level = int(cfg.get("dungeon_level", 0))
	patrol_path.clear()
	if cfg.has("path") and cfg["path"] is Array:
		for pt in cfg["path"]:
			if pt is Array and pt.size() >= 2:
				patrol_path.append(Vector2i(int(pt[0]), int(pt[1])))
			elif pt is Dictionary and pt.has("x") and pt.has("y"):
				patrol_path.append(Vector2i(int(pt["x"]), int(pt["y"])))
	if patrol_path.size() > 0:
		# 起点不在路径首格时找最近的一格作为当前巡逻点，避免一上来横穿地图
		var best_i := 0
		var best_d := 999999
		for i in patrol_path.size():
			var d: int = absi(patrol_path[i].x - gx) + absi(patrol_path[i].y - gy)
			if d < best_d:
				best_d = d
				best_i = i
		_patrol_idx = best_i

	# 序列帧分支：cfg 给了动作表路径才启用（山贼）。行号和主角表一致：
	# 行走 down=7/left=8/up=9，待机 down=10/left=11/up=12，每行 6 帧。
	var sheet_path := String(cfg.get("sheet", ""))
	if not sheet_path.is_empty():
		sheet = load(sheet_path) as Texture2D
		if sheet != null:
			_slice_anim_frames()
			_has_anim = not walk_frames.is_empty()
			if _has_anim:
				tex = idle_frames.get("down", [null])[0]   # 初始贴图用正面待机第 0 帧

	# 脚下扁椭圆影子（22% 黑），少这块会像浮在地上。用 Polygon2D 免依赖 npc.gd 内的 Shadow 类。
	# 序列帧敌人放大到 2.0 后，影子也跟着放到玩家同款 8×3.4，不然会比玩家小一圈。
	var shadow_rx := 8.0 if _has_anim else 5.0
	var shadow_ry := 3.4 if _has_anim else 2.2
	shadow = Polygon2D.new()
	shadow.name = "Shadow"
	var pts := PackedVector2Array()
	for i in 12:
		var a := TAU * float(i) / 12.0
		pts.append(Vector2(cos(a) * shadow_rx, sin(a) * shadow_ry))
	shadow.polygon = pts
	shadow.color = Color(0, 0, 0, 0.22)
	shadow.z_index = -1
	add_child(shadow)

	# 序列帧敌人（山贼）用 2.0 和玩家等高；单帧静态（蛇/狼）沿用 1.2。
	var draw_scale := SHEET_SCALE if _has_anim else SCALE
	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.centered = false
	sprite.scale = Vector2(draw_scale, draw_scale)
	# 单帧静态（蛇/狼）：贴图 64×64、脚底帧内 y≈45，让脚底贴格心。
	# 序列帧（山贼）：动作表帧里人物脚底 y≈62（同主角的 63），得用 62 才不浮空。
	var feet_y := 62.0 if _has_anim else 45.0
	sprite.position = Vector2(-FRAME * 0.5 * draw_scale, -feet_y * draw_scale)
	if tex != null:
		sprite.texture = tex
	add_child(sprite)

	name_label = _label(display_name, 10, Color("f0574a"))   # 敌人红名，和 NPC 绿名区分
	add_child(name_label)
	# 名字框底边贴头顶上方，按各自身高算（照 npc.gd 的算法），避免放大后压头发。
	# 序列帧 2.0：帧内头顶 y≈24、脚底 62 → 头顶世界 y=(-62+24)*2=-76；
	# 静态 1.2：沿用原 -52。
	if _has_anim:
		var head_y := (-62.0 + 24.0) * SHEET_SCALE
		name_label.position = Vector2(-LABEL_W * 0.5, head_y - 2.0 - _text_h(name_label))
	else:
		name_label.position = Vector2(-LABEL_W * 0.5, -52.0)

	_place_at(gx, gy)


func _label(text: String, size: int, color: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.position = Vector2(-LABEL_W * 0.5, -40.0)
	lb.custom_minimum_size = Vector2(LABEL_W, 0)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	lb.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	lb.add_theme_constant_override("outline_size", 3)
	lb.z_index = 100
	return lb


func _place_at(tx: int, ty: int) -> void:
	if center_fn.is_valid():
		position = center_fn.call(tx, ty)


## 从 384×832 动作表切出 6 帧×3 朝向的行走/待机 AtlasTexture（照搬主角的切法）。
## 侧面那一行素材本身朝左，向右走靠 sprite.flip_h 镜像。
func _slice_anim_frames() -> void:
	var walk_rows := {"down": 7, "left": 8, "up": 9}
	var idle_rows := {"down": 10, "left": 11, "up": 12}
	for dir_name in walk_rows:
		var warr: Array = []
		var iarr: Array = []
		# 侧面行走跳过站姿帧 1、4，只切 4 帧纯奔跑；正面/背面仍用满 6 帧。
		var walk_cols: Array = SIDE_RUN_ORDER if dir_name == "left" else \
				[0, 1, 2, 3, 4, 5]
		for col in walk_cols:
			var wa := AtlasTexture.new()
			wa.atlas = sheet
			wa.region = Rect2(int(col) * FRAME, int(walk_rows[dir_name]) * FRAME, FRAME, FRAME)
			warr.append(wa)
		for i in ANIM_FRAMES:
			var ia := AtlasTexture.new()
			ia.atlas = sheet
			ia.region = Rect2(i * FRAME, int(idle_rows[dir_name]) * FRAME, FRAME, FRAME)
			iarr.append(ia)
		walk_frames[dir_name] = warr
		idle_frames[dir_name] = iarr


## 根据这一步的格方向定朝向：横移→侧面(向右走镜像)，上→背面，下→正面。
func _face_from_step(d: Vector2i) -> void:
	if absi(d.x) > absi(d.y):
		anim_facing = "left"
		anim_flip = d.x > 0        # 素材朝左，向右走才镜像
	elif d.y < 0:
		anim_facing = "up"
		anim_flip = false
	else:
		anim_facing = "down"
		anim_flip = false


## 序列帧换帧：moving=true 播行走、按计时循环；否则播待机呼吸。
func _anim_tick(delta: float, moving: bool) -> void:
	if not _has_anim or sprite == null:
		return
	anim_t += delta
	var fps := ANIM_FPS if moving else ANIM_IDLE_FPS
	var pool: Dictionary = walk_frames if moving else idle_frames
	var arr: Array = pool.get(anim_facing, [])
	if arr.is_empty():
		return
	# 按当前帧组实际长度取模：侧面奔跑 4 帧、其余 6 帧，别再用写死的 ANIM_FRAMES。
	var idx := int(anim_t * fps) % arr.size()
	sprite.texture = arr[idx]
	sprite.flip_h = anim_flip


## 每帧推进：按状态分派。
## player_gx/player_gy 是玩家当前所在格（移动途中按起点格算即可）。
func tick(delta: float, player_gx: int, player_gy: int) -> void:
	match _state:
		EnemyState.HIDDEN:
			return   # 打赢后消失，等游戏内跨天由 respawn_on_new_day() 唤回
		EnemyState.CALM:
			_tick_calm(player_gx, player_gy)
		_:
			match mode:
				"guard": _tick_guard(player_gx, player_gy)
				"patrol": _tick_patrol(delta, player_gx, player_gy)
				_: _tick_chase(delta, player_gx, player_gy)
	# 序列帧：走过程中的每一步播行走帧，停下播待机呼吸（CALM 也呼吸）。
	_anim_tick(delta, _moving)


## 驻守：不索敌、不移动、不主动离开路口；只有贴身同格（或 main 里的 F 交互）才开战，
## 所以玩家可以从旁边格绕过去。
func _tick_guard(player_gx: int, player_gy: int) -> void:
	if gx == player_gx and gy == player_gy:
		touched.emit(enemy_id)


## 巡逻：沿 path 往返走，只看正面 vision_range 格；发现玩家才进入追击，
## 玩家拉开到 lose_range 之外就放弃追击、回到原巡逻路线。
func _tick_patrol(delta: float, player_gx: int, player_gy: int) -> void:
	if _moving:
		_t += delta / STEP_TIME
		if _t >= 1.0:
			_t = 0.0
			_moving = false
			gx = _to.x
			gy = _to.y
			_place_at(gx, gy)
		else:
			var a: Vector2 = center_fn.call(_from.x, _from.y)
			var b: Vector2 = center_fn.call(_to.x, _to.y)
			position = a.lerp(b, _t)
	var dist: int = maxi(absi(player_gx - gx), absi(player_gy - gy))
	if _alerted:
		if dist > lose_range:
			_alerted = false
	elif _in_vision(player_gx, player_gy):
		_alerted = true
	if not _moving:
		if _alerted and dist > 0:
			_pick_step(player_gx, player_gy)
		elif not _alerted:
			_patrol_step()
	if gx == player_gx and gy == player_gy:
		touched.emit(enemy_id)


## 正面视野：贴身 1 格必然察觉，其余要求在朝向的正面半平面内（背后/正侧可绕过）。
func _in_vision(pgx: int, pgy: int) -> bool:
	var dist: int = maxi(absi(pgx - gx), absi(pgy - gy))
	if dist > vision_range:
		return false
	if dist <= 1:
		return true
	var v := Vector2i(0, 1)
	match anim_facing:
		"up": v = Vector2i(0, -1)
		"left": v = Vector2i(1 if anim_flip else -1, 0)
	return (v.x * (pgx - gx) + v.y * (pgy - gy)) > 0


## 沿巡逻路径逐格往返；被地形挡住就折返，不原地卡死。
func _patrol_step() -> void:
	if patrol_path.size() < 2:
		return
	var next_idx := _patrol_idx + _patrol_dir
	if next_idx < 0 or next_idx >= patrol_path.size():
		_patrol_dir = -_patrol_dir
		next_idx = _patrol_idx + _patrol_dir
	var target := patrol_path[next_idx]
	if target == Vector2i(gx, gy):
		_patrol_idx = next_idx
		return
	if _pick_step(target.x, target.y):
		_patrol_idx = next_idx
	else:
		_patrol_dir = -_patrol_dir
		var back_idx := _patrol_idx + _patrol_dir
		if back_idx >= 0 and back_idx < patrol_path.size():
			_pick_step(patrol_path[back_idx].x, patrol_path[back_idx].y)


## 追击态：索敌 → 逐格靠近 → 同格触碰开战。
func _tick_chase(delta: float, player_gx: int, player_gy: int) -> void:
	var dist: int = maxi(absi(player_gx - gx), absi(player_gy - gy))
	if dist <= AGGRO_TILES:
		_chasing = true
	else:
		# 走出范围：停下（不回出生点）。当前这一步走完就停，不发起下一步。
		_chasing = false

	if _moving:
		_t += delta / STEP_TIME
		if _t >= 1.0:
			_t = 0.0
			_moving = false
			gx = _to.x
			gy = _to.y
			_place_at(gx, gy)
		else:
			var a: Vector2 = center_fn.call(_from.x, _from.y)
			var b: Vector2 = center_fn.call(_to.x, _to.y)
			position = a.lerp(b, _t)
	elif _chasing and dist > 0:
		_pick_step(player_gx, player_gy)

	# 触碰开战：与玩家同格（移动途中用当前逻辑格判定）。
	if gx == player_gx and gy == player_gy:
		touched.emit(enemy_id)


## 冷静态（玩家撤退）：原地不动、不索敌、不触碰。
## 恢复条件（用户选「走远后恢复」）：玩家先走出索敌范围一次，之后走近才恢复追击。
## 两人撤退后本来就同格，若不加「必须先走远」这一步，会同帧又触碰开战 = 退不出战斗。
func _tick_calm(player_gx: int, player_gy: int) -> void:
	var dist: int = maxi(absi(player_gx - gx), absi(player_gy - gy))
	if not _calm_needs_leave:
		if dist > AGGRO_TILES:
			_calm_needs_leave = true
		return
	if dist <= AGGRO_TILES:
		# 玩家走远后又走近：恢复行为（巡逻怪回到原巡逻路线，不直接扑上来）
		_state = EnemyState.CHASE
		_calm_needs_leave = false
		_chasing = true
		_alerted = false


## 贪心选一格：优先缩短差距大的轴，走不通再试另一轴。后山无障碍时就是直线逼近。
## 返回是否真的迈出了一步，供巡逻路径推进判定。
func _pick_step(target_x: int, target_y: int) -> bool:
	if not walkable_fn.is_valid():
		return false
	var dx: int = target_x - gx
	var dy: int = target_y - gy
	var try_x_first: bool = absi(dx) >= absi(dy)
	var axes: Array[Vector2i] = []
	if try_x_first:
		axes.append(Vector2i(signi(dx), 0))
		axes.append(Vector2i(0, signi(dy)))
	else:
		axes.append(Vector2i(0, signi(dy)))
		axes.append(Vector2i(signi(dx), 0))
	for a in axes:
		if a == Vector2i.ZERO:
			continue
		var nx := gx + a.x
		var ny := gy + a.y
		if bool(walkable_fn.call(nx, ny)):
			_from = Vector2i(gx, gy)
			_to = Vector2i(nx, ny)
			_t = 0.0
			_moving = true
			_face_from_step(a)   # 序列帧朝向跟着这一步走
			anim_t = 0.0         # 换方向从头播，避免半帧跳变
			return true
	return false


## 玩家从战斗撤退：留在场景原地，进入冷静态，不再追击/触碰；
## 玩家走远后再走近才恢复（见 _tick_calm）。
func calm() -> void:
	if _state == EnemyState.HIDDEN:
		return
	_state = EnemyState.CALM
	_calm_needs_leave = false
	_moving = false
	_chasing = false
	_alerted = false


## 被击败：原地消失，等游戏内跨天（main 调 respawn_on_new_day）才重生。
func defeat() -> void:
	if _state == EnemyState.HIDDEN:
		return
	_state = EnemyState.HIDDEN
	_home = Vector2i(gx, gy)
	_moving = false
	_chasing = false
	_calm_needs_leave = false
	visible = false


## 游戏内跨天：把隐藏的敌人唤回消失时的位置。追击/冷静中的不受影响。
func respawn_on_new_day() -> void:
	if _state != EnemyState.HIDDEN:
		return
	_state = EnemyState.CHASE
	gx = _home.x
	gy = _home.y
	_place_at(gx, gy)
	_moving = false
	_chasing = false
	_calm_needs_leave = false
	_alerted = false
	_patrol_idx = 0
	_patrol_dir = 1
	visible = true


func is_defeated() -> bool:
	return _state == EnemyState.HIDDEN


func is_calm() -> bool:
	return _state == EnemyState.CALM


func state_name() -> String:
	match _state:
		EnemyState.CALM: return "calm"
		EnemyState.HIDDEN: return "hidden"
		_: return "chase"


func grid_pos() -> Vector2i:
	return Vector2i(gx, gy)


func _text_h(lb: Label) -> float:
	var font: Font = lb.get_theme_font("font")
	var fsize: int = lb.get_theme_font_size("font_size")
	if font == null:
		return float(fsize)
	return font.get_ascent(fsize) + font.get_descent(fsize)


func is_chasing() -> bool:
	return _chasing


## 序列帧自检接口（2026-12-17）
func has_anim() -> bool:
	return _has_anim


func anim_state() -> Dictionary:
	return {"facing": anim_facing, "flip": anim_flip, "has_anim": _has_anim,
		"walk": walk_frames.size(), "idle": idle_frames.size()}


## 统一交互接口（与 IsoProp / Npc / PickupItem 对齐）：驻守敌人可靠近按 F 开战。
func set_glow(v: float) -> void:
	if name_label != null:
		name_label.add_theme_color_override("font_color",
			Color("ffd97a") if v > 0.5 else Color("f0574a"))


func set_prompt(_v: bool) -> void:
	pass


func behavior() -> String:
	return mode


func is_alerted() -> bool:
	return _alerted


func patrol_index() -> int:
	return _patrol_idx

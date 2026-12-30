class_name Npc
extends Node2D
## 镇上的 NPC：可对话；配置了动作的 NPC 还会待机呼吸 + 附近巡逻。
##
## 素材与主角同规格（武侠修仙免费包：384×832、6 列 × 13 行、单帧 64×64）。
## 默认仍是站桩：cfg 不带 anim 时只用第 0 帧当站姿——这包动作表只有行走循环，
## 硬播走循环会让站着的人一直原地踏步，反而穿帮。
## 2026-12-19 起：cfg 带 anim 的 NPC（先只王婶）切出三套动作帧：
##   - 待机 idle：正面用行3前5帧呼吸；侧面/背面用对应行第0帧静止（不穿帮）。
##     2026-12-19 用户定：不再一直循环——按 idle_fps 播完一轮后定住帧0，
##     随机等 idle_gap_min~idle_gap_max 秒（默认 4~8 秒，每实例错开）才播下一轮。
##   - 行走 walk：down=行10 / left=行11 / up=行12（按 cfg 指定）
##   - 对话 talk：行6 前3帧（正面站→侧身招手→抬手），每说一句话播一遍、播完停回站姿
## 王婶的侧面行走（行11）素材脸朝左，与主角一致：向左走直接播、向右走才镜像。
## 2026-12-19 修：上一版误判成"脸朝右"设 side_right=true，实际左右倒退，改回 false。
##
## 约定与主角完全一致：节点原点 = 所站格的中心，精灵脚底线落在原点上，
## 所以直接进 entity_layer 参与 y-sort，和房子/树的遮挡关系自动正确。

const FRAME := 64
const IDLE_GAP_MIN := 4.0            # 一轮待机播完后，至少安静几秒（2026-12-19 用户定）
const IDLE_GAP_MAX := 8.0            # 最多安静几秒；随机值让各 NPC 动作错落
const ROWS := {"down": 7, "left": 8, "up": 9}   # 0 基行号（站桩默认）：正面 / 侧面（朝左）/ 背面
const SCALE := 2.0
const FEET_Y := 63.0                            # 帧内脚底线下沿

## 名字颜色按"身份"分三档（参考用户给的样图）：
##   路人 = 白，普通 NPC = 绿，敌人 = 红；不认识的 kind 一律按普通 NPC 绿。
const KIND_COLORS := {
	"passerby": Color("f4f4ee"),
	"npc": Color("8ce06a"),
	"enemy": Color("f0574a"),
}
const NAME_GAP := 2.0        # 名字底边与头顶之间留的像素（字框底边，实际字底还要再低几像素）
const PROMPT_GAP := 2.0      # "按 F 交谈" 与名字之间的间距
const LABEL_W := 160.0       # 标签按固定宽度居中，长名字（4 个字以上）也不会被裁

var data: Dictionary = {}      # {id, name, sheet, x, y, facing, prompt}
var sprite: Sprite2D
var shadow: Node2D
var name_label: Label
var prompt_label: Label
var quest_mark: Label       # 头顶感叹号：有可接/可交付任务时显示（用户 2026-12-11 定）
var frames := {}
var facing := "down"
var flip := false
var _has_quest := false     # 是否有任务标记要显示（由 main 算好后 set_quest_mark 注入）
var _prompt_on := false     # 当前是否在显示"按 F 交谈"（与感叹号互斥）

# ---- 动作帧（cfg.anim 配置时启用；无配置则纯站桩） ----
var has_anim := false
var walk_frames := {}          # {down/left/up: [AtlasTexture]}
var idle_frames := {}
var talk_frames: Array = []    # 对话帧（正面），方向无关
var side_right := false        # 侧面素材是否朝右：朝右则向左走镜像（王婶 true），朝左则向右走镜像（主角 false）
var idle_fps := 3.0
var idle_gap_min := IDLE_GAP_MIN
var idle_gap_max := IDLE_GAP_MAX
var walk_fps := 9.0
var talk_fps := 3.0
var anim_t := 0.0
var _talking := false          # 对话中：停巡逻、每说一句播一遍对话动作
var _talk_playing := false     # 本句对话动作是否还在播（播完停住，不循环）
var _idle_playing := false     # 本轮待机是否正在播；播完定住并倒计时下一次
var _idle_wait := 0.0          # 距离下一轮待机的剩余安静秒数

# ---- 巡逻（enable_patrol 注入后启用） ----
var has_patrol := false
var home_cell := Vector2i.ZERO
var patrol_radius := 3
var patrol_min_steps := 1
var patrol_max_steps := 2
var patrol_min_pause := 2.0
var patrol_max_pause := 4.0
var patrol_step_time := 0.34
var center_fn: Callable = Callable()       # (tx,ty)->Vector2 格心坐标
var walkable_fn: Callable = Callable()     # (tx,ty)->bool 该格能否走
var cell_changed_fn: Callable = Callable() # ()->void 走完一格后通知 main 重算占格
var _patrol_from := Vector2i.ZERO
var _patrol_to := Vector2i.ZERO
var _patrol_t := 0.0
var _patrol_moving := false
var _pause_left := 0.0
var _steps_left := 0
var _last_cell := Vector2i(-999, -999)


func setup(cfg: Dictionary) -> void:
	data = cfg
	var sheet: Texture2D = load(String(cfg.get("sheet", "")))
	if sheet == null:
		push_error("NPC 动作表读不到：" + String(cfg.get("sheet", "")))
		return
	for dir_name in ROWS:
		var at := AtlasTexture.new()
		at.atlas = sheet
		at.region = Rect2(0, int(ROWS[dir_name]) * FRAME, FRAME, FRAME)
		frames[dir_name] = at
	# 动作帧：cfg 带 anim 才切，其他 NPC 保持原站桩
	if cfg.has("anim") and cfg["anim"] is Dictionary:
		_setup_anim(sheet, cfg["anim"])
	# 巡逻参数：cfg 带 patrol 只读取参数，是否启用由 main 调 enable_patrol 决定
	if cfg.has("patrol") and cfg["patrol"] is Dictionary:
		var p: Dictionary = cfg["patrol"]
		patrol_radius = int(p.get("radius", patrol_radius))
		patrol_min_steps = int(p.get("min_steps", patrol_min_steps))
		patrol_max_steps = int(p.get("max_steps", patrol_max_steps))
		patrol_min_pause = float(p.get("min_pause", patrol_min_pause))
		patrol_max_pause = float(p.get("max_pause", patrol_max_pause))
		patrol_step_time = float(p.get("step_time", patrol_step_time))

	sprite = Sprite2D.new()
	sprite.name = "Sprite"
	sprite.centered = false
	sprite.scale = Vector2(SCALE, SCALE)
	# 锚点与主角同一套：帧内脚底 (32,63) 落到节点原点（= 格心）
	sprite.position = Vector2(-FRAME * 0.5 * SCALE, -FEET_Y * SCALE)
	add_child(sprite)

	shadow = Shadow.new()
	shadow.z_index = -1
	add_child(shadow)

	facing = String(cfg.get("facing", "down"))
	_apply_frame()
	_build_labels(String(cfg.get("name", "")), String(cfg.get("prompt", "按 F 交谈")),
		_measure_head_top(sheet), String(cfg.get("kind", "npc")))


## 从 cfg.anim 切三套动作帧。行号/帧数/帧率全部可配，便于以后推给别的 NPC。
func _setup_anim(sheet: Texture2D, cfg: Dictionary) -> void:
	has_anim = true
	side_right = bool(cfg.get("side_right", false))
	idle_fps = float(cfg.get("idle_fps", idle_fps))
	idle_gap_min = float(cfg.get("idle_gap_min", idle_gap_min))
	idle_gap_max = maxf(idle_gap_min, float(cfg.get("idle_gap_max", idle_gap_max)))
	walk_fps = float(cfg.get("walk_fps", walk_fps))
	talk_fps = float(cfg.get("talk_fps", talk_fps))
	_idle_wait = randf_range(idle_gap_min, idle_gap_max)   # 各实例随机错开，别整条街同时呼吸
	var idle_row: Dictionary = cfg.get("idle", {"down": 3, "left": 11, "up": 12})
	var idle_cnt: Dictionary = cfg.get("idle_count", {"down": 5, "left": 1, "up": 1})
	var walk_row: Dictionary = cfg.get("walk", {"down": 10, "left": 11, "up": 12})
	var walk_cnt: Dictionary = cfg.get("walk_count", {"down": 6, "left": 6, "up": 6})
	for d in ["down", "left", "up"]:
		var ia: Array = []
		var ir := int(idle_row.get(d, 3))
		var ic := maxi(1, int(idle_cnt.get(d, 1)))
		for i in ic:
			ia.append(_at(sheet, i, ir))
		idle_frames[d] = ia
		var wa: Array = []
		var wr := int(walk_row.get(d, 10))
		var wc := maxi(1, int(walk_cnt.get(d, 6)))
		for i in wc:
			wa.append(_at(sheet, i, wr))
		walk_frames[d] = wa
	talk_frames = []
	var trow := int(cfg.get("talk", 6))
	var tcnt := maxi(1, int(cfg.get("talk_count", 3)))
	for i in tcnt:
		talk_frames.append(_at(sheet, i, trow))


func _at(sheet: Texture2D, col: int, row: int) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = sheet
	at.region = Rect2(col * FRAME, row * FRAME, FRAME, FRAME)
	return at


## 注入巡逻能力（main 调用）。home 记为当前站位；先随机停一小会再开始走。
func enable_patrol(center: Callable, walkable: Callable, on_cell_changed: Callable) -> void:
	has_patrol = true
	center_fn = center
	walkable_fn = walkable
	cell_changed_fn = on_cell_changed
	home_cell = cell()
	_last_cell = home_cell
	_pause_left = randf_range(patrol_min_pause, patrol_max_pause)


## 对话开始/结束：停巡逻、面向玩家；结束恢复待机与巡逻。
## 动作不在开屏时播，而是由 main 每显示一句台词调一次 play_talk_line()。
func set_talking(v: bool, target: Vector2i = Vector2i(-999, -999)) -> void:
	if not has_anim:
		return
	_talking = v
	anim_t = 0.0
	_talk_playing = false
	_reset_idle_gap()     # 对话打断/结束后都不立刻续播待机，先安静一会
	if v:
		_patrol_moving = false
		_place_at(cell().x, cell().y)   # 停在两格之间时吸回逻辑格心，别悬空站立
		if target.x != -999:
			face_toward(target)
	else:
		_pause_left = randf_range(patrol_min_pause, patrol_max_pause)
	_apply_frame()


func is_talking() -> bool:
	return _talking


## 每说一句话调一次：从头播一遍对话动作（正面站→招手→抬手），播完停住不循环。
func play_talk_line() -> void:
	if not has_anim or not _talking or talk_frames.is_empty():
		return
	anim_t = 0.0
	_talk_playing = true
	sprite.texture = talk_frames[0]
	sprite.flip_h = flip


## 每帧推进（main 在 _process 里对 has_anim 的 NPC 调用）。
func tick(delta: float) -> void:
	if not has_anim or sprite == null:
		return
	if _talking:
		# 每句话只播一遍：播完停回站姿（帧0），不再循环
		if _talk_playing:
			anim_t += delta
			var idx := int(anim_t * talk_fps)
			if idx >= talk_frames.size():
				_talk_playing = false
				sprite.texture = talk_frames[0]
			else:
				sprite.texture = talk_frames[idx]
			sprite.flip_h = flip
		return
	if has_patrol:
		_patrol_tick(delta)
	if _patrol_moving:
		_anim_tick(delta, walk_frames.get(facing, []), walk_fps)
	else:
		_idle_tick(delta)


func _anim_tick(delta: float, arr: Array, fps: float) -> void:
	if arr.is_empty():
		return
	anim_t += delta
	var idx := int(anim_t * fps) % arr.size()
	sprite.texture = arr[idx]
	sprite.flip_h = flip


## 播完一轮待机后定回帧0，安静 4~8 秒再播下一轮（不再一直循环）。
## 侧面/背面素材只有1帧，没有可播动作，直接保持静止且不消耗等待计时。
func _idle_tick(delta: float) -> void:
	var arr: Array = idle_frames.get(facing, [])
	if arr.is_empty():
		return
	if arr.size() <= 1:
		sprite.texture = arr[0]
		sprite.flip_h = flip
		return
	if _idle_playing:
		anim_t += delta
		var idx := int(anim_t * idle_fps)
		if idx >= arr.size():
			_reset_idle_gap()
			sprite.texture = arr[0]
		else:
			sprite.texture = arr[idx]
		sprite.flip_h = flip
	else:
		_idle_wait -= delta
		if _idle_wait <= 0.0:
			_idle_playing = true
			anim_t = 0.0
			sprite.texture = arr[0]
			sprite.flip_h = flip


func _reset_idle_gap() -> void:
	_idle_playing = false
	_idle_wait = randf_range(idle_gap_min, idle_gap_max)


func _patrol_tick(delta: float) -> void:
	if _patrol_moving:
		_patrol_t += delta / patrol_step_time
		if _patrol_t >= 1.0:
			_patrol_t = 0.0
			_patrol_moving = false
			data["x"] = _patrol_to.x
			data["y"] = _patrol_to.y
			_last_cell = _patrol_to
			_place_at(_patrol_to.x, _patrol_to.y)
			_steps_left -= 1
			if cell_changed_fn.is_valid():
				cell_changed_fn.call()
			if _steps_left <= 0:
				_pause_left = randf_range(patrol_min_pause, patrol_max_pause)
				_reset_idle_gap()   # 停下后先安静一会，再决定播不播一轮待机
		else:
			if center_fn.is_valid():
				var a: Vector2 = center_fn.call(_patrol_from.x, _patrol_from.y)
				var b: Vector2 = center_fn.call(_patrol_to.x, _patrol_to.y)
				position = a.lerp(b, _patrol_t)
	else:
		_pause_left -= delta
		if _pause_left <= 0.0:
			_try_patrol_step()


## 选下一格：四向随机，限制在 home 的曼哈顿半径内，且不走碰撞/玩家格。
func _try_patrol_step() -> void:
	if _steps_left <= 0:
		_steps_left = randi_range(patrol_min_steps, patrol_max_steps)
	if not walkable_fn.is_valid():
		return
	var here: Vector2i = cell()
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	dirs.shuffle()
	# 先避开刚走过来的那格，避免两点来回横跳；都不行再放开这一条
	for pass_no in 2:
		for d in dirs:
			var nx: int = here.x + d.x
			var ny: int = here.y + d.y
			if absi(nx - home_cell.x) + absi(ny - home_cell.y) > patrol_radius:
				continue
			if pass_no == 0 and Vector2i(nx, ny) == _last_cell:
				continue
			if not bool(walkable_fn.call(nx, ny)):
				continue
			_patrol_from = here
			_patrol_to = Vector2i(nx, ny)
			_patrol_t = 0.0
			_patrol_moving = true
			_face_from_delta(d)
			anim_t = 0.0
			return
	# 四周都走不通：稍后再试，别每帧空转
	_pause_left = 0.5


func _place_at(tx: int, ty: int) -> void:
	if center_fn.is_valid():
		position = center_fn.call(tx, ty)


## 量"头"在哪：帧是 64×64，但小人只有 ~38px 高、脚底贴着 y=63，
## 头顶上方留了 20 多 px 空白。标签若按整帧高度摆，会飘在人头上一大截。
##
## 取**三个朝向里最高的那个头顶**，不是当前朝向：对话时会转头，若按正面量，
## 换成朝左/朝上那帧头顶更高，名字就会压到发髻上（王婶的发髻就是这么被压的）。
func _measure_head_top(sheet: Texture2D) -> float:
	var img: Image = sheet.get_image()
	if img == null or img.is_empty():
		return FRAME * 0.25          # 量不到就按"上面留 1/4 帧"估
	var best := float(FRAME)
	for dir_name in ROWS:
		var row := int(ROWS[dir_name])
		for y in FRAME:
			var hit := false
			for x in FRAME:
				if img.get_pixel(x, row * FRAME + y).a > 0.3:
					best = minf(best, float(y))
					hit = true
					break
			if hit:
				break
	return best if best < FRAME else FRAME * 0.25


func _apply_frame() -> void:
	if sprite == null:
		return
	if has_anim:
		var pool: Array = talk_frames if _talking else idle_frames.get(facing, [])
		if not pool.is_empty():
			sprite.texture = pool[0]
		sprite.flip_h = flip
		return
	var tex: Texture2D = frames.get(facing, null)
	if tex == null:
		return
	sprite.texture = tex
	sprite.flip_h = flip


func cell() -> Vector2i:
	return Vector2i(int(data.get("x", 0)), int(data.get("y", 0)))


## 转头看向某格（对话时叫一声，站桩也会有人味）
func face_toward(target: Vector2i) -> void:
	_face_from_delta(target - cell())


## 从格方向定朝向：横移→侧面、上→背面、下→正面。
## 镜像按素材朝向：side_right（王婶行11脸朝右）向左走才翻；否则向右走才翻（主角）。
func _face_from_delta(d: Vector2i) -> void:
	if absi(d.x) > absi(d.y):
		facing = "left"
		flip = (d.x < 0) if side_right else (d.x > 0)
	elif d.y < 0:
		facing = "up"
		flip = false
	else:
		facing = "down"
		flip = false
	_reset_idle_gap()   # 转向后重新计时，避免沿用旧朝向的待机节奏
	_apply_frame()


# ---- 与 IsoProp 对齐的接口（main 的交互/标签逻辑是同一个循环，鸭子类型） ----
func set_prompt(v: bool) -> void:
	_prompt_on = v
	if prompt_label != null:
		prompt_label.visible = v
	# "按 F 交谈"与任务感叹号互斥：靠近时显示提示、藏起感叹号；走开后恢复。
	_apply_quest_mark()


## 任务感叹号：main 在任务状态变更时按"有可接/可交付任务"算好后调这里。
func set_quest_mark(v: bool) -> void:
	_has_quest = v
	_apply_quest_mark()


func _apply_quest_mark() -> void:
	if quest_mark != null:
		quest_mark.visible = _has_quest and not _prompt_on


func set_name_visible(_v: bool) -> void:
	pass                        # NPC 名字常显，不随距离隐藏


func set_glow(_v: float) -> void:
	pass                        # NPC 不做泛光（泛光材质是可拾取物用的）


## 自检/调试：导出当前动作与巡逻状态。
func anim_state() -> Dictionary:
	return {
		"has_anim": has_anim, "has_patrol": has_patrol, "side_right": side_right,
		"facing": facing, "flip": flip, "talking": _talking, "talk_playing": _talk_playing,
		"idle_playing": _idle_playing, "idle_wait": _idle_wait,
		"moving": _patrol_moving,
		"cell": [int(data.get("x", 0)), int(data.get("y", 0))],
		"home": [home_cell.x, home_cell.y],
		"walk_n": walk_frames.get(facing, []).size(),
		"idle_n": idle_frames.get(facing, []).size(),
		"talk_n": talk_frames.size(),
	}


## 名字摆在头顶上方、整块让开人物；"按 F 交谈"再叠在名字上方。
## 摆法：标签底边贴着头顶上方 NAME_GAP 像素（`VERTICAL_ALIGNMENT_BOTTOM` + 底边定位），
## 这样换字号、换动作表都不会压到人，也不会像"垂直居中"那样凭空多出半行空白。
func _build_labels(nm: String, prompt: String, head_top: float, kind: String) -> void:
	# ⚠️ head_top 是**帧内像素坐标**（0 在帧顶），必须先换算到节点坐标：
	#    帧内 y → 节点 y = -FEET_Y*SCALE + y*SCALE
	#    之前少加这一项，算出来的"头顶"比真实头顶低 26*2=52px，名字就压在发髻上，
	#    靠一个 -22 的魔法数硬顶也顶不准。
	var head_y := (-FEET_Y + head_top) * SCALE
	name_label = _label(nm, 10, KIND_COLORS.get(kind, KIND_COLORS["npc"]))
	add_child(name_label)
	var nh := _text_h(name_label)
	name_label.position = Vector2(-LABEL_W * 0.5, head_y - NAME_GAP - nh)

	prompt_label = _label(prompt, 8, Color("ffe9b0"))   # 用暖黄，跟白色的"路人名"区分开
	add_child(prompt_label)
	var ph := _text_h(prompt_label)
	prompt_label.position = Vector2(-LABEL_W * 0.5, name_label.position.y - PROMPT_GAP - ph)
	prompt_label.visible = false

	# 任务感叹号：和"按 F 交谈"同在名字上方那层，两者互斥（set_prompt 里联动）。
	# 暖黄大字 + 现有黑描边，醒目又不需要新素材；比 prompt 再高一点，避免字框重叠。
	quest_mark = _label("！", 16, Color("ffd24a"))
	quest_mark.name = "QuestMark"
	add_child(quest_mark)
	var qh := _text_h(quest_mark)
	quest_mark.position = Vector2(-LABEL_W * 0.5, name_label.position.y - PROMPT_GAP - qh - 2.0)
	quest_mark.visible = false


func _label(text: String, fsize: int, col: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.position = Vector2(-LABEL_W * 0.5, 0.0)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	lb.add_theme_font_size_override("font_size", fsize)
	lb.add_theme_color_override("font_color", col)
	lb.add_theme_color_override("font_outline_color", Color(0.07, 0.08, 0.05, 0.9))
	lb.add_theme_constant_override("outline_size", 3)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lb.size = Vector2(LABEL_W, fsize + 6.0)
	return lb


## 文字实际占多高：别用 Label.size / get_minimum_size()。
## Label 的最小高度会被主题行距和默认字号残留撑到 23，而字只有 14 高，
## 一旦拿 rect 高度定位，位置就跟着"看不见的留白"漂 —— 名字离头顶忽高忽低就是这么来的。
## 直接问字体本身要 ascent+descent，才是真正墨迹占的高度。
func _text_h(lb: Label) -> float:
	var font: Font = lb.get_theme_font("font")
	var fsize: int = lb.get_theme_font_size("font_size")
	if font == null:
		return float(fsize)
	return font.get_ascent(fsize) + font.get_descent(fsize)


## 脚下影子：和主角同一形状（8×3.4 的扁椭圆、22% 黑），少这一块人会像浮在地上
class Shadow extends Node2D:
	func _draw() -> void:
		var pts := PackedVector2Array()
		for i in 12:
			var a := TAU * float(i) / 12.0
			pts.append(Vector2(cos(a) * 8.0, sin(a) * 3.4))
		draw_colored_polygon(pts, Color(0, 0, 0, 0.22))

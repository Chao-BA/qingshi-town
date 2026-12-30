extends Node2D
## 河床水体 v1 · 演示验收场景
## 坐标与合成顺序严格对齐交接包 reference_impl/generate_riverbed_master.py::render_scene
## 与 render_full_water_preview.py：深底 → 19×15 草格 → 双网格 16 格干河床 → 32 帧 RGBA 水层。
## 不动青石镇/后山任何现有地图；水层由 tools/riverbed_handoff/bake_rgba_frames.py 预烘。

const NI := 19
const NJ := 15
const MARGIN := 24.0
const OX := 32.0 * (NJ - 1) + MARGIN      # 472
const OY := MARGIN                        # 24
const CW := 32.0 * (NI + NJ) + MARGIN * 2 # 1136
const CH := 16.0 * (NI + NJ) + MARGIN * 2 # 592
const FRAME_STEP := 0.12                  # 32 帧 × 120ms = 3.84s 无缝循环

var _atlas: Texture2D
var _grass: Texture2D
var _project_grass: Texture2D
var _frames: Array[Texture2D] = []
var _bed: Array[String] = []
var _idx := 0
var _acc := 0.0
var _fixed_frame := -1
var _project_grass_mode := false
var _cam: Camera2D


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a == "--project-grass":
			_project_grass_mode = true
		elif a.begins_with("--riverbed-frame="):
			_fixed_frame = int(a.substr("--riverbed-frame=".length()))
	_atlas = load("res://assets/riverbed/riverbed_master_256x128.png")
	_grass = load("res://assets/riverbed/grass7-export.png")
	_project_grass = load("res://assets/tiles_grass_new.png")
	for i in 32:
		_frames.append(load("res://assets/riverbed/water_frame_%02d.png" % i) as Texture2D)
	var f := FileAccess.open("res://assets/riverbed/riverbed_demo_bed.txt", FileAccess.READ)
	if f != null:
		for line in f.get_as_text().strip_edges().split("\n"):
			_bed.append(String(line))
		f.close()

	_cam = Camera2D.new()
	_cam.enabled = true
	add_child(_cam)
	if args.has("--riverbed-native"):
		# 1× 原生像素对齐视口左上角，便于与 golden_frames 逐像素比对
		_cam.zoom = Vector2.ONE
		_cam.position = Vector2(320.0, 200.0)
	else:
		_cam.zoom = Vector2(0.55, 0.55)
		_cam.position = Vector2(CW * 0.5, CH * 0.5)
	if _fixed_frame >= 0:
		_idx = _fixed_frame % _frames.size()
	queue_redraw()

	if args.has("--shot") or args.has("--shot=riverbed"):
		await get_tree().create_timer(0.35).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute("res://render")
		var fname := "校验_河床水体演示.png"
		for a in args:
			if a.begins_with("--shot-name="):
				fname = a.substr("--shot-name=".length())
		var err := img.save_png("res://render/" + fname)
		print("CAPTURE err=", err, " path=res://render/", fname,
			" size=", img.get_width(), "x", img.get_height(), " frame=", _idx)
		get_tree().quit()


func _process(delta: float) -> void:
	if _fixed_frame >= 0 or _frames.is_empty():
		return
	_acc += delta
	while _acc >= FRAME_STEP:
		_acc -= FRAME_STEP
		_idx = (_idx + 1) % _frames.size()
		queue_redraw()


func _bed_cell(a: int, b: int) -> bool:
	var ii: int = int((a + b) / 2)
	var jj: int = int((b - a) / 2)
	if ii < 0 or ii >= NI or jj < 0 or jj >= NJ:
		return false
	return _bed[ii][jj] == "1"


func _draw() -> void:
	# 1. 深灰绿底（与参考 render_scene 同色）
	draw_rect(Rect2(0, 0, CW, CH), Color(35.0 / 255.0, 40.0 / 255.0, 38.0 / 255.0))

	# 2. 19×15 草格：i 行 j 列 → (32*(i-j)+OX, 16*(i+j)+OY)
	for i in NI:
		for j in NJ:
			var x := 32.0 * float(i - j) + OX
			var y := 16.0 * float(i + j) + OY
			if _project_grass_mode:
				draw_texture_rect_region(_project_grass, Rect2(x, y, 64, 32), Rect2(0, 0, 64, 32))
			else:
				draw_texture(_grass, Vector2(x, y))

	# 3. 双网格干河床覆盖点 (p+q)%2==1，掩码 T=1,R=2,B=4,L=8
	for p in range(-NJ - 1, NI + 2):
		for q in range(-1, NI + NJ + 2):
			if (p + q) % 2 == 0:
				continue
			var mask := 0
			if _bed_cell(p, q - 1):
				mask |= 1   # T
			if _bed_cell(p + 1, q):
				mask |= 2   # R
			if _bed_cell(p, q + 1):
				mask |= 4   # B
			if _bed_cell(p - 1, q):
				mask |= 8   # L
			if mask == 0:
				continue
			var x0 := 32.0 * float(p) + OX
			var y0 := 16.0 * float(q) + OY
			var src := Rect2(float(mask % 4) * 64.0, float(mask / 4) * 32.0, 64.0, 32.0)
			draw_texture_rect_region(_atlas, Rect2(x0, y0, 64, 32), src)

	# 4. 32 帧 RGBA 水体/反光/泡沫覆盖层
	if not _frames.is_empty():
		draw_texture(_frames[_idx], Vector2.ZERO)

extends Control

## 武学角标：像贴纸一样**压住图标右上角/右下角**，层级在图标之上（z_index=10）。
## 内功/外功=彩色竖条贴纸写竖排全名，主内功=红色竖条写「主内」；右下角重数为白字黑描边。
## 2026-12-20：角标允许略超出槽位上沿，滚动容器已关掉裁切，不再被切掉。
## 2026-12-20 再调：竖条**竖中线对齐槽位右边线**（BADGE_X+宽/2=40），半压半出不脱离方框。
class MartialBadge extends Control:
	const BADGE_W := 13.0
	const BADGE_X := 33.5          # 中线 = 33.5 + 13/2 = 40 = 槽位右边线
	const SLOT_EDGE := 40.0
	## 2026-12-20：等级文字也按竖中线对齐槽位右边线，字体调小 12→9。
	const LEVEL_W := 14.0
	const LEVEL_FONT := 9
	var _font_res: Font
	var _kind: String = ""
	var _level: String = ""

	func configure(f: Font, kind: String, level: String) -> void:
		if f != null:
			_font_res = f
		_kind = kind
		_level = level
		queue_redraw()

	func marks() -> Dictionary:
		return {"kind": _kind, "level": _level, "style": "sticker", "shape": "vbar",
			"vertical": true, "overflow": true, "z_index": z_index, "corner": true,
			"badge_center_x": BADGE_X + BADGE_W * 0.5, "slot_edge_x": SLOT_EDGE,
			"level_center_x": SLOT_EDGE, "level_font": LEVEL_FONT,
			"level_edge_x": SLOT_EDGE}

	func _draw() -> void:
		if _kind.is_empty() and _level.is_empty():
			return
		var f: Font = _font_res
		if f == null:
			f = ThemeDB.fallback_font
		if not _kind.is_empty():
			# 竖条贴纸压住右上角并略超出槽位上沿（y=-6），滚动容器已关裁切。
			var bc := Color("9e3030") if _kind == "主内功" else (
				Color("6b4423") if _kind == "外功" else Color("2f5d4f"))
			draw_rect(Rect2(BADGE_X, -6, BADGE_W, 22), bc)
			if _kind == "主内功":
				draw_string(f, Vector2(BADGE_X, 2), "主", HORIZONTAL_ALIGNMENT_CENTER, 13, 9, Color("fff3da"))
				draw_string(f, Vector2(BADGE_X, 12), "内", HORIZONTAL_ALIGNMENT_CENTER, 13, 9, Color("fff3da"))
			else:
				# 「内功」/「外功」竖排两字，不再用菱形框
				draw_string(f, Vector2(BADGE_X, 2), _kind.substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER,
					13, 9, Color("f5e5bb"))
				draw_string(f, Vector2(BADGE_X, 12), _kind.substr(1, 1), HORIZONTAL_ALIGNMENT_CENTER,
					13, 9, Color("f5e5bb"))
		if not _level.is_empty():
			# 右下重数：竖中线对齐槽位右边线（同右上分类），白字黑描边。
			# 用 CENTER 对齐绘制在 [x, x+LEVEL_W]，令 x+LEVEL_W/2 = SLOT_EDGE。
			var lv_x := SLOT_EDGE - LEVEL_W * 0.5
			var p := Vector2(lv_x, 40)
			for dx in [-1.0, 0.0, 1.0]:
				for dy in [-1.0, 0.0, 1.0]:
					if dx == 0.0 and dy == 0.0:
						continue
					draw_string(f, p + Vector2(dx, dy), _level, HORIZONTAL_ALIGNMENT_CENTER,
						LEVEL_W, LEVEL_FONT, Color(0.05, 0.04, 0.03, 0.92))
			draw_string(f, p, _level, HORIZONTAL_ALIGNMENT_CENTER,
				LEVEL_W, LEVEL_FONT, Color("fff6df"))


## 战斗属性查看浮层（2026-12-20 三 Tab 重构，640×400 视口，BOX 600×364）。
##
## 顶部三标签点击切换：Tab1 总览（头像/六维/天赋/核心14属性/武学栏）、
## Tab2 装备（14 部位 4列×4行网格 + hover 详情）、Tab3 详细属性（22 行 2 列）。
## 纯查看，不改战斗状态；打开时由 battle_field 吞掉战斗输入，关掉再继续。

const DERIVED := preload("res://scripts/derived_stats.gd")
const RATING := preload("res://scripts/power_rating.gd")
const ITEM_STATS := preload("res://scripts/item_stats.gd")
const ITEM_DB := preload("res://scripts/item_db.gd")
const TALENT_DB := preload("res://scripts/talent_db.gd")
const QUALITY_DB := preload("res://scripts/quality_db.gd")
const MARTIAL := preload("res://scripts/martial.gd")
const ENEMY_DB := preload("res://scripts/enemy_db.gd")
const EQUIPMENT := preload("res://scripts/equipment.gd")
const MASTERY := preload("res://scripts/weapon_mastery.gd")

signal closed

const BOX := Rect2(20.0, 18.0, 600.0, 364.0)
const FONT_PATH := "res://assets/fonts/LXGWWenKai-Regular.ttf"
## 背景模糊取样步幅（2026-12-19 加大）：5×5 高斯核 + 2.8px。
const BLUR_STEP := 2.8

## 装备 14 部位（equipment.gd SLOT_IDS：左7+右7），4列×4行留 2 空位。
const EQUIP_SLOTS: Array = [
	"head", "necklace", "inner", "outer", "waist", "pants", "shoes",
	"weapon", "offhand", "gloves", "acc1", "acc2", "bag", "relic",
]
const TALENT_SLOTS := 10
const MARTIAL_SLOTS := 10
## 布局锚点：人物框与右侧文字块等高，六维雷达中心（总览页坐标）。
const PORTRAIT_RECT := Rect2(12.0, 4.0, 48.0, 48.0)
## 2026-12-20 再下移 6px：雷达中心 y172→178；「六维」标题同步 y56→62。
const RADAR_CENTER := Vector2(104.0, 178.0)
const SIX_TITLE_Y := 62.0
## 力量/悟性相对雷达对称拉开：力量 -10，悟性 +10，两边与雷达边缘留同样间距。
const SIX_LABEL_TOP_DY := -10.0
const SIX_LABEL_BOTTOM_DY := 10.0
const TALENT_COLS := 2
const TALENT_TAG_SIZE := Vector2(88.0, 22.0)
## 天赋：标题 206 不动；2026-12-20 再缩短「方框组 ↔ 天赋标题」的间距（滚动区 242→228）。
## 两行方框之间仍留 12px（用户上轮定），滚动区高度 58 保证两行方框下沿完整显示。
const TALENT_TITLE_Y := 206.0
const TALENT_SCROLL_Y := 228.0
const TALENT_SCROLL_H := 58.0
const TALENT_V_SEP := 12.0
## 武学格之间的间距（用户 2026-12-20 定：增大武学间距）。
const MARTIAL_H_SEP := 10.0
const EQUIP_ICON_SIZE := 20.0
## 装备格边长（空槽占位图标居中要用）。
const EQUIP_CELL := 60.0
## 核心属性两列（用户 2026-12-20 反馈单列太挤）。
const CORE_COLS := 2
## 武学框恢复改版前的 40×40，滚动条容器高度 46，避免整行压出面板下边框。
const MARTIAL_SLOT_SIZE := 40.0
const MARTIAL_SCROLL_H := 46.0
## Tab 标签行（2026-12-20 再上抬到 y12，按钮顶边与右上角 ✕ 字形顶边对齐）。
const TAB_Y := 12.0
const TAB_H := 20.0
const CONTENT_TOP := 52.0

## 核心 14 条（2026-12-20 用户定：原 8 条 + 免伤/会心伤害/招架/连击/反击/移动力）。
## 两列七行，行距 24；暴击=会心率，按项目标签显示。
const CORE_KEYS: Array = [
	"hp", "mp", "atk", "def", "crit", "hit", "qi_speed", "dodge",
	"damage_reduce", "crit_damage", "parry", "combo", "counter", "move",
]
## 主内功阴阳调映射（用户 2026-12-20 确认按现有内功直接映射，不改数据表）。
const INTERNAL_NATURE := {
	"jinli_fire": "阳", "youxu_ice": "阴",
	"manual": "调", "internal_manual": "调",
	"panshi_zhuang": "调", "kuanglan_jin": "调",
	"langshen_bu": "调", "qianhe_xi": "阴",
}
const INTERNAL_NATURE_COLOR := {
	"阳": Color("e07555"), "阴": Color("8fa9d8"),
	"调": Color("7fc79a"), "—": Color("8b7f66"),
}
## 三行提示行的中文名（DERIVED.LABELS 未收录武器熟练度，单独补）。
const DETAIL_HINT_LABELS := {
	"weapon_mastery": "武器熟练度", "elem_damage": "属性伤害", "elem_res": "属性抗性",
}
## 详细属性 22 行口径（角色页）：18 项六维派生 + 实战 + 武器熟练度 + 属性伤害 + 属性抗性。
const DETAIL_KEYS: Array = [
	"hp", "mp", "atk", "def", "damage_reduce", "crit", "crit_damage",
	"hit", "dodge", "parry", "combo", "counter", "move", "qi_speed",
	"status_res", "crit_res", "recover", "knowledge",
	"practice", "weapon_mastery", "elem_damage", "elem_res",
]

var _unit: Dictionary = {}
var _extra: Dictionary = {}
var _result: Dictionary = {}
var _font: Font
var _art: Control
var _labels: Dictionary = {}
var _portrait: TextureRect
var _portrait_frame: Panel
var _close_btn: Button
var _mask: ColorRect
var _box: Panel
var _blur: ColorRect

# Tab 结构
var _tab_btns: Array = []
var _tab_pages: Array = []
var _current_tab := 0

# 图标槽位与详情浮层
var _equip_slots: Array = []
var _talent_slots: Array = []
var _martial_slots: Array = []
var _martial_decor: Array = []   # 每个武学槽的 {"badge": MartialBadge} 角标绘制层
var _talent_scroll: ScrollContainer
var _martial_scroll: ScrollContainer
## 武学角标独立覆盖层：不属于 ScrollContainer，才能压住角并超出槽位而不被裁切。
var _martial_badge_layer: Control
var _tip: Panel
var _tip_title: Label
var _tip_body: Label
var _slot_filled := {"equip": 0, "talent": 0, "martial": 0}
# 自检记录
var _talent_tag_info: Array = []
var _equip_quality_colors: Array = []
var _equip_placeholders: Array = []   # 空槽放占位图标的槽位 id（自检用）
var _martial_quality_colors: Array = []
var _martial_mark_info: Array = []
var _scrollbar_hidden := false
var _detail_count := 0
## 详细属性里三行提示行（武器熟练度/属性伤害/属性抗性）：参照角色页 —— 金色标签 + 右对齐「—」+ 悬停详情。
var _detail_hint_rows: Dictionary = {}
var _detail_hint_info: Dictionary = {}
var _martial_db: RefCounted = null   # level_of/detail_rows 是非静态，需实例（只读静态表）
var _basic_id := "punch"             # 当前单位的普攻招式 id（敌人读 basic_attack，主角默认直拳）


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = load(FONT_PATH) as Font
	_martial_db = MARTIAL.new() as RefCounted
	_build()


func _build() -> void:
	# 背景强模糊（5×5 高斯）：面板与文字在模糊层之后绘制，只糊留空处。
	var bbc := BackBufferCopy.new()
	bbc.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(bbc)
	_blur = ColorRect.new()
	_blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\n" + \
		"uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;\n" + \
		"uniform float step_px : hint_range(0.0, 8.0) = " + str(BLUR_STEP) + ";\n" + \
		"void fragment() {\n" + \
		"  vec2 px = SCREEN_PIXEL_SIZE * step_px;\n" + \
		"  vec2 uv = SCREEN_UV;\n" + \
		"  vec4 c = texture(screen_tex, uv) * 36.0;\n" + \
		"  c += (texture(screen_tex, uv + px * vec2(1.0, 0.0)) + texture(screen_tex, uv + px * vec2(-1.0, 0.0)) + texture(screen_tex, uv + px * vec2(0.0, 1.0)) + texture(screen_tex, uv + px * vec2(0.0, -1.0))) * 24.0;\n" + \
		"  c += (texture(screen_tex, uv + px * vec2(1.0, 1.0)) + texture(screen_tex, uv + px * vec2(-1.0, 1.0)) + texture(screen_tex, uv + px * vec2(1.0, -1.0)) + texture(screen_tex, uv + px * vec2(-1.0, -1.0))) * 16.0;\n" + \
		"  c += (texture(screen_tex, uv + px * vec2(2.0, 0.0)) + texture(screen_tex, uv + px * vec2(-2.0, 0.0)) + texture(screen_tex, uv + px * vec2(0.0, 2.0)) + texture(screen_tex, uv + px * vec2(0.0, -2.0))) * 6.0;\n" + \
		"  c += (texture(screen_tex, uv + px * vec2(2.0, 1.0)) + texture(screen_tex, uv + px * vec2(-2.0, 1.0)) + texture(screen_tex, uv + px * vec2(2.0, -1.0)) + texture(screen_tex, uv + px * vec2(-2.0, -1.0)) + texture(screen_tex, uv + px * vec2(1.0, 2.0)) + texture(screen_tex, uv + px * vec2(-1.0, 2.0)) + texture(screen_tex, uv + px * vec2(1.0, -2.0)) + texture(screen_tex, uv + px * vec2(-1.0, -2.0))) * 4.0;\n" + \
		"  c += texture(screen_tex, uv + px * vec2(2.0, 2.0)) + texture(screen_tex, uv + px * vec2(-2.0, 2.0)) + texture(screen_tex, uv + px * vec2(2.0, -2.0)) + texture(screen_tex, uv + px * vec2(-2.0, -2.0));\n" + \
		"  COLOR = c / 256.0;\n" + \
		"}\n"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_blur.material = mat
	add_child(_blur)

	_mask = ColorRect.new()
	_mask.color = Color(0.03, 0.02, 0.01, 0.35)
	_mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mask.mouse_filter = Control.MOUSE_FILTER_STOP
	_mask.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed \
				and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			hide_panel())
	add_child(_mask)

	var box := Panel.new()
	_box = box
	box.anchor_left = 0.5
	box.anchor_top = 0.5
	box.anchor_right = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = -BOX.size.x * 0.5
	box.offset_top = -BOX.size.y * 0.5
	box.offset_right = BOX.size.x * 0.5
	box.offset_bottom = BOX.size.y * 0.5
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.08, 0.06, 1.0)
	sb.set_border_width_all(2)
	sb.border_color = Color("b89660")
	sb.set_corner_radius_all(2)
	box.add_theme_stylebox_override("panel", sb)
	add_child(box)

	_close_btn = Button.new()
	_close_btn.text = "✕"
	_close_btn.position = Vector2(570, 2)
	_close_btn.size = Vector2(26, 24)
	_close_btn.add_theme_font_size_override("font_size", 15)
	_close_btn.add_theme_color_override("font_color", Color("e2685a"))
	_close_btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_close_btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	_close_btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	_close_btn.pressed.connect(hide_panel)
	box.add_child(_close_btn)

	# ---- 顶部三标签 ----
	var tab_names := ["总览", "装备", "详细属性"]
	for i in tab_names.size():
		var btn := Button.new()
		btn.text = String(tab_names[i])
		btn.position = Vector2(14.0 + float(i) * 96.0, TAB_Y)
		btn.size = Vector2(90.0, TAB_H)
		btn.add_theme_font_size_override("font_size", 11)
		btn.add_theme_color_override("font_color", Color("d9c79c"))
		btn.add_theme_stylebox_override("normal", _tab_style(false))
		btn.add_theme_stylebox_override("hover", _tab_style(false))
		btn.add_theme_stylebox_override("pressed", _tab_style(true))
		btn.pressed.connect(_switch_tab.bind(i))
		box.add_child(btn)
		_tab_btns.append(btn)
	# 标签下方分隔线由 _draw_art 画
	_update_tab_buttons()

	# ---- 三个内容页 ----
	for i in 3:
		var pg := Control.new()
		pg.position = Vector2(0, CONTENT_TOP)
		pg.size = Vector2(BOX.size.x, BOX.size.y - CONTENT_TOP)
		pg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(pg)
		_tab_pages.append(pg)
	_build_tab_overview(_tab_pages[0] as Control)
	_build_tab_equip(_tab_pages[1] as Control)
	_build_tab_detail(_tab_pages[2] as Control)
	set_tab(0)

	# 详情浮层：悬浮/点击图标时显示中文名 + 加成，跟随图标定位，默认隐藏。
	_tip = Panel.new()
	_tip.size = Vector2(250, 58)
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.07, 0.055, 0.04, 0.98)
	tsb.set_border_width_all(1)
	tsb.border_color = Color("b89660")
	tsb.set_corner_radius_all(3)
	tsb.set_content_margin_all(6)
	_tip.add_theme_stylebox_override("panel", tsb)
	_tip_title = Label.new()
	_tip_title.position = Vector2(6, 4)
	_tip_title.size = Vector2(238, 16)
	_tip_title.add_theme_font_size_override("font_size", 10)
	_tip_title.add_theme_color_override("font_color", Color("f3dca4"))
	if _font != null:
		_tip_title.add_theme_font_override("font", _font)
	_tip_body = Label.new()
	_tip_body.position = Vector2(6, 22)
	_tip_body.size = Vector2(238, 32)
	_tip_body.add_theme_font_size_override("font_size", 9)
	_tip_body.add_theme_color_override("font_color", Color("ddd2b8"))
	_tip_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _font != null:
		_tip_body.add_theme_font_override("font", _font)
	_tip.add_child(_tip_title)
	_tip.add_child(_tip_body)
	_tip.visible = false
	box.add_child(_tip)


func _tab_style(active: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color("3a2e1e") if active else Color(0.16, 0.13, 0.10, 0.9)
	s.set_border_width_all(1)
	s.border_color = Color("b89660") if active else Color(0.42, 0.34, 0.24, 0.6)
	s.set_corner_radius_all(2)
	return s


func _switch_tab(idx: int) -> void:
	set_tab(idx)


func set_tab(idx: int) -> void:
	_current_tab = clampi(idx, 0, 2)
	for i in _tab_pages.size():
		(_tab_pages[i] as Control).visible = (i == _current_tab)
	_update_tab_buttons()
	_hide_tip()
	if _art != null:
		_art.queue_redraw()


func _update_tab_buttons() -> void:
	for i in _tab_btns.size():
		var b := _tab_btns[i] as Button
		b.add_theme_stylebox_override("normal", _tab_style(i == _current_tab))
		b.add_theme_color_override("font_color", Color("f2cf6a") if i == _current_tab else Color("d9c79c"))


# ==================== Tab1 总览 ====================

func _build_tab_overview(pg: Control) -> void:
	# 绘制层（雷达/分隔线/角纹）挂在总览页
	_art = Control.new()
	_art.position = Vector2.ZERO
	_art.size = Vector2(BOX.size.x, BOX.size.y - CONTENT_TOP)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.draw.connect(_draw_art)
	pg.add_child(_art)

	# 人物头像 + 外边框（2026-12-20 用户要求加外框）
	_portrait_frame = Panel.new()
	_portrait_frame.position = Vector2(PORTRAIT_RECT.position.x - 2, PORTRAIT_RECT.position.y - 2)
	_portrait_frame.size = Vector2(PORTRAIT_RECT.size.x + 4, PORTRAIT_RECT.size.y + 4)
	_portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pfs := StyleBoxFlat.new()
	pfs.bg_color = Color(0.16, 0.13, 0.10, 0.9)
	pfs.set_border_width_all(1)
	pfs.border_color = Color("b89660")
	pfs.set_corner_radius_all(2)
	_portrait_frame.add_theme_stylebox_override("panel", pfs)
	pg.add_child(_portrait_frame)
	_portrait = TextureRect.new()
	_portrait.position = Vector2(2, 2)
	# 2026-12-20：框不变（PORTRAIT_RECT 仍 48×48），人物放大 —— 用裁剪过不透明区域的
	# AtlasTexture 填满框，比整帧 64×64 塞进 48×48 的「小人」大得多。
	_portrait.size = PORTRAIT_RECT.size
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.clip_contents = true
	_portrait_frame.add_child(_portrait)

	# 名字/等级/战力
	_mk("title", 94, 4, 230, 18, 14, Color("f3dca4"), pg)
	_mk("sub", 94, 24, 230, 14, 10, Color("d9c79c"), pg)
	_mk("score", 94, 40, 230, 16, 11, Color("f2cf6a"), pg)

	# 六维标题 + 标签（雷达中心在页内坐标 = RADAR_CENTER.y - CONTENT_TOP）
	var cy := RADAR_CENTER.y - CONTENT_TOP
	_mk("six_title", 12, SIX_TITLE_Y, 190, 14, 10, Color("cfc19c"), pg)
	_label_text("six_title", "六维")
	var six_keys := ["strength", "agility", "constitution", "wisdom", "fortune", "will"]
	for i in 6:
		var ang := -PI / 2.0 + float(i) * TAU / 6.0
		var lx := RADAR_CENTER.x + cos(ang) * 62.0
		var ly := cy + sin(ang) * 44.0
		# 力量（顶部）上移、悟性（底部）下移，与雷达边缘拉开距离
		var dy := 0.0
		if i == 0:
			dy = SIX_LABEL_TOP_DY
		elif i == 3:
			dy = SIX_LABEL_BOTTOM_DY
		var key: String = "six_" + String(six_keys[i])
		if i == 0 or i == 3:
			_mk(key, lx - 24, ly - 7 + dy, 48, 14, 9, Color("ecdcb8"), pg)
			(_labels[key] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		elif i == 1 or i == 2:
			_mk(key, lx, ly - 7 + dy, 48, 14, 9, Color("ecdcb8"), pg)
			(_labels[key] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		else:
			_mk(key, lx - 48, ly - 7 + dy, 48, 14, 9, Color("ecdcb8"), pg)
			(_labels[key] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# 天赋文字标签（2列，全名+品阶色）
	_mk("talent_title", 12, TALENT_TITLE_Y, 190, 13, 9, Color("c9a86a"), pg)
	_label_text("talent_title", "天赋")
	_build_talent_slots(pg)
	_mk("talent", 12, 300, 186, 1, 1, Color("ddd2b8"), pg)
	(_labels["talent"] as Label).visible = false

	# 右栏：核心 14 属性
	_mk("stats_title", 214, 4, 370, 14, 11, Color("c9a86a"), pg)
	_label_text("stats_title", "核心属性")
	# 两列七行：左列 x216 / 右列 x394，行距 24。
	for i in CORE_KEYS.size():
		var col := i % CORE_COLS
		var row := i / CORE_COLS
		var x := 216.0 + float(col) * 178.0
		var y := 26.0 + float(row) * 24.0
		_mk("core_%d" % i, x, y, 176, 18, 11, Color("e6dcc5"), pg)
	# 真气上限行右侧：主内功阴阳调标识（与 core_1 同一行）
	_mk("internal_type", 540, 26, 30, 18, 11, Color("8b7f66"), pg)
	(_labels["internal_type"] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# 武学技能栏（10槽，横滑）
	_mk("martial_title", 214, 214, 370, 14, 10, Color("c9a86a"), pg)
	_label_text("martial_title", "武学")
	_build_martial_slots(pg)
	_mk("martial", 214, 300, 370, 1, 1, Color("ddd2b8"), pg)
	(_labels["martial"] as Label).visible = false


# ==================== Tab2 装备 ====================

func _build_tab_equip(pg: Control) -> void:
	_mk("equip_title", 14, 4, 300, 16, 12, Color("c9a86a"), pg)
	_label_text("equip_title", "装备 · 14 部位")
	_mk("equip_hint", 14, 24, 560, 14, 9, Color("9c8b6a"), pg)
	_label_text("equip_hint", "悬停查看详情　·　格子边框颜色代表品阶")
	# 12 件常规装备：4列×3行居中；背包/秘宝另起右侧一组，与主格拉开明显距离。
	# 用户 2026-12-20 定：背包/秘宝空槽放到右侧，和其他装备距离大一点。
	var cell := 60.0
	var gap := 8.0
	var cols := 4
	var main_w := float(cols) * cell + float(cols - 1) * gap
	var x0 := 104.0
	var y0 := 52.0
	# 背包/秘宝：右侧一列两格，与主格右沿相隔 60px（远大于普通 8px 间距）。
	var side_gap := 60.0
	var side_x := x0 + main_w + side_gap
	var side_y := y0 + 40.0
	for i in EQUIP_SLOTS.size():
		var x: float
		var y: float
		if i < 12:
			x = x0 + float(i % cols) * (cell + gap)
			y = y0 + float(i / cols) * (cell + gap)
		else:
			# 第 12=背包、第 13=秘宝，右侧同列上下排
			x = side_x
			y = side_y + float(i - 12) * (cell + gap)
		var slot := _empty_slot(pg, x, y, cell, true)
		_equip_slots.append(slot)
		# 部位名（框上方小字）
		var lbl := Label.new()
		lbl.text = String(EQUIPMENT.SLOT_LABELS.get(String(EQUIP_SLOTS[i]), String(EQUIP_SLOTS[i])))
		lbl.position = Vector2(x + 2, y + cell - 14)
		lbl.size = Vector2(cell - 4, 12)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_font_size_override("font_size", 8)
		lbl.add_theme_color_override("font_color", Color("bdb196"))
		if _font != null:
			lbl.add_theme_font_override("font", _font)
		pg.add_child(lbl)
	# 保留 equip 文本 label（隐藏，作详情数据源 + 自检接口）
	_mk("equip", 12, 300, 186, 1, 1, Color("ddd2b8"), pg)
	(_labels["equip"] as Label).visible = false


# ==================== Tab3 详细属性 ====================

func _build_tab_detail(pg: Control) -> void:
	_mk("detail_title", 14, 4, 300, 16, 12, Color("c9a86a"), pg)
	_label_text("detail_title", "详细属性 · 22 条")
	_mk("detail_hint", 14, 24, 560, 14, 9, Color("9c8b6a"), pg)
	_label_text("detail_hint", "六维派生 + 等级成长 + 装备 / 武学 / 武道加成　·　悬停看分池详情")
	var cols := 2
	var rows := 11
	var col_w := 280.0
	var x0 := 16.0
	var y0 := 48.0
	var row_h := 23.0
	for i in DETAIL_KEYS.size():
		var col := i / rows
		var row := i % rows
		var x := x0 + float(col) * col_w
		var y := y0 + float(row) * row_h
		var key := "detail_%d" % i
		var dkey := String(DETAIL_KEYS[i])
		if dkey == "weapon_mastery" or dkey == "elem_damage" or dkey == "elem_res":
			# 角色页同款：金色标签（左）+ 右对齐「—」，悬停弹分池详情。
			_build_detail_hint_row(dkey, x, y, pg)
		else:
			_mk(key, x, y, 264, 18, 10, Color("e6dcc5"), pg)
		_detail_count += 1
	# 保留原 l/r 隐藏 label（兼容旧自检/数据源）
	for i in 9:
		_mk("l%d" % i, 214, 48, 172, 16, 10, Color("e6dcc5"), pg)
		_mk("r%d" % i, 396, 48, 182, 16, 10, Color("e6dcc5"), pg)
		(_labels["l%d" % i] as Label).visible = false
		(_labels["r%d" % i] as Label).visible = false


# ==================== 通用槽位/标签 ====================

func _mk(key: String, x: float, y: float, w: float, h: float,
		size: int, color: Color, parent: Control) -> void:
	var lb := Label.new()
	lb.position = Vector2(x, y)
	lb.size = Vector2(w, h)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	if _font != null:
		lb.add_theme_font_override("font", _font)
	parent.add_child(lb)
	_labels[key] = lb


func _label_text(key: String, text: String) -> void:
	if _labels.has(key):
		(_labels[key] as Label).text = text


## 角色页同款提示行：金色标签（DEFAULT 9px 口径对齐）+ 右对齐「—」，
## 整行悬停弹分池详情（武器熟练度 8 类 / 属性伤害亲和池 / 属性抗性池）。
func _build_detail_hint_row(key: String, x: float, y: float, parent: Control) -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(x, y)
	row.size = Vector2(264, 18)
	row.custom_minimum_size = Vector2(264, 18)
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var name_l := _hint_label(String(DETAIL_HINT_LABELS.get(key, String(DERIVED.LABELS.get(key, key)))), 10, Color("d8bb78"))
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_l)
	var val_l := _hint_label("—", 10, Color("ece2c8"))
	val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_l.custom_minimum_size = Vector2(40, 0)
	row.add_child(val_l)
	var lbl: String = String(DETAIL_HINT_LABELS.get(key, String(DERIVED.LABELS.get(key, key))))
	row.mouse_entered.connect(_show_detail_hint.bind(key, lbl, row))
	row.mouse_exited.connect(_hide_tip)
	parent.add_child(row)
	_detail_hint_rows[key] = {"name": name_l, "value": val_l, "row": row,
		"name_color": Color("d8bb78")}


func _hint_label(text: String, size: int, color: Color) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lb.add_theme_font_size_override("font_size", size)
	lb.add_theme_color_override("font_color", color)
	if _font != null:
		lb.add_theme_font_override("font", _font)
	return lb


func _show_detail_hint(key: String, lbl: String, row: Control) -> void:
	var detail: String = String(_detail_hint_info.get(key, "无数据"))
	_show_tip({"title": lbl, "detail": detail}, row)


## 空槽品类占位标识（与角色页装备栏一致）：assets/icons_slots/<slot_id>.png。
## 32×32 像素图，压到 0.62 透明度与真穿上的实物图标区分。缺图返回 null，保持空框。
func _slot_placeholder(slot_id: String) -> Texture2D:
	var path := "res://assets/icons_slots/%s.png" % slot_id
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _empty_slot(parent: Control, x: float, y: float, s: float, square: bool = false) -> Panel:
	var p := Panel.new()
	p.position = Vector2(x, y)
	p.size = Vector2(s, s)
	p.custom_minimum_size = Vector2(s, s)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sbs := StyleBoxFlat.new()
	sbs.bg_color = Color(0.16, 0.13, 0.10, 0.85)
	sbs.set_border_width_all(1)
	sbs.border_color = Color(0.42, 0.34, 0.24, 0.6)
	p.add_theme_stylebox_override("panel", sbs)
	parent.add_child(p)
	return p


func _icon_button(parent: Control, x: float, y: float, s: float,
		tex: Texture2D, info: Dictionary) -> TextureRect:
	var btn := TextureRect.new()
	btn.position = Vector2(x, y)
	btn.size = Vector2(s, s)
	btn.custom_minimum_size = Vector2(s, s)
	btn.texture = tex
	btn.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.mouse_entered.connect(_show_tip.bind(info, btn))
	btn.mouse_exited.connect(_hide_tip)
	btn.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed \
				and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_show_tip(info, btn))
	parent.add_child(btn)
	return btn


func _build_talent_slots(parent: Control) -> void:
	_talent_slots.clear()
	_talent_scroll = ScrollContainer.new()
	_talent_scroll.position = Vector2(12, TALENT_SCROLL_Y)
	_talent_scroll.size = Vector2(180, TALENT_SCROLL_H)
	_talent_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_talent_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_talent_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_slim_scrollbar(_talent_scroll, true)
	var grid := GridContainer.new()
	grid.columns = TALENT_COLS
	grid.add_theme_constant_override("v_separation", int(TALENT_V_SEP))
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in TALENT_SLOTS:
		_talent_slots.append(_empty_tag_slot(grid, TALENT_TAG_SIZE))
	_talent_scroll.add_child(grid)
	parent.add_child(_talent_scroll)


func _empty_tag_slot(parent: Control, sz: Vector2) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sbs := StyleBoxFlat.new()
	sbs.bg_color = Color(0.16, 0.13, 0.10, 0.85)
	sbs.set_border_width_all(1)
	sbs.border_color = Color(0.42, 0.34, 0.24, 0.6)
	sbs.set_corner_radius_all(3)
	p.add_theme_stylebox_override("panel", sbs)
	parent.add_child(p)
	return p


func _build_martial_slots(parent: Control) -> void:
	_martial_slots.clear()
	_martial_decor.clear()
	_martial_scroll = ScrollContainer.new()
	_martial_scroll.position = Vector2(214, 232)
	_martial_scroll.size = Vector2(372, MARTIAL_SCROLL_H)
	_martial_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_martial_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_martial_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_slim_scrollbar(_martial_scroll, false)
	# 角标画在独立覆盖层：ScrollContainer 保持裁切，空槽不会溢出面板；
	# 覆盖层不受裁切，角标可以压住角并略超出槽位。
	_martial_badge_layer = Control.new()
	_martial_badge_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_martial_badge_layer.clip_contents = false
	_martial_badge_layer.z_index = 10
	var grid := GridContainer.new()
	grid.columns = MARTIAL_SLOTS
	grid.add_theme_constant_override("h_separation", int(MARTIAL_H_SEP))
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in MARTIAL_SLOTS:
		var slot := _empty_slot(grid, 0, 0, MARTIAL_SLOT_SIZE)
		_martial_slots.append(slot)
		var badge := MartialBadge.new()
		badge.set_anchors_preset(Control.PRESET_FULL_RECT)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.z_index = 10
		badge.configure(_font, "", "")
		_martial_badge_layer.add_child(badge)
		_martial_decor.append({"badge": badge})
	_martial_scroll.add_child(grid)
	parent.add_child(_martial_scroll)
	parent.add_child(_martial_badge_layer)
	var hbar := _martial_scroll.get_h_scroll_bar()
	if hbar != null:
		hbar.value_changed.connect(_sync_martial_badges)
	_sync_martial_badges_later()


## 等布局排完再同步一次角标（GridContainer 首帧位置才确定）。
func _sync_martial_badges_later() -> void:
	if get_tree() != null:
		await get_tree().process_frame
		await get_tree().process_frame
	_sync_martial_badges()


## 武学横滑时把覆盖层角标同步到对应槽位，保证角标始终压在图标角上。
func _sync_martial_badges(_value: float = 0.0) -> void:
	if _martial_scroll == null or _martial_badge_layer == null:
		return
	for i in _martial_slots.size():
		var slot: Control = _martial_slots[i]
		var d: Dictionary = _martial_decor[i] as Dictionary
		var badge: Control = d.get("badge") as Control
		if badge == null:
			continue
		# 用全局矩形换算，避免 GridContainer 尚未排布时 slot.position 全是 0
		var gp: Rect2 = slot.get_global_rect()
		badge.position = _martial_badge_layer.get_global_transform().affine_inverse() * gp.position
		badge.size = gp.size


func _slim_scrollbar(sc: ScrollContainer, _vertical: bool) -> void:
	call_deferred("_hide_scrollbar_deferred", sc)


func _hide_scrollbar_deferred(sc: ScrollContainer) -> void:
	if sc == null or not is_instance_valid(sc):
		return
	for bar in [sc.get_v_scroll_bar(), sc.get_h_scroll_bar()]:
		if bar == null:
			continue
		bar.modulate = Color(1, 1, 1, 0)
		bar.custom_minimum_size = Vector2.ZERO
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var empty := StyleBoxEmpty.new()
		bar.add_theme_stylebox_override("slider", empty)
		bar.add_theme_stylebox_override("scroll", empty)
		bar.add_theme_stylebox_override("grabber", empty)
		bar.add_theme_stylebox_override("grabber_area", empty)
		bar.add_theme_stylebox_override("grabber_highlight", empty)
		bar.add_theme_stylebox_override("grabber_area_highlight", empty)
		_scrollbar_hidden = true


func _clear_slot(slot: Control) -> void:
	for c in slot.get_children():
		# 保留装饰 label（武学框的 kind/level）
		if c is Label and (c as Label).name.begins_with("decor_"):
			continue
		c.queue_free()


func _fill_equip_slots(eq: Dictionary) -> void:
	_slot_filled["equip"] = 0
	_equip_quality_colors.clear()
	_equip_placeholders.clear()
	for i in EQUIP_SLOTS.size():
		var slot: Control = _equip_slots[i]
		for c in slot.get_children():
			c.queue_free()
		# 默认暗边框
		var sbs := StyleBoxFlat.new()
		sbs.bg_color = Color(0.16, 0.13, 0.10, 0.85)
		sbs.set_border_width_all(1)
		sbs.border_color = Color(0.42, 0.34, 0.24, 0.6)
		slot.add_theme_stylebox_override("panel", sbs)
		var eid := String(eq.get(String(EQUIP_SLOTS[i]), ""))
		if eid.is_empty():
			# 空槽：品类占位图标（与角色页装备栏一致），0.62 透明度，居中压在框里。
			var ph := _slot_placeholder(String(EQUIP_SLOTS[i]))
			if ph != null:
				var ph_rect := TextureRect.new()
				ph_rect.texture = ph
				ph_rect.size = Vector2(40, 40)
				ph_rect.position = Vector2((EQUIP_CELL - 40.0) * 0.5, (EQUIP_CELL - 40.0) * 0.5 - 5.0)
				ph_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				ph_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				ph_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
				ph_rect.modulate = Color(1, 1, 1, 0.62)
				slot.add_child(ph_rect)
				_equip_placeholders.append(String(EQUIP_SLOTS[i]))
			continue
		_slot_filled["equip"] += 1
		var qcolor := QUALITY_DB.color_of(eid)
		_equip_quality_colors.append(qcolor)
		sbs.border_color = qcolor
		sbs.set_border_width_all(2)
		var info := {"title": ITEM_DB.display_name(eid), "detail": _equip_detail(eid)}
		var tex := ITEM_DB.icon(eid)
		# 60px 格子：图标 44px 居中偏上，底部留给部位名
		var btn := _icon_button(slot, 8, 2, 44.0, tex, info)


func _fill_talent_slots(talents: Array) -> void:
	_slot_filled["talent"] = 0
	_talent_tag_info.clear()
	for i in TALENT_SLOTS:
		var slot: Control = _talent_slots[i]
		_clear_slot(slot)
		if i >= talents.size():
			continue
		var tid := String(talents[i])
		_slot_filled["talent"] += 1
		var tname := TALENT_DB.name_of(tid)
		var tcolor := TALENT_DB.rarity_color(tid)
		_talent_tag_info.append({"name": tname, "color": tcolor})
		var info := {"title": tname, "detail": _talent_detail(tid)}
		var btn := Button.new()
		btn.text = tname
		btn.size = TALENT_TAG_SIZE
		btn.custom_minimum_size = TALENT_TAG_SIZE
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.add_theme_font_size_override("font_size", 10)
		btn.add_theme_color_override("font_color", tcolor)
		var tsb := StyleBoxFlat.new()
		tsb.bg_color = Color(0.20, 0.17, 0.13, 0.95)
		tsb.set_border_width_all(1)
		tsb.border_color = tcolor
		tsb.set_corner_radius_all(3)
		btn.add_theme_stylebox_override("normal", tsb)
		btn.add_theme_stylebox_override("hover", tsb)
		btn.add_theme_stylebox_override("pressed", tsb)
		btn.mouse_entered.connect(_show_tip.bind(info, btn))
		btn.mouse_exited.connect(_hide_tip)
		btn.pressed.connect(_show_tip.bind(info, btn))
		slot.add_child(btn)


## 角标分类：主内功（当前装备的那门）/ 内功 / 外功。
## 用 kind_of（passive=内功 / skill=外功），不是 kind_label_of（拳掌/剑法/刀法招式类）。
func _badge_kind_of(mid: String, main_internal: String) -> String:
	if not main_internal.is_empty() and mid == main_internal:
		return "主内功"
	var k := MARTIAL.kind_of(mid)
	return "内功" if k == "passive" else "外功"


func _fill_martial_slots(martials: Array, main_internal: String,
		mlevels: Dictionary) -> void:
	_slot_filled["martial"] = 0
	_martial_quality_colors.clear()
	_martial_mark_info.clear()
	for i in MARTIAL_SLOTS:
		var slot: Control = _martial_slots[i]
		# 清图标，但保留角标绘制层
		for c in slot.get_children():
			if c is MartialBadge:
				continue
			c.queue_free()
		var sbs := StyleBoxFlat.new()
		sbs.bg_color = Color(0.16, 0.13, 0.10, 0.85)
		sbs.set_border_width_all(1)
		sbs.border_color = Color(0.42, 0.34, 0.24, 0.6)
		slot.add_theme_stylebox_override("panel", sbs)
		var badge: MartialBadge = (_martial_decor[i] as Dictionary).get("badge") as MartialBadge
		badge.configure(_font, "", "")
		if i >= martials.size():
			continue
		var mid := String(martials[i])
		_slot_filled["martial"] += 1
		# 品阶色边框
		var qcolor := QUALITY_DB.color_of(mid)
		_martial_quality_colors.append(qcolor)
		sbs.border_color = qcolor
		sbs.set_border_width_all(2)
		# 第一格固定普攻（2026-12-23 用户定）：右上分类显示「普攻」、右下重数显示「—」。
		# 其余按 主内功 / 内功 / 外功 判定；主内功跟随当前装备实时判定。
		var is_basic := mid == _basic_id
		var kind := "普攻" if is_basic else _badge_kind_of(mid, main_internal)
		# 右下重数：主角读真实 martial.level_of，其余默认 1
		var lv := 1
		if mlevels.has(mid):
			lv = maxi(1, int(mlevels.get(mid, 1)))
		elif _martial_db != null:
			lv = maxi(1, int(_martial_db.call("level_of", mid)))
		var cn := ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
		# 普攻不标等级（用户 2026-12-23 定）：右下重数留空，只保留右上「普攻」角标。
		var lv_text: String = "" if is_basic else (cn[lv] if lv < cn.size() else str(lv))
		# 角标贴纸盖在图标上（右上分类 + 右下重数）
		if badge != null:
			badge.configure(_font, kind, lv_text)
		_martial_mark_info.append({"kind": kind, "level": lv_text})
		var info := {"title": _martial_name(mid), "detail": _martial_detail(mid)}
		var tex := _martial_icon(mid)
		var btn := _icon_button(slot, 2, 2, MARTIAL_SLOT_SIZE - 4.0, tex, info)
	_sync_martial_badges_later()


func _martial_name(mid: String) -> String:
	if mid == _basic_id:
		if mid == "punch" and String(_unit.get("basic_attack", "")).is_empty():
			return "直拳（普攻）"
		var sk := ENEMY_DB.skill(mid)
		var bn := String(sk.get("name", "直拳"))
		return bn + "（普攻）"
	var learn := String(ITEM_STATS.of(mid).get("learn", ""))
	return learn if not learn.is_empty() else ITEM_DB.display_name(mid)


func _martial_icon(mid: String) -> Texture2D:
	var skill_path := "res://assets/icons_skill/" + mid + ".png"
	if ResourceLoader.exists(skill_path):
		return load(skill_path) as Texture2D
	if mid == _basic_id and mid != "punch":
		# 毒咬/扑咬暂无专属技能图，普攻格沿用直拳图标，不留空槽
		return load("res://assets/icons_skill/punch.png") as Texture2D
	return ITEM_DB.icon(mid)


func _equip_detail(eid: String) -> String:
	var rows: Array = ITEM_STATS.display_rows(eid)
	if rows.is_empty():
		return ITEM_DB.description(eid)
	var parts: Array = []
	for r in rows:
		parts.append("%s %s" % [String((r as Dictionary).get("label", "")),
			String((r as Dictionary).get("value", ""))])
	return "  ".join(PackedStringArray(parts))


func _talent_detail(tid: String) -> String:
	var d: Dictionary = TALENT_DB.def_of(tid)
	var s := String(d.get("desc", ""))
	if s.is_empty():
		var fx: Dictionary = d.get("effects", {})
		var parts: Array = []
		for k in fx:
			parts.append("%s %s" % [String(k), str(fx[k])])
		s = "  ".join(PackedStringArray(parts))
	return s


func _martial_detail(mid: String) -> String:
	## 普攻格：显示招式名 + 威力 + 不耗气（蛇带中毒概率、狼为扑咬）。
	if mid == _basic_id:
		if mid == "punch" and String(_unit.get("basic_attack", "")).is_empty():
			return "直拳 · 普攻 · 威力 25 · 不耗气"
		var bsk := ENEMY_DB.basic_attack_of(_unit)
		var pw := int(round(float(bsk.get("power", 25.0))))
		var s := "%s · 普攻 · 威力 %d · 不耗气" % [String(bsk.get("name", "直拳")), pw]
		var eff := String(bsk.get("effect", ""))
		if not eff.is_empty():
			var eff_names := {"poison": "中毒", "slow": "减速", "armor_break": "破甲", "internal": "内伤"}
			s += " · %s %d%%" % [String(eff_names.get(eff, eff)),
				int(round(float(bsk.get("chance", 1.0)) * 100.0))]
		return s
	## 武学详情：威力/真气/冷却（外功）或被动数值（内功），复用参考图口径。
	var rows: Array = []
	if _martial_db != null:
		rows = _martial_db.call("detail_rows", mid) as Array
	if not rows.is_empty():
		var parts: Array = []
		for r in rows:
			parts.append("%s %s" % [String((r as Dictionary).get("label", "")),
				String((r as Dictionary).get("value", ""))])
		return "  ".join(PackedStringArray(parts))
	var d: Dictionary = ITEM_STATS.of(mid)
	var s := String(d.get("desc", ""))
	if s.is_empty():
		s = String(ITEM_DB.description(mid))
	return s


# ==================== 详情浮层 ====================

## 详情浮层：按内容行数动态撑高。原先写死 250×58，属性抗性列 9 行时文字溢出边框；
## 现在先按 238 宽完整排版，用 Label 实际 minimum_size 撑开正文与面板，并限制在 BOX 内。
func _show_tip(info: Dictionary, btn: Control) -> void:
	_tip_title.text = String(info.get("title", ""))
	_tip_body.text = String(info.get("detail", ""))
	_tip_body.size.y = 1000.0
	var lines: int = maxi(1, _tip_body.get_line_count())
	# Label 的 minimum_size 已含字体实际行高与自动换行结果，比手算 font.get_height 准。
	var body_h: float = clampf(_tip_body.get_minimum_size().y + 4.0, 14.0, float(BOX.size.y) - 60.0)
	_tip_body.size = Vector2(238, body_h)
	_tip.size = Vector2(250, 28.0 + body_h)
	_tip.visible = true
	if _box == null or btn == null:
		return
	var gp: Rect2 = btn.get_global_rect()
	# Control 没有 to_local()（Node2D 才有），原来每次悬停都报错，浮层停在面板左上角。
	var local: Vector2 = gp.position - _box.get_global_rect().position
	var tx := clampf(local.x, 4.0, BOX.size.x - _tip.size.x - 4.0)
	var ty := local.y - _tip.size.y - 3.0
	if ty < 4.0:
		ty = local.y + gp.size.y + 3.0
	ty = clampf(ty, 4.0, BOX.size.y - _tip.size.y - 4.0)
	_tip.position = Vector2(tx, ty)


func _hide_tip() -> void:
	if _tip != null and is_instance_valid(_tip):
		_tip.visible = false


## 人物放大（框不变）：把序列帧裁到人物不透明包围盒再填满 48×48 框。
## 原做法整帧 64×64 塞进 48×48，人物只占一小块；裁剪后按 KEEP_ASPECT 放大，人物明显变大。
func _portrait_zoom_texture(src: Texture2D) -> Texture2D:
	if src == null:
		return null
	var atlas: Texture2D = null
	var scan := Rect2i()
	if src is AtlasTexture:
		var at := src as AtlasTexture
		if at.atlas == null:
			return src
		atlas = at.atlas
		scan = Rect2i(int(at.region.position.x), int(at.region.position.y),
			int(at.region.size.x), int(at.region.size.y))
	else:
		atlas = src
		scan = Rect2i(0, 0, src.get_width(), src.get_height())
	var img: Image = atlas.get_image()
	if img == null:
		return src
	# 导入的 PNG 可能是压缩纹理，get_pixel 需先解压，否则 alpha 全 0 扫不到人物。
	if img.is_compressed():
		var err := img.decompress()
		if err != OK:
			return src
	# 统一转 RGBA8，否则部分纹理格式 get_pixel 的 alpha 恒为 0。
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var min_x := scan.position.x + scan.size.x
	var min_y := scan.position.y + scan.size.y
	var max_x := scan.position.x - 1
	var max_y := scan.position.y - 1
	for y in range(scan.position.y, scan.position.y + scan.size.y):
		for x in range(scan.position.x, scan.position.x + scan.size.x):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			if img.get_pixel(x, y).a > 0.03:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
	if max_x < min_x:
		return src
	# 留 1px 边距，避免贴边被裁掉
	var ex := maxi(scan.position.x, min_x - 1)
	var ey := maxi(scan.position.y, min_y - 1)
	var ew := mini(max_x + 2, scan.position.x + scan.size.x) - ex
	var eh := mini(max_y + 2, scan.position.y + scan.size.y) - ey
	if ew <= 0 or eh <= 0:
		return src
	var crop := Rect2i(ex, ey, ew, eh)
	if src is AtlasTexture:
		var out := AtlasTexture.new()
		out.atlas = atlas
		out.region = Rect2(crop)
		return out
	return ImageTexture.create_from_image(img.get_region(crop))


func show_panel(unit: Dictionary, extra: Dictionary = {}, portrait: Texture2D = null) -> void:
	_unit = unit.duplicate(true)
	_extra = extra.duplicate(true)
	_result = RATING.rate(_unit)
	_hide_tip()
	var name_str := String(_unit.get("name", "?"))
	var pf: Dictionary = _unit.get("profile", {})
	var extra_pf: Dictionary = _extra.get("profile", {})
	if extra_pf.is_empty():
		extra_pf = _extra
	var tier_id := String(_unit.get("tier", ""))
	var tier_names := {"mob": "杂兵", "elite": "精英", "boss": "头目", "yao": "妖物",
		"actor": "人物", "dummy": "人偶"}
	var tier_label := String(pf.get("label", tier_names.get(tier_id, tier_id)))
	_label_text("title", "%s  ·  %s" % [name_str, tier_label])
	_label_text("sub", "等级 %d" % int(_unit.get("level", 1)))
	_label_text("score", "战力 %d" % int(_result["total"]))
	_portrait.texture = _portrait_zoom_texture(portrait)

	# 六维
	var six: Dictionary = _unit.get("six", {})
	var six_names := {"strength": "力量", "agility": "敏捷", "constitution": "体质",
		"wisdom": "悟性", "fortune": "福缘", "will": "定力"}
	for k in six_names:
		_label_text("six_" + String(k), "")
	for k in six:
		_label_text("six_" + String(k), "%s %d" % [
			String(six_names.get(String(k), String(k))), int(roundf(float(six[k])))] )

	# 装备（14 部位）
	var eq: Dictionary = pf.get("equipment", extra_pf.get("equipment", {}))
	_fill_equip_slots(eq)
	var eq_names: Array = []
	for slot in EQUIP_SLOTS:
		var eid := String(eq.get(String(slot), ""))
		if not eid.is_empty():
			eq_names.append(ITEM_DB.display_name(eid))
	_label_text("equip", "装备：" + ("、".join(PackedStringArray(eq_names)) if not eq_names.is_empty() else "无"))

	# 天赋
	var talents: Array = pf.get("talents", extra_pf.get("talents", []))
	_fill_talent_slots(talents)
	var t_names: Array = []
	for tid in talents:
		t_names.append(TALENT_DB.name_of(String(tid)))
	_label_text("talent", "天赋：" + ("、".join(PackedStringArray(t_names)) if not t_names.is_empty() else "无"))

	# 武学：第一格固定普攻（青蛇=毒咬、野狼=扑咬、其余默认直拳），后面接已配武学
	_basic_id = String(_unit.get("basic_attack", "punch"))
	if _basic_id.is_empty():
		_basic_id = "punch"
	var martials: Array = [_basic_id]
	for raw_m in pf.get("martials", extra_pf.get("martials", [])):
		var mid0 := String(raw_m)
		if not mid0.is_empty() and mid0 != _basic_id:
			martials.append(mid0)
	var main_skill: Dictionary = pf.get("main_skill", {})
	if not main_skill.is_empty() and not martials.has(String(main_skill.get("id", ""))):
		var m_skill_id := String(main_skill.get("id", ""))
		if not m_skill_id.is_empty():
			martials.append(m_skill_id)
	var main_internal := String(pf.get("main_internal", extra_pf.get("main_internal", "")))
	var mlevels: Dictionary = pf.get("martial_levels", extra_pf.get("martial_levels", {}))
	_fill_martial_slots(martials, main_internal, mlevels)
	var m_names: Array = []
	for mid in martials:
		m_names.append(_martial_name(String(mid)))
	_label_text("martial", "武学：" + ("、".join(PackedStringArray(m_names)) if not m_names.is_empty() else "无"))

	# 核心 14 属性
	for i in CORE_KEYS.size():
		_label_text("core_%d" % i, _stat_line(String(CORE_KEYS[i])))
	# 真气上限行右侧的主内功阴阳调（无主内功显示「—」）
	var nature := String(INTERNAL_NATURE.get(main_internal, "—"))
	_label_text("internal_type", nature)
	if _labels.has("internal_type"):
		(_labels["internal_type"] as Label).add_theme_color_override("font_color",
			INTERNAL_NATURE_COLOR.get(nature, Color("8b7f66")))

	# 详细属性 22 行（三行提示行改走角色页同款：金色标签 + 右对齐「—」+ 悬停详情）
	_detail_hint_info = _build_detail_hint_info()
	# 野兽没有武器熟练度（mastery_id 为空时整行隐藏，不显示「—」）
	var has_mastery := not String(_unit.get("mastery_id", "")).is_empty()
	if _detail_hint_rows.has("weapon_mastery"):
		(_detail_hint_rows["weapon_mastery"]["row"] as Control).visible = has_mastery
	_label_text("detail_title", "详细属性 · %d 条" % (DETAIL_KEYS.size() - (0 if has_mastery else 1)))
	for i in DETAIL_KEYS.size():
		var key := String(DETAIL_KEYS[i])
		if key != "weapon_mastery" and key != "elem_damage" and key != "elem_res":
			_label_text("detail_%d" % i, _stat_line(key))

	visible = true
	if _art != null:
		_art.queue_redraw()


func hide_panel() -> void:
	if not visible:
		return
	visible = false
	_hide_tip()
	closed.emit()


## 三行提示行悬停文案：口径与角色页 inventory_ui._mastery_tip_text / _elem_tip_text 一致。
## 战斗面板 unit 自带 mastery 与 mastery_id；亲和池由 extra.profile 的 talents + 主内功推。
func _build_detail_hint_info() -> Dictionary:
	return {
		"weapon_mastery": _mastery_tip_text(),
		"elem_damage": _elem_tip_text(true),
		"elem_res": _elem_tip_text(false),
	}


func _mastery_tip_text() -> String:
	var mid := String(_unit.get("mastery_id", ""))
	var mv := float(_unit.get("mastery", 0.0))
	var tip := "武器熟练度（当前兵器）\n"
	if mid.is_empty():
		return tip + "  无数据"
	var label := String(MASTERY.LABELS.get(mid, mid))
	return tip + "  %s　%d\n" % [label, int(roundf(mv))] + "  其余 7 类见角色页"


func _elem_tip_text(is_damage: bool) -> String:
	var tip := "属性伤害（按属性分池）\n" if is_damage else "属性抗性（按属性记录）\n"
	var pf: Dictionary = _unit.get("profile", {})
	var extra_pf: Dictionary = _extra.get("profile", {})
	if extra_pf.is_empty():
		extra_pf = _extra
	var talents: Array = pf.get("talents", extra_pf.get("talents", []))
	var main_internal := String(pf.get("main_internal", extra_pf.get("main_internal", "")))
	var pool: Dictionary = {}
	if is_damage:
		for elem in TALENT_DB.ELEMENTS:
			var m := TALENT_DB.affinity_mult(talents, String(elem))
			if m > 0.0:
				pool[String(elem)] = m
		if main_internal == "jinli_fire":
			pool["fire"] = float(pool.get("fire", 0.0)) + 0.5
		elif main_internal == "youxu_ice":
			pool["ice"] = float(pool.get("ice", 0.0)) + 0.5
	else:
		var res_pool: Dictionary = _unit.get("elem_resist", {})
		for eid2 in res_pool:
			if float(res_pool[eid2]) != 0.0:
				pool[String(eid2)] = float(res_pool[eid2])
	var any := false
	for elem in TALENT_DB.ELEMENTS:
		var eid := String(elem)
		if is_damage:
			if not pool.has(eid):
				continue
			any = true
			tip += "  %s　+%d%%\n" % [String(TALENT_DB.ELEMENT_NAMES[eid]),
				int(roundf(float(pool[eid]) * 100.0))]
		elif not pool.is_empty():
			if not pool.has(eid):
				continue
			any = true
			# elem_resist 存的是百分点（如 20 / -30），不能再 ×100 否则显示 2000%/-3000%。
			tip += "  %s　%d%%\n" % [String(TALENT_DB.ELEMENT_NAMES[eid]),
				int(roundf(float(pool[eid])))]
		else:
			any = true
			tip += "  %s　0%%\n" % String(TALENT_DB.ELEMENT_NAMES[eid])
	if not any:
		tip += "  无"
	return tip.rstrip("\n")


func _stat_line(key: String) -> String:
	var label := String(DERIVED.LABELS.get(key, key))
	if key == "hp" or key == "mp":
		return "%s %d/%d" % [label,
			int(roundf(float(_unit.get(key, 0.0)))),
			int(roundf(float(_unit.get(key + "_max", _unit.get(key, 0.0)))))]
	if key == "practice":
		return "实战 %d" % int(roundf(float(_unit.get("practice", 0.0))))
	var v := float(_unit.get(key, 0.0))
	if DERIVED.PERCENT_IDS.has(key):
		return "%s %d%%" % [label, int(roundf(v))]
	return "%s %d" % [label, int(roundf(v))]


## 古风角纹 + 六维雷达（总览页）；Tab 分隔线。
func _draw_art() -> void:
	var ci := _art as CanvasItem
	var gold := Color("c9a86a")
	var dim := Color(0.72, 0.58, 0.36, 0.35)
	# 四角回纹小折线（相对内容页）
	for sx in [0.0, BOX.size.x]:
		for sy in [BOX.size.y - CONTENT_TOP]:
			var dx := 1.0 if sx == 0.0 else -1.0
			var dy := -1.0
			ci.draw_line(Vector2(sx + dx * 6, sy + dy * 14), Vector2(sx + dx * 6, sy + dy * 6), gold, 1.5)
			ci.draw_line(Vector2(sx + dx * 6, sy + dy * 6), Vector2(sx + dx * 14, sy + dy * 6), gold, 1.5)
	# 总览页分栏线
	if _current_tab == 0:
		ci.draw_line(Vector2(202, 0), Vector2(202, BOX.size.y - CONTENT_TOP - 6), dim, 1.0)
		ci.draw_line(Vector2(10, 196), Vector2(198, 196), dim, 1.0)
		var cy := RADAR_CENTER.y - CONTENT_TOP
		for ring in [0.33, 0.66, 1.0]:
			var pts := PackedVector2Array()
			for i in 6:
				var a := -PI / 2.0 + float(i) * TAU / 6.0
				pts.append(Vector2(RADAR_CENTER.x, cy) + Vector2(cos(a), sin(a)) * 42.0 * float(ring))
			pts.append(pts[0])
			ci.draw_polyline(pts, dim, 1.0)
		var six: Dictionary = _unit.get("six", {})
		var vals := PackedFloat32Array()
		for k in ["strength", "agility", "constitution", "wisdom", "fortune", "will"]:
			vals.append(clampf(float(six.get(String(k), 10.0)) / 20.0, 0.08, 1.0))
		var poly := PackedVector2Array()
		for i in 6:
			var a := -PI / 2.0 + float(i) * TAU / 6.0
			poly.append(Vector2(RADAR_CENTER.x, cy) + Vector2(cos(a), sin(a)) * 42.0 * vals[i])
		for i in 6:
			ci.draw_line(Vector2(RADAR_CENTER.x, cy),
				Vector2(RADAR_CENTER.x, cy) + Vector2(cos(-PI / 2.0 + float(i) * TAU / 6.0),
				sin(-PI / 2.0 + float(i) * TAU / 6.0)) * 42.0, dim, 1.0)
		ci.draw_colored_polygon(poly, Color("b89660", 0.35))
		var poly_line := poly.duplicate()
		poly_line.append(poly[0])
		ci.draw_polyline(poly_line, Color("f2cf6a"), 1.6)


# ==================== 自检接口 ====================

func debug_box_rect() -> Rect2:
	if _box == null:
		return Rect2()
	return _box.get_global_rect()


func debug_blur_enabled() -> bool:
	return _blur != null and is_instance_valid(_blur) \
		and _blur.material != null and _blur.visible


func debug_blur_step() -> float:
	return BLUR_STEP


func debug_slots() -> Dictionary:
	return {
		"equip_capacity": EQUIP_SLOTS.size(),
		"talent_capacity": TALENT_SLOTS,
		"martial_capacity": MARTIAL_SLOTS,
		"equip_filled": int(_slot_filled.get("equip", 0)),
		"talent_filled": int(_slot_filled.get("talent", 0)),
		"martial_filled": int(_slot_filled.get("martial", 0)),
		"equip_slots": _equip_slots.size(),
		"talent_slots": _talent_slots.size(),
		"martial_slots": _martial_slots.size(),
	}


func debug_scroll_modes() -> Dictionary:
	return {
		"talent_h": int(_talent_scroll.horizontal_scroll_mode),
		"talent_v": int(_talent_scroll.vertical_scroll_mode),
		"martial_h": int(_martial_scroll.horizontal_scroll_mode),
		"martial_v": int(_martial_scroll.vertical_scroll_mode),
	}


func debug_fold() -> Dictionary:
	# 三 Tab 版不再有折叠，但保留接口兼容自检（advanced_count=0，视图恒为收起）。
	return {"advanced_visible": false, "advanced_count": 0}


func debug_tip() -> Dictionary:
	return {"visible": _tip.visible, "title": _tip_title.text, "body": _tip_body.text,
		"w": _tip.size.x, "h": _tip.size.y,
		"body_w": _tip_body.size.x, "body_h": _tip_body.size.y,
		"lines": _tip_body.get_line_count()}


func debug_layout() -> Dictionary:
	return {
		"portrait": {"x": PORTRAIT_RECT.position.x, "y": PORTRAIT_RECT.position.y,
			"w": PORTRAIT_RECT.size.x, "h": PORTRAIT_RECT.size.y},
		"radar_center": {"x": RADAR_CENTER.x, "y": RADAR_CENTER.y},
		"six_title_y": SIX_TITLE_Y,
		# 力量/悟性标签顶边（页内坐标），用于自检与雷达保持间距
		"six_top_label_y": RADAR_CENTER.y - CONTENT_TOP - 44.0 - 7.0 + SIX_LABEL_TOP_DY,
		"six_bottom_label_y": RADAR_CENTER.y - CONTENT_TOP + 44.0 - 7.0 + SIX_LABEL_BOTTOM_DY,
		"equip_icon_size": EQUIP_ICON_SIZE,
		"talent_cols": TALENT_COLS,
		"scrollbar_hidden": _scrollbar_hidden,
		"portrait_frame": _portrait_frame != null,
		"tab_y": TAB_Y,
		"content_top": CONTENT_TOP,
		"core_cols": CORE_COLS,
		"martial_slot_size": MARTIAL_SLOT_SIZE,
		"martial_scroll_h": MARTIAL_SCROLL_H,
		# 武学行底边（页内坐标），须显著小于内容页高，避免压出面板下边框。
		"martial_bottom": 232.0 + MARTIAL_SCROLL_H,
		"page_h": BOX.size.y - CONTENT_TOP,
		"talent_title_y": TALENT_TITLE_Y,
		"talent_y": TALENT_SCROLL_Y,
		"talent_h": TALENT_SCROLL_H,
		"talent_v_sep": TALENT_V_SEP,
		"martial_h_sep": MARTIAL_H_SEP,
		"equip_cell": EQUIP_CELL,
		"equip_side_gap": 60.0,
		"martial_badge_overlay": _martial_badge_layer != null,
		# 2026-12-20：提示行金色标签 + 右对齐「—」；头像框不变但人物裁剪放大。
		"detail_hint_rows": _detail_hint_rows.size(),
		"portrait_zoom": _portrait != null and _portrait.clip_contents,
	}


## 自检用：空槽是否放了品类占位图标（与角色页装备栏一致）。
func debug_equip_placeholders() -> Array:
	return _equip_placeholders.duplicate()


## 自检用：背包/秘宝空槽是否移到右侧且与主格拉开距离。
func debug_equip_layout() -> Dictionary:
	var main_right := 104.0 + 4.0 * EQUIP_CELL + 3.0 * 8.0
	var bag_x := main_right + 60.0
	return {"main_cols": 4, "main_rows": 3, "main_right": main_right,
		"bag_x": bag_x, "gap": bag_x - main_right, "side_slots": ["bag", "relic"]}


func debug_talent_tags() -> Array:
	return _talent_tag_info.duplicate(true)


func debug_equip_colors() -> Array:
	return _equip_quality_colors.duplicate(true)


## 自检用：三 Tab 结构。
func debug_tabs() -> Dictionary:
	return {
		"count": _tab_pages.size(),
		"current": _current_tab,
		"visible_page": _visible_tab_index(),
		"tab_y": TAB_Y,
	}


func _visible_tab_index() -> int:
	for i in _tab_pages.size():
		if (_tab_pages[i] as Control).visible:
			return i
	return -1


func debug_core_keys() -> Array:
	return CORE_KEYS.duplicate()


func debug_detail_keys() -> Array:
	return DETAIL_KEYS.duplicate()


func debug_martial_marks() -> Array:
	return _martial_mark_info.duplicate(true)


func debug_martial_colors() -> Array:
	return _martial_quality_colors.duplicate(true)


## 自检用：给定武学 id 与当前主内功，返回实时角标分类。
func debug_badge_kind_of(mid: String, main_internal: String) -> String:
	return _badge_kind_of(mid, main_internal)


## 自检用：武学角标是否按参考图贴纸绘制（矩形全名/红竖条 + 白字描边重数）。
## 自检用：三行提示行的表现形式（金色标签 + 右对齐「—」+ 悬停详情）。
func debug_detail_hints() -> Dictionary:
	var out: Dictionary = {}
	for key in _detail_hint_rows:
		var d: Dictionary = _detail_hint_rows[key] as Dictionary
		var name_l: Label = d.get("name") as Label
		var val_l: Label = d.get("value") as Label
		out[String(key)] = {
			"name": name_l.text if name_l != null else "",
			"name_color": d.get("name_color", Color()),
			"value": val_l.text if val_l != null else "",
			"align": int(val_l.horizontal_alignment) if val_l != null else -1,
			"detail": String(_detail_hint_info.get(String(key), "")),
		}
	return out


func debug_portrait_zoom() -> Dictionary:
	var tex: Texture2D = _portrait.texture if _portrait != null else null
	var region := Rect2()
	if tex is AtlasTexture:
		region = (tex as AtlasTexture).region
	return {
		"frame": {"w": PORTRAIT_RECT.size.x, "h": PORTRAIT_RECT.size.y},
		"zoom_applied": _portrait != null and _portrait.clip_contents,
		"texture_region": {"w": region.size.x, "h": region.size.y},
		"tex_size": {"w": tex.get_width() if tex != null else 0,
			"h": tex.get_height() if tex != null else 0},
	}


func debug_martial_badges() -> Array:
	var out: Array = []
	for i in _martial_decor.size():
		var d: Dictionary = _martial_decor[i] as Dictionary
		var badge: MartialBadge = d.get("badge") as MartialBadge
		if badge == null:
			continue
		var m: Dictionary = badge.marks()
		if not String(m.get("kind", "")).is_empty():
			out.append(m)
	return out


## 自检用：主内功阴阳调映射 + 当前面板显示值。
func debug_internal_nature() -> Dictionary:
	var cur := ""
	if _labels.has("internal_type"):
		cur = (_labels["internal_type"] as Label).text
	return {"map": INTERNAL_NATURE.duplicate(true), "current": cur}

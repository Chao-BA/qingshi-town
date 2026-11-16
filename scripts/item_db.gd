class_name ItemDB
extends RefCounted
## 物品定义表（数据驱动）：id → 名称 / 描述 / 堆叠上限 / 像素图标
## 图标用字符画现画（与角色贴图同一套做法），不依赖额外美术素材

const SCALE := 4          # 每个字符像素放大倍数（8×8 → 32×32）
const MAX_STACK := 99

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
}

static var _tex_cache := {}


static func has_item(id: String) -> bool:
	return ITEMS.has(id)


static func display_name(id: String) -> String:
	return String(ITEMS.get(id, {}).get("name", id))


static func description(id: String) -> String:
	return String(ITEMS.get(id, {}).get("desc", ""))


## 图标纹理（8×8 字符画放大 4 倍，最近邻采样），按 id 缓存
static func icon(id: String) -> Texture2D:
	if _tex_cache.has(id):
		return _tex_cache[id]
	var def: Dictionary = ITEMS.get(id, {})
	if def.is_empty():
		return null
	var art: Array = def["px"]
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

extends RefCounted
## 河床双网格 / 水体覆盖层公共坐标口径（编辑器与游戏共用，避免两边漂移）。
##
## 布局 rows[y][x] ↔ 掩码格 mask(x,y) ↔ 草格 (gx=x, gy=y)，格心 (32(x-y), 16(x+y))。
## 河床 16 格瓦片落在双网格覆盖点，位于 RiverbedTiles 层（position=(-32,0)）的 cell (a,b)：
##   掩码 T=1/R=2/B=4/L=8 由四邻掩码格决定，与交接包 render_full_water_preview.py 的
##   (p,q-1)/(p+1,q)/(p,q+1)/(p-1,q) 逐一等价（bed[i][j] = rows[j][i] 转置后）。
## 水体 32 帧 RGBA 覆盖层纹理：canvas = 32*(h+w)+48 × 16*(h+w)+48，
##   bed[i][j] 草格中心在纹理 (32(i-j)+OX+32, 16(i+j)+OY+16)，
##   OX=32*(h-1)+24, OY=24（h=布局行数、w=列数）；挂场景时整体平移 water_origin(h)。

const MARGIN := 24.0
const FRAME_STEP := 0.12
const FRAME_COUNT := 32

static func water_canvas_size(h: int, w: int) -> Vector2i:
	return Vector2i(int(32 * (h + w) + MARGIN * 2), int(16 * (h + w) + MARGIN * 2))


static func water_origin(h: int) -> Vector2i:
	var ox := 32 * (h - 1) + MARGIN
	return Vector2i(-int(ox + 32), -int(MARGIN + 16))


## 布局行数组 rows[y][x]（'1'=河道，其余=岸）→ 交接包口径 bed[i][j]（转置：i=x, j=y）
static func bed_from_rows(rows: Array) -> Array:
	var h := rows.size()
	var w := 0
	for r in rows:
		w = maxi(w, String(r).length())
	var bed: Array = []
	for i in w:
		var line := ""
		for j in h:
			var s := String(rows[j])
			line += "1" if i < s.length() and s.substr(i, 1) == "1" else "0"
		bed.append(line)
	return bed


## 覆盖点 cell (a,b) 的 16 格掩码；mask_set 是 Vector2i(x,y) 的字典/集合
static func tile_mask_at(mask_set, a: int, b: int) -> int:
	var m := 0
	if mask_set.has(Vector2i(a, b)):
		m |= 1   # T
	if mask_set.has(Vector2i(a + 1, b)):
		m |= 2   # R
	if mask_set.has(Vector2i(a + 1, b + 1)):
		m |= 4   # B
	if mask_set.has(Vector2i(a, b + 1)):
		m |= 8   # L
	return m


static func atlas_for(m: int) -> Vector2i:
	return Vector2i(m % 4, int(m / 4))


## 烘焙出的水层 PNG 还没被 Godot 编辑器导入（没有 .import）时，load() 会失败；
## 直接从磁盘读成 ImageTexture，保证刚烘焙完即可在编辑器预览与游戏里立即显示。
static func load_water_frame(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var real := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(real):
		var img := Image.load_from_file(real)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

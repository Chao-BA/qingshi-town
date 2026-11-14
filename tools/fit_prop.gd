extends SceneTree
## 测量精灵的“接地菱形”（图片里建筑与地面接触的那个 2:1 菱形），
## 并给出严格贴合格子所需的 scale / position 参数。
## 用法：godot --headless --path . --script res://tools/fit_prop.gd -- <图片> <fw> <fh>
##   fw/fh = footprint 占格。输出：接地菱形四角、实测斜率、推荐 sx/sy、W、alignX

const HW := 32.0
const HH := 16.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path: String = args[0] if args.size() > 0 else "res://assets/hall_base.png"
	var fw: int = int(args[1]) if args.size() > 1 else 8
	var fh: int = int(args[2]) if args.size() > 2 else 2

	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	print("IMAGE ", path, "  ", w, "x", h, "   footprint ", fw, "x", fh)

	# 每列最低的“实心”像素（可选亮度过滤：排除软阴影）
	var lum_min: float = float(args[3]) if args.size() > 3 else 0.0
	var bottom := []
	bottom.resize(w)
	for x in w:
		var by := -1
		for y in range(h - 1, -1, -1):
			var px := img.get_pixel(x, y)
			if px.a > 0.05 and px.get_luminance() >= lum_min:
				by = y
				break
		bottom[x] = by
	if lum_min > 0.0:
		print("亮度过滤 >=", lum_min)

	# 最低点 = 南顶点
	var yS := -1
	for x in w:
		if int(bottom[x]) > yS:
			yS = int(bottom[x])
	var xs: Array[int] = []
	for x in w:
		if int(bottom[x]) == yS:
			xs.append(x)
	var xS := float(xs[xs.size() / 2])

	# 从南顶点向两侧走，只有斜率接近 ±0.5 的列才算“接地棱”
	var tol := 0.55
	var left_pts: Array[Vector2] = []
	var right_pts: Array[Vector2] = []
	var bad := 0
	for i in range(1, w):
		var x := int(xS) - i
		if x < 0:
			break
		var d := float(bottom[x]) - float(bottom[x + 1])
		if absf(d + 0.5) <= tol:
			left_pts.append(Vector2(x, float(bottom[x])))
			bad = 0
		else:
			bad += 1
			if bad >= 4:
				break
	bad = 0
	for i in range(1, w):
		var x := int(xS) + i
		if x >= w:
			break
		var d := float(bottom[x]) - float(bottom[x - 1])
		if absf(d + 0.5) <= tol:
			right_pts.append(Vector2(x, float(bottom[x])))
			bad = 0
		else:
			bad += 1
			if bad >= 4:
				break

	print("南顶点 x=", xS, " y=", yS, "   左棱列数=", left_pts.size(), " 右棱列数=", right_pts.size())
	if left_pts.size() < 4 or right_pts.size() < 4:
		print("FAIL 接地棱太短，无法拟合")
		quit(1)
		return

	var l := _fit(left_pts)
	var r := _fit(right_pts)
	print("左棱 斜率=", snappedf(l.x, 0.0001), " 截距=", snappedf(l.y, 0.01),
		"   右棱 斜率=", snappedf(r.x, 0.0001), " 截距=", snappedf(r.y, 0.01))

	# 两棱交点 = 精确南顶点
	var sx := (r.y - l.y) / (l.x - r.x)
	var sy := l.x * sx + l.y

	# 左右端点 = 接地菱形的东西顶点
	var wx := left_pts[left_pts.size() - 1].x
	var wy := l.x * wx + l.y
	var ex := right_pts[right_pts.size() - 1].x
	var ey := r.x * ex + r.y
	var base_w := ex - wx
	var base_h := absf(l.x) * base_w * 0.5 + absf(r.x) * base_w * 0.5

	print("接地菱形：W角=(%.1f,%.1f)  S角=(%.1f,%.1f)  E角=(%.1f,%.1f)" % [wx, wy, sx, sy, ex, ey])
	print("  实测宽=%.2f px   实测高(按两棱斜率)=%.2f px  高宽比=%.4f（理论 0.5）" % [base_w, base_h, base_h / base_w])

	# 目标：footprint 菱形宽=(fw+fh)*HW，高=(fw+fh)*HH
	var target_w := float(fw + fh) * HW
	var target_h := float(fw + fh) * HH
	var sx_scale := target_w / base_w
	var sy_scale := target_h / base_h
	print("推荐 sx=%.6f  sy=%.6f   （sx/sy=%.4f，理想应为 1.0）" % [sx_scale, sy_scale, sx_scale / sy_scale])
	print("  → display_w = %.2f   display_h = %.2f" % [base_w * sx_scale, float(h) * sy_scale])
	print("  → alignX = %.6f   （S角 x / 图宽）" % (sx / float(w)))
	print("  → 贴图 S角 在图片坐标 (%.2f, %.2f)；渲染时该点须落在 footprint 南顶点" % [sx, sy])
	quit(0)


## 最小二乘拟合 y = a*x + b，返回 Vector2(a, b)
func _fit(pts: Array[Vector2]) -> Vector2:
	var n := float(pts.size())
	var mx := 0.0
	var my := 0.0
	for p in pts:
		mx += p.x
		my += p.y
	mx /= n
	my /= n
	var sxy := 0.0
	var sxx := 0.0
	for p in pts:
		sxy += (p.x - mx) * (p.y - my)
		sxx += (p.x - mx) * (p.x - mx)
	var a := sxy / sxx
	return Vector2(a, my - a * mx)

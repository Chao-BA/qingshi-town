extends SceneTree
## 验证 IsoProp 的等距轴仿射缩放：msx=1,msy=1.5 时
##   A·e1=msx·e1, A·e2=msy·e2（方向不变、只变长度）
## 用法: godot --headless --path . --script res://tools/_verify_affine.gd

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var cases: Array[Vector2] = [Vector2(1, 1), Vector2(1, 1.5), Vector2(1.5, 1), Vector2(1.3474, 1.4587)]
	for c in cases:
		var msx: float = c.x
		var msy: float = c.y
		var a11: float = (msx + msy) / 2.0
		var a12: float = msx - msy
		var a21: float = (msx - msy) / 4.0
		var a22: float = (msx + msy) / 2.0
		# e1=(32,16), e2=(-32,16)
		var e1: Vector2 = Vector2(32, 16)
		var e2: Vector2 = Vector2(-32, 16)
		var a_e1: Vector2 = Vector2(a11 * e1.x + a12 * e1.y, a21 * e1.x + a22 * e1.y)
		var a_e2: Vector2 = Vector2(a11 * e2.x + a12 * e2.y, a21 * e2.x + a22 * e2.y)
		var want_e1: Vector2 = e1 * msx
		var want_e2: Vector2 = e2 * msy
		var ok1 := a_e1.distance_to(want_e1) < 0.01
		var ok2 := a_e2.distance_to(want_e2) < 0.01
		# 角度：A·e1 与 A·e2 的斜率是否仍为 0.5 / -0.5
		var s1 := a_e1.y / a_e1.x
		var s2 := a_e2.y / a_e2.x
		print("msx=%.4f msy=%.4f | A.e1=(%.2f,%.2f) want=(%.2f,%.2f) %s | slope1=%.3f slope2=%.3f %s" % [
			msx, msy, a_e1.x, a_e1.y, want_e1.x, want_e1.y, "OK" if ok1 else "FAIL",
			s1, s2, "OK" if (ok1 and ok2 and absf(s1 - 0.5) < 0.01 and absf(s2 + 0.5) < 0.01) else "FAIL"])
	quit()

# PROPS 布局存档 · 「村口初版」（含 2×8 大型厅堂）

> 存档时间：2026-11-14
> 恢复方式：把下面代码块里 `var PROPS := [ ... ]` 整段复制回 `main.gd` 的同名位置即可。
> 也可用 git 回滚：`git checkout 43b94da -- main.gd`

```gdscript
var PROPS := [
	{"name": "古树", "src": "res://assets/tree.png", "x": 2, "y": 0, "W": 104.0, "alignX": 0.5109, "block": true,
		"fade": true, "fadeAlpha": 0.5},
	{"name": "古树", "src": "res://assets/tree.png", "x": 14, "y": 0, "W": 112.0, "alignX": 0.5109, "block": true,
		"fade": true, "fadeAlpha": 0.5},
	{"name": "古树", "src": "res://assets/tree.png", "x": 1, "y": 5, "W": 112.0, "alignX": 0.5109, "block": true,
		"fade": true, "fadeAlpha": 0.5},
	{"name": "古树", "src": "res://assets/tree.png", "x": 0, "y": 11, "W": 104.0, "alignX": 0.5109, "block": true,
		"fade": true, "fadeAlpha": 0.5},
	{"name": "古树", "src": "res://assets/tree.png", "x": 14, "y": 11, "W": 112.0, "alignX": 0.5109, "block": true,
		"fade": true, "fadeAlpha": 0.5},
	{"name": "古树", "src": "res://assets/tree.png", "x": 6, "y": 14, "W": 112.0, "alignX": 0.5109, "block": true,
		"fade": true, "fadeAlpha": 0.5},
	{"name": "山石", "src": "res://assets/rock.png", "x": 6, "y": 5, "W": 96.0, "alignX": 0.526, "block": true},
	{"name": "山石", "src": "res://assets/rock.png", "x": 12, "y": 8, "W": 96.0, "alignX": 0.526, "block": true},
	{"name": "山石", "src": "res://assets/rock.png", "x": 3, "y": 10, "W": 96.0, "alignX": 0.526, "block": true},
	{"name": "茅草民居", "src": "res://assets/cottage2.png", "x": 8, "y": 5, "W": 120.0, "alignX": 0.4364,
		"fw": 2, "fh": 2, "block": true, "fade": true, "fadeAlpha": 0.34},
	{"name": "茅草民居", "src": "res://assets/cottage2.png", "x": 13, "y": 11, "W": 120.0, "alignX": 0.4364,
		"fw": 2, "fh": 2, "block": true, "fade": true, "fadeAlpha": 0.34},
	# 大型厅堂（2×8）：基座（石基+墙体，永远不透明，带碰撞）+ 屋顶（单独一层，被遮挡时渐隐）
	#   两层锚点相同；屋顶用画布坐标映射偏移叠放到墙上
	{"name": "大厅基座", "src": "res://assets/hall_base.png", "x": 14, "y": 2, "W": 535.0, "alignX": 0.6877,
		"fw": 8, "fh": 2, "block": true, "solid": true},
	{"name": "大厅屋顶", "src": "res://assets/hall_roof.png", "x": 14, "y": 2, "W": 531.0, "alignX": 0.6853,
		"fw": 8, "fh": 2, "block": false, "fade": true, "fadeAlpha": 0.3, "yOff": -102.3}
]
```

## 摆放位置一览

| 物件 | 锚点格 | 覆盖范围 | 占格 |
|---|---|---|---|
| 古树 ×6 | (2,0) (14,0) (1,5) (0,11) (14,11) (6,14) | 单格 | 1×1 |
| 山石 ×3 | (6,5) (12,8) (3,10) | 单格 | 1×1 |
| 茅草民居 ×2 | (8,5) (13,11) | (7..8,4..5) (12..13,10..11) | 2×2 |
| 大厅基座+屋顶 | (14,2) | (7..14,1..2) | 8×2 |

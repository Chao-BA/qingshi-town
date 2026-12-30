extends RefCounted

## JSON 数据表通用加载器。
## Godot 的 JSON.parse_string 会把整数 15 读回成 float 15.0；本加载器以 LEGACY 表
## 作类型模板，递归地把「整数值的 float」还原成 int，保证从 JSON 读回的表与
## 原 const 表逐字段类型一致（0.5 / 1.0 这类真小数、bool、字符串不受影响）。
## 文件缺失 / 解析失败 / 空表 → 回退 LEGACY 副本，游戏不崩。

static func load_table(path: String, legacy: Dictionary) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("JSONTable: open failed, using legacy -> " + path)
		return legacy.duplicate(true)
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary) or (parsed as Dictionary).is_empty():
		push_warning("JSONTable: empty/invalid, using legacy -> " + path)
		return legacy.duplicate(true)
	return _restore_types(parsed, legacy)


static func _restore_types(v: Variant, tpl: Variant) -> Variant:
	if v is Dictionary and tpl is Dictionary:
		var out := {}
		for k in (v as Dictionary).keys():
			out[k] = _restore_types((v as Dictionary)[k], (tpl as Dictionary).get(k, null))
		return out
	if v is Array and tpl is Array:
		var out: Array = []
		var ta := tpl as Array
		for i in (v as Array).size():
			out.append(_restore_types((v as Array)[i], ta[i] if i < ta.size() else null))
		return out
	if v is float and tpl is int:
		var fl := v as float
		if is_equal_approx(fl, floorf(fl)) and absf(fl) < 9000000000000000.0:
			return int(fl)
	return v

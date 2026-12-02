class_name SaveGame
extends RefCounted
## 存档读写：一句话存进 user://save.json。
##
## 只存"和开局不一样的东西"：地图名 + 角色位置 + 背包 + 已拾取物件名 + 任务状态。
## 不存的东西（故意的）：相机视角（已有 user://view.cfg，各管各的）、
## 地表/建筑布局（那是 res:// 里的关卡文件，不是存档）。
##
## 为什么用 node 名记录"已拾取"：物件实例名形如「包子_13_8」（名字 + 锚点格），
## 只要关卡布局不变就一定对得上；布局一改坐标变了，旧存档这条自然失效，
## 比存下标安全得多。

const PATH := "user://save.json"
const VERSION := 1

## 自检时改成临时文件，别动玩家的真档
static var override_path := ""


static func path() -> String:
	return override_path if override_path != "" else PATH


static func exists() -> bool:
	return FileAccess.file_exists(path())


static func load_data() -> Dictionary:
	if not exists():
		return {}
	var f := FileAccess.open(path(), FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var d: Variant = JSON.parse_string(txt)
	if d is Dictionary:
		return d
	push_warning("存档解析失败，按新档处理：" + path())
	return {}


static func write_data(d: Dictionary) -> bool:
	var f := FileAccess.open(path(), FileAccess.WRITE)
	if f == null:
		push_error("存档写不进去：" + path())
		return false
	f.store_string(JSON.stringify(d, "\t"))
	f.close()
	return true


static func erase() -> void:
	if not exists():
		return
	var p := path()
	var dir := DirAccess.open(p.get_base_dir())
	if dir != null:
		dir.remove(p.get_file())

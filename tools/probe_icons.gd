## 探针：确认 ItemDB.icon() 现在加载的是真 PNG 而不是字符画回退
extends SceneTree

func _init() -> void:
	var ids := ["stone_piece", "herb", "dry_ration", "copper_coin", "baozi",
		"old_letter", "wild_veg", "firewood", "mushroom", "straw_shoes", "basket"]
	for id in ids:
		var p: String = "res://assets/icons/" + id + ".png"
		var exists: bool = ResourceLoader.exists(p)
		var tex: Texture2D = null
		if exists:
			tex = load(p) as Texture2D
		var from_db: Texture2D = ItemDB.icon(id)
		var png_size: Vector2i = Vector2i.ZERO if tex == null else Vector2i(tex.get_width(), tex.get_height())
		print(id, " png=", exists,
			" pngsize=", png_size,
			" dbsize=", Vector2i(from_db.get_width(), from_db.get_height()),
			" same=", (tex == from_db))
	quit(0)

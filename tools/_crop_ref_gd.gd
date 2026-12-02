extends SceneTree
func _init():
    var img = Image.load_from_file("C:/Users/Nitongle/Documents/Tencent Files/2193094600/nt_qq/nt_data/Pic/2026-11/Ori/b7d8c8d9ae8ada361ca793db984ed255.jpg")
    print("ref size ", img.get_size())
    var c1 = img.duplicate()
    c1.crop(Rect2i(20,60,220,150))
    c1.resize(c1.get_width()*4, c1.get_height()*4, Image.INTERPOLATE_NEAREST)
    var e1 = c1.save_png("C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render/_ref_grass_crop1.png")
    print("save1 err=", e1)
    quit()

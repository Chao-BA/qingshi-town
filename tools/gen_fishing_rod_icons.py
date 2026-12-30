"""按竹钓鱼竿图标的构图生成三把品质钓竿图标（32×32、低饱和无黑描边）。"""
from PIL import Image
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "icons", "fishing_rod.png")
OUT = os.path.join(ROOT, "assets", "icons")

BASE = {
    (148, 174, 128): "shaft_hi",
    (92, 126, 84): "shaft_lo",
    (226, 212, 180): "grip",
    (118, 128, 132): "line",
}

VARIANTS = {
    "fishing_rod_green": {
        "shaft_hi": (126, 178, 132), "shaft_lo": (70, 132, 98),
        "grip": (196, 164, 104), "line": (156, 168, 152),
    },
    "fishing_rod_blue": {
        "shaft_hi": (116, 108, 122), "shaft_lo": (72, 64, 80),
        "grip": (132, 168, 190), "line": (172, 190, 204),
    },
    "fishing_rod_purple": {
        "shaft_hi": (206, 204, 198), "shaft_lo": (150, 150, 158),
        "grip": (176, 148, 188), "line": (220, 208, 182),
    },
}

im = Image.open(SRC).convert("RGBA")
for name, pal in VARIANTS.items():
    out = Image.new("RGBA", im.size)
    px = []
    for r, g, b, a in im.getdata():
        role = BASE.get((r, g, b))
        if role is None:
            px.append((r, g, b, a))
        else:
            nr, ng, nb = pal[role]
            px.append((nr, ng, nb, a))
    out.putdata(px)
    path = os.path.join(OUT, name + ".png")
    out.save(path)
    print("wrote", path)

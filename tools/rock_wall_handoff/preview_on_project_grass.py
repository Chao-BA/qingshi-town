"""把 rock_wall_tileset_iso_v3 的 14 件素材按 64x32 网格摆到项目自制草地上做 1x 视觉验收。
不改正式地图，只出 render/校验_岩壁素材_项目草地.png。
"""
import json
import sys
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
KIT = ROOT / "tools/rock_wall_handoff/rock_wall_tileset_iso_v3"
sys.path.insert(0, str(KIT))
import generate_rock_wall_set as gen  # noqa: E402

MANIFEST = json.loads((KIT / "rockset_manifest.json").read_text(encoding="utf-8"))

# 与 generate_rock_wall_set.main() 同参数，取裁剪前的虚拟 bbox 以反推格心锚点
WALL_SPECS = {
    "wall_straight_u_2cell": ([(0, 0), (1, 0)], 404, "wall"),
    "wall_straight_v_2cell": ([(0, 0), (0, 1)], 505, "wall"),
    "wall_long_u_4cell": ([(0, 0), (1, 0), (2, 0), (3, 0)], 414, "wall"),
    "wall_long_v_4cell": ([(0, 0), (0, 1), (0, 2), (0, 3)], 515, "wall"),
    "corner_turn_left": ([(0, 0), (1, 0), (1, 1)], 606, "wall"),
    "corner_turn_right": ([(0, 0), (0, 1), (1, 1)], 707, "wall"),
    "corner_outer_convex": ([(0, 0), (1, 0), (0, 1)], 808, "wall"),
    "corner_inner_concave": ([(0, 0), (1, 1)], 909, "wall"),
    "wall_end_cap": ([(0, 0)], 1010, "end"),
    "wall_end_cap_low": ([(-1, 0), (0, 0)], 1111, "end"),
}
VIRTUAL_BBOX = {}
for _name, (_cells, _seed, _style) in WALL_SPECS.items():
    VIRTUAL_BBOX[_name] = gen.render_mass(_cells, _style, _seed, _style).getbbox()
GRASS = Image.open(ROOT / "assets/tiles_grass_new.png").convert("RGBA")
HW, HH = 32, 16

# 12x9 草地，固定变体（避免纯色一片）
GW, GH = 14, 10
CANVAS_W = (GW + GH) * HW + 80
CANVAS_H = (GW + GH) * HH + 260
OX, OY = (GW * HW) + 40, 40


def cell_center(u, v):
    return (OX + HW * u - HW * v, OY + HH * u + HH * v)


def anchor_of(name, meta):
    """返回素材中 footprint (0,0) 格心的像素坐标（脚点）。"""
    w, h = meta["canvas"]
    if name.startswith("rock_pillar_"):
        bottom_margin = 0 if "low" in name or "mid" in name else 16
        return (w / 2.0, h - bottom_margin - 2.0)
    if name == "rubble_32x32":
        return (16.0, 24.0)
    # 多格件 crop_pad(im, pad=8)，虚拟原点 wc(0,0)=(300,250)
    bb = VIRTUAL_BBOX[name]
    return (308.0 - bb[0], 258.0 - bb[1])


def blit_grass(base, u, v, variant):
    cx, cy = cell_center(u, v)
    tile = GRASS.crop((variant * 64, 0, variant * 64 + 64, 32))
    base.alpha_composite(tile, (int(cx - HW), int(cy - HH)))


def main():
    base = Image.new("RGBA", (CANVAS_W, CANVAS_H), (30, 32, 28, 255))
    for v in range(GH):
        for u in range(GW):
            blit_grass(base, u, v, (u * 3 + v * 5) % 7)

    # [素材名, 锚点格(u,v)] —— 沿 +u 一排 + 沿 +v 一排 + 转角/端帽/散柱
    placements = [
        ("rock_pillar_low_64", (2, 2)),
        ("rock_pillar_mid_96", (4, 2)),
        ("rock_pillar_high_128", (6, 2)),
        ("wall_end_cap", (1, 5)),
        ("wall_straight_u_2cell", (2, 5)),
        ("wall_long_u_4cell", (5, 5)),
        ("wall_end_cap_low", (10, 5)),
        ("wall_straight_v_2cell", (2, 7)),
        ("wall_long_v_4cell", (4, 7)),
        ("corner_turn_left", (9, 2)),
        ("corner_turn_right", (10, 4)),
        ("corner_outer_convex", (9, 7)),
        ("corner_inner_concave", (11, 7)),
        ("rubble_32x32", (7, 4)),
    ]
    # 按脚点屏幕 y 排序（远的先画），多格件按 footprint 最深格 y 排
    def sort_key(item):
        name, (u, v) = item
        cells = MANIFEST["sprites"][name]["footprint_cells"]
        return max(cell_center(u + du, v + dv)[1] for du, dv in cells or [(0, 0)])

    for name, (u, v) in sorted(placements, key=sort_key):
        meta = MANIFEST["sprites"][name]
        im = Image.open(KIT / "sprites" / (name + ".png")).convert("RGBA")
        ax, ay = anchor_of(name, meta)
        cx, cy = cell_center(u, v)
        base.alpha_composite(im, (int(round(cx - ax)), int(round(cy - ay))))

    out = ROOT / "render/校验_岩壁素材_项目草地.png"
    base.save(out)
    print("saved", out, base.size)


if __name__ == "__main__":
    main()

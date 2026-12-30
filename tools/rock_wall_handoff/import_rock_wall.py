"""把 rock_wall_tileset_iso_v3 的 14 件素材按项目等距物件口径导入 assets/rock_wall/。

项目口径：物件锚点 (x,y) 是 footprint 最南格，占格向西北展开 (x-fw+1..x, y-fh+1..y)；
素材口径：cells 向 +u/+v 展开，(0,0) 是西北角。这里把多格墙件整体平移，
让最南格落在 (0,0) 后重渲染（同 seed，像素内容不变），再按 crop_pad 起点反推
精灵中锚点格心的像素坐标 (mox, moy)。原包 tools/rock_wall_handoff/... 不动。
"""
import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
KIT = ROOT / "tools/rock_wall_handoff/rock_wall_tileset_iso_v3"
OUT = ROOT / "assets/rock_wall"
sys.path.insert(0, str(KIT))
import generate_rock_wall_set as gen  # noqa: E402

MANIFEST = json.loads((KIT / "rockset_manifest.json").read_text(encoding="utf-8"))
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
NAMES = {
    "rock_pillar_low_64": "岩柱·低",
    "rock_pillar_mid_96": "岩柱·中",
    "rock_pillar_high_128": "岩柱·高",
    "wall_straight_u_2cell": "岩壁·直u2",
    "wall_straight_v_2cell": "岩壁·直v2",
    "wall_long_u_4cell": "岩壁·长u4",
    "wall_long_v_4cell": "岩壁·长v4",
    "corner_turn_left": "岩壁·左转",
    "corner_turn_right": "岩壁·右转",
    "corner_outer_convex": "岩壁·外凸",
    "corner_inner_concave": "岩壁·内凹",
    "wall_end_cap": "岩壁·端帽",
    "wall_end_cap_low": "岩壁·端帽低",
    "rubble_32x32": "碎石·岩",
}


def build():
    OUT.mkdir(parents=True, exist_ok=True)
    result = []
    for key, meta in MANIFEST["sprites"].items():
        src = KIT / "sprites" / (key + ".png")
        w, h = meta["canvas"]
        cells = meta["footprint_cells"]
        if key.startswith("rock_pillar_"):
            bm = 0 if ("low" in key or "mid" in key) else 16
            ax, ay = w / 2.0, h - bm - 2.0
            fw = fh = 1
            shutil.copy2(src, OUT / (key + ".png"))
        elif key == "rubble_32x32":
            ax, ay = 16.0, 24.0
            fw = fh = 1
            shutil.copy2(src, OUT / (key + ".png"))
        else:
            raw_cells, seed, style = WALL_SPECS[key]
            # 项目 footprint 是锚点 (0,0) 向西北展开的矩形 [-fw+1..0]×[-fh+1..0]，
            # 因此锚点格必须是 (max_u, max_v) 这个东南角，而不是 u+v 最大的那格：
            # 外凸件 [(0,0),(1,0),(0,1)] 的 (1,0)/(0,1) 同为 u+v=1，
            # 按旧「平局取 u 大」会把整块墙往西南错 1 格，蓝框对不上。
            ua = max(u for u, v in raw_cells)
            va = max(v for u, v in raw_cells)
            cells = [(u - ua, v - va) for u, v in raw_cells]
            im = gen.render_mass(cells, style, seed, style)
            bb0 = im.getbbox()
            canvas, _ = gen.crop_pad(im, pad=8)
            canvas.save(OUT / (key + ".png"))
            # crop_pad 起点 = (bb0[0]-8, bb0[1]-8)；wc(0,0)=(300,250)
            ax, ay = 308.0 - bb0[0], 258.0 - bb0[1]
            fw = ua - min(u for u, v in raw_cells) + 1
            fh = va - min(v for u, v in raw_cells) + 1
        multi = fw * fh > 1
        # iso_prop: multi 时精灵 (mox,moy) 落格心+(0,HH) → 要精灵 (ax,ay) 落格心，moy=ay+HH
        mox = ax
        moy = ay + (16.0 if multi else 0.0)
        # 2026-12-26 用户校准：外凸件原包东南角 (67,151) 让石块整体偏高、
        # 2×2 蓝框下半截空着；下移并居中到 (67,141)，石块底边坐进蓝框、
        # 底尖处留一小块蓝色。仅这一件特调，其余 13 件保持原包口径不变。
        if key == "corner_outer_convex":
            mox, moy = 67.0, 141.0
        # 2026-12-26 用户校准：岩柱·低贴图真实底尖 (30,63)，原锚点 moy=62
        # 让底尖落在格心、离 1×1 蓝框南顶点差 15px；改 50 下移 12px 坐进蓝框。
        if key == "rock_pillar_low_64":
            mox, moy = 32.0, 50.0
        block = key != "rubble_32x32"
        result.append({
            "key": key, "name": NAMES[key], "src": "res://assets/rock_wall/" + key + ".png",
            "canvas": [w, h] if not key in WALL_SPECS else [canvas.width, canvas.height],
            "fw": fw, "fh": fh, "multi": multi, "mox": round(mox, 2), "moy": round(moy, 2),
            "block": block,
        })
    (ROOT / "tools/rock_wall_handoff/rock_wall_props.json").write_text(
        json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
    for r in result:
        print(f"{r['name']:<10} {r['key']:<24} {r['canvas'][0]:>3}x{r['canvas'][1]:<3} "
              f"fw={r['fw']} fh={r['fh']} multi={str(r['multi']):<5} "
              f"mox={r['mox']:>6.2f} moy={r['moy']:>6.2f} block={r['block']}")


if __name__ == "__main__":
    build()

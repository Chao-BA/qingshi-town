#!/usr/bin/env python3
"""把网页等距编辑器导出的 JSON 同步进项目 assets/layout_v2.json。

用法（在项目根目录）：
    python tools/apply_editor_layout.py <导出的json路径> [--target assets/layout_v2.json]

做的事：校验字段/物件名/格子范围 → 备份现有 layout 到 render/layout_backups/ →
写入目标文件 → 打印物件清单，方便你看一眼再进游戏截图验收。
"""
import argparse
import json
import os
import shutil
import sys
from datetime import datetime

PROP_FIELDS = {"msx", "msy", "name", "x", "xOff", "y", "yOff"}
# 工作台这条老记录没有 sx/sy 快照（游戏走 -mox*msx 回退公式），属于合法缺字段；
# fw/fh 是 12-11 新增的逐物件占格（最小 1），只在改过时才由编辑器导出
OPTIONAL_FIELDS = {"ndy", "sx", "sy", "fw", "fh"}
TOP_FIELDS = {"h", "ox", "oy", "props", "rows", "spawn", "w"}
KNOWN_NAMES = {
    "工坊民居", "新民居", "棚屋", "民居墙体", "民居屋顶", "古树", "圆冠树",
    "巨石", "矿脉", "草药丛", "池塘", "桌子", "包子", "大陶缸", "工作台",
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src", help="网页编辑器导出的 JSON 文件")
    ap.add_argument("--target", default="assets/layout_v2.json")
    args = ap.parse_args()

    with open(args.src, encoding="utf-8") as f:
        d = json.load(f)

    # 1) 顶层字段
    missing = TOP_FIELDS - set(d)
    if missing:
        sys.exit(f"FAIL 顶层缺字段: {sorted(missing)}")
    w, h = int(d["w"]), int(d["h"])
    if w <= 0 or h <= 0:
        sys.exit("FAIL 地图尺寸非法")
    if len(d["rows"]) != h or any(len(r) != w for r in d["rows"]):
        sys.exit(f"FAIL rows 尺寸与 {w}x{h} 不符")

    # 2) 物件字段 / 名字 / 格范围
    for i, p in enumerate(d["props"]):
        miss = PROP_FIELDS - set(p)
        if miss:
            sys.exit(f"FAIL props[{i}] 缺字段: {sorted(miss)}")
        if p["name"] not in KNOWN_NAMES:
            sys.exit(f"FAIL props[{i}] 未知物件名: {p['name']}")
        x, y = int(p["x"]), int(p["y"])
        if not (0 <= x < w and 0 <= y < h):
            sys.exit(f"FAIL props[{i}] {p['name']} 格 ({x},{y}) 超出 {w}x{h}")
        for k in {"msx", "msy", "xOff", "yOff"} | (OPTIONAL_FIELDS & set(p)):
            if not isinstance(p[k], (int, float)):
                sys.exit(f"FAIL props[{i}].{k} 不是数字")
        for k in ("fw", "fh"):
            if k in p:
                fv = float(p[k])
                if fv < 1:
                    sys.exit(f"FAIL props[{i}].{k} 必须 ≥1（最小 1×1 格）")
                if fv != int(fv):
                    print(f"  提示: props[{i}] {p['name']} 的 {k}={fv} 是小数；"
                          f"游戏侧占格/碰撞目前按整数取整（int()），实际落地为 {int(fv)}")

    # 3) 备份 + 写入
    os.makedirs("render/layout_backups", exist_ok=True)
    if os.path.exists(args.target):
        stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        bak = f"render/layout_backups/{os.path.basename(args.target)}.{stamp}.bak"
        shutil.copy2(args.target, bak)
        print("备份:", bak)
    with open(args.target, "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)
        f.write("\n")

    print(f"OK 已写入 {args.target}: {w}x{h}, {len(d['props'])} 个物件")
    counts = {}
    for p in d["props"]:
        counts[p["name"]] = counts.get(p["name"], 0) + 1
    for name, n in sorted(counts.items()):
        spots = [f"({p['x']},{p['y']})" for p in d["props"] if p["name"] == name]
        print(f"  {name:6s} x{n}  {' '.join(spots)}")


if __name__ == "__main__":
    main()

## 等距房屋"加高墙身、屋顶整体上移"脚本（保地基 2:1 不变）
##
## 为什么不能直接 msy>msx：等距地基菱形是 2:1，竖向拉伸会把底边斜率从 0.5 变成
## 0.5×(msy/msx)，4 格长的边累积 7px 偏差 → 底边离开网格线（2026-12-02 用户报的 bug）。
## 正确做法是**改素材**：只把地面线以上的墙身拉高 Δ 像素，屋顶整体平移 Δ（不拉伸），
## 地基一行不动 → 底边仍与网格严丝合缝。
##
## 用法: python tools/taller_walls.py <in.png> <out.png> [delta=12]
##   - 地面线按实测底边轮廓拟合：南顶点 (80.5,110)，两侧斜率 ±0.5
##   - 墙高基准 WALL_H=46（贴图内实测 45~50），Δ 默认 12 → 墙身 +26%
##   - 逐列前向映射 + 空隙补行（保持硬边像素，不做插值）
import sys, math
from PIL import Image

S, SY, K = 80.5, 110.0, 0.5
WALL_H = 46.0

def ground(x):
    return SY - K * (S - x) if x <= S else SY - K * (x - S)

def main(src_path, out_path, delta=12.0):
    src = Image.open(src_path).convert('RGBA'); px = src.load(); W, H = src.size
    def shift(x, y):
        t = max(0.0, min(1.0, (ground(x) - y) / WALL_H))
        return delta * t
    pts = [(x, y) for x in range(W) for y in range(H) if px[x, y][3] > 8]
    min_y = min(y - shift(x, y) for x, y in pts)
    max_y = max(y - shift(x, y) for x, y in pts)
    H2 = int(math.ceil(max_y - min_y)) + 1
    out = Image.new('RGBA', (W, H2), (0, 0, 0, 0)); po = out.load()
    for x in range(W):
        col = [y for y in range(H) if px[x, y][3] > 8]
        if not col: continue
        rows = {}
        for y in range(min(col), max(col) + 1):
            if px[x, y][3] <= 8: continue
            rows.setdefault(int(round(y - shift(x, y) - min_y)), []).append(px[x, y])
        lo, hi = min(rows), max(rows)
        for i in range(lo, hi + 1):
            if i in rows: po[x, i] = rows[i][-1]
            elif i > lo: po[x, i] = po[x, i - 1]
    out.save(out_path)
    # 自检：底边斜率必须仍是 ±0.5
    bots = {}
    for x in range(W):
        c = [y for y in range(H2) if po[x, y][3] > 8]
        if c: bots[x] = max(c)
    print(f'{out_path} {out.size} 南顶点y={bots[int(S)]} 左斜率={(bots[80]-bots[8])/72:.3f} 右斜率={(bots[124]-bots[80])/44:.3f}')

if __name__ == '__main__':
    a = sys.argv[1:]
    main(a[0], a[1], float(a[2]) if len(a) > 2 else 12.0)

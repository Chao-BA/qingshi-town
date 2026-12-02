"""武道行迹预览：按具体物品外形排布节点（崩铁行迹思路）。

每派 18 节点（10 小 / 5 中 / 3 大），节点名取自《武道加点树.md》§2。
连线 = 点 + 折角；轮廓线较粗，内部脉络较细。仅出预览 PNG，不动游戏代码。
"""

from PIL import Image, ImageDraw, ImageFont

OUT_DIR = "C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render"
FONT = "C:/Windows/Fonts/msyh.ttc"
FONT_B = "C:/Windows/Fonts/msyhbd.ttc"

W, H = 1200, 800
BG = "#EFE3C8"
PANEL = "#F7EEDB"
WOOD = "#6B4E32"
INK = "#3B2F22"
MUTED = "#6B5B45"
SHAPE_FILL = "#E9DDC2"
SHAPE_EDGE = "#C7B590"
LINE = "#8B7554"
LINE_HI = "#C08A2E"
BORDER = "#5C4A34"
SMALL_FILL = "#DFCEA9"
MID_FILL = "#C99542"
BIG_FILL = "#A8452E"

F_TITLE = ImageFont.truetype(FONT_B, 30)
F_SUB = ImageFont.truetype(FONT, 16)
F_NAME = ImageFont.truetype(FONT_B, 16)
F_TIER = ImageFont.truetype(FONT, 13)
F_LEGEND = ImageFont.truetype(FONT, 15)


def zigzag(d, p1, p2, amp=9, color=LINE, width=3, dots=True):
    x1, y1 = p1
    x2, y2 = p2
    dx, dy = x2 - x1, y2 - y1
    length = (dx * dx + dy * dy) ** 0.5
    if length < 1:
        return
    nx, ny = -dy / length, dx / length
    pts = [p1]
    for i, t in enumerate((0.34, 0.68)):
        off = amp if i == 0 else -amp
        pts.append((x1 + dx * t + nx * off, y1 + dy * t + ny * off))
    pts.append(p2)
    d.line(pts, fill=color, width=width, joint="curve")
    if dots:
        for p in pts[1:-1]:
            d.ellipse([p[0] - 3, p[1] - 3, p[0] + 3, p[1] + 3], fill=color)


def draw_node(d, x, y, tier):
    r = {"s": 17, "m": 23, "b": 29}[tier]
    fill = {"s": SMALL_FILL, "m": MID_FILL, "b": BIG_FILL}[tier]
    label = {"s": "小", "m": "中", "b": "大"}[tier]
    d.ellipse([x - r, y - r, x + r, y + r], fill=fill, outline=BORDER, width=3)
    d.ellipse([x - r + 4, y - r + 4, x + r - 4, y + r - 4], outline=BORDER, width=1)
    d.text((x, y), label, font=F_TIER, fill="#FFF4DC" if tier == "b" else INK, anchor="mm")


def _intersect(a, b):
    return max(0, min(a[2], b[2]) - max(a[0], b[0])) * max(0, min(a[3], b[3]) - max(a[1], b[1]))


def place_labels(d, nodes):
    """标签在上下左右候选中挑一个最少遮挡的位置，优先大节点。"""
    order = sorted(range(len(nodes)), key=lambda i: {"b": 0, "m": 1, "s": 2}[nodes[i][2]])
    circles = []
    for x, y, tier, _ in nodes:
        r = {"s": 17, "m": 23, "b": 29}[tier]
        circles.append((x - r - 2, y - r - 2, x + r + 2, y + r + 2))
    placed = []
    for idx in order:
        x, y, tier, name = nodes[idx]
        r = {"s": 17, "m": 23, "b": 29}[tier]
        box = d.textbbox((0, 0), name, font=F_NAME)
        w, h = box[2] - box[0], box[3] - box[1]
        candidates = [
            ((x, y + r + 8), "ma", (x - w / 2, y + r + 8, x + w / 2, y + r + 8 + h)),
            ((x, y - r - 8), "mb", (x - w / 2, y - r - 8 - h, x + w / 2, y - r - 8)),
            ((x + r + 8, y), "lm", (x + r + 8, y - h / 2, x + r + 8 + w, y + h / 2)),
            ((x - r - 8, y), "rm", (x - r - 8 - w, y - h / 2, x - r - 8, y + h / 2)),
        ]
        best = None
        best_score = None
        for rank, (pos, anchor, rect) in enumerate(candidates):
            if rect[1] < 140 or rect[3] > 732 or rect[0] < 56 or rect[2] > W - 56:
                continue
            score = rank * 4
            for ci, circle in enumerate(circles):
                if ci != idx:
                    score += _intersect(rect, circle) * 2
            for other in placed:
                score += _intersect(rect, other) * 3
            if best_score is None or score < best_score:
                best, best_score = (pos, anchor, rect), score
        if best is None:
            best = candidates[0]
        d.text(best[0], name, font=F_NAME, fill=INK, anchor=best[1])
        placed.append(best[2])


ROUTES = {
    "风": {
        "obj": "羽毛",
        "shape": "feather",
        "nodes": [
            (260, 640, "s", "轻身"), (380, 540, "s", "疾行"),
            (500, 440, "m", "健步如飞"), (520, 360, "s", "身轻如燕"),
            (620, 340, "s", "顺风"), (740, 250, "m", "神行"),
            (760, 300, "m", "连环"), (860, 170, "b", "追风掣电"),
            (360, 420, "s", "快意"), (460, 320, "s", "眼疾"),
            (580, 220, "m", "一骑绝尘"), (700, 150, "s", "追风"),
            (820, 100, "b", "风隐无踪"), (430, 600, "s", "连击"),
            (560, 530, "s", "迅捷"), (680, 450, "m", "踏雪无痕"),
            (820, 380, "s", "腾挪"), (940, 300, "b", "风卷残云"),
        ],
        "edges": [
            (0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 7),
            (1, 8), (8, 9), (9, 10), (10, 11), (11, 12),
            (1, 13), (13, 14), (14, 15), (15, 16), (16, 17),
            (2, 9), (4, 10), (5, 11), (7, 12), (2, 14), (4, 15), (5, 16), (7, 17),
        ],
    },
    "山": {
        "obj": "盾牌",
        "shape": "shield",
        "nodes": [
            (320, 220, "s", "壮体"), (480, 190, "s", "铁壁"),
            (600, 185, "b", "金刚不坏"), (720, 190, "s", "磐石"),
            (880, 220, "s", "强身"), (295, 330, "m", "积甲如山"),
            (905, 330, "m", "铜墙铁壁"), (350, 490, "s", "金身"),
            (850, 490, "s", "稳如泰山"), (450, 600, "m", "不动如山"),
            (750, 600, "m", "金钟罩"), (600, 670, "b", "万夫莫开"),
            (600, 300, "s", "厚重"), (600, 430, "b", "泰山崩"),
            (600, 550, "s", "守株"), (470, 330, "s", "横练"),
            (730, 330, "s", "硬功"), (480, 480, "m", "铁骨"),
        ],
        "edges": [
            (0, 1), (1, 2), (2, 3), (3, 4), (4, 6), (6, 8), (8, 10),
            (10, 11), (11, 9), (9, 7), (7, 5), (5, 0),
            (2, 12), (12, 13), (13, 14), (14, 11),
            (5, 15), (15, 12), (6, 16), (16, 12),
            (7, 17), (17, 14), (8, 16), (16, 13), (9, 14), (10, 14),
        ],
    },
    "火": {
        "obj": "剑",
        "shape": "sword",
        "nodes": [
            (600, 140, "b", "力拔千钧"), (520, 240, "s", "刚力"),
            (480, 340, "s", "神力"), (500, 430, "m", "孔武有力"),
            (680, 240, "s", "猛火"), (720, 340, "s", "会心"),
            (700, 430, "s", "气力"), (600, 220, "s", "暴击"),
            (600, 320, "m", "乘胜追击"), (600, 420, "s", "战意"),
            (380, 500, "m", "排山倒海"), (490, 500, "s", "灼热"),
            (600, 500, "b", "焚天"), (710, 500, "s", "破甲"),
            (820, 500, "m", "一鼓作气"), (600, 560, "s", "破坚"),
            (600, 620, "m", "烈焰"), (600, 680, "b", "燎原"),
        ],
        "edges": [
            (0, 1), (1, 2), (2, 3), (3, 11),
            (0, 4), (4, 5), (5, 6), (6, 13),
            (0, 7), (7, 8), (8, 9), (9, 12),
            (10, 11), (11, 12), (12, 13), (13, 14),
            (12, 15), (15, 16), (16, 17),
        ],
    },
    "林": {
        "obj": "树叶",
        "shape": "leaf",
        "nodes": [
            (300, 640, "s", "调息"), (360, 520, "s", "养气"),
            (380, 380, "b", "万木回春"), (460, 240, "s", "护体"),
            (720, 140, "b", "血河"), (820, 220, "s", "绵长"),
            (840, 380, "b", "反噬"), (760, 540, "s", "回春"),
            (450, 520, "s", "借力打力"), (580, 400, "m", "还其彼身"),
            (680, 270, "s", "以柔制刚"), (500, 300, "s", "吸血"),
            (760, 300, "s", "噬血"), (520, 600, "s", "生生不息"),
            (640, 470, "m", "血海"), (620, 200, "m", "百折不挠"),
            (420, 440, "m", "枯木逢春"), (700, 520, "m", "疗伤"),
        ],
        "edges": [
            (0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 7), (7, 0),
            (0, 8), (8, 9), (9, 10), (10, 4),
            (1, 8), (2, 16), (16, 9), (3, 11), (11, 10),
            (5, 12), (12, 10), (6, 14), (14, 9),
            (7, 13), (13, 8), (10, 15), (15, 4), (9, 17), (17, 7),
        ],
    },
    "雷": {
        "obj": "雷斧",
        "shape": "axe",
        "nodes": [
            (350, 200, "m", "蓄力"), (500, 180, "b", "万钧"),
            (650, 200, "s", "斗志昂扬"), (680, 270, "m", "跬步千里"),
            (620, 340, "m", "破防"), (380, 340, "s", "滴水穿石"),
            (320, 270, "s", "拔山扛鼎"), (500, 260, "b", "天雷引"),
            (540, 360, "s", "雷霆"), (600, 440, "m", "力拔山兮"),
            (660, 520, "s", "势"), (720, 600, "s", "迅雷"),
            (800, 670, "b", "破军"), (420, 230, "s", "裂甲"),
            (580, 230, "s", "稳扎稳打"), (450, 310, "s", "势如破竹"),
            (560, 310, "s", "雷霆万钧"), (630, 400, "m", "天雷"),
        ],
        "edges": [
            (0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 0),
            (1, 7), (7, 4), (6, 13), (13, 7), (2, 14), (14, 7),
            (5, 15), (15, 7), (3, 16), (16, 7),
            (7, 8), (8, 9), (9, 10), (10, 11), (11, 12), (9, 17), (17, 12),
        ],
    },
    "阴": {
        "obj": "玉佩",
        "shape": "jade",
        "nodes": [
            (600, 140, "b", "阴符"), (680, 160, "s", "玉髓冰心"),
            (760, 200, "s", "明镜止水"), (820, 360, "b", "幽冥"),
            (760, 520, "s", "会心抗性"), (680, 560, "s", "镇魂"),
            (600, 580, "b", "万象"), (520, 560, "s", "凝神"),
            (440, 520, "m", "气海"), (380, 360, "m", "万法不侵"),
            (440, 200, "s", "聚气"), (600, 270, "s", "静心"),
            (690, 360, "m", "藏锋"), (600, 450, "s", "恶来"),
            (510, 360, "m", "临机应变"), (600, 640, "m", "阴柔"),
            (560, 700, "s", "摄魂"), (640, 700, "s", "绝境逢生"),
        ],
        "edges": [
            (0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6),
            (6, 7), (7, 8), (8, 9), (9, 10), (10, 0),
            (11, 12), (12, 13), (13, 14), (14, 11),
            (0, 11), (3, 12), (6, 13), (9, 14),
            (6, 15), (15, 16), (15, 17),
        ],
    },
}


def draw_shape(d, kind):
    if kind == "feather":
        pts = [(260, 640), (330, 500), (360, 420), (460, 320), (580, 220),
               (700, 150), (820, 100), (940, 300), (820, 380), (680, 450),
               (560, 530), (430, 600)]
        d.polygon(pts, fill=SHAPE_FILL, outline=SHAPE_EDGE)
        d.line(pts + [pts[0]], fill=SHAPE_EDGE, width=2, joint="curve")
    elif kind == "shield":
        pts = [(320, 220), (480, 190), (600, 185), (720, 190), (880, 220),
               (905, 330), (850, 490), (750, 600), (600, 670),
               (450, 600), (350, 490), (295, 330)]
        d.polygon(pts, fill=SHAPE_FILL, outline=SHAPE_EDGE)
        d.line(pts + [pts[0]], fill=SHAPE_EDGE, width=2, joint="curve")
    elif kind == "sword":
        pts = [(600, 140), (680, 240), (720, 340), (700, 430), (820, 500),
               (710, 500), (600, 500), (490, 500), (380, 500),
               (500, 430), (480, 340), (520, 240)]
        d.polygon(pts, fill=SHAPE_FILL, outline=SHAPE_EDGE)
        d.line(pts + [pts[0]], fill=SHAPE_EDGE, width=2, joint="curve")
        d.rounded_rectangle([586, 500, 614, 680], radius=8, fill=SHAPE_FILL, outline=SHAPE_EDGE, width=2)
    elif kind == "leaf":
        pts = [(300, 640), (360, 520), (380, 380), (460, 240),
               (720, 140), (820, 220), (840, 380), (760, 540)]
        d.polygon(pts, fill=SHAPE_FILL, outline=SHAPE_EDGE)
        d.line(pts + [pts[0]], fill=SHAPE_EDGE, width=2, joint="curve")
    elif kind == "axe":
        pts = [(350, 200), (500, 180), (650, 200), (680, 270),
               (620, 340), (380, 340), (320, 270)]
        d.polygon(pts, fill=SHAPE_FILL, outline=SHAPE_EDGE)
        d.line(pts + [pts[0]], fill=SHAPE_EDGE, width=2, joint="curve")
        d.line([(540, 330), (800, 670)], fill=SHAPE_EDGE, width=28)
        d.line([(540, 330), (800, 670)], fill=SHAPE_FILL, width=24)
    elif kind == "jade":
        d.ellipse([380, 140, 820, 580], fill=SHAPE_FILL, outline=SHAPE_EDGE, width=2)
        d.ellipse([530, 290, 670, 430], fill=PANEL, outline=SHAPE_EDGE, width=2)
        d.line([(600, 570), (600, 660)], fill=SHAPE_EDGE, width=16)
        d.line([(600, 570), (600, 660)], fill=SHAPE_FILL, width=12)


def render(route_id, cfg):
    nodes = cfg["nodes"]
    counts = {t: sum(1 for n in nodes if n[2] == t) for t in ("s", "m", "b")}
    assert len(nodes) == 18 and counts == {"s": 10, "m": 5, "b": 3}, (route_id, counts)

    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([32, 32, W - 32, H - 32], radius=14, fill=PANEL, outline=WOOD, width=4)
    d.text((70, 55), "%s系武道 · %s行迹（预览）" % (route_id, cfg["obj"]),
           font=F_TITLE, fill=INK)
    d.text((70, 100), "节点沿物品轮廓与内部脉络排布 · 18 节点（10 小 / 5 中 / 3 大）· 尚未定稿",
           font=F_SUB, fill=MUTED)
    d.line([70, 132, W - 70, 132], fill="#C8B693", width=2)

    draw_shape(d, cfg["shape"])

    for i, j in cfg["edges"]:
        p1 = (nodes[i][0], nodes[i][1])
        p2 = (nodes[j][0], nodes[j][1])
        main = (i, j) in [(0, 1), (1, 2), (2, 3), (3, 4)]
        zigzag(d, p1, p2, amp=9 if main else 7,
               color=LINE if main else LINE_HI, width=3 if main else 2)

    for x, y, tier, _ in nodes:
        draw_node(d, x, y, tier)
    place_labels(d, nodes)

    d.line([70, 742, W - 70, 742], fill="#C8B693", width=2)
    d.text((70, 758), "深线 = 物品外轮廓 · 金线 = 内部脉络 · 圆点 = 折角标记 · 大节点 = 流派质变",
           font=F_LEGEND, fill=INK)
    d.text((W - 70, 758), "节点名取自《武道加点树.md》§2", font=F_LEGEND, fill=MUTED, anchor="ra")

    path = "%s/行迹预览_%s_%s.png" % (OUT_DIR, route_id, cfg["obj"])
    img.save(path)
    return path


def main():
    paths = []
    for route_id, cfg in ROUTES.items():
        paths.append(render(route_id, cfg))

    cols, rows = 3, 2
    cell_w, cell_h, top = 800, 534, 56
    sheet = Image.new("RGB", (cols * cell_w, top + rows * cell_h), BG)
    sd = ImageDraw.Draw(sheet)
    sd.text((24, 14), "六派行迹外形预览（崩铁行迹思路 · 节点沿物品轮廓排布 · 尚未定稿）",
            font=F_TITLE, fill=INK)
    for idx, path in enumerate(paths):
        im = Image.open(path).convert("RGB").resize((cell_w - 8, cell_h - 8), Image.LANCZOS)
        x = (idx % cols) * cell_w + 4
        y = top + (idx // cols) * cell_h + 4
        sheet.paste(im, (x, y))
    overview = "%s/六派行迹外形预览_总览.png" % OUT_DIR
    sheet.save(overview)
    for p in paths + [overview]:
        print(p)


if __name__ == "__main__":
    main()

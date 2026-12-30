"""从 384×832 动作表重出山贼/黑大风的 64×64 单帧与 384×192 战斗跑步表。

两张动作表本身就是 38px 人物、脚底 y=63，与主角和漕帮/石大夯同规格；
此前 enemy_bandit.png / enemy_heidadafeng.png 与 *_walk.png 用的是另一套 46px 旧素材，
导致战斗形象与头像、世界动作表不一致，还被 1.65× 非整数缩放拉花。
"""
from PIL import Image

PAIRS = [
    ("assets/enemy_bandit_sheet.png", "assets/enemy_bandit.png", "assets/enemy_bandit_walk.png"),
    ("assets/enemy_heidadafeng_sheet.png", "assets/enemy_heidadafeng.png", "assets/enemy_heidadafeng_walk.png"),
]

# 384×832 = 6 列 × 13 行，每格 64×64。
# 行 2 = 正面待机（col 0 正面站立）；行 3 = 正面行走，行 8 = 侧面行走，行 7 = 背面行走。
IDLE_ROW, IDLE_COL = 2, 0
WALK_ROWS = (3, 8, 7)   # → 384×192 的 down / left / up 三行

for sheet_path, idle_path, walk_path in PAIRS:
    sheet = Image.open(sheet_path).convert("RGBA")
    frame = sheet.crop((IDLE_COL * 64, IDLE_ROW * 64, IDLE_COL * 64 + 64, IDLE_ROW * 64 + 64))
    frame.save(idle_path)
    print("idle", idle_path, frame.size, frame.getbbox())

    walk = Image.new("RGBA", (384, 192), (0, 0, 0, 0))
    for out_row, src_row in enumerate(WALK_ROWS):
        for col in range(6):
            cell = sheet.crop((col * 64, src_row * 64, col * 64 + 64, src_row * 64 + 64))
            walk.paste(cell, (col * 64, out_row * 64))
    walk.save(walk_path)
    print("walk", walk_path, walk.size, walk.getbbox())

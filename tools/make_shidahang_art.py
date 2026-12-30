"""从 008-1787672703578-frames64.png 提取石大夯战斗/世界/头像素材。"""
from pathlib import Path
from PIL import Image, ImageChops

ROOT = Path("C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game")
PACK = Path("D:/像素小游戏/free-character-pack")


def find_caobang_front():
    ref = Image.open(ROOT / "assets/enemy_caobang.png").convert("RGBA")
    src = Image.open(PACK / "004-1787672375727-frames64.png").convert("RGBA")
    matches = []
    for r in range(13):
        for c in range(6):
            cell = src.crop((c * 64, r * 64, c * 64 + 64, r * 64 + 64))
            diff = ImageChops.difference(cell, ref)
            score = sum(sum(p) for p in diff.getdata())
            matches.append((score, r, c, cell.getbbox()))
    matches.sort()
    print("ref bbox:", ref.getbbox())
    print("best 004 matches:", matches[:6])
    return matches[0][1], matches[0][2]


def main():
    r, c = find_caobang_front()
    src = Image.open(PACK / "008-1787672703578-frames64.png").convert("RGBA")
    # 动作表直接复制一份给世界形态使用
    (ROOT / "assets/enemy_shidahang_sheet.png").write_bytes(
        (PACK / "008-1787672703578-frames64.png").read_bytes()
    )
    front = src.crop((c * 64, r * 64, c * 64 + 64, r * 64 + 64))
    front.save(ROOT / "assets/enemy_shidahang.png")
    print("front:", r, c, front.getbbox())
    front.resize((256, 256), Image.NEAREST).save(ROOT / "render/石大夯_正面帧_预览.png")


if __name__ == "__main__":
    main()

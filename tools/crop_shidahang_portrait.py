"""从 008 r3c5 侧面帧裁出「向右看头部 + 一小截脖子」头像。"""
from pathlib import Path
from PIL import Image, ImageChops

ROOT = Path("C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game")
PACK = Path("D:/像素小游戏/free-character-pack")
src = Image.open(PACK / "008-1787672703578-frames64.png").convert("RGBA")

# r3c5 是朝右的侧面帧；限定头部区域，按 alpha 紧裁后再保留 2~3px 脖子
frame = src.crop((5 * 64, 3 * 64, 6 * 64, 4 * 64))
head_region = frame.crop((20, 22, 48, 40))
bbox = head_region.getbbox()
print("head_region bbox:", bbox)

# 基于 alpha bbox 裁出紧致头部，再往下多取 2px 脖子（不带衣领）
if bbox:
    x0, y0, x1, y1 = bbox
    crop = frame.crop((20 + x0, 22 + y0, 20 + x1, 22 + min(y1 + 2, 42)))
else:
    crop = frame.crop((24, 24, 42, 42))

# 2026-12-24 用户指出头像朝左：008 r3c5 这一帧朝左，与全项目「向右看」口径不一致，
# 水平镜像后得到向右看的头部（头 + 一小截脖子）。
crop = crop.transpose(Image.FLIP_LEFT_RIGHT)
crop.save(ROOT / "assets/portraits_battle/shidahang_right.png")
preview = crop.resize((crop.width * 10, crop.height * 10), Image.NEAREST)
preview.save(ROOT / "render/石大夯_向右头像_放大.png")

# 与漕帮头像并排对比
cao = Image.open(ROOT / "assets/portraits_battle/caobang_right.png").convert("RGBA")
comp = Image.new("RGBA", (max(crop.width, cao.width) * 10 * 2 + 40, 220), (32, 32, 32, 255))
comp.alpha_composite(cao.resize((cao.width * 10, cao.height * 10), Image.NEAREST), (10, 10))
comp.alpha_composite(preview, (cao.width * 10 + 30, 10))
comp.save(ROOT / "render/石大夯_头像对比.png")
print("shidahang portrait:", crop.size)

#!/usr/bin/env python3
"""把等距瓦片大图（4x4 菱形密铺）切成 4x4 独立瓦片图集。

复刻 TileCropper 插件的算法（addons/TileCropper/TileCropper.gd）：
  tile (i,j) 取自大图矩形 ((i+3-j)*32, (i+j)*16, 64, 32)，用 64x32 菱形遮罩裁形，
  再按 (i*64, j*32) 贴到输出图集。

用法：
  python tools/crop_iso_bigsheet.py 输入.png 输出图集.png
  python tools/crop_iso_bigsheet.py 输入.png 输出图集.png --tiles-dir render/tiles
  python tools/crop_iso_bigsheet.py 输入.png 输出图集.png --mask 遮罩.png

输入图应为 256x128（4x4 个别名菱形拼成的大菱形）。若实际是 1024x512 等
整数倍大图，脚本会自动按倍数缩到 256x128 再切（box 平均，不锯齿）。
"""
import argparse
import os
import sys

from PIL import Image, ImageDraw

TW, TH, N = 64, 32, 4


def diamond_mask(scale: int = 1) -> Image.Image:
    """生成 64x32 菱形 alpha 遮罩（插件示例 tilemask.png 的等价物）。"""
    w, h = TW * scale, TH * scale
    m = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(m)
    d.polygon([(w // 2, 0), (w - 1, h // 2), (w // 2, h - 1), (0, h // 2)], fill=255)
    return m


def load_mask(path: str, scale: int = 1) -> Image.Image:
    if not path:
        return diamond_mask(scale)
    m = Image.open(path).convert("RGBA").getchannel("A")
    if m.size == (TW * scale, TH * scale):
        return m
    if m.size == (TW, TH) and scale > 1:
        return m.resize((TW * scale, TH * scale), Image.Resampling.NEAREST)
    raise ValueError(f"遮罩尺寸不对：{m.size}，应为 {TW}x{TH} 或其 {scale} 倍")


def crop(src: Image.Image, mask: Image.Image) -> tuple[Image.Image, list[Image.Image]]:
    """src 必须是 256x128，mask 必须是 64x32。"""
    if src.size != (N * TW, N * TH):
        raise ValueError(f"输入图必须先缩到 {N*TW}x{N*TH}，当前 {src.size}")
    atlas = Image.new("RGBA", (N * TW, N * TH), (0, 0, 0, 0))
    tiles = []
    for i in range(N):
        for j in range(N):
            bx = (i + N - 1 - j) * (TW // 2)
            by = (i + j) * (TH // 2)
            tile = src.crop((bx, by, bx + TW, by + TH))
            tile.putalpha(mask)
            atlas.paste(tile, (i * TW, j * TH))
            tiles.append(tile)
    return atlas, tiles


def main() -> int:
    ap = argparse.ArgumentParser(description="等距瓦片大图 → 4x4 独立瓦片图集")
    ap.add_argument("src", help="输入大图（256x128 或 2/4/8 倍）")
    ap.add_argument("dst", help="输出图集（256x128）")
    ap.add_argument("--mask", default="", help="可选菱形遮罩图；缺省用内置菱形")
    ap.add_argument("--tiles-dir", default="", help="可选：另存 16 张单瓦片")
    args = ap.parse_args()

    src = Image.open(args.src).convert("RGBA")
    scale = min(src.width // (N * TW), src.height // (N * TH))
    scale = max(1, scale)
    if src.size != (N * TW, N * TH):
        if src.width != N * TW * scale or src.height != N * TH * scale:
            print(f"警告：输入尺寸 {src.size} 不是 256x128 的整数倍，强行缩放", file=sys.stderr)
        # 预乘 alpha 再缩放，避免透明区的黑边渗进菱形边缘
        px = list(src.getdata())
        premul = Image.new("RGBA", src.size)
        premul.putdata([
            (r * a // 255, g * a // 255, b * a // 255, a) for r, g, b, a in px
        ])
        del px
        src = premul.resize((N * TW, N * TH), Image.Resampling.BOX)
        px = list(src.getdata())
        src.putdata([
            (min(255, r * 255 // a) if a else 0,
             min(255, g * 255 // a) if a else 0,
             min(255, b * 255 // a) if a else 0, a) for r, g, b, a in px
        ])
        del px

    mask = load_mask(args.mask, 1)
    atlas, tiles = crop(src, mask)
    os.makedirs(os.path.dirname(os.path.abspath(args.dst)), exist_ok=True)
    atlas.save(args.dst)
    print(f"已输出 {args.dst}（{atlas.size[0]}x{atlas.size[1]}，16 格）")

    if args.tiles_dir:
        os.makedirs(args.tiles_dir, exist_ok=True)
        for idx, tile in enumerate(tiles):
            i, j = divmod(idx, N)
            tile.save(os.path.join(args.tiles_dir, f"tile_{i}_{j}.png"))
        print(f"单瓦片已输出到 {args.tiles_dir}（16 张）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

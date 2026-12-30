# AI Integration Contract — Pixel Brazier with Animated Flame

You are integrating a **two-layer animated pixel-art prop** into a game. Read this file and `manifest.json` before writing code. The PNGs are final native-resolution assets; do not redraw, smooth, crop, recolor, or bake the flame into the base.

## 1. Source of truth

- `manifest.json` — machine-readable sizes, pivots, frame rectangles, timing, draw order, hashes.
- `assets/brazier_base_128x160.png` — static RGBA base (iron tripod + bowl + logs). No flame.
- `assets/flame_sheet_8frames_1024x160.png` — RGBA horizontal sprite strip, 8 frames × 128×160, no gaps.
- `assets/frames/flame_frame_00.png … 07.png` — optional per-frame exports, same pixels as the strip regions. Use either the strip or separate files, **not both simultaneously**.
- `previews/` — human-only previews/GIF, **never import these as gameplay sprites**.

## 2. Non-negotiable visual rules

1. **Canvas**: every real asset frame is exactly `128 × 160` px, origin at **top-left**, x→right, y→down.
2. **Alignment**: draw the base and the current flame frame at the **same top-left `(x, y)`**. The flame is already positioned over the bowl. Do not center each layer separately and do not offset the flame.
3. **Recommended placement pivot**: bottom-center ground contact at native pixel coordinate `(64, 153)` from the canvas top-left. For a sprite at world position `P` whose local origin is the ground contact, top-left is `P - (64, 153)`. Equivalent normalized pivot for a 128×160 texture: `(0.5, 153/160 = 0.95625)`.
4. **Draw order**: base first, then current flame frame on top. Normal alpha blending. Never draw the flame beneath the base.
5. **Scale**: integer / nearest-neighbor only. Use texture filtering `Nearest`; no bilinear, mipmap blur, outline generation, anti-aliasing or palette conversion. At 3× the native pivot becomes `(192, 459)`.
6. **Alpha**: use straight/unassociated RGBA alpha as stored in PNG. Do not premultiply twice. Flame PNGs use hard edges, not soft additive glow.
7. **No mirroring/tinting required**. If tinting for scene darkness, apply it to the static base only; keep fire luminous. Optional warm light is an engine light/CanvasModulate choice — it is not part of the PNGs and not required for the animation to work.

## 3. Animation playback

- Frames: 8, indices `0…7`.
- Frame duration: **110 ms** each; cycle length **880 ms**; nominal ≈9.09 FPS; loop forever.
- Atlas rect for frame `i`: `x = i * 128`, `y = 0`, `w = 128`, `h = 160`.
- Per-frame files: `assets/frames/flame_frame_%02d.png` for index 0–7.
- With elapsed time `t_ms`, `frame = floor(t_ms / 110) % 8`. Advance from accumulated time, not one-frame-per-render-frame.
- Base frame never changes. Only replace the flame layer. The loop is seamless: frame 7→0 continues the same cycle. If pausing gameplay, either freeze the phase or hide only the flame layer; base remains.
- Multiple braziers may share one texture/sheet and have independent time phases. Do not duplicate assets per instance.

Minimal engine-agnostic update:

```text
on draw:
    draw_texture(base_png, top_left(x, y))
    i = floor(elapsed_ms / 110) % 8
    draw_texture_region(flame_sheet_png, region=(i*128, 0, 128, 160), dest_top_left=(x, y))
```

## 4. Reference implementations

### Godot 4 (GDScript)

`examples/TorchBrazier.gd` is a ready-to-adapt script. Expected scene:

```text
TorchBrazier (Node2D, script examples/TorchBrazier.gd)
├── Base  (Sprite2D: assets/brazier_base_128x160.png)
└── Flame (Sprite2D: assets/flame_sheet_8frames_1024x160.png)
```

- Set both Sprite2D textures to the files above, region disabled for Base; the script enables region on Flame.
- Put both children at local position `(0, 0)`. Move/rotate/scale the parent for world placement.
- Recommended import: Lossless compression, Nearest filter, no mipmaps, no auto crop.
- If your root origin is top-left instead of ground contact, rotate/offset the parent accordingly; never change relative alignment of Base and Flame.

### Any other engine / immediate renderer

Use the manifest directly. Bind base as static sprite; bind flame sheet as animated frames with duration 110 ms; anchor both to the same top-left or to normalized pivot `(0.5, 0.95625)`.

## 5. Acceptance checks

- [ ] At rest, flame visually emerges from the center of the bowl/logs; iron legs and spokes do not move between frames.
- [ ] All 8 flame frames cycle in 0.88 s, then repeat without a flash/pop.
- [ ] Base dimensions `128×160`; sheet `1024×160`; all 8 per-frame images `128×160`.
- [ ] Transparent corners remain transparent; hard pixel edges remain crisp under nearest filtering.
- [ ] No preview/GIF is referenced by runtime code.
- [ ] Only 2 draw calls per brazier are required (base + flame region) if batching is unavailable; no per-pixel CPU simulation needed at runtime.

## 6. Do not

- Do not bake the flame into the base for the animated version, and do not add a permanent drop shadow/glow to the shipped assets.
- Do not slice the sheet with bilinear scaling or animated texture interpolation.
- Do not treat the preview background as part of the sprite; the actual PNGs are transparent outside silhouette/flame.
- Do not regenerate art from `previews/`; they are down/up-scaled documentation only. Use `assets/` originals.

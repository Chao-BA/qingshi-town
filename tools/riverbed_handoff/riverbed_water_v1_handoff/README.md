# 河床水体 v1 · 视觉定稿与落地交接包

给接手实现的 AI / 开发者：**先读本文件，再读 [`AI_HANDOFF.md`](AI_HANDOFF.md)。**

## 这是什么

这是一套 2:1 斜等轴、**单格 64×32 原生像素**的干涸河床 + 固定水位水体方案。v1 只做一个固定水位和一种外观：

- 平时显示为**干河床 16 格双网格图集**：灰褐石质河底、土色岩岸、近岸散石；透明处露出草地。
- 加水后：**水位比岸边满水线再退 2 px**；水体名义不透明度 **80%**，中央深水区向 **~90%** 增加；表面有**横向拖长的柔和反光**；岸边有**向岸推进、前浪消失后浪续上的白色碎浪**。
- 已明确删除荷花、荷叶、花苞及其全部代码/素材。v1 的水体与泡沫层里都没有植物。
- 美术外观暂定为 v1。接手方的任务是把它可靠地做到目标引擎里，**不要重新设计视觉风格**。

![v1 定稿静帧](visual_target/preview.png)

动图看 [`visual_target/preview_loop.gif`](visual_target/preview_loop.gif)，局部看 [`visual_target/preview_detail_5x.png`](visual_target/preview_detail_5x.png)。

## 包里有什么

```text
riverbed_water_v1_handoff/
├─ README.md                          ← 本文件：入口与最短流程
├─ AI_HANDOFF.md                      ← 给接手 AI 的实现合同、参数、验收
├─ manifest.json                      ← 全部文件的尺寸/角色/校验和，机器可读
├─ visual_target/                     ← 唯一外观基准
│  ├─ preview.png                     最终静帧（等同 golden frame 00）
│  ├─ preview_loop.gif                32 帧无缝循环（120 ms/帧，共 3.84 s）
│  ├─ preview_detail_5x.png           左侧水池 5× 最近邻局部
│  └─ motion_strip_4_phases.png       一个泡沫周期内 4 个相位（左池 3×）
├─ golden_frames/frame_00.png … 31.png ← 32 张原始 RGB 帧，像素级黄金参考
├─ dry_tileset/                       ← 可直接导入的干河床底层素材
│  ├─ riverbed_master_256x128.png     4×4 图集，每格 64×32 RGBA
│  ├─ riverbed_master_261x133_1px_gutter.png  1 px 透明分割线的切片版
│  ├─ riverbed_master_tileset.json    掩码、坐标、调色板、遮挡规则
│  ├─ tiles/riverbed_mask_00.png … 15.png
│  ├─ riverbed_master_tileset_preview.png / riverbed_demo_scene.png
│  └─ grass7-export.png               预览用草地砖（用户提供，仅原样作底）
├─ layers/                            ← 仅用于对答案的辅助图
│  ├─ wet_mask_low2_gray.png          白=最终 −2 px 水体覆盖，黑=不覆盖
│  ├─ depth_proxy_gray.png            参考实现的连续水深代理 0…255
│  └─ foam_layer_frame00_rgba.png     第 0 帧透明泡沫层样例（RGBA）
└─ reference_impl/                    ← 可运行的 Python 参考渲染器
   ├─ render_full_water_preview.py
   ├─ full_water_masks.py
   ├─ generate_riverbed_master.py
   ├─ wave_modes.json                 反光/泡沫用的确定性频域系数（跨语言移植直接读）
   ├─ grass7-export.png
   └─ requirements.txt
```

## 五分钟复现

环境：Windows / Python 3.12 实测；依赖仅 `numpy`（实测 2.3.5）和 `Pillow`（实测 12.3.0）。无需联网、无需 GPU。

```powershell
python -m pip install -r reference_impl/requirements.txt
python reference_impl/render_full_water_preview.py 2 --deep --wave-v2 --foam-move
```

脚本会在 `reference_impl/` 写出 `full_water_low2_deep_glint_v2_foam_move_*` 文件：

- `_preview.png` ↔ 包里 `visual_target/preview.png`
- `_wave_loop.gif` ↔ 包里 `visual_target/preview_loop.gif`
- `_preview_detail_5x.png`、`_motion_strip.png` 对应包里的局部图
- `_preview.png` 应与 `golden_frames/frame_00.png` 逐像素相同（本包已核验）。

参考输出：`wet px 36820/672512 (5.5%)`，`32 frames at drop 2px, loop 3.84s`。全流程是确定性的；不需要改写 `generate_riverbed_master.py` 或 `visual_target/`。

## 制作流程（简洁版）

1. **干河床底图**：`generate_riverbed_master.py` 逐像素生成 16 张 64×32 RGBA。四角/四向覆盖用 `T=1,R=2,B=4,L=8` 的双网格掩码；河床只在被标记的象限内，石岸有受压遮挡规则，透明区域留给草地。产物在 `dry_tileset/`，已定稿。
2. **覆盖范围**：`full_water_masks.py` 从干瓦片推出每格湿区：满水位覆盖河床+散石+可见水下崖壁，只留受光岩顶干燥；再做一次 2 px 欧氏内缩得到 v1 的 `WATER`。16 格湿像素数见 `AI_HANDOFF.md`。
3. **水体底色/深浅**：由湿区向内做平滑“离岸距离”当水深代理；浅水偏青灰蓝、约 80% 不透明，深潭偏深蓝、约 90% 不透明并进一步压暗河底纹理。再叠加一层很慢的亮度起伏。
4. **水面反光**：屏空间/世界空间的正弦波场叠加成横向拉长的亮斑（不是每格重复贴图）；深水里自动减弱。32 帧覆盖 3.84 s 并首尾无缝。
5. **移动白浪**：对湿区逐环求到岸距离 `d`；一个沿 `d` 向岸边移动、在 `d≈0` 淡出、后一个接上的周期波前，用泡沫遮罩打碎、按离岸距离和静态岸段门控，映射为 4 档暖白/浅青白硬色。32 帧走 2 个浪周期，所以浪周期 1.92 s，和 3.84 s 水光循环共同闭合。

参考实现按这个顺序合成：**干底图 → 半透明水体（含深浅）→ 横向反光 → 不透明碎片浪花**。公式、常量、随机种子、像素布点与验收数都在 `AI_HANDOFF.md`。

## 交接方先看这三条

- 外观以 `visual_target/` 和 `golden_frames/` 为准；`reference_impl/` 是行为说明书，不要求运行时带 Python。
- 这是**单状态固定水位**，不是可调水位系统；不要加广度深度模拟、折射、荷花或额外装饰。
- 像素素材保持 nearest、整数像素，不抗锯齿、不烘焙 GIF 抖动。先把“底图 + 覆盖 + 80/90% 深浅底色 + 反光 + 移动浪”跑通，再按 `AI_HANDOFF.md` 的验收表对帧。

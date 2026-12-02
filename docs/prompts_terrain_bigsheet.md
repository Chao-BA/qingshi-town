# 等距地形大图 · 出图规格与提示词（2026-11-28）

> 本分册 = 完整规格与切图流程。**要出图直接开总集**：`docs/素材提示词总集.md` 第 6 节。

> 目标：AI 出一张「等距瓦片大图」→ 我用 `tools/crop_iso_bigsheet.py` 切成 16 张独立 64×32 瓦片 → 混进
> `assets/ground_tileset.tres` 作为**新地形变体**（不动现有草地/石板/土路/菜畦）。
> 切割脚本已用 TileCropper 插件自带示例对拍通过（输出逐像素一致）。

## 0. 先看清现实

AI 直接画「严格 16 格菱形网格」成功率不高，常见翻车：格线画歪、菱形不是 2:1、格间留缝、每格画成孤立小岛。
所以流程是：

1. **你出图**：按下面规格画一张大菱形地面（可以只画连续纹理，不用管格线是否绝对精确）。
2. **我处理**：检查/校正格位 → 按插件算法切 16 格 → 去重挑废格 → 接进 TileSet。

格位参考图：`render/等距大图_16格编号参考.png`（1024×512，Only for me；**不要画进图里**）。
图上编号是输出瓦片序号 `(i,j)`：0,0 在最上，3,3 在最下，0,3 最左，3,0 最右。

## 1. 出图规格（硬约束）

| 项 | 要求 |
|---|---|
| 画布 | **1024×512**（4 倍出图我再缩，细节足）；也接受 256×128 |
| 构图 | 一整块等距大菱形**铺满画布**，四个角透明/留空 |
| 网格 | 4×4 = 16 个小菱形，每个菱形宽:高 = **2:1**，彼此**无缝咬合** |
| 视角 | 等距斜俯视约 45°（2:1 菱形），正交，无透视收缩 |
| 内容 | 只有地面纹理；**无物件、无角色、无阴影投影、无格线、无数字、无边框** |
| 画风 | 16-bit 像素游戏地表，硬边像素，**无黑描边**，低饱和土色，平面色块，无渐变 |
| 配色 | 对齐现有青石冷调：草 `#5e7a4c` / 石板 `#8a908a` / 土 `#7f6d55` / 泥缝 `#6e6353` / 石亮 `#c8cbc2` / 石暗 `#7e8179` |

## 2. 提示词（直接复制）

### 2.1 通用主体（必贴最前）

```
A single continuous isometric ground tile sheet: one large diamond-shaped patch filling the
whole canvas, seamlessly subdivided into a 4 by 4 grid of 16 smaller diamond tiles.
Each small diamond is exactly twice as wide as it is tall (2:1 isometric rhombus),
and all 16 diamonds interlock edge-to-edge with NO gaps, NO outlines between cells.
Orthographic isometric top-down 45-degree view, no perspective, no foreshortening.
Authentic 16-bit pixel art terrain, crisp hard-edged pixels, flat cel shading,
NO black outline, NO contour line, no gradient, no anti-aliasing, no soft blur.
Muted desaturated earthy chinese wuxia village palette, soft cool green-grey tone.
Only flat ground texture, no objects, no props, no characters, no grass tufts sticking up,
no cast shadows, no grid lines, no numbers, no labels, no frames, no watermark.
Transparent or empty corners outside the large diamond.
```

### 2.2 负面词（必贴）

```
grid lines, cell borders, outline, black contour, numbers, text, labels, watermark,
gaps between tiles, separated floating diamonds, isolated tile islands,
objects, props, characters, trees, rocks, grass blades, flowers, shadows,
perspective, 3d render, photo, realistic, gradient, smooth shading, anti-aliasing,
oversaturated, neon colors, vignette, decorative frame
```

### 2.3 四套地形正文（选一套贴在通用主体后面）

**A · 青苔石阶（推荐，和现有石板路最搭）**
```
Surface material: weathered blue-grey stone flagstones with sparse moss creeping along
the seams, irregular hand-cut stone shapes, a few pale stone highlights on the upper-left
of each slab, darker grout lines, damp cool atmosphere.
```

**B · 浅水溪滩**
```
Surface material: shallow clear stream bed, smooth grey pebbles under pale blue-grey water,
small ripples, wet sand patches at the edges, cool and clean, low contrast.
```

**C · 落叶小径**
```
Surface material: packed earth path scattered with a few dry gingko and bamboo leaves,
small pebbles, subtle worn tracks, muted ochre-brown with grey-green edges.
```

**D · 碎瓦土坡**
```
Surface material: broken grey clay tile fragments half buried in dark earth,
small dirt clumps, weathered and old, desaturated grey-brown, no grass.
```

### 2.4 中文对照（给支持中文的绘图工具）

```
一张连续的等距地面大图：一整块大菱形铺满画布，无缝分成 4×4 共 16 个小菱形瓦片。
每个小菱形宽是高两倍（2:1 等距菱形），16 块严丝合缝、格子之间没有缝隙和描边。
正交等距斜俯视 45 度，没有透视。16-bit 像素风地表，硬边像素，平面色块，
无黑色描边、无渐变、无抗锯齿、无模糊。低饱和土色、青石冷调。
只有地面纹理，不要任何物件、角色、草叶、投影、格线、数字、文字、边框。
大菱形以外的四个角留空或透明。
```

## 2.5 极简版（石子路方向，直接复制）

**正向**
```
One continuous isometric ground tile sheet, exact canvas size 1024x512 pixels, a 4x4 grid of 16 seamless diamond tiles forming one large diamond, each diamond tile exactly 256x128 pixels wide by tall (2:1 rhombus), edge-to-edge with no gaps. 16-bit pixel art, hard-edged pixels, flat colors, no outline, no gradient, muted desaturated blue-grey stone flagstones with sparse moss in the seams, chinese wuxia village style. Ground texture only: no objects, no shadows, no grid lines, no text.
```

**Negative prompt**
```
outline, gaps, separated tiles, grid lines, numbers, text, objects, shadows, gradient, blur, 3d, photo
```

**中文备用**
```
一张连续的等距地面大图，画布精确 1024×512 像素，4×4 共 16 块无缝菱形瓦片拼成一个大菱形，每块菱形的包围盒精确为 256×128 像素（宽是高两倍），彼此严丝合缝没有缝隙。硬边像素、平面色块、无黑描边、无渐变，低饱和青灰色石子路、石缝少量青苔，武侠小镇风格。只有地面纹理，无物件、无投影、无格线、无文字。
```

> 像素层级说明：1024×512 是**出图**尺寸 → 每格菱形 256×128；脚本缩到 256×128 后**每格瓦片 64×32**，正好对齐项目 TileSet。这两个尺寸写进提示词是给绘图工具定构图，最终 64×32 由我这边保证。

### 2.6 硬边像素强化版（即梦 AI 实测可用，2026-11-28）

> 11/28 第一张出图（1920×960）构图完美、水印没进格子，但画风是柔和渐变/3D 光照感，
> 和项目硬边像素瓦片不统一。原因：单纯写 "no gradient" 对即梦无效，必须**正面强调**像素画特征。
> 量化压色会冒粉色噪点，**不要用后期补救，直接重出**。

**正向（直接复制给即梦）**
```
2D复古像素艺术游戏地砖素材，一张连续的等距地面大图，画布1920×960像素，一整块大菱形铺满画面，内部无缝分成4×4共16块菱形瓦片，每块菱形宽480像素高240像素（宽是高的两倍），格子间严丝合缝没有缝隙。严格的16-bit像素画风：有限色板约12种颜色，纯色块填色，硬边缘，每个像素块清晰可见，无渐变，无抗锯齿，无柔和过渡，无光照明暗变化。低饱和青灰色石子路面，石板缝隙有少量苔藓。平面俯视等距45度，正交无透视。只有地砖纹理，无物件、无角色、无草叶、无投影、无格线、无数字、无文字、无边框。大菱形四角留白。
```

**负面（直接复制）**
```
渐变，柔和光照，3D渲染，写实，照片，抗锯齿，平滑过渡，阴影，高光，模糊，色彩丰富，鲜艳，水印，文字，数字，格线，边框，分离的瓦片，缝隙，物件，角色，植物，透视
```

> 尺寸说明：即梦出图是 1920×960 → 每格 480×240；切割脚本自动缩到 256×128 再切 64×32 瓦片。
> 只要保持 **2:1 宽高比**，出别的尺寸（如 1024×512）也行，告诉我实际尺寸即可。
> 水印提示：上一张的"即梦AI"两处都在大菱形外的空白角，被遮罩切掉了；重出时注意别让水印压进菱形内部。

---

## 3. 出图后我做什么

1. 检查 16 格是否对齐 2:1 网格；歪了就按格心校正（轻微）或让你重出（严重）。
2. `python tools/crop_iso_bigsheet.py 你的图.png render/新地形_16格.png` 切图。
3. 逐格看废格（串味/留缝/画歪），用备份或程序化补。
4. 等你确认后接进 `assets/ground_tileset.tres`，加 brush_name，同步 `main.gd` 地表常量。
   **不会动**已冻结的 `layout.json`，也不重建 v2 地图。

## 4. 省额度提醒

按你之前定的「3 张/天」节奏（见 `docs/prompts_next_batch.md`）：
一次只出**一套**地形（16 格够用很久），确认画风对了再出下一套；四套一次出容易串味且返工费额度。

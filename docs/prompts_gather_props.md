# 采集点素材提示词 · 草药丛 / 青石矿脉（2 张）

> 本分册 = 细节与压扁比例实测。**要出图直接开总集**：`docs/素材提示词总集.md` 第 3 节。

> 用途：给地图补上「可采草药」和「可采矿石」两种资源实体，让采集小游戏从"只有砍树"变成
> "砍树 / 采药 / 采矿"三条线。这两张图**同时用于地图实体和采集界面里的目标物**，不用另出特写图。
>
> 画风基准：`C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/assets/tree_round.png`
> （圆冠树，等距、低饱和土色、无黑描边、同色系压暗收边、左上打光）
> 石头基准：`C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/assets/rock.png`（96×78 山石）

---

## 一、通用风格段（每个提示词都贴在最前面）

**英文（推荐）**

```
isometric 2:1 pixel art game prop, chinese ancient mountain town setting, muted desaturated
earthy palette, 3 to 4 shades per material, soft light from top-left, thin darker colored edge
instead of a black outline, crisp hard-edged pixels, no anti-aliasing, no dithering gradient,
object centered and fully inside frame with small margin, plain solid white background
```

**中文关键词版（国产工具用）**

```
等距 2:1 像素风游戏物件，中国古代山村题材，低饱和土色配色，每种材质 3 到 4 阶明暗，
左上打光，边缘用同色系压暗一阶代替黑色描边，硬边像素、无抗锯齿，物件居中完整、四周留少量白边，纯白背景
```

## 二、通用负面词（每张都带）

```
black outline, thick dark outline, cartoon, anime, cel shading, 3d render, photo, realistic,
glossy specular highlight, drop shadow, cast shadow, ground shadow, blur, anti-aliasing,
smooth gradient, neon colors, oversaturated, fluorescent green, glowing gem, magic sparkle,
multiple objects, item sheet, grid, frame, border, background scenery, floor, grass field,
watermark, signature, text, ui, character, animal
```

---

## 三、草药丛 `bush_herb.png`

> 目标尺寸 **96×61**（显示宽 96px ≈ 1.5 格，高度到主角腰部）
> 出图建议 **512×512**，我缩到 96×61 并抠白底。
>
> ⚠️ **必须竖直压扁**：主角显示身高只有 76px（`PLAYER_SCALE=2.0`，帧内本体 16×36），
> 而 AI 出的草药原比例是 96×122 —— 草比人还高一半，会穿帮。
> 按等距游戏惯例把草丛压到腰高（纵向压缩约 0.5），看起来反而更贴地。
> 实测 96×61 最舒服；96×67 偏高但可接受；**绝不要超过 80**。

**英文**

```
a wild medicinal herb bush, 6 to 8 slender upright stems growing from bare dark soil,
long serrated narrow leaves in grey-green and olive tones, several stems topped with tiny
pale white-yellow flower clusters, one or two withered yellow-brown leaves mixed in,
stems spreading naturally and slightly asymmetric, root area showing a little dark brown soil,
low ground-hugging silhouette about knee height, seen from 2:1 isometric angle about 30 degrees
from above, whole bush centered with white margin around it
```

**中文**

```
一丛野生草药：6 到 8 根细长的茎从裸露的深褐色泥土里长出，叶片细长带锯齿，
灰绿与橄榄绿两种色调，几根茎顶端有细碎的白色偏淡黄小花，混着一两片枯黄叶子，
茎向四周自然散开、略微不对称，根部露出一点深褐泥土，整体矮矮贴地、约及膝高，
2:1 等距俯视约 30 度，整丛居中、四周留白
```

**注意**
- 不要底面椭圆阴影、不要成片草地、不要木桩石头
- 花要小、要碎，不要画成明显的野花特写（否则 96px 下会糊成一团白点）

---

## 四、青石矿脉 `ore_rock.png`

> 目标尺寸 **112×68**（显示宽 112px ≈ 1.75 格，比普通山石略大，用来区分"这是能采的"）
> 出图建议 **512×512**，我缩到 112×68 并抠白底。
>
> 参考：`rock.png` 96×78（普通山石，带柔和阴影）；这块要比它宽、比它扁，并且**带泥土底座**
> ——"有土台"是本项目里"可采集"的视觉规律（草药也有），普通装饰石只有阴影。

**英文**

```
a chunk of exposed blue-grey rock ore half buried in soil, 3 to 4 flat faceted planes in
isometric view, blue-grey body with slightly darker right-facing planes and lighter
top-left planes, 2 or 3 thin pale blue-white mineral veins running across the surface,
one freshly chipped notch on the left side showing a lighter inner cross-section,
base partly buried in dark brown soil with a few small loose stones and one small tuft of
short grass, seen from 2:1 isometric angle about 30 degrees from above, rock centered
with white margin around it
```

**中文**

```
一块半埋在土里的青灰色矿石，3 到 4 个平整的等距切面，石体青灰、右向切面偏暗、
左上切面偏亮，表面有 2 到 3 条淡青白色的细矿脉纹路，左侧有一处新凿开的缺口、
断面比外皮亮一档，石根半埋在深褐泥土里、散着几块小碎石和一撮矮草，
2:1 等距俯视约 30 度，整块居中、四周留白
```

**注意**
- **不要发光宝石、不要魔法光效**——这是普通青石矿，不是矿洞水晶
- 缺口必须画出来，它是我给"已被开采"预留的视觉线索
- 碎石不要撒太开，会超出 1 格 footprint

---

## 五、交付后的处理（我来做，你不用管）

1. 白底泛洪抠除 → 最大连通域去水印 → 清边缘晕色（沿用 `gen_pond3.js` / `gen_table.js` 那套）
2. BOX 采样降到目标尺寸 → alpha 二值化（≥128）
3. 颜色吸附回项目调色板（树/石的绿灰系），避免出现荧光绿
4. 宽高比微调：底边要能对齐菱形南尖，我会按"底尖比例 × 图宽"反算锚点，写进 `PROPS`
5. 落盘位置：`C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/assets/`

**文件名必须固定**：`bush_herb.png`、`ore_rock.png`（代码里按 id 挂，改名要同步改代码）

# 武学技能图标提示词（四门 · 圆形槽用）

> 本分册 = 细节与圆框约束的来由。**要出图直接开总集**：`docs/素材提示词总集.md` 第 4 节。

> 日期 2026-11-28。用途：填 `scripts/circle_icon.gd` 现在自绘的空圆环——
> 武学页「已学习武功」四格（34×34）和右侧六个圆形大槽都靠它。
>
> 取向（用户 2026-11-28 定）：**器物/符号化**，不画人形动作；**一张 2×2 图集**出四格，
> 省额度、风格天然统一。
>
> 目标尺寸 **32×32**（与 `assets/icons/` 全库一致，`circle_icon.gd` 里
> `draw_texture_rect` 是 1:1 直显、不缩放），出图请出 **1024×1024**。

## 一、出图前必须知道的四条约束

1. **圆框裁切**：图标贴上去是圆形槽（深底 `#14130f` + 品质色环）。构图要**收在居中圆形安全区**里，
   四个角不能放东西，否则被圆边切掉。
2. **深底可读**：主色用中间调，**禁止接近纯黑**的填充，也不要大面积纯白（在深底上像破洞）。
3. **不要长投影**：AI 爱自动加一片斜影，缩到 32px 就成一团灰雾。只要物件自身下缘一点暗部。
4. **四张主色必须分开**，否则 32px 同色系会糊成一块：
   陶炉暖褐 / 缠布米白 / 草鞋浅麦黄 / 剑冷银灰 + 石青灰。

## 二、图集整段提示词（复制到最前面）

```
a 2 by 2 grid sheet of four separate pixel art game skill icons, 4 cells arranged in 2 rows
and 2 columns, each cell contains exactly one isolated emblem on pure white background,
generous white margin inside every cell so nothing touches the cell borders,
every emblem is composed inside a centered circular safe area — nothing important near the
cell corners, because each icon will be displayed inside a small round dark frame,
no ground, no soil, no platform, no cast shadow, no frame, no grid lines, no numbers, no text,
all four share one consistent art style: pixel art game icon, 32x32 pixel art sprite look,
chinese ancient martial arts theme, muted desaturated earthy palette,
mid-tone values only — no near-black fills, no large pure-white areas, the icons must stay
readable on a very dark brown-black background,
3 to 4 shades per material, soft light from top-left, the darker shade on the lower-right,
edge defined by a darker shade of the same color instead of a black outline,
sparse dithering only, crisp hard-edged pixels, flat cel shading, no gradient
```

**负面词**

```
black outline, thick dark outline, dark border line, cartoon, anime, chibi, 3d render, photo,
realistic, glossy specular highlight, drop shadow, long cast shadow, ground, soil clump,
grass patch, platform, attached base, frame, border lines, grid lines, gradient, anti-aliasing,
blur, smooth shading, neon colors, oversaturated, multiple objects in one cell,
objects touching cell borders, uneven cell sizes, human figure, full body, face, hand with arm,
text, letters, numbers, watermark, signature
```

## 三、逐格描述（接上面整段后面，按格序）

```
row1: [1] a small round chinese clay incense burner standing on three short feet, warm brown
glaze with a darker lower half, a domed pierced lid, and one pale blue-grey smoke ribbon
spiralling upward from the lid in a single loop, the smoke tapering to a point, no fire, no ash;
[2] a single clenched fist facing the viewer, the hand and wrist tightly wrapped in dirty
off-white hemp cloth strips with a few loose fibres, the wrist cut clean and flat at the bottom,
no forearm, no sleeve, no body, knuckles forward, the wrap shading in two greys.

row2: [3] one woven straw sandal seen from below so the sole faces the viewer, pale wheat-yellow
plaited straw with visible crossing cords and a short heel strap, two bent grass blades curling
behind its upper edge, sole slightly tilted, nothing underneath it;
[4] a short straight chinese straight-sword driven diagonally down into a block of grey-blue
rock, the blade a cool silver-grey with a bright edge, three cracks radiating from where it
enters, the rock's top face lighter than its sides, a small dark wooden hilt with a plain guard
pointing up-left, the lower half of the blade buried in the stone.
```

**格位对照**：左上 养元诀（`manual`）· 右上 青石拳（`external_manual`）·
左下 踏草步（`internal_manual`）· 右下 碎石剑法（`yellow_scroll`）——两行按行读，
**不是四个角顺时针**。

## 四、中文版（国产工具，接在逐格描述后面）

```
像素风游戏技能图标，四个图标排在 2×2 网格里，每格一个独立图标、纯白背景，格内留足白边不贴边；
构图收在居中的圆形安全区内，四角不放东西（图标要放进小的圆形深色框里显示）；
不要地面、不要土坨、不要投影、不要外框、不要格线、不要数字和文字；
统一画风：32×32 像素图质感，中国古代武侠题材，低饱和土色，
只用中间调（不要接近纯黑，也不要大面积纯白，底子是深褐黑，图标必须跳得出来），
每种材质 3 到 4 阶明暗，左上打光、暗部压在右下，
边缘用同色系压暗一阶代替黑色描边，极少抖动，硬边像素，平涂。
```

## 五、收图后我做的（用户只管出图）

1. 按 2×2 切格 → 每格找非透明 bbox → 检查有没有越格/串色。
2. 白底→透明（只删"接近纯白且与背景连通"的像素）。
3. 居中贴进 32×32，必要时按全库平均占格率（约 26~28px 宽）微调视觉重量。
4. 圆形安全区自查：把 32×32 裁成圆看有没有切到主体。
5. 落位 `assets/icons_skill/<id>.png`（**不覆盖 `assets/icons/` 里那四本书的封面**——
   行囊/详情卡里露的是秘籍，书封面要留着），接进 `circle_icon.gd` 的 `texture`。
6. 跑 `--headless --editor --quit` 生成 `.import`，再三套相关自检 `fails=0` + 截图。

## 六、备用：单张版

额度够、或某格废了要单独返工时，把「二」的整段改成单图标版即可：

```
pixel art game skill icon, single emblem centered on pure white background,
composed inside a centered circular safe area, generous margin from every border,
pixel art game icon, 32x32 pixel art sprite look, chinese ancient martial arts theme,
muted desaturated earthy palette, mid-tone values only (no near-black fills),
3 to 4 shades per material, soft light from top-left, darker shade on the lower-right,
edge defined by a darker shade of the same color instead of a black outline,
sparse dithering only, crisp hard-edged pixels, flat cel shading, no gradient,
no ground, no soil, no platform, no cast shadow, no frame, no text
```

后面接「三」里对应的那一格描述（去掉 `[n]` 编号即可）。

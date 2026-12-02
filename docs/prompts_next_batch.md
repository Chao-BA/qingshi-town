# 下一批素材提示词 · 省额度版（3 张/天）

> 本分册 = 细节与额度排法。**要出图直接开总集**：`docs/素材提示词总集.md` 第 2、7 节。

> 日期 2026-11-24。用户出图免费额度约 **3 张/天**，所以按「一张图塞多个物件」来组织。
> 你之前那 16 个图标就是**一张 4×4 图集**出的（`good3f.png`），同样的路子这里接着用。

## 0. 三张额度怎么花

| 天 | 额度 | 出什么 | 得到 |
|---|---|---|---|
| 第 1 张 | 1 张 | 后山 B 套 **4×4 图集** | 11 个后山场景物件 |
| 第 2 张 | 1 张 | 图鉴 Q 版 **狼+蛇 2-up** | 2 张图鉴头像 |
| 第 3 张 | 1 张 | **机动**：返工废格 / 补战斗敌人 | 备用 |

11 个后山物件 + 2 个头像，**2 张额度搞定**，第 3 张留着返工——AI 出图集经常有 1~2 格画歪或串味，有机动额度才不卡进度。

先去重，这些别再花额度：老者头像、地面采集物 3 张、第三批 16 图标（都给过了）；角色动作表（AI 生会抽搐，用免费包换色）；音效（找素材库，不出图）。

## 1. 画风分两套，别混

- **A 套**（道具图标，进 `assets/icons/`）：32×32，**无黑描边**，同色系压暗收边，低饱和土色。
- **B 套**（场景物件/采集物，摆地图上）：48×48，**等距斜俯视、无黑描边**，靠深浅色块分体积（对齐现有树石），低饱和土色。**物件不自带土坨/草垫底座。**

第 1 张图集全是 B 套；第 2 张狼蛇头像是单独的 Q 版风格。两套别塞进同一张图，AI 会串味。

> **2026-11-24 修订**：原 B 套写「带深色描边才能在草地上立住」是误判——游戏现有树石无黑边，粗描边会像贴纸；首版出图还每格自带土坨底座，摆上去像补丁。下面提示词已按这两点重写。

---

## 2. 第 1 张：后山物件 4×4 图集（B 套，11 个）

**出图尺寸建议 1024×1024**（4×4，每格约 256²，缩到 48×48 有足够细节）。

**图集专用提示词（直接复制，放在最前面）**
```
a 4 by 4 grid sheet of separate pixel art game assets, 16 cells arranged in 4 rows
and 4 columns, each cell contains exactly one isolated object on pure white background,
generous white margin inside every cell so objects never touch the cell borders,
NO ground patch, NO soil clump, NO grass tuft, NO platform under any object —
the object is the entire asset and its bottom is cut clean, nothing attached below it,
all 16 objects share one consistent art style: chinese ancient mountain wilderness,
isometric three-quarter top-down view at about 45 degrees, like 16-bit RPG world map props,
NO outline, NO black contour — volume shown only by 2 to 4 flat color blocks per material,
the darker shade on the lower-right side, soft light from top-left,
muted desaturated earthy palette, flat cel shading, no gradients, crisp hard-edged pixels,
no grid lines, no frames, no text
```

**负面词**
```
outline, black contour, dark border line, soil clump, grass tuft, ground patch, platform,
attached base, cast shadow, overlapping objects, objects touching cell borders,
uneven cell sizes, gradient, anti-aliasing, smooth shading, 3d render, photo, realistic,
oversaturated, neon colors, background scenery, grass field, frame, border lines, text, watermark
```

**每格画什么**（按行从左到右；后 5 格画重复件当备份，防某格废掉）

| | 第1列 | 第2列 | 第3列 | 第4列 |
|---|---|---|---|---|
| **行1** | 灵芝 | 老山参 | 蜂巢 | 山栗 |
| **行2** | 松树 | 竹丛 | 灌木丛 | 岩石堆 |
| **行3** | 水洼 | 木栈道 | 后山入口木牌 | 松树（备份） |
| **行4** | 蜂巢（备份） | 岩石堆（备份） | 水洼（备份） | 灌木（备份） |

**逐格物件描述**（贴在通用图集提示词后面，按格子顺序列出）
```
row1: [1] a wild lingzhi mushroom, flat fan-shaped reddish-brown cap with faint concentric rings and a short pale stem, no soil; [2] a wild ginseng root, pale gnarled root with three green leaves on top, no soil; [3] a broken chunk of wild honeycomb with golden hexagonal cells, no leaves underneath; [4] three chestnuts and one opened spiky green burr shell, no ground.
row2: [5] a chinese mountain pine tree with dark green needle clusters and a gnarled trunk, no ground; [6] a small clump of green bamboo with visible node rings, no ground; [7] a dense low shrub with small dark leaves and a few red berries, no ground; [8] a small pile of grey-brown mountain rocks, no grass between them.
row3: [9] a small shallow stream pool of clear blue-grey water ringed by smooth pebbles, no grass; [10] a short section of weathered wooden plank walkway, no grass; [11] an old wooden signpost with a horizontal plank and abstract carved marks (not readable characters), no stone base; [12] same mountain pine as cell 5.
row4: duplicate backups of cells 3, 8, 9 and 7.
```

**出图后我做的处理**：逐格找非透明 bbox → 检查有没有越界/串格 → **若 AI 仍带出土坨/草垫，沿物件底缘裁掉** → 缩到 48×48，必要时加深暗部让无描边物件也能在草地上立住 → 命名对上 id 接进地图和采集点。废格用行 3~4 的备份补。

---

## 3. 第 2 张：图鉴 Q 版狼 + 蛇（2-up）

一张图里并排画两个头像，风格才一致。

```
two separate chibi pixel animal portraits side by side on pure white background,
each head centered with generous margin, [left] a cute chibi wolf head with grey fur,
darker ear tips, rounded triangular ears and small dark nose, [right] a cute chibi snake
head slightly coiled with green scales, simple darker pattern and small forked tongue,
both with big simple friendly eyes, chibi pixel art style, muted earthy colors,
thick dark outline, flat cel shading, crisp hard pixels, no text, no frame
```

**负面词**
```
scary, realistic, 3d render, photo, full body, more than two heads, dark shadow,
gradient, text, watermark, frame
```

---

## 4. 第 3 张：机动

优先留给第 1 张图集的返工。如果图集 16 格都干净，再考虑战斗敌人——但那是最后才做的玩法，且**只能单张出**（全身立绘细节多，拼图集会糊）：

- 野狼：`a wild grey wolf standing side view, lean build, dark grey fur with lighter belly, alert posture, full body, pixel art, muted earthy palette, thick dark outline, pure white background`
- 毒蛇：`a coiled venomous green snake, dark pattern along the back, raised head, forked tongue, full body, pixel art, muted earthy palette, thick dark outline, pure white background`
- 山贼：`a chinese ancient mountain bandit in coarse brown clothes with a headband, holding a simple knife, full body standing front view, pixel art, muted earthy palette, thick dark outline, pure white background`

> 战斗敌人只出单张立绘，**别让 AI 出多帧动作表**（帧间不一致会抽搐）。真要动起来还是走免费包换色。

---

## 5. 出图后的固定流程（你只管出图）

1. **白底 → 透明**：连通判定只删"接近纯白且与背景连通"的像素，物件内部浅色不动（这坑踩过两次）。
2. **切图集**：16 格图集用 `tools/split_user_icons.js`（4×4 分格 + bbox + 最近邻），场景物件我会调缩放参数到 48×48。
3. **裁底座 + 缩尺寸**：AI 带的土坨/草垫沿底缘裁掉；整数倍降采样，边缘不糊；按现有物件占格率微调。
4. **导入**：跑一次 `--headless --editor --quit` 生成 `.import`，再接进 `ItemDB` / 采集点 / 地图布局。

**老坑提醒**：别让 AI 画长投影（缩到 48px 会成一团灰雾）；A 套图标和 B 套场景物件**都不要黑描边**，区别只在视角（A 正/俯视小物件、B 等距 3/4）和尺寸（32 vs 48）；两套别塞同一张图；Q 版狼蛇头像那张是单独风格，不在此列。

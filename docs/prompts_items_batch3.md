# 物品图标提示词 · 第三批（16 个）

> 本分册 = 细节与交付记录。**要出图直接开总集**：`docs/素材提示词总集.md` 第 1 节。

> 用途：补齐/扩充道具图标，让每个物件都长成同一套画风。
> 现有 34 张是手工抠的像素图，**没有黑描边**、低饱和土色、左上打光。金疮药目前是代码字符画，
> 跟它们摆一起最出戏，所以这批第一张就是它。

## 一、通用风格段（每张都贴在最前面）

**英文（推荐，直接放在物件描述之前）**

```
pixel art game item icon, 32x32 pixel art sprite, single object centered, side view or slight
three-quarter top-down view, chinese ancient small mountain town setting, muted desaturated
earthy palette, 3 to 4 shades per material, soft light from top-left, thin darker colored edge
instead of a black outline, sparse dithering only, crisp hard-edged pixels, object fills most
of the frame with a small margin, plain solid white background
```

**中文关键词版（国产工具用，接在物件描述后面）**

```
像素风游戏物品图标，32×32 像素图，单物件居中，正面或轻微斜俯视，
中国古代山村题材，低饱和土色配色，每种材质 3 到 4 阶明暗，左上打光，
边缘用同色系压暗一阶代替黑色描边，极少抖动，硬边像素，物件占满格子留少量边距，纯白背景
```

## 二、通用负面词（每张都带）

```
black outline, thick dark outline, cartoon, anime, 3d render, photo, realistic, glossy specular
highlight, strong drop shadow, long cast shadow, blur, anti-aliasing, smooth gradient, neon colors,
oversaturated, multiple objects, scattered items, frame, border, background scenery, floor, table,
watermark, signature
```

---

## 三、16 个物件

> 出图建议统一 **512×512**，我会缩到 32×32 并做最近邻 + 白边清理。
> 文件名按括号里的 id 存，我这边直接接进 ItemDB 就不用改代码。

### 1. 金疮药（`healing_salve`）— 替换掉现在的字符画瓶子

```
a small chinese ceramic medicine bottle with rounded shoulders, off-white glazed body,
a dusty red cloth stopper tied with a thin hemp cord at the neck, one narrow paper label
pasted vertically on the body, slightly weathered, no readable text on the label
```
中文：小白瓷药瓶，圆肩，口上塞着一团暗红布塞、颈间系一根细麻绳，瓶身贴一张竖条纸签（不要能读的字）。

### 2. 灵芝（`lingzhi`）

```
a single lingzhi mushroom cap, flat fan-shaped glossy reddish-brown cap with faint concentric
growth rings, pale cream underside rim, short dark stem at the bottom
```
中文：一枚灵芝，扁平扇形菌盖，赤褐色带淡淡的同心生长纹，边缘一圈米白，底下短柄。

### 3. 老山参（`ginseng`）

```
a ginseng root, pale cream human-shaped root with several thin forked roots, a small cluster of
three green leaves on a short stem at the top, faint horizontal ring marks on the body
```
中文：一支山参，米黄人形根，下方分出几缕细须，顶端一小簇三片绿叶，根身有横向细纹。

### 4. 回气丹（`qi_pill`）

```
three small round reddish-brown pills piled on a small square of folded brown kraft paper,
pills have a soft matte sheen with a single tiny highlight each
```
中文：三颗赭红小药丸堆在一小片折角的牛皮纸上，丸面微哑光，各带一点高光。

### 5. 药酒（`medicinal_wine`）

```
a small round-bellied clay wine jar, dark olive-brown glaze, mouth sealed with a dusty red cloth
and tied with hemp twine, a short paper tag hanging from the twine
```
中文：小陶酒坛，深橄榄褐釉，坛口红布封口、系麻绳，绳上挂一张小纸签。

### 6. 竹筒（`bamboo_tube`）

```
a short section of green bamboo tube used as a water container, one open end plugged with a
wooden cork, a hemp cord loop handle tied around the middle, visible bamboo node rings
```
中文：一节青竹筒当水器，一端木塞封口，中间系一圈麻绳提手，看得见竹节。

### 7. 兽皮（`animal_hide`）

```
a folded animal pelt, greyish-brown fur on the outside, pale tan leather underside showing at
the fold, roughly rolled with the tail end hanging out
```
中文：一张折叠的兽皮，外层灰褐短毛，折口露出浅褐内皮，大致卷起、尾端垂出来。

### 8. 蜂巢（`honeycomb`）

```
a broken chunk of wild honeycomb, warm golden-amber hexagonal cells, a few cells empty and dark,
a little honey glistening at the bottom edge
```
中文：一块掰下来的野蜂巢，金黄琥珀色六边形巢房，几个空巢发暗，底边挂着一点蜜。

### 9. 山栗（`chestnut`）

```
three chestnuts clustered together, dark reddish-brown glossy shells, pale flat bases,
small pointed tips, one slightly overlapping the others
```
中文：三颗山栗聚在一起，深红褐亮壳，底面浅色平整，带小尖头，一颗略压住另一颗。

### 10. 鸟蛋（`bird_egg`）

```
two small speckled bird eggs lying in a loose nest of dry straw, cream shells with fine brown
speckles, one egg tilted against the other
```
中文：两枚带褐色细斑的米色鸟蛋，垫在几根干草上，一枚斜靠着另一枚。

### 11. 斗笠（`bamboo_hat`）

```
a conical woven bamboo hat seen from a slight three-quarter top-down angle, pale tan woven
surface with visible radial ribs, small pointed tip, dark underside rim
```
中文：锥形竹编斗笠，轻微斜俯视，米黄编织面看得见放射状竹骨，顶部小尖，底沿一圈深色。

### 12. 蓑衣（`straw_cape`）

```
a straw rain cape laid open, layered dried grass strands hanging downward, a hemp rope tie at
the shoulder, warm tan and pale ochre tones
```
中文：摊开的草编蓑衣，草茎一层层向下垂，肩部系一根麻绳，暖褐色与浅赭色。

### 13. 柴刀（`woodcutter_knife`）

```
a short heavy chopping knife, thick dark steel blade with a worn cutting edge, short wooden
handle wrapped with hemp cord, blade pointing up-right
```
中文：短柄厚背柴刀，深色钢刃、刃口有磨损，木柄缠麻绳，刀身斜向右上。

### 14. 药方（`prescription`）

```
a folded yellowed paper prescription, vertical columns of abstract ink brush strokes (not
readable characters), a small square vermilion seal stamp at the bottom corner, one crease line
```
中文：一张折过的发黄药方，竖排抽象的毛笔笔画（不要能读的字），右下角一方朱红印章，有一道折痕。

> 这张要把负面词里的 `text` 去掉，否则 AI 会拒绝画字迹；用 "abstract ink brush strokes, not readable characters" 代替。

### 15. 铁钥匙（`iron_key`）

```
an old iron skeleton key, dark pitted metal, round bow with a simple pierced hole, straight shaft
with two square teeth at the end, slight rust at the joints
```
中文：老式铁钥匙，深色麻点铁质，圆环柄中间一个孔，直杆末端两个方齿，接头处略有锈。

### 16. 油纸伞（`oil_paper_umbrella`）

```
a closed traditional oil-paper umbrella standing at a slight angle, pale ochre paper canopy
folded into pleats, visible bamboo ribs along the folds, middle bound with a hemp cord, short
dark wooden handle at the bottom
```
中文：收拢的油纸伞斜立着，米黄纸伞面折成褶，褶脊上露出竹骨，中段用麻绳束住，底部短木柄。

---

## 四、出图后我会做的处理（你只要出图就行）

1. **白底→透明**：从背景透明区做连通判定，只删"接近纯白且与背景连通"的像素，人物/物件内部的浅色不动。
2. **缩到 32×32**：整数倍降采样 + 最近邻，边缘不糊。
3. **统一视觉重量**：如果某张物件明显比现有图标小/大，我会按现有图标的平均占格率（约 26–28px 宽）微调，不改你的画。
4. **导入**：跑一次编辑器生成 `.import`，再接 `assets/icons/<id>.png`。文件名对上 id 就自动生效，代码不用改。

**三条要避开的坑**（跟上次一样）：

- **别让 AI 画长投影**：它会自动给物件加一片斜影，缩到 32px 后变成一团灰雾。只要物件正下方一点点暗部。
- **别出多物件拼图**：一张图一个物件，不然切图时抠不干净。
- **别让 AI 描黑边**：这批图标是"同色系压暗"当边缘，黑边会让它在新图标里像贴纸。

---

## 五、实际交付（2026-11-23）

用户提供 `D:/像素小游戏/DIYsucai/good3f.png`（186×188，4×4 网格），已切图缩放进 `assets/icons/`。
原提示词里第 1 张按「回气丹」描述出图，实际画成了**药囊**；用户确认改为**金疮药**，
第 4 张改为**药酒**，第 5 张是普通**酒**（新登记 id `wine`，已上货架）。
`qi_pill`（回气丹）仍是字符画占位，等下一批图。

| 格 | id | 格 | id |
|---|---|---|---|
| 1 | `healing_salve` | 9 | `chestnut` |
| 2 | `lingzhi` | 10 | `bird_egg` |
| 3 | `ginseng` | 11 | `bamboo_hat` |
| 4 | `medicinal_wine` | 12 | `straw_cape` |
| 5 | `wine` | 13 | `woodcutter_knife` |
| 6 | `bamboo_tube` | 14 | `prescription` |
| 7 | `animal_hide` | 15 | `iron_key` |
| 8 | `honeycomb` | 16 | `oil_paper_umbrella` |

白边检测：原图贴边像素 2467、近白残留 0；缩到 32px 后贴边 2061、近白 4（均为米黄纸/布本身，非抠图残留）。

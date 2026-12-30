# AI 落地说明 · 河床水体 v1

> 面向接手实现的 AI/开发者。目标：在运行时复现 v1 的**固定水位**外观与动画。外观已定稿；如无新的人工指令，不要改配色、布局、泡沫密度，也不要恢复任何荷花/荷叶内容。

## 1. 验收物与口径

- 原生逻辑像素：干瓦片 **64×32**；演示画布 **1136×592**（19×15 草格、双网格覆盖层）。预览用最近邻，不做抗锯齿。
- 运行时每帧应连续可用；视觉基准是 `golden_frames/frame_00.png` … `frame_31.png`（原始 RGB、无 GIF 量化）。
- GIF 只是给人看的：共享 160 色自适应调色板、无抖动、120 ms/帧。不要用 GIF 的调色板当运行时调色板。
- 参考实现：`reference_impl/render_full_water_preview.py`，精确命令：

```powershell
python reference_impl/render_full_water_preview.py 2 --deep --wave-v2 --foam-move
```

`reference_impl/wave_modes.json` 是下面所有频域系数（float）的机器可读导出，跨语言移植时不必复刻 NumPy RNG。

## 2. 底层素材：干河床双网格

- `dry_tileset/riverbed_master_256x128.png`：4×4=16 格，每格 64×32 RGBA。`row=floor(mask/4)`, `col=mask%4`。
- 位定义 `T=1,R=2,B=4,L=8`；置 1 表示该方向**属于河床**（低处）。`0x0` 全透明（纯草地）；`0xF` 纯河床无岸。其余是直岸/对角双湾/单角床/三水角等。
- 适用双网格：演示中在 `(p+q)%2==1` 的覆盖点采样四邻域草格，`bed` 为真则置位 T/R/B/L。可直接复用现成双网格插件；底层无需重画。`dry_tileset/README.md` 与 `riverbed_master_tileset.json` 记录了逐格标注、透视遮挡、12 个暖土色、单像素硬边。
- 干素材 alpha 仅 0/255，无渐变；不要过滤插值。`riverbed_master_261x133_1px_gutter.png` 只是切片方便版，运行用无间距图集或单张。
- `grass7-export.png` 是用户给的预览底图，运行时请用项目自己的草地；透明区域是留给它的。

## 3. 固定覆盖：−2 px 水位

`full_water_masks.py` 从干瓦片颜色推出湿区，确定性规则：

1. `PURE_RIM` = 不透明且颜色属受光岩顶色（`g.RIM`，不含暗色河壁/河床/碎石）。
2. 满水线 `WATER_FULL = OPAQUE & ~PURE_RIM`：床面、散石、被切开的暗河壁都在水下，只露岩顶。
3. **v1 用 `lowered(2)`**：在水面内，删除到任一干燥岩顶的欧氏距离 ≤2 px 的像素；向上/向下取整同参考代码（枚举 `dx²+dy²≤4` 邻域）。得到每格 `WATER[m]`，按覆盖位置 OR 成屏幕 `WET`。

`WET` 在演示画布上 **36,820 px**。16 格覆盖像素数（mask 0→15）：

```text
[0, 149, 154, 396, 154, 303, 394, 647, 149, 391, 303, 638, 396, 650, 636, 1024]
```

这是唯一水位，不做高度渐变/可调水位。`layers/wet_mask_low2_gray.png` 可用于对答案。任意新地图仍按每格 `WATER[mask]` 铺。

## 4. 水深代理与水体底色

- 参考图尺寸 `W=1136,H=592`，`WET` 布尔图经 `PIL.ImageFilter.GaussianBlur(radius=13)`，取 `soft/255`：

```text
d = clip((soft - 0.5) * 2, 0, 1) ** 1.12       # 浅水→深潭；仅 WET 内有意义
```

  这是“宽水面中间深、近岸和窄水道浅”的**视觉代理**，不是水文求解。`layers/depth_proxy_gray.png` 是 `round(d*255)` 的辅助图；要逐像素重现金帧请用上式的 float 值。演示图 `d` 分位数(5/25/50/75/95%) ≈ `0 / .122 / .402 / .723 / .913`，最大 1。
- 时间 `t` 秒，循环 `T=3.84`。`BROAD_V2` 是 `wave_modes.json` 中 8 个模态按 `Σ amp·cos(kx·x+ky·y+ph+om·t)` 求和、再除全画布标准差，得 `broad`；`shade=clip(broad/3,-1,1)`。
- 深度三段色：`c0=(79,143,158)` 浅、`c1=(45,112,146)` 中、`c2=(23,68,108)` 深。

```text
wmid  = clip(d*2, 0, 1)
wdeep = clip((d-0.5)*2, 0, 1)
tint_d = (c0*(1-wmid) + c1*wmid)*(1-wdeep) + c2*wdeep
tint   = tint_d + shade*(-6,-4,-2)
a_d    = (0.80 + 0.10*d**1.15) + 0.026*tanh(broad*0.9)
a3     = clip(a_d + 0.022*shade, 0, 1)
water  = a3*tint + (1-a3)*BASE_RGB
```

  只替换 `WET` 内像素。即：浅缘名义不透明度 **80%**，深潭中心约 **90%**；是普通 sRGB 数值混合，无预乘/线性化。`BASE_RGB` 是已铺好的干素材+草地底图。

## 5. 水面反光（wave v2）

- 与水体同一坐标系；不是每格重复。对以下四组模态分别求和并除全画布标准差。角度弧度，`rr` 固定种子 `np.random.default_rng(seed)`；直接读取 `wave_modes.json` 更稳。

| 集合 | seed | 数量 | k 范围 | 角度范围 | 每模态 cycles 池 | decay |
|---|---:|---:|---|---|---|---:|
| BROAD_V2 | 20261224 | 8 | .012–.040 | 0…2π | -1,0,0,1 | .16 |
| RIP_V2 | 8841 | 10 | .24–.58 | 1.22…1.92 | 1,1,2,2,-1 | .14 |
| CROSS_V2 | 5573 | 6 | .15–.30 | -.28….28 | 1,2,-1 | .17 |
| ENV_V2 | 9901 | 9 | .035–.11 | 0…2π | -1,0,0,1 | .16 |

  生成：`kx=k·cosθ, ky=k·sinθ`，`amp=1/(0.55+decay·i)^.32`，`ω=cycle·2π/T`，`ph~U(0,2π)`；场=Sigma amp·cos(kx·x+ky·y+ph+ωt)，再除标准差。`BROAD_V2` 已用于水体；反光用：

```text
W   = normalize(RIP + 0.22*CROSS)       # 各场先各自标准化再组合，再标准化
env = ENV
gate = clip((env + 0.42)*0.88, 0, 1)
glow = clip((W - 0.44)/1.50, 0, 1)**1.2
heart= clip((W - 1.02)/0.95, 0, 1)**1.1
DEEP_VIS = 1 - 0.38*d                  # 深水压弱水面亮斑
a_soft  = clip(0.44*glow *(0.28+0.72*gate)*DEEP_VIS, 0, 0.42)
a_heart = clip(0.52*heart*gate*DEEP_VIS, 0, 0.54)
```

  在 `WET` 内，先对 `m_soft = glow>0.035` 以 `a_soft` over 混合 `(124,184,202)`；再对 `m_heart = heart>0.025` 以 `a_heart` 混合 `(186,224,229)`。`over`: `out=base*(1-a)+rgb*a`。形态应是横向拖长、软边、时隐时现的浅青光斑；深潭中更弱。全部频率整数周期/循环，T 内闭合。

## 6. 向岸推进的白色碎浪

先算每像素到最近非湿边界的**四邻域内距离环**：迭代 `erode4`（上/下/左/右），第1环=湿区最外缘，最多12环。记 `DEPTH_PX`（单位原生 px；`layers/` 和参考代码可取到）。

- 两个静态频谱：`FOAM_C1=alt_modes(seed3101,count8,k .085–.24,decay.16,cycles[0])`，`FOAM_M1=alt_modes(seed7723,count12,k .33–.82,decay.16,cycles[0])`，角度均0…2π；见 `wave_modes.json`。各自除标准差后：

```text
gate_raw = 0.82*C1 + 0.42*M1 ;  gate_static = gate_raw/std(gate_raw)
wob_raw  = 0.72*C1 + 0.30*M1 ;  wobble      = wob_raw/std(wob_raw)
```

- 常量：波长 `λ=4.0 px`，最大摆荡带 `Dmax=9 px`，每循环浪周期数 `loops=2`，半厚 `σ=.82 px`。时间 `t`，`T=3.84`。

```text
deff   = DEPTH_PX + wobble*0.48
phase  = deff/4.0 + 2*t/T + 0.25
front  = exp(-((cos(2π*phase)-1)/(2π*.82/4.0))**2)
depn   = clip(DEPTH_PX/9.0, 0, 1)
env_f  = clip(sin(π*depn), 0, 1)**0.85
cover  = clip((gate_static-0.02)/1.15, 0, 1)
val    = clip(front*env_f*cover, 0, 1) 仅在 WET
```

- 色阶（不透明硬色，对 `WET` 内按阈值从低到高覆盖）：`val>.20 → (168,207,208)`；`.36 → (207,229,222)`；`.56 → (235,242,232)`；`.76 → (248,249,240)`。泡沫层最后画，盖住反光与水体；**只有4个纯色，alpha 0/255**。
- 运动方向：`phase` 随 t 增，整数值对应峰位 `DEPTH_PX≈4(n-.25-2t/T)-wobble*.48`；随时间 d 减小，浪从河心推向岸边；靠岸 `env_f→0` 前浪淡出；后一个峰按 λ 间距续上，新峰从外带渐显。`loops=2` 使泡沫模式每 T/2=1.92 s 重复一次，而水体/GIF T=3.84 s 闭合。
- `foam_layer_frame00_rgba.png` 是第0帧外包样例；运行时不能整段平移这一张位图当动画（会露出透明洞/边缘穿帮），应按上式逐帧求，或预烘32张RGBA层循环。

## 7. 帧、播放与建议实现

- 32 帧：`t_i = T*i/32`, `i=0..31`；120 ms/帧，循环播放，首尾相接。参考最终一帧后回到 frame00 无跳变。不要用 GIF 帧直接抠图；用参考脚本/公式生成无损帧。
- 推荐引擎结构：双网格底层（普通 TileMap/瓦片层）→ 透明湿区/效果层（每格覆盖图或屏幕遮罩）→ 1个水体+深浅 shader → 反光复用同一 shader/另一 canvas pass → 泡沫 shader/预烘层。效果是**世界空间/屏幕空间坐标**，不要逐格重复采样同一噪声，否则会周期纹。
- 引擎若不支持 float 噪声实时计算：可直接把 golden 帧用于仅验证；生产建议把水色/反光/泡沫按上式烘成32帧透明序列或小尺寸纹理循环。`grass7-export` 只是参考场景底图，地图可任意；双网格16瓦片本身通用。

## 8. 验收清单

1. `reference_impl` 重跑成功，`frame(t=0)` 与 `golden_frames/frame_00.png` **逐像素完全一致**；输出湿像素 36,820；深度分位数 `[0,.122,.402,.723,.913]`。
2. GIF/预览：1136×592，GIF 32帧、每帧120ms、loop=0；所有32帧不要求各不相同但必须连续运动。
3. 泡沫验收：32帧中只有**16种**不同泡沫层；每帧泡沫像素数序列（i=0..15循环两遍）：

```text
3203,3489,3649,3190,3005,3307,3508,3056,2930,3257,3166,3247,3101,3433,3281,3384
```

   相邻帧泡沫掩码变化像素数 min/median/max = **370/645/1063**（证明在动，不是静态贴图）；颜色只能出现上列4种白/浅青白。视觉上应是前浪到岸消失、后面的浪接上。
4. 深浅验收：近岸/窄道浅青、中央宽池深蓝且河底更不明显；浅区名义不透明度0.80、深核0.90；水面横向柔光斑在深水更弱。对照 `visual_target/preview_detail_5x.png`。
5. 禁止项：无荷花/荷叶/水草/鱼/石头堆积等新增装饰；无抗锯齿、无渐变PS光晕、无文字水印、无可调水位；干素材及底图不得被改色。若移植到GPU，建议以原始 golden 帧做回归：逐通道平均绝对误差 ≤2/255、99百分位 ≤6/255（仅GPU舍入容差；纯参考脚本须bit-exact）。

## 9. 速查源文件

- 合成顺序/所有公式：`reference_impl/render_full_water_preview.py`，入口 `frame(t)`（约256–338行），`moving_foam(t)`（224–244行）。
- 16格湿区：`reference_impl/full_water_masks.py`，要 `lowered(2)`（不是默认 `WATER_FULL`）。
- 干图集与调色板：`reference_impl/generate_riverbed_master.py` + `dry_tileset/riverbed_master_tileset.json`。
- 质量校验：`manifest.json` 的 SHA-256；`layers/` 的灰度辅助图；`golden_frames/` 的32张原始帧。

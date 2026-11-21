# 青石镇 · 项目交接单

> 给"新会话里的自己"看的一页纸。读完这份 + `git log --oneline -15`，就能接手。
> **新会话请先读同目录的 `HANDOFF.md`**（一页纸：环境命令、当前状态、别动的文件、八条铁律），
> 本文件是它的详细展开版。
> 最后更新：2026-11-21 16:40

## 0. 一句话现状

Godot 4.7.2 等距像素小游戏，2D 预制体（`.tscn`）路线。已完成：地形/碰撞/深度遮挡/渐隐、背包、拾取交互、桌上摆件（桌子+桌上包子）。
分支 `prefab-props`（`master` 是迁移前的旧版本，别动）。

**2026-11-20 本轮**：地表图集换成「配色 A 青石冷调」（`gen_tileset.js --palette=A`），并新增**第二套地图**
`scenes/editor/level_editor_v2.tscn` + `assets/layout_v2.json`（26×20，只用工坊体系建筑，无老茅草屋）。
两套地图各导各的 json。**默认跑 v2**（`--map=v1` 看旧镇，`--layout=` 可指定任意布局），
HUD 左上角常显「地图：…」，避免"在编辑器里搭 v2、按 F5 却看到旧镇"的误会。旧地图 `layout.json` 一字未动。

**维护范围（2026-11-20 定案）**：**旧镇 v1 冻结**——`assets/layout.json`、`scenes/editor/level_editor.tscn`
从此只读，当作老版本对照 / 回归基准，不再改地表、不再加物件、不再换建筑。
**以后所有新内容（地图、建筑、物件、玩法）只进新镇 v2**：`scenes/editor/level_editor_v2.tscn` +
`assets/layout_v2.json` + `tools/_build_v2.gd`。要改地图一律开 v2 那个场景。
`main.gd` 的 `v1` 条目保留（`--map=v1` 还能进旧镇看老版本），但不投入维护。

**主角换成动作表（2026-11-20 收尾）**：原先那个程序化 20×25 ASCII 小人（`SPRITE_PAL`/`FRAME_A..D`）
已停用，改用 `assets/player_wuxia05.png`（武侠修仙免费包 5 号角色）的 64×64 动作表，
正面/侧面/背面三套各 6 帧，`scale=2`、锚点 `(32,63)`、一格走完一轮 6 帧。细节见第 3 节。

**2026-11-21 本轮（三条线，全部已提交、自检全绿）**：
1. **视角**（`83e3194`）：Tab 全景**常驻**（边走边看，不再一走动就弹回跟随）、滚轮/`-` `=`
   分档缩放 `ZOOM_STEPS`、`user://view.cfg` 记住偏好、`--overview/--follow/--zoom=` 可覆盖。
   ⚠️ 逻辑视口恒 640×400，全屏只是整数倍放大**不多露地图**；真想看全镇只能降 `cam.zoom`
   （全屏 4× × 0.5 档 = 每美术像素 2 屏 px，最锐利）。他用编辑器"嵌入游戏"跑时 F11 无效（嵌入只支持窗口）。
2. **渐隐两连修**（`45768e0`、`cae9054`）：洞的 shader 梯度写反（洞只有一个点）→ 梯度改到
   `radius→radius+edge`、洞心上移 `HOLE_LIFT=36`；真元凶是 `player_layer()` 用包围矩形判重叠
   把 8 格外的房子算成"人在后面"，而 `_update_player_layering()` 又用**一个** z 表达所有物件关系，
   一个 -1 就把玩家沉到身后石头之下 → 改 alpha 掩膜按实心像素判、玩家不参与 z。
3. **穿模**（`004559b`）：「人在前面」的判定只用于关渐隐、没落到画面上，一整张贴图按南角锚点
   y-sort 把人整块压住（墙根只露一截鞋）→ `player_layer==1` 且 `pixel_overlap≥0.15` 时把人抬到
   `z_index=1`。详见第 8 节末三条。

**当前工作树**：只剩用户自己两处改动未提交 —— `assets/layout_v2.json`（巨石挪到 (12,3)）、
`scenes/editor/level_editor_v2.tscn`（GroundTiles 加 `texture_filter=1`）。别覆盖，也别顺手提交。

## 1. 环境与命令

```
Godot = D:/像素小游戏/2026-11-11-10-44-33/tools/godot/Godot_v4.7.2-stable_win64.exe
项目根 = C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game
```

```bash
# 改素材后必须重新导入
"$Godot" --headless --import --path .

# 自检四件套（每种都要跑 默认 / --no-prefab 两遍）
"$Godot" --headless --path . -- --test
"$Godot" --headless --path . -- --fade-test
"$Godot" --headless --path . -- --pick-test

# 地表图集配色：A=青石冷调（默认，配灰瓦民居）/ base=旧亮黄绿 / B=暖夯土
node tools/gen_tileset.js assets/tiles_ground.png --palette=A
# 改完图集要重新导入（尺寸没变也要，否则 .ctex 还是旧像素）

# 新地图 v2：铺地表 → 存回 tscn → 导 layout_v2.json，一条命令走完
"$Godot" --headless --path . --script res://tools/_build_v2.gd

# 游戏加载哪套地图：默认 v2（新镇）；--map=v1 = 旧镇；--layout= 可指定任意 json
"$Godot" --path . -- --map=v1 --shot=full --nogrid
"$Godot" --path . -- --layout=assets/layout_v2.json --shot=full --nogrid   # 等价于默认

# 任意搭图场景的编辑器视角截图（对账/看效果）
"$Godot" --path . --script res://tools/_shot_editor.gd -- --scene=res://scenes/editor/level_editor_v2.tscn --out=res://render/editor_v2.png
# 和游戏同相机、去掉编辑器橙格线的对比图（--zoom 是相机 zoom，最终像素=zoom×2 整数缩放）
"$Godot" --path . --script res://tools/_shot_editor.gd -- --scene=res://scenes/editor/level_editor_v2.tscn --out=res://render/ed_match.png --zoom=0.4174 --center=12.5,9.5 --nogrid

# 证明「编辑器场景 == 游戏地图」：按场景重导一次，diff 为空即一致
"$Godot" --headless --path . --script res://tools/_regen_layout.gd -- --scene=res://scenes/editor/level_editor_v2.tscn
git diff --stat assets/layout_v2.json

# 截图：必须开窗口！--headless 下 frame_post_draw 永不触发，会永久卡住
"$Godot" --path . -- --at=11,4 --shot          # 输出固定为 render/game.png
"$Godot" --path . -- --shot-absorb             # 抓拾取吸附动画中间帧
"$Godot" --path . -- --shot-pick               # 拾取后状态
"$Godot" --path . -- --bag                     # 开局打开背包
"$Godot" --path . -- --manifest                # 重新生成 assets/manifest.json
"$Godot" --path . -- --shot=full --blocked     # 把"不可走"的格子整套染红（排查走不动）
"$Godot" --headless --path . -- --dump-blocked # 打印不可走网格 ASCII + 每格来源（可配 --map=v1）

# 主角走动帧截图（--shot 只拍站立帧，看不到步行动画）：走一步、把 mt 摆到目标值再截
"$Godot" --path . --script res://tools/_shot_walk.gd -- --dir=e --mt=0.35 --at=11,13 --out=res://render/walk_e.png
#   --dir = n/s/e/w 或 grid:dx,dy；会打印 facing / flip / region（核对朝向与切图）
```

提交身份：`git -c user.name="Qingshi Dev" -c user.email="dev@local" commit -m "..."`

## 2. 文件地图

| 路径 | 作用 |
|---|---|
| `main.gd`（~1150 行） | 唯一主脚本：地图/地表绘制、`PROPS` 物件表、`PREFABS` 映射、深度排序、遮挡渐隐、交互与拾取、背包接线、所有调试开关 |
| `scripts/iso_prop.gd` | 物件节点：多精灵（`sprites`/`mats`）、逐精灵空洞材质、名字/提示标签、glow、`screen_rect()`、`player_layer()` |
| `scripts/inventory.gd` / `item_db.gd` | 20 格堆叠 99；6 种物品含 8×8 字符画图标 |
| `scenes/props/house_6x2.tscn` | 民居合体预制体（墙 + 屋顶两 Sprite2D + 菱形碰撞） |
| `scenes/props/baozi.tscn` | 包子预制体 |
| `scenes/props/house_wall.tscn` | 旧样板，保留不用 |
| `scenes/ui/inventory_ui.tscn` | 背包 UI（CanvasLayer + 5×4 格） |
| `scenes/editor/level_editor.tscn` + `.gd` | **关卡搭图编辑器**（`@tool`）。`level_editor.tscn` 指向旧镇 `layout.json`（**已冻结，只读**）；日常搭图请用下面的 `level_editor_v2.tscn`。见第 6 节 |
| `scenes/editor/baozi_positioner.tscn` + `.gd` | 早期单物件定位工具（`@tool`）：拖包子打印等效参数。已被 level_editor 覆盖，保留备用 |
| `assets/ground_tileset.tres` | 真实 TileSet 资源（等距 DIAMOND_DOWN，图集 `tiles_ground.png` 8×3=512×96，20 个 tile、16 个有 brush_name），供 level_editor 画笔刷地 |
| `assets/tiles_ground.png` + `tools/gen_tileset.js` | 程序化生成的地表图集（纯 Node，无依赖，8×3=512×96）。**三档配色**写在脚本顶部 `PALETTES` 里，`--palette=A\|base\|B` 切换，默认 A。地表永远不用 AI 生图（菱形必须像素级对齐） |
| `assets/player_wuxia05.png` | **主角贴图**（武侠修仙免费包第 5 号角色，384×832 = 6 列 × 13 行，单帧 64×64）。只用 0 基第 7/8/9 行 = 正面/侧面/背面 的 6 帧行走循环；侧面那一行画的是**朝左**，向右走才靠 `flip_h` |
| `assets/tb_house_6x4.png` | 工坊民居贴图（460×561，**无台基/无台阶**，落地 6×4 米 = 占 6×4 格）。`mox/moy=(246,368.49)` 是占地矩形南顶点（那点没有像素，位于两根廊柱之间）。**廊下 4 格是地面格**：`PROPS` 里用 `openCells`（相对 footprint 西北角的 (i,j)）标出来，两端柱脚格仍挡；这 4 格同时从遮挡/层级判定里剔除，否则站进廊子会被人判成"在房子后面"而沉到墙面底下。**其中 i=4 那格压着贴图自带的木货架**，用 `blockCells` 单独挡人（详见下方"廊下两件事别混"一条） |
| `tools/_compose_house.js` | 离线合成：把房屋按「锚点格南顶点 = mox/moy」贴到真实地表瓦片上并画出 footprint 轮廓，用来独立验证「精灵/占格/地表」三者对齐（不依赖编辑器场景状态） |
| `tools/_check_sprites.js` | 落点体检：`mox/moy` 必须正好落在贴图**最底部不透明像素**上（±2px）。`node tools/_check_sprites.js` 全量跑，也可 `node tools/_check_sprites.js a.png mox moy` 单查 |
| `assets/layout.json` | **旧地图 · 已冻结（只读）**（47×36，含老茅草民居）。关卡布局（rows 地表字符 + props 物件 x/y/xOff/yOff/sx/sy/msx/msy/ndy + spawn）。`--map=v1` 加载；不存在则走内置数据。**不再修改**，只作老版本对照 |
| `assets/layout_v2.json` | **新地图 · 唯一维护目标**（26×20，只用工坊体系建筑）。**游戏默认加载这张**（`--map=v1` 看旧镇） |
| `scenes/editor/level_editor_v2.tscn` | 新地图的搭图场景：同一个 `level_editor.gd`，区别只是根节点 `[布局文件]` 指向 `layout_v2.json` |
| `tools/_cropimg.gd` | 通用裁剪/放大（Godot 侧，能吃 jpg）：`--src= --out= --x= --y= --w= --h= --scale=`，看像素细节用 |
| `tools/_bottom_profile.js` | 统计贴图每列最底部不透明像素 → 反推墙脚/柱脚在贴图里的真实位置（校 `mox/moy` 用） |
| `tools/_red_quads.js` | 从游戏截图里抠出红色占格框，输出四角坐标与按格宽折算的边长（快速判断 footprint 是不是画大了） |
| `tools/_annotate.js` | 在截图上画标注框（指认"哪座是哪座"） |
| `tools/_make_v2_tscn.py` | 从 v1 场景生成 v2 场景骨架（不留地表二进制，只摆点位） |
| `tools/_build_v2.gd` | 给 v2 铺地表（`set_cell`）→ `PackedScene.pack` 存回 tscn → 调 `do_export` 出 `layout_v2.json`。**地表二进制必须由引擎编码，不要手拼**。顶部 `HX/HY` 是工坊民居锚点格，房前院子按它相对铺（房子挪了改这两个数再跑） |
| `tools/_shot_walk.gd` | 走动中截图：真走一步（`_try_step`）→ 把 `mt` 摆到指定值 → `reset_smoothing()` 后截屏，打印 `facing/flip/region`。`--shot` 只能拍站立帧，验步行动画/朝向必须用它 |
| `tools/_audit_visible.gd` | **穿模唯一可信判据**（渲染级）：每格渲 4 张（物件开/关 × 人开/关），角色轮廓 = 后两张之差，"物件显示时没变化"的像素即被盖住。`-- --all` 扫 491 格，目标恒 0 处；默认只扫建筑 2 格内 83 格。**必须关相机平滑并每格硬设 `cam.position`** |
| `tools/_diag_layer.gd` / `_why_occlude.gd` | 几何判据：`-- --tile=x,y` 打印 `player.z_index`、每物件 `layer/pixel_overlap/掩膜覆盖`、洞心偏差。只用于解释，不能当保险（它只看 `layer==-1`，漏过 +1 那条 bug） |
| `assets/` | 素材；`raw/` 是 AI 原图，`manifest.json` 是导出文档 |
| `tools/` | 28 个 Node/GDScript 工具：生成、测量、修复、比对、截图裁剪 |

## 3. 等距约定

- `HW=32, HH=16, TH=32`；**地图尺寸不再写死**：`main.gd` 的 `MAPW/MAPH` 是 `var`（默认 24，无 layout 时的回退），`_load_layout()` 按 `assets/layout.json` 的 `rows` 实际行列数重建 `ROWS` 并覆盖 `MAPW/MAPH` → **你搭多大，游戏场景就多大**。屏幕坐标 `sx=(gx-gy)*HW`，`sy=(gx+gy)*HH`。
  - **编辑器侧**：`do_export()` 按「已刷地表 ∪ 物件占格」的外接框决定导出尺寸，并写 `w/h` 字段；不再输出固定 48×48（避免搭 24 格却导出一整片空草地）。`_fill_missing_ground()` 只在外接框内补空洞（含物件格，防止物件脚下悬空），不向外扩边。`iso_grid_overlay.gd` 的网格范围由 `level_editor` 每 0.4s 按外接框同步（`map_ox/map_oy` + `map_w/map_h`）。
	- ⚠️ **网格必须带原点（2026-11-20 修）**：旧版 `_sync_grid_size()` 里 `mx/my` 从 0 起算、隐含"左上角是原点"，而 `_draw()` 又从 `(-1,-1)` 画到 `(map_w,map_h)`。一旦在原点西北方向也刷过地（本图地表是 `(-13,-8) → (33,27)`），网格只会画右下角 34×28 那一块，地图左上一大片没有格线 → 编辑器里"地图边界"和真实地表对不上，看起来像地图大小变了。现在 `_sync_grid_size()` 取完整 min/max（含物件 footprint），写 `map_ox/map_oy`，`_draw()` 从 `map_ox-1/map_oy-1` 起画。校验：`tools/_check_grid.gd` 打印地表外接框 vs 网格范围，须 `覆盖一致: OK`。
  - ⚠️ **地表图层位置必须恒为 `Vector2(-HW, -HH)` = `(-32,-16)`**（游戏里 `ground_layer.position` 同值）。`_ensure_tileset()` 和 `_ready()` 都会强制归位；若被误拖整层（曾出现 `(64,448)`，等于把地表整体偏移 (16,13) 格），编辑器画面里的地表会与导出的格数据错开——表现为「编辑器里房子贴着路、游戏里房子站在草地中间」。归位时会打印 `[关卡] 地表图层位置异常(...) → 已归位`。
  - **相机**：**启动 = 跟随角色、`zoom=1.0`（原始 1:1 视角，改造成全景之前的同款手感）**，`overview` 默认 `false`，`CAM_ZOOM=1.0`。**Tab 切「整张地图」全景（`_fit_overview()`），2026-11-21 起是全景点住不掉的常驻视角**：切进全景后 WASD 走路、左键点地寻路都**不再**自动弹回跟随（改之前一动就被踢回，等于"只能看不能玩"）；只有再按 Tab 或滚轮缩放才离开。滚轮 / `-` `=` 调跟随缩放，档位 `ZOOM_STEPS=[0.35,0.5,0.75,1.0,1.25,1.5,2.0]`（`play_zoom`）。视角偏好存 `user://view.cfg`（`zoom` + `overview`），下次启动照旧；`--overview` / `--follow` / `--zoom=0.5` 可命令行覆盖，且**任何截图/自检参数（`--shot*` `--at=` `--test` `--fade-test` `--pick-test` `--canwalk=` `--blocked` `--dump-blocked`）都强制跟随视角**——那些工具都假设"画面正中是角色"。离开全景时必须把 `cam.zoom` 复原成 `play_zoom`（不是写死的 1.0，否则滚轮调过的档位全丢）。全景外接框由 `_ground_world_rect()` 取地表真正铺过的格子（`get_used_rect()` 四角 ± 半格）+ 台地土层 `PLATEAU_DEEP=86`；zoom = min(vp/外接框)*0.96，位置 = 外接框中心。⚠️ `_process()` 末尾**不能**无条件写 `cam.position = player.position`，否则跟随模式下每帧覆盖全景 → 现为 `if overview: _fit_overview() else: cam.position = player.position`。`--shot=full` 会先置 `overview=true` 再 fit（否则等待期间被 `_process` 拉回角色）。物件的红色占格框改为 `show_footprints`（默认 false，只在调试时画）。白色等距格线由 `show_grid`（默认 true）控制，命令行加 `--nogrid` 可临时关掉出对比图（如 `-- --shot --nogrid`），不影响默认行为。
  - **窗口/拉伸**：`project.godot` 除 `canvas_items + integer` 外**必须**有 `window/stretch/aspect="expand"`。缺它时窗口大于 1280×800（或高 DPI 缩放到 1756×967）引擎会按 2 倍整数缩放只在中间画 1280×800、四周留黑边，导致"地图没变小但看着很小、黑边很多"；expand 后视口按窗口比例扩展，`_fit_overview()` 读到的新 `get_viewport_rect()` 自动重算，地图稳定占宽 96% 且四周黑边对称（实测 1280×800 → 1229px 宽 / 1374×800 → 1320px 宽）。
  - **全屏（2026-11-20）**：游戏里按 **F11** 或 **Alt+Enter** 全屏/窗口来回切（`_toggle_fullscreen()`：`DisplayServer.window_set_mode(FULLSCREEN/WINDOWED)`，切完等两帧再按 `overview` 状态修正 `_fit_overview()`/`cam.position`，否则全景模式下缩放会停在全屏前的值）；全屏时按 **Esc** 回窗口（行囊打开时 Esc 优先关行囊）。命令行 `-- --fullscreen` 启动即全屏（`_ready()` 最开始就切，早于建图）。因为已经是 `canvas_items + expand + integer`，全屏不会出现黑边，只是按整数倍放大、视野多露地图（实测 2560×1600 全屏截图边缘无黑边）。**想默认全屏**：`project.godot` 里加 `window/size/mode=3`（或在编辑器 项目设置 > 显示 > 窗口 > 模式 选"全屏"）。⚠️ 若在 Godot 编辑器里勾了「嵌入游戏」运行，全屏作用于编辑器主窗口而不生效，需先关掉嵌入（编辑器设置 > 运行 > Game Window > 关闭 Embed Game）或直接双击导出的 exe。
  - **"按了 F11 但没觉得变大"怎么判（2026-11-20 加）**：像素画项目里"全屏"= **整数倍**放大（`stretch/scale_mode=integer`），**逻辑视口恒为 640×400**，所以构图一点不变、只有每个美术像素从 2 屏px 变 4 屏px。实测本机：窗口 1280×800 → 2.00×，全屏 2560×1600 → 4.00×。为了让"按键有没有进来"立刻可见，切换后会在屏幕中上闪一行 `全屏 · 画面放大 4.00×（可见区 640×400）` 并在控制台打 `[display] …`：**没出现这行提示 = 按键根本没进游戏窗口**（焦点在编辑器/别的窗口），而不是全屏失败。诊断脚本：`tools/_win_probe.gd`（屏幕/窗口/视口/缩放，窗口态+全屏态各一次）、`tools/_f11_probe.gd`（加载 main.tscn → 注入 F11 → 打印前后倍率并截图 `render/_f11_fullscreen.png`）。
  - **"想看到更多地图"只有一条路：降相机 zoom（2026-11-21 定论）**：全屏**不会**多露地图，因为 `stretch=canvas_items + integer` 下逻辑视口恒为 640×400，屏幕再大也只是把同样的 640×400 放大。要看整张 26×20 镇子（地表约 1472×830 世界 px）必须 `cam.zoom ≈ 0.42`。代价是像素缩放不再整数：**全屏 4× × zoom 0.5 = 每美术像素 2 屏 px（整数、锐利）**，是"看得多又清楚"的最佳组合；窗口 2× × 0.42 = 每美术像素 0.83 屏 px（缩小采样、细节丢，角色脸会糊）——所以窗口态别看全景，全屏再看。实测对比图 `render/_zoom_compare.png`（1.0/0.75/0.6/0.5 并排）、`render/_fs_z05.png`（全屏 0.5）、`render/_ov_win.png`（窗口全景）。验收脚本 `tools/_zoom_probe.gd`（注入 Tab / W / 滚轮，断言"全景里能走且不被踢出"）。
  - **导出坐标归一化（2026-11-20，修"编辑器摆好、游戏里错位"）**：`do_export()` 旧版用 `w = max(cell.x+1)` 从 **0** 开始逐格读，等于假设左上角永远是 (0,0)。只要在原点左上方刷过地（cell 是负坐标），负坐标那一片会被整块丢掉——实测刷了 47×36 只导出 34×28，游戏里地图小一圈、物件相对地图看起来"移位"。现改为先求外接框（地表已刷格 ∪ 物件锚点与 footprint，负坐标也算），导出时整体平移到 (0,0)，并把用掉的偏移写成 `ox/oy` 存档；外接框内的空格按 `g` 输出（与游戏"空字符默认铺草"一致）。
  - **出生点随布局走**：`layout.json` 新增 `spawn {x,y}`，导出取"民居锚点 +(0,2)"（没有房子则取地图中心）；`main.gd::_load_layout()` 用它设 `px/py`，命令行 `--at=x,y` 优先级更高。原因是归一化搬走了原点，写死的 `9,8` 会让角色站到地图角落。
  - **物件"存在性"只看 layout，内置表只是参数库（2026-11-20，修"编辑器里删了物件、游戏里还在"）**：`main.gd::_build_entities()` 旧版无条件遍历内置 `PROPS` 表逐个实例化，`_load_layout()` 只覆盖坐标、从不删除条目 → 只要内置表里还写着"池塘"，不管你在编辑器里删没删，游戏里都会画出来（`layout` 里没有它就退回内置默认格）。现改为：`_load_layout()` 收集 `layout_prop_names` 并置 `layout_props_active=true`，实例化时**跳过名字没在 `layout.json` 出现的项**。于是删物件 = 重新导出即可，游戏里立刻消失；内置 `PROPS` 退化成"msx/mox/fw/fade 等参数模板"。无 `layout.json` 时行为不变（整表照画）。
  - **编辑器 ↔ 游戏 像素级一致（2026-11-20，修"物件位置对不上"的根本原因）**：`layout.json` 每条物件现在多存 4 个精灵快照字段：`sx/sy`（精灵在节点内的真实局部位置）、`msx/msy`（真实缩放）、`ndy`（节点相对格心的纵向亚格偏移）。旧版只存 `xOff/yOff`，且游戏侧用 `mox/msy` 公式**重推**精灵位置——只要精灵在节点内被挪过，重推就会把它拉回"标准位"。实测一棵古树的 `sprite.position.x` 是 43 而非公式值 -52.975（差 96px = 1.5 格），于是游戏里那棵树横移贴到墙上。现在 `iso_prop.gd` 优先采用 `sprite_x/sprite_y/sprite_msx/sprite_msy`（仅数据驱动模式；预制体仍走 `layoutDX/DY` 增量）。
  - **物件占格/深度跟着精灵走（同日，修"只搬了画面没搬格子"）**：`_prop_anchor()` 以精灵里 `(mox,moy)` 那个像素的**世界落点**反推格（多格物件落点在南顶点、单格在格心，再减模板自带 `yOff`），外接框、导出、`tools/_dump_editor.gd` 三处同口径。旧版直接用节点位置算格，精灵一旦被挪就"画面在右、格子还在左"——角色能站进树里、站树后不渐隐。现在视觉由 `sx/sy` 残差补偿（画面一点不变），变的只是 `x/y`（格）、碰撞与深度排序。实测三棵古树 `(22,19)(35,18)(24,19)` → `(23,17)(36,16)(25,17)`，巨石 `(27,15)` → `(26,15)`。
  - **场景根节点必须归零**：`level_editor.tscn` 的根 `LevelEditor` 曾带 `position=(2,1)`，导致编辑器所见比导出/游戏整体偏 2px。已归零。**以后别拖根节点**，要平移视野请移相机/滚动视图。
  - **坐标对账工具（每次改完导出必跑）**：`node tools/_check_align.js` —— 拉 `tools/_dump_editor.gd`（编辑器侧，已带归一化平移）与 `main.gd --dump-props`（游戏侧）两份 JSON，按「名字@格」配对逐项比精灵世界坐标与缩放，容差 0.6px，输出 `fails=N`。目标恒为 **fails=0**；任何物件在游戏里"看起来偏了"先用它定位是数据错还是渲染错。
  - **空壳物件自愈（仅限"节点还在、精灵丢了"）**：编辑器场景里若某物件只剩一个 Node2D、没有 `Sprite` 子节点，它在编辑器里不可见、导出时被 `Sprite == null` 跳过 → 游戏退回 `PROPS` 默认格。`_repair_props()` 在打开场景和导出前按原型参数补回精灵（节点位置不动）。**注意它不会凭空创建节点**，所以"彻底删掉一个物件"是安全的，不会被自愈复活；反过来说，别为了让某个物件显示而手动往 `.tscn` 里加节点（2026-11-20 曾这样把用户已删的池塘加回去，导致它复活一次）。
  - **外部建筑工坊（Topdown 建筑工坊 v1.2）对接参数**：出图用 **正交 + 俯角 30° + yaw 45° + ppm 45.25 + 关抗锯齿 + 透明底 + 尺寸 auto**。这套参数下 `sin30°=0.5`，进深压缩后与本地 `HW=32/HH=16`（2:1）的菱形完全同构，且**1 米 = 1 格**。导出的 PNG 直接用，`mox/moy` 不用量图：`--godot-prefab` 产出的 `.tscn` 里 `CollisionPolygon2D` 是台基投影四边形、`prefabStats.origin` 是地基中心在画布上的位置，**「南顶点」（数组里 y 最大的那个点）+ origin 即 mox/moy**。
  - **台基是可选件（2026-11-20 二次改）**：2D 里人物不该"走上台阶"，所以本项目的房屋一律 **`plinth=0`**——工坊不再调用 `foundation()`（台基 + 踏跺整体不生成），`base` 从 0.36 改为 0，墙体直接落地。`foundation(S,w,d,h,ex,front)` 的两个外扩参数仍保留（给 3D 口径用），但这里不用了。
  - **廊深 `porchDepth` 是对齐整格的关键**：廊柱站在 `z = d/2 + porchDepth`，柱脚半宽 0.15 → 房屋落地深度 = `d + porchDepth + 0.15`。`d` 被 `clampf(p.depth,3,10)` 夹到最小 3，所以取 **`porchDepth=0.85`** → 落地 6×4 米，正好整数格，**不需要向上取整到 7×5**。
  - **无台基时的占格**：`plinth=0` 分支自己 `setFootprint(w, d+porchDepth+0.15, 0, (porchDepth+0.15)/2)`，`mox/moy` 仍按 `CollisionPolygon2D` 南顶点 + `prefabStats.origin` 读，不靠量图。当前 (246,368.49) = (16,87.99)+(230,280.5)。
  - **工坊加的这两个参数要登记白名单**：`cli/lib/spec.js` 的 `PARAM_SPEC`（`plinth` 布尔、`porchDepth` 0.3~3）。不登记时 CLI 直接报「未知建筑参数」，注意这个文件在工坊目录，不在本工程。
  - **调试工具**：`tools/_shot_editor.gd` 把搭图场景按真实节点位置渲成 png（`--scene= --out=`，可与游戏 `--shot` 做同数据双视角对比；`--zoom= --center=gx,gy` 可锁定与游戏相同的相机参数）；`tools/_regen_layout.gd --scene=…` 不进编辑器直接重跑一次导出（**可用来证明"编辑器场景 == layout"**：重导后 `diff` 为空即完全一致）；`tools/_dump_ground.gd --scene=…` 把地表逐格还原成字符行，和 layout 的 `rows` 逐行比对；`tools/_dump_editor.gd` + `main.gd --dump-props` + `tools/_check_align.js` 做坐标对账（见上条，目标 `fails=0`）。
- 深度 = `gx+gy`；物件 footprint 从锚点 (x,y) 向西北展开（占位格 `x-fw+1..x`）
- **主角（2026-11-20 换成动作表）**：`assets/player_wuxia05.png`，6 列 × 13 行、单帧 64×64，只用 R7/R8/R9 = 正面/侧面/背面。四向映射按**格坐标**给：`W(0,-1)`=背面、`S(0,1)`=正面、`D(1,0)`=右侧、`A(-1,0)`=左侧（素材侧面**朝左**，向右走靠 `flip_h`；⚠️ 曾经写反成 `d.x < 0` 才翻，表现为"按左键时面朝右往后倒着走"，判据是 f0 放大 10 倍看马尾甩向右、鼻尖与前脚尖朝左）。**锚点 `(32,63)`**：`player_sprite.position = (-32*2, -63*2)`、`scale=2`（帧里小人约 24×38px，×2 后 76px ≈ 旧程序化小人的 25px×3）。**一格 = 一轮 6 帧**（`int(mt*6)`），脚落地正好对上格子、不会滑步；站立时固定第 0 帧。表里有几行只有 3 帧（R4/R6）或语义混杂（R0~R3、R5、R10~R12），**别拿来当动画**。
- 素材映射：显示尺寸由 `msx/msy` 缩放，`mox/moy` 是**素材图内锚点像素坐标**
  → `sprite.position = (-mox*msx, HH - moy*msy)`（动态模式）
- 逐像素对齐时，把物件投影回"墙空间"（`X_wall = X_screen - OFFX` 等）再逐列比 `gap`

## 4. 场景内容（PROPS 表）

| 物件 | 格 | footprint | 说明 |
|---|---|---|---|
| 民居墙体 | (13,6) | 6×2 | `msx 0.38965`、锚点 **(496, 550)**、solid |
| 民居屋顶 | (13,6) | — | `merged`，预制体模式下由 house_6x2 一体的屋顶精灵承担 |
| 巨石 | (5,7) | 2×2 | solid |
| 古树 | (1,14) | 1×1 | `holeRadius 36 / fadeGap 1.0` 径向渐隐 |
| 池塘 | (15,12) | 3×3 | `msx 0.10180`、锚点 (947,942)、不可走 |
| 桌子 | (9,10) | 1×1 | `msx 1.0`、锚点 (26,34.8)、`yOff +16`（落到南顶点，见第8节）、block+solid；素材 AI 生成 → `gen_table.js`；桌面中心在格心上方 18.4px |
| 包子 | (9,10) 桌上 | 1×1 | 与桌子同格、`yOff -4.5`（截图实测顶面菱形中心，见第8节）、`block false`（占格归桌子）；`labelScale 0.6 / labelLift -10`（小字号+上移避免盖住包子）；glow、`interact pickup`、`item baozi` |

## 5. 预制体机制

`use_prefabs := true`（默认）。`PREFABS` 里登记名字 → `PackedScene`；`merged` 标记的条目在预制体模式下跳过单独实例化。
`--no-prefab` 回退到运行时构建（参数烘焙成 Sprite2D 的 scale/position）。**两条路径都要保活**，改完双向验证。

## 6. 交互 / 背包

- `INTERACT_RANGE = 46.0`（≈1.4 格）内选最近目标 → glow + 提示；F 拾取
- `NAME_REVEAL_TILES = 3`：切比雪夫格距 ≤3 才显示名字（`set_name_visible`）
- 拾取：逻辑立即（入包 / 解锁占格 / 清交互 / `_refresh_grid()`）+ 表现异步（`_play_absorb`：0.26s 加速飞向 `player.position+(0,-5)`、缩到 0.55、0.12s 淡出、`queue_free`）
- 空洞 shader 与 glow shader 互斥；遮挡用 `is_blocking_view` + `player_layer()`
- 背包：B 开关、Esc 关闭；开包时冻结移动与点地寻路
- **做地图 / 调物件位置 → 用关卡搭图编辑器，全程鼠标不碰代码**：在 Godot 编辑器左下文件系统双击 **`scenes/editor/level_editor_v2.tscn`**（`@tool`）打开——**打开即显示完整等距地图**（`_ready` 检测地表全空时自动铺内置默认地图，用户刷地后 Ctrl+S 存进 tscn 就不再重铺）。旧镇那个 `level_editor.tscn` 已冻结（只导出 `layout.json`），别再往里加东西。注意：主场景 `main.tscn` 是空的（地图由代码运行时生成），别打开它找地图。像搭积木一样编辑：
  - **刷地表**：选中 `GroundTiles` 图层，用画笔刷（TileSet 瓦片已按 brush_name 命名：草1-6 / 石1-2 / 土路1-2 / 菜畦1-2 / **沙土路1-2 / 石板路1-2 / 小草1-2**）。后三组是参考 AI 村落图/按需求新增的**浅米黄泥土路**（`#d8bf92` + 土斑/草绿碎点/浅踩踏痕）、**碎石板路**（`cobbleTile`：3×2 抖动网格 + 中央补块共 7 块不规则鹅卵石，极坐标扰动轮廓，泥缝 `#6e6353` 占 28%，石块 `#b3afa2` 带上缘高光/下缘阴影 + 缝间草绿碎点）、**带小草的草地（2026-11-19 按参考图重做）**：`grassTile` 改成**纯色平涂** `#689050`（色值直接取自参考图），6 个草地变体底色完全一致；`grassTuftTile` 用 7~9px 宽的字符模板小草丛（`TUFT_SHAPES` 共 4 种形态 + 随机水平翻转，簇心 `#3a5f24` / 主体 `#4d7730` / 叶尖 `#6a9445`），row0 六个变体簇数 0/1/1/2/2/2，`(4,1)(5,1)` 仍是密草点缀瓦片（4/7 簇 + 2/3 朵野花）。旧的「16 个 2×2 硬块噪点 `#5b7d46` + 立起来的亮黄绿大草」已废弃——那正是"干巴巴、脏"的来源；⚠️ **同一张图集里所有草地变体的底色必须完全一致**，给每块瓦片各加色斑会在铺开时露出菱形网格边界（已实测踩到，回退成纯色）；**深色圆点（2026-11-19，第 4 轮定稿）**：`scatterPale()` 的圆点由 `grassTile` 按 seed 哈希决定数量 **0 / 1 / 2 个**（6 个变体里 2 个不放、3 个放 1 个、1 个放 2 个，铺开后自然出现"有的格子有点、有的完全没有"），直径只 **4/5px** 两档（`DOT_SHAPES` 像素掩码，4px 占 72%），颜色两档 `#5f8f42` / `#547f39`（比草地主色只深半度到一度），彼此间距 ≥10px、圆心外圈 3px 必须在菱形内。⚠️ 两个反复踩到的坑：①**不要用椭圆公式画小圆**，`dx²+dy²/0.68≤r²` 在 r=1.5 时是「＋」字形，最小直径必须 4px 且写掩码；②**不要用 `rng(seed)` 的第一个值做"放几个点"的判定**——xorshift 在种子小时前几个输出都接近 0（11/22/33 首值 0.02/0.04/0.06），会把所有变体全判成 0 个点，必须用 `hash01()` 混合后再取。历史试错：1~2px 碎点×20 会变"撒盐"，3~6px 椭圆块读成"方形硬块"，浅色点发白抢眼；
  - **地表字符表**（`ROWS` / `layout.json` rows，编辑器导出与游戏加载共用）：`g` 草、`m` 旧石板、`p` 旧土路、`v` 菜畦、`s` 沙土路(新)、`l` 石板路(新)、`w` 带小草的草地(新)。`main.gd` 的 `GRASS/STONE/DIRT/FIELD/SAND/SLAB/TUFT_TILES` 与 `level_editor.gd` 的 `ATLAS_*` 一一对应；导出只记类别（同类别的 2 个变体由 `_pick_tile` 按格 hash 随机选），所以 layout 里 `s`/`l`/`w` 不区分变体是正常设计；小草瓦片放在图集 `row1` 空位 `(4,1)(5,1)`，**图集尺寸仍 512×96 不变**，不触发 "outside the texture" 缓存坑（但 PNG 内容变了仍要重导入，见下）；
  - **瓦片效果预览脚本**：`node tools/gen_tileset_preview.js [图集] [输出]` → `render/tileset_tuft_preview.png`（700×480：上半 8×6 等距铺地中央一片小草草地、下半两格 5 倍放大对照「普通草 vs 带小草草地」）。调完 `gen_tileset.js` 参数后先跑 `node tools/gen_tileset.js assets/tiles_ground.png` 再跑本脚本即可复现效果；另有两个通用小工具：`--script tools/preview_atlas.gd -- <图集> <输出> <宽格> <高格> [倍数] [索引csv]` 把任意瓦片按等距拼成一片（看重复感/接缝用），`--script tools/combine.gd -- <输出> <h|v> <缩放> <图...>` 把多张图拼成前后对比（都是 headless 可跑）；
  - **石板路（row2 (2,2)(3,2)）= 程序化碎石板路**：由 `gen_tileset.js` 的 `cobbleTile()` 生成（3×2 抖动网格 + 中央补块共 7 块不规则鹅卵石，泥缝 `#6e6353` 占 28%）。「外部 AI 石板图导入 / 整块大平台」方案已按用户要求全部撤销：相关原图、平台贴图、导入脚本、所有预览图与导入缓存均已删除，重跑 `gen_tileset.js` 即可复现当前图集；
  - ⚠️ **改图集尺寸后必须重新导入**：`tiles_ground.png` 从 512×64 扩到 512×96 后，`.godot/imported/*.ctex` 若仍是旧缓存，Godot 会把 row2 判为 "outside the texture" 并报 4 条 `Cannot create tile`（自检仍 fails=0 但瓦片画不出来）。处理：删 `.godot/imported/tiles_ground.png-*.ctex/*.md5` → 跑 `--headless --editor --quit` 强制重导入；已在编辑器里则关掉/重开场景刷新纹理。本次已把新缓存同步进主项目；
  - ⚠️ **画笔面板看不到新瓦片**：外部改 `ground_tileset.tres` 后，已打开的编辑器用的还是内存旧实例（还残留过 4 个 4:1~7:1 空白瓦片，误选会刷出空格）。修法：① 清掉 tres 里 4 个无 brush_name 的空白条目；② `_ensure_tileset()` 自检——tile_set 缺 `(0,2)` 瓦片即判定为过期资源，自动 `load()` 从磁盘重载。仍需关掉 `level_editor.tscn` 标签重开一次触发 `_ready`；
  - **拖物件**：`Props` 下有民居/巨石/古树/池塘/桌子/包子，移动工具拖——拖物件节点改格、拖其下 Sprite 改格内像素偏移。民居是"墙体+屋顶"两层（`民居墙体` 节点下的 `Sprite` 墙 + `Roof` 屋顶，与 house_6x2 预制体同偏移 `-217.81,-250.94`），拖墙体节点两层一起走；导出会同时写 `民居墙体` 和 `民居屋顶` 两条（同格同 xOff、屋顶 yOff=-129），保证 `--no-prefab` 模式独立屋顶跟着墙走不错位；**遮挡排序**：`Props` 已开 `y_sort_enabled`（tscn 显式设置 + `_ensure_props()` 兜底强制开），与游戏 `entity_layer.y_sort_enabled = true` 一致——锚点 y 大（靠南）的物件后画，靠北的石头会正确被南边房子的屋顶盖住；不开 y-sort 时按节点树顺序绘制，巨石会永远压在民居屋顶上（即使格子不相接），这是编辑器与游戏遮挡不一致的典型坑。
  - **网格常驻**：`GridOverlay` 节点（`scenes/editor/iso_grid_overlay.gd`，`@tool` `_draw` 画等距菱形线）夹在 GroundTiles 和 Props 之间——刷地表、拖物件时格线都在，不再像 TileMap 绘制模式那样退出就没网格。根节点 Inspector `[显示网格]` 勾掉可隐藏；GridOverlay 节点的 `[线色]/[线宽]` 可调。格线公式与 TileMap `map_to_local` 完全对齐（误差 0）。
  - **选中高亮占格**：选中 `Props` 下任一物件（或它下面的 Sprite/Roof）时，`GridOverlay` 用青色半透明菱形+亮青描边高亮该物件的 footprint 占格。占格数据 `fw/fh` 存在节点的 `meta.proto_fw/proto_fh`（与 main.gd PROPS 一致：民居 6×2、巨石 2×2、池塘 3×3、其余 1×1），锚点为 footprint **最南格**，覆盖 `(x-fw+1..x, y-fh+1..y)`；`_ensure_props()` 会给旧场景节点补 meta，Ctrl+D 副本继承。检测走 `Engine.get_singleton("EditorInterface").get_selection()`，`_owner_prop()` 把选中的精灵向上追溯到 Props 下物件节点；**只读不写位置**，绝不影响拖拽/吸附。根节点 `[显示占用格]` 可关，GridOverlay 节点的 `[占用格填充色]/[占用格线色]/[占用格线宽]` 可调。无头验证：格公式与游戏一致（巨石@(5,7)→(4..5,6..7)、民居@(13,6)→(8..13,5..6)、池塘@(15,12)→(13..15,10..12)）；选中物件节点/其 Sprite 均能识别，清空选择即消失，绘制路径无脚本错误。**拖动跟随（两次踩坑后的最终方案）**：①只按节点位置算格 → 拖 Sprite 时高亮留原地；②改用"首次见到的精灵位置"当基准 → **已经拖过的物件会把偏移误当基准**，高亮仍留在旧格（用户截图实测）。最终方案：高亮锚点 = `节点位置 + 精灵位置 + tip_offset`，其中 `tip_offset = (mox,moy)*scale` 是贴图底尖（树根/桌腿落点）的局部偏移，纯几何量、不依赖任何"基准"记录；`_process` 除选中变化外还检测锚点变化才 `queue_redraw`，拖动全程实时跟随。`meta.tip_offset` 在建节点/兼容旧节点时写入，切换 `[显示占用格]` 也会补。**关键坑：热重载后 `@onready` 的 `_props` 是 null，`_ensure_props()` 开头若直接 `if _props == null: return` 会导致补数据整个跳过**，高亮因缺 tip_offset 算到树冠左上方（用户截图：格 (-3,8)）——已改为实时 `get_node_or_null("Props")`，并让网格层选中时检测缺 meta 主动调 `_ensure_props()`，双重保险。对照验证：缺 tip → 格(-3,8) 错位；切换开关/直接选中补回 tip=(52.975,139.75) → 格(2,11)，中心(-288,208) 贴树根(-288,212)。**multi 物件偏一格（第二个坑）**：multi 物件贴图底尖落在 footprint 南顶点（格心+HH），非 multi 带 yOff 的也会抬离格心，直接用底尖当格心反算会偏一格（池塘高亮整体偏下，截图实证）。tip_offset 改为「底尖到格心的回退量」= `(mox,moy)*scale - (0,(multi?HH:0)+yOff)`，仅减 y 分量，使锚点回到格心。公式升级后旧场景里残留的旧 tip 会过期，网格层改为**选中对象变化时无条件刷一次** `_ensure_props()`（幂等，覆盖缺失和过期两种情况）。全物件验证：民居 anchor_err≈0/12格、池塘 0/9格、桌子 1.3px/1格、包子 4.5px/1格（后两者 yOff 抬升属正常，格仍对）；巨石/古树因用户拖过精灵 anchor 偏移属正确视觉落点。过期值刷新验证：池塘旧 tip→格(14,11)，选中后新 tip=(96.4046,79.8956)→格(13,10) 贴池塘。无头验证：已拖过的古树（sprite.position=(43,-152) vs 理论基准(-53,-140)）高亮落在 (2,11)=树根落点(-288,212)；再拖 (+240,-30) 高亮跟到 (5,6)，与逆投影一致；吸附回归通过。
  - **按格吸附**：根节点 Inspector `[按格吸附]`（默认开）。**关键教训：绝不能在 `_process` 里每帧改正在被拖的节点位置——会和 Godot 编辑器拖拽打架导致瞬移飞走**。现方案：拖动中只记录位置、什么都不改；物件位置静止 `SNAP_SETTLE_SEC=0.2s` 后才一次性吸附到最近格心（逆投影 round 再正投影）。拖节点、拖其下 Sprite/Roof 都支持：松手稳定后把精灵相对基准的净位移转给父节点、精灵恢复基准偏移（包子桌面中心等格内微调不丢），整物件落到格心；占地多格大物件锚点在格心整块随动。净位移用「当前位置-基准」算，不能用逐帧差值累加（seen 每帧覆盖会得 0）。要像素级微调就关掉开关。开/关和 `[重置物件]` 会 `_clear_snap_cache()` 防跳变。无头验证：拖巨石 Sprite 8 帧中 node 不动、松手后吸到 (32,240) 且精灵偏移归零；直接拖包子节点/拖民居屋顶同样通过。
  - **复制物件（多棵树等）**：在场景树选中 `Props` 下物件（如 `古树`）`Ctrl+D` 复制 → 用移动工具拖到新格（会自动按格吸附）→ 根节点勾 `[导出布局]`。副本节点名会是"古树2/@古树@2"，但 `_proto_name()` 靠 `meta.proto_name`（Ctrl+D 会继承）或名字前缀认出原型"古树"，导出成**同名多条记录**。`main.gd` 的 `_load_layout()` 改为：同名第 1 条改内置 PROPS 原项，第 2 条起克隆原始模板追加到 PROPS（模板原始 xOff/yOff 先快照，避免被第 1 条覆盖污染），后续 `_build_blocked`/`_build_entities` 按 PROPS 遍历自动多实例化。双模式一致，默认布局（无副本）零回归。验证：复制古树导出得 2 条"古树"，双模式各生成 2 棵（位置 (1,13)/(15,10)），`--test` fails=0；原项目默认布局仍 1 棵。
  - **导出**：根节点 Inspector 勾 `[导出布局]` → 写根节点 `[布局文件]` 指定的那份 json（v2 场景 = `res://assets/layout_v2.json`；旧镇场景 = `res://assets/layout.json`，已冻结不要导）（勾选后自动复位）；另有 `[重置物件]`、`[填充默认地表]` 按钮。
  - 游戏 `main.gd` 启动 `_load_layout()`：文件存在则用 rows 覆盖 ROWS、props 覆盖对应物件 x/y/xOff/yOff（同名多条 = 多个实例，见上）；**文件不存在 → 走内置数据，行为与改造前完全一致**。预制体模式 yOff 烘在 .tscn 里，布局增量存 `layoutDX/layoutDY`，由 `IsoProp.setup` 对预制体精灵叠加，双模式位置一致。
  - 换算（与游戏同一套）：物件节点 position=格心 `((x-y)*32,(x+y)*16)`；`格=round(逆等距投影)`（`gx=(px/HW+py/HH)/2, gy=(py/HH-px/HW)/2`）；`xOff=节点x-格心x`；`yOff=Sprite.y - 基准`，基准 `=(multi?HH:0) - moy*|scale.y|`。已验证导出默认布局精确还原（桌子 yOff=16、包子 yOff=-4.5 分毫不差）。
  - 验证过：默认布局和"包子移到(4,4)+改地表"两种布局，三件套双模式六项全 fails=0；截图确认改布局后地表/物件都真实变化。`--pick-test` 占格断言已改为动态判断（包子摆哪都能自检）。
  - `baozi_positioner.tscn` 是早期单物件定位工具，功能已被 level_editor 覆盖，保留备用。两者都是**开发期工具**，不进主场景、不影响游戏运行。

## 7. 像素修复管线（最重要，务必先读）

历史遗留是"AI 素材本身歪"，修法全是对 PNG 做逐列像素位移。**所有修复脚本都已应用并提交，绝对不要再跑一遍**——它们是"从当前状态再改"，重跑会双重叠加把素材毁掉。

应用顺序（也是依赖顺序）：

1. `fix_house6_skew.js` → `c9a109e` 东南底边斜率 -0.43 校正到 -0.5003，锚点改南角 (496,526)
2. `fix_wall_se.js` → `e36d2e9` 短侧面墙顶整体上移（最高 18px），补檐下草缝
3. `fix_wall_wc.js` → `7e4a44c` 西端墙角石帽上移（最高 20px）；**顶部加 24px padding → 锚点 y 526→550**，同步改了 `main.gd moy`、`house_6x2.tscn`、`house_wall.tscn`
4. `fix_roof_west.js` + `fill_wall_west.js` → `73d8b72` 屋顶左端檐口下缘压回直线 + 补墙体 x0~15 缺失三角

**要重做某一环，必须先 `git checkout <该环之前的提交> -- assets/*.png` 回到基线，再按序往后跑。**

测量工具：`eave_gap.js`（逐列 gap）、`measure_house6_edges.js`、`roof_segments.js`、`roof_grid.js`、`crop.js`（支持缩放裁剪）、`zoom_png.js`、`diff_png.js` / `diff_dump.js`（逐像素回归）

## 8. 已知坑

- `--headless` + `--shot` = 永久卡死；截图必须开窗口
- 残留 Godot 进程会锁资源，`taskkill //IM "Godot_v4.7.2-stable_win64.exe" //F` 后重跑
- 自写 PNG 编码器 CRC32：`c = table[x] ^ (c>>>8)`，写错会 IHDR CRC error，Godot 拒载且留坏 `.import`
- `@export` 不能用于 RefCounted（Inventory），改普通 var 由 main 注入
- `queue_free` 是延迟的，自检要判 `is_queued_for_deletion()`
- 逐列验证必须覆盖**全部**列区间（曾从 x=60 起检查，漏掉最左端墙角）
- 双模式截图有约 4% 像素差，是历史亚像素取整（0.12px），非 bug
- 桌上包子与桌子同格：包子 `block=false` 占格归桌子；拾取走 `_cell_has_blocker()` 重算，**不能**直接按地表解锁，否则会误释放桌子的格子
- 预制体模式下 `yOff` 不生效（偏移烘进 tscn）：改桌上物件高度要同时改数据表 `yOff` 和对应 `.tscn` 的 Sprite.position，两模式才一致
- **单格物件默认锚点落格心，立体家具会浮空半格**：`IsoProp._build_sprite` 只有 `multi=fw*fh>1` 才 `+HH(16px)` 把底边落到 footprint 南顶点；单格物件底边停在格心（菱形中心），比红色占格线底部高 16px。桌子这种铺满一格的立体家具必须加 `yOff +16` 让桌腿落到南顶点。地面平坦的贴片（池塘）或树尖端落格心是正常，不要一律 +16
- **桌上摆件的高度以截图量菱形中心为准，别信脚本的满宽带中点**：`gen_table.js` 的 `yOffForTopItem`（-18.4）用"逐行不透明宽度≥90%的带中点"估顶面中心，但桌沿/侧面宽度≈顶面宽度，把带向下拉长，估值偏低约 2px。包子最初按 18.4−16=−2.4 摆，视觉上明显偏前/偏下；截图量得顶面菱形上顶点 y≈364、下顶点≈411、中心≈387.5（红格心≈399.5），包子中心要到 ≈390 → `yOff≈-4.5`（预制体 tscn Sprite.y −7−4.5=−11.5）。改桌上摆件高度务必开窗口截图核对，不要只按脚本数字算
- `--shot-pick` 单独用只拾取不截图（窗口不退出会被超时杀掉）；要出图需配 `--shot`
- **`tile_map_data` 的 PackedByteArray 不要手拼**：格式不是干净的 12 字节/格（有头部），手写会报 `Corrupted tile map data: tiles might be missing`，地表静默丢格、导出尺寸变小。正确做法：`set_cell` 铺好 → `PackedScene.pack()` → `ResourceSaver.save()`，让引擎编码（见 `tools/_build_v2.gd`）
- **换了图集配色（像素变了、尺寸没变）也必须重新导入**：删 `.godot/imported/tiles_ground.png-*` → `--headless --import`。只改像素不删缓存时，Godot 偶尔仍拿旧 ctex，编辑器里看到的还是旧配色
- **单格物件的 node 位置 ≠ 格心**：精灵自带 `mox/moy` 偏移，导出时 `_prop_anchor()` 按"落点"反推格号。摆树/石/桌时要按 `落点 = 格心` 反算 node 坐标，否则导出的格号会整体偏 1~2 格（`tools/_make_v2_tscn.py` 里的 `stand()` 就是干这个的）
- **换一张精灵图 = mox/moy 全链路重算**：`mox/moy` 是"图里哪个像素是落点"，图边了就得重读。要同步 4 处：① `main.gd` PROPS 的 `mox/moy/fw/fh/src`；② `level_editor.gd` 原型表同一行；③ 场景里 `Props/xxx` 节点的 `proto_fw/proto_fh` 与 `position`、`Sprite.position`、`base_offset/tip_offset`（不变式：`Sprite.position = (-mox, -(moy-16))`，`node.position` = 落点格南角）；④ 重新导 `layout.json`（`sx/sy` 是精灵局部位置快照，会跟着变）。漏一处就表现为"编辑器和游戏差一格"
- **`.tscn` 里 `ext_resource` 的 `uid=` 要跟着换**：贴图改名后只改 `path` 不改 `uid`，Godot 会按旧 uid 找到旧文件（或报缺失）。换图时把 `uid="uid://..."` 整个删掉，让它按 path 重新解析
- `--layout=res://assets/xxx.json` 以前会被拼成 `res://res://...` 然后**静默退回内置数据**（看起来"地图没变"）。已修（`_load_layout` 会剥掉多余前缀），但写参数时仍建议用 `--layout=assets/xxx.json`
- **编辑器青色占用格 ≠ 导出占格（少减一个 HH）**：`iso_grid_overlay.footprint_cells()` 原来直接拿落点当格心算 `gx/gy`，而多格物件的落点是「格心 + HH」（南顶点），结果高亮整体偏 **(1,1) 格**（屏幕上 32px 偏南），看着像"占格算错了"，导出其实是准的。已改成直接调 `level_editor._prop_anchor()`——**高亮和导出必须同一个函数**。以后再看到青色错位，先打印 `[ED] cells=` 对比 layout 里的 x/y。
- **"游戏里还是老房子"先查跑的是哪张图，别急着改坐标**：旧镇 layout.json 里有 `民居墙体/民居屋顶`（6×2 茅草土墙）和 `工坊民居`（6×4 灰瓦白墙）两座，同屏可见；新镇 layout_v2.json 里只有 `工坊民居`。以前默认加载旧镇，在 v2 编辑器里改完按 F5 看到的是旧镇那座，会误判"改了没用"。现在默认 v2，HUD 左上常显地图名；对账前先看 `[布局] 已加载 …（地图名 WxH）`。
- **编辑器↔游戏对比图必须用同一个相机口径，否则"看着像两张不同的地图"**：project.godot 是 `viewport 640×400 + stretch=canvas_items + 整数 2 倍`。`_shot_editor.gd` 原来用 `root.size`（=窗口 1280×800）算 zoom，相机再乘 2 倍 stretch → 画面比游戏大一倍、地图被裁掉半张，拿去和游戏全景一比就误判成"地图不一样"。现已改用 `display/window/size/viewport_width|height`（640×400）。要逐像素对比就两边锁同一相机：编辑器 `--zoom=<游戏zoom> --center=<格心>`，游戏全景 zoom=`min(640/外接框宽, 400/高)*0.96`、中心=外接框中心（含台地土层 `PLATEAU_DEEP`，所以比地图几何中心低约 36 屏幕像素）
- **"编辑器地图 vs 游戏地图"先做数据对账，别靠肉眼**：`_regen_layout.gd --scene=res://scenes/editor/level_editor_v2.tscn` 会按编辑器场景重导一次 layout，重导后 `diff assets/layout_v2.json` **为空**即说明两边内容完全一致（地表逐格、7 个物件坐标、归一化原点全同）；再用 `_dump_ground.gd` 比地表字符行、`_check_align.js --v2` 比物件世界坐标（fails=0）。三项都过，剩下的差异只可能来自相机取景/缩放
- **"有些地块走不动"= 幽灵阻挡（2026-11-20 修）**：`_build_entities()` 早已按"布局里有没有这个名字"决定画不画，但 `_build_blocked()` 仍然无脑遍历**整张内置 PROPS 表**加碰撞。于是旧镇的老 `民居墙体`(6×2)、`池塘`(3×3)、`巨石`、`桌子`、`古树` 在新镇里**不画出来却照样挡路**——一片空草地/石板路上莫名走不过去，玩家完全看不出原因（v2 实测被挡 20 格）。现在三处（实例化 / 碰撞 / 自检）共用 `_prop_exists(p)`：布局里没有的名字 = 不存在 = 不画也不挡。自检加了不变量「每个不可走格必须有 `blocked_src` 来源」，幽灵阻挡会直接报 FAIL。排查命令：`--dump-blocked`（ASCII + 来源统计）、`--shot=full --blocked`（整片染红）
- **工坊 `--godot-prefab` 会顺手把贴图改写成「裁掉透明边」的版本**（`prefabStats.crop`，例：508×592 → 404×344），而 `mox/moy` 是按**完整画布**算的。把这张裁过的图当正式贴图用，精灵整体就偏 `(裁掉左边, 裁掉上边)`，例：房子偏 (49,57) px —— 编辑器里青色占用格整块跑到房子右下角的草地上，看着像"格子没修"，其实是图被裁了。正确做法：出正式贴图只给 `-o`，**不要加 `--godot-prefab`**；要读碰撞多边形就把预制体导到临时路径（`_chk.tscn` + `_chk.png`）读完即删。兜底：`node tools/_check_sprites.js`
- **廊下"能不能走"和"算不算在房子前面"是两件事，别用一个 openCells 表达（2026-11-20 踩过）**：工坊民居门前那排 4 格地面，其中东端一格压着**贴图自带的木货架**（那排带红橙色陶罐的架子），人不该走上去。第一版图省事，直接把该格从 `openCells` 里删掉 → 阻挡对了，但站在旁边第 3 格时**整个人沉进墙里、只露一截鞋尖**：因为 `player_layer()` / `is_blocking_view()` 用 `openCells`（`open_set`）判断"这格算不算房子的一部分"，删掉后那格按深度 `gx+gy` 比角色深，角色被判成"在房子后面"→ `z_index=-1`。正确模型是两个字段分开：`openCells` = 廊下地面格（决定遮挡/层级，保持 4 格），`blockCells` = 地面上的家具格（决定能不能走，只写货架那格）。自检同步改成双向断言「`blockCells` 必须挡 / 其余 openCells 必须可走」。判货架在哪一格别猜：`--shot --at=x,y` 逐格拍，人被整块架子盖住的那格就是它（v2 里房子在 (20,8)，货架格 = footprint 相对 (4,3) = 世界 (19,8)）

- **「石头还是挡住人物，可石头放一边就正常」：真因是玩家 `z_index` 被一个远处的房子拉成 -1（2026-11-21 二修）**：上一条把洞修好后，站在巨石跟前仍会被压住。`--script res://tools/_diag_layer.gd -- --tile=12,4` 打出来是 `player.z_index=-1` / `巨石 layer=1` / `工坊民居 layer=-1` —— 角色明明在石头**前面**，却被 8 格外的房子判成"在它后面"。原因有三层，缺一不可：
  1. `player_layer()` 用**包围矩形**判重叠。民居贴图 460×561，站在它北侧 3 格外的草地上，头顶的屏幕位置照样落进这个矩形里（那片是透明的天空）；
  2. `_update_player_layering()` 把**所有物件**压进**一个** z 值：只要有一个判 -1 就把玩家设成 -1，于是玩家沉到所有 z=0 的物件下面 —— 包括他身后的石头。换个站位没有房子参与判定就不是 -1，所以"石头放一边就正常"；
  3. z 是全局单值，本来也表达不了"在石头前、同时在房子后"。

  修法是三件事：①`IsoProp` 实例化时给每个精灵建**降采样 alpha 掩膜**（`_build_alpha_masks()`，2px 一点），`player_layer()` / `is_blocking_view()` / `covers_char()` 全部改成算**实心像素**比例，透明区不再算遮挡；③渐隐触发只剩一条门：`pixel_overlap > 0.01` 且头肩被实心像素压住 ≥15%，不再用格距离/深度差去筛（屋顶挑檐本来就能伸到几格之外，筛掉就会漏人）；②玩家的 z 只在"确实站在某个物件正面"时抬到 1（判据见下面 2026-11-21 三修那条），其余恒 0 交给 y-sort。

  ⚠️ 走过的两条弯路，别再回去：**把玩家压成 -1**（沉到所有物件下面，就是这次报的 bug）；**无条件把玩家抬成 +1**（浮到屋顶上面，人像站在瓦片上——现只在 `player_layer==1 且 pixel_overlap≥15%` 时抬）。判据工具：`tools/_diag_layer.gd -- --tile=x,y`（打印 `z_index` / 每个物件的 layer / pixel_overlap / 掩膜覆盖）；`tools/_audit_occlusion.gd` 目标恒 **0 处**（491 个可走格逐格扫）。

- **「站在墙根/廊下，人被墙面吃掉半个身子」的穿模：`player_layer` 的判定没有落到画面上（2026-11-21 三修）**：前两条修的都是"人被盖住却不渐隐"，这条是反过来 —— 渐隐确实被关掉了（因为 `player_layer==1` 说"人在前面"），但**画在谁上面仍由 y-sort 决定**：一栋楼是一整张贴图、按"南角锚点"`position.y` 一次性绘制，站在正面一排（v2 房子 (20,8)，正面 `y=9` 那排和廊下 `y=8` 那排）时，楼的锚点在人的南边，y 更大 → 楼后画 → 整块压在人和墙上，结果只剩一截鞋尖露在墙根（`--shot --at=17,8` 复现，像素差分只有 48×60 可见）。
  修法：`_update_occlusion()` 里把"`player_layer()==1`"同时用于两件事 —— 关渐隐 **且** 把玩家抬到 `z_index=1`（画在整栋楼之上），判定和画面终于一致。抬 z 是全局的，所以加了门槛 `FRONT_LIFT_OVERLAP=0.15`：物件必须压住角色自身像素 ≥15% 才为它抬 z。踩过的坑：不加门槛时，站在房子北侧被 8 格外的**巨石**判 `layer=1`、重叠仅 **2.5%**，人就被抬到旁边那栋楼的瓦片上了（`--shot --at=15,4` 复现）——这正是"弯路 2"的翻版，门槛就是它的免疫。
  另：曾试过"站进廊下就无条件渐隐挖洞"，能看到人但整栋楼跟着变透明（还得隔着半透明的墙看自己），观感差，已废弃 —— **廊下要的是"画在前面"，不是"挖洞"**。
  判据工具：`tools/_audit_visible.gd`（**渲染级**，唯一可信的那种）。每格渲 4 张图——(物件+人)/(物件)/(贴图全隐+人)/(贴图全隐)——角色轮廓取后两张之差，轮廓里"物件显示时没变化"的像素就是被盖住的。`-- --all` 扫全部 491 格，目标恒 **0 处**（现最大 8%，来自巨石圆角边）。默认只扫建筑 2 格内的 83 格，跑得快。
  ⚠️ 审计工具有两个必须做对的细节：①**关掉相机平滑**并每格硬设 `cam.position`，否则四张图之间画面在飘，差分全乱（实测 83 格报 81 格"被盖住"）；②别用几何判据代替它 —— `_audit_occlusion.gd` 只看 `player_layer==-1` 的物件，这条 bug 里 `player_layer` 恰恰返回 1，所以它一直是 0 处、什么都看不见。

- **「石头挡住人物、房子却正常渐隐」的真因：洞的梯度写反了（2026-11-21 修）**：`_apply_hole_material()` 里原来是 `target = mix(hole_alpha, 1.0, smoothstep(0.0, radius_px, d))`，即透明度从圆心 0.3 **在半径之内就爬到 1.0** —— 所谓"洞"其实只有一个点，半径一半处已经 65% 不透明、到半径就完全实心。房子够大，肉眼看它"整体淡了"以为正常；巨石 `holeRadius=34`、`fadeGap=1.0`，人一站到它后面，离脚 10px 以外就恢复实心，整个人被压住。正确写法是梯度只发生在 `radius → radius+edge` 这条边上（洞内恒为 `hole_alpha`）。同时两处配套修正：①洞心从**脚点**抬到**身体中段**（`HOLE_LIFT=36`），否则半径 34 的洞只护得住小腿、头肩正好在洞外；②渐隐触发改用 `covers_char()`（角色 40×74 矩形与贴图矩形在头肩区的重叠 ≥15%）+ `player_layer()!=1`，不再只靠逐格深度 —— 宽建筑带出檐，人站在墙角斜后一格时最深覆盖列只比角色深 1 格（<`fadeGap` 1.5），会被判成"没挡"，可墙角的像素实实在在盖住半张脸。判据工具：`--script res://tools/_audit_occlusion.gd` 逐格扫「头肩被实心像素压住却没渐隐」，目标恒为 **0 处**；`tools/_why_occlude.gd -- --tile=x,y --prop=名字` 打印单点全部中间量（含洞心偏差）。

## 9. 待办 / 未决

- **角色替换已结束，下一站最可能是"NPC"**：包内还有 18 个角色（`assets/player_wuxia*.png` 同规格动作表），
  可做站桩/游走 NPC：名字标签、碰撞、交互对话。动手前先确认"要几个、放在哪、是否要对话内容"。
- 左端檐角"悬出量"是否再截短一点（用户尚未拍板；现形态已与右端封檐板一致）
- 进屋交互：已论证**不需要重做预制体**，只需门标记 + 交互 → 切场景 + 室内素材
- 渐隐手感微调（未定，等他说"还不够"再动）：`PROPS` 里单物件 `holeRadius`（默认 60）、`fadeAlpha`（0.3→0.45 会更"雾"）
- 相机：跟随缓冲 / 地图边界钳制（现在全屏 4× + zoom 0.5 能看到镇外暗色边）
- 调整地图/物件位置：用第 6 节的关卡搭图编辑器 **`level_editor_v2.tscn`**（新镇，唯一维护目标）刷地拖物件并导出 `layout_v2.json`，勿改代码坐标、勿截图猜坐标。旧镇 `level_editor.tscn` / `layout.json` 已冻结，不要再动
- 后续方向见 `output/srs-1116/stage3/青石镇等距像素游戏需求规格说明书.docx`（剧情冒险，43 条 FR）

## 10. 用户偏好（写代码前先记住）

- 要求"严丝合缝""居中""字号不要太大""体型不要太大"——量化的、逐像素的，不接受"看起来差不多"
- 对齐类问题喜欢说"**仿照右边那个来做**"——即拿一个已正确的样本当模板，而非从零推导
- 文档**不要表格**（要复制到学习通），纯文字
- 每轮改完要截图给他看，不是只报"改好了"
- 在意积分消耗，长会话成本高，适合阶段性开新会话

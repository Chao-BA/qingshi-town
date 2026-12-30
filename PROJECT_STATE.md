# 青石镇 · 项目交接单

> ⚠️ 历史交接流水（最后同步 11-27）：仅作早期设计演进参考，不作为当前规格或数值证据；当前以 `README.md`、`AGENTS.md`、`docs/spec/` 与代码为准。
> 给"新会话里的自己"看的一页纸。读完这份 + `git log --oneline -15`，就能接手。
> **新会话请先读同目录的 `HANDOFF.md`**（一页纸：环境命令、当前状态、别动的文件、八条铁律），
> 本文件是它的详细展开版。
> 最后更新：**2026-11-27 19:20**（顶部 §0 已刷新；正文按时间追加，越靠后越新）

## 0. 一句话现状

**2026-11-27 现状（以此为准，旧段落已降为历史主线）**

Godot 4.7.2 等距像素武侠小游戏，2D 预制体（`.tscn`）路线，分支 `prefab-props`
（`master` 是迁移前的旧版本，**别动**）。地形/碰撞/深度遮挡/渐隐/背包/拾取/行走/NPC/对话/两条任务/存档/日循环
都已稳定，**九套自检全 `fails=0`**：`--test / --shop-test / --martial-test / --derived-test /
--quest-test / --day-test / --codex-test / --pick-test / --save-test`。

- 界面：行囊（角色 / 物品 / 武学三页有内容）、商店、对话框（带头像）、任务记事 `J`、图鉴 `T`、
  右侧三块木牌、`R` 歇息、`G` 网格、`B` 行囊、`C` 角色、`F` 交谈、`F9` 手存。
- 数据：物品库 71 条、图标 84 张（32×32、UI 1:1 直显）；真档第 28 天、每类 30 格、
  55 堆 / 139 件、`starter_grant=2`、两条任务都已完成。
- **仍未实现**（字段写了 ≠ 系统做了）：战斗、交互式采集小游戏（`PICKUPS := []` 后"采→卖→买"的采断了）、
  鉴定（路线已作废，古铜镜改秘宝）、照明生效、武学倍率进战斗、兵器熟练度进伤害、福缘的任何消费方。
- 11/27 一天做了 29 次改动（武学页、二级属性 28 项、详情卡数值、图标 32px 1:1、配饰降档、
  储物袋与容量三连锁 bug、悬停介绍卡、竹编筐改凡品……），逐条见 §一~§二十九。

### 历史主线（11/20 ~ 11/22，地图/主角/维护范围的约定仍然有效）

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

**当前工作树**（2026-11-21 17:10）：用户自己两处改动 —— `assets/layout_v2.json`（巨石 (12,3)，且 h=22、rows 多行比 HEAD 新）、
`scenes/editor/level_editor_v2.tscn`（`texture_filter=1`、巨石 position 320,256）。别覆盖，也别顺手提交。
本轮又加了「用户提供的草地瓦片」一整条线（字符 `n`、图集扩到 512×128），详见 HANDOFF.md 顶部；改动文件：
`assets/tiles_ground.png`、`assets/ground_tileset.tres`、`main.gd`、`scenes/editor/level_editor.gd`、`tools/gen_tileset.js`，
新文件 `assets/tiles_grass_new.png`、`assets/raw/grass_tiles_src.png`、`tools/_grass_build2.js`。自检三项全 fails=0。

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
| `scripts/npc.gd` | 站桩 NPC：动作表第 0 帧、转头看人、头顶名字标签（按实测头顶像素 + 字体度量摆）、脚下影子、占一格 |
| `scripts/dialogue_ui.gd` | 对话条（CanvasLayer 30）：逐字出字 + **选项屏**（`open_choices` / `chosen` 信号 / 数字键选） |
| `scripts/pickup_item.gd` | 地上的采集物（野菜/柴火/山菇）：直接拿 `ItemDB` 32×32 图标当世界贴图，24px 大小 + 淡暖底盘 + 光环 |
| `scripts/save_game.gd` | 存档读写（`user://save.json`，`override_path` 供自检用临时档） |
| `scripts/inventory.gd` / `item_db.gd` | 20 格堆叠 99；6 种物品含 8×8 字符画图标 |
| `scenes/props/house_6x2.tscn` | 民居合体预制体（墙 + 屋顶两 Sprite2D + 菱形碰撞） |
| `scenes/props/baozi.tscn` | 包子预制体 |
| `scenes/props/house_wall.tscn` | 旧样板，保留不用 |
| `scenes/ui/inventory_ui.tscn` | 背包 UI（CanvasLayer + 5×4 格） |
| `scenes/editor/level_editor.tscn` + `.gd` | **关卡搭图编辑器**（`@tool`）。`level_editor.tscn` 指向旧镇 `layout.json`（**已冻结，只读**）；日常搭图请用下面的 `level_editor_v2.tscn`。见第 6 节 |
| `scenes/editor/baozi_positioner.tscn` + `.gd` | 早期单物件定位工具（`@tool`）：拖包子打印等效参数。已被 level_editor 覆盖，保留备用 |
| `assets/ground_tileset.tres` | 真实 TileSet 资源（等距 DIAMOND_DOWN，图集 `tiles_ground.png` **8×4=512×128**，25 个 tile、23 个有 brush_name），供 level_editor 画笔刷地。row3 的「新草1~7」是用户提供瓦片 |
| `assets/pebble_tileset.tres` + `assets/tiles_pebbles.png` (+ `assets/gengdi1.png`) | 第二层透明瓦片集：用户手绘 `shizi1/2/3.png` 与 `gengdi1.png`（各 64×32 透明底）横向拼成 256×32 四格，tile 名「石子1/2/3」+「耕地」。**只在 Godot 关卡编辑器的 `PebbleOverlay` 图层刷**，导出 `overlay_rows`（`o`=石子 / `f`=耕地 / `.`=空）；游戏运行时读取并叠加在地表之上，不在游戏内做编辑 UI |
| `assets/tiles_ground.png` + `tools/gen_tileset.js` | 地表图集（纯 Node，无依赖，**8×4=512×128**）。**三档配色**写在脚本顶部 `PALETTES` 里，`--palette=A\|base\|B` 切换，默认 A。row0~2 程序化生成；row3 是用户提供的 7 块草地瓦片，从 `assets/tiles_grass_new.png` 附加（脚本末尾检测该文件存在则自动扩到 4 行贴上）。重建链：`node tools/_grass_build2.js`（原图→tiles_grass_new.png）再 `node tools/gen_tileset.js`（→tiles_ground.png），均逐字节可复现。原有 g/m/p/v/s/l/w 瓦片仍程序化生成（菱形像素级对齐）；**用户提供的新瓦片例外**，按四顶点重采样对齐到 64×32 |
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
  - **相机**：**启动 = 跟随角色、`zoom=1.0`（原始 1:1 视角，改造成全景之前的同款手感）**，`overview` 默认 `false`，`CAM_ZOOM=1.0`。**Tab 切「整张地图」全景（`_fit_overview()`），2026-11-21 起是全景点住不掉的常驻视角**：切进全景后 WASD 走路、左键点地寻路都**不再**自动弹回跟随（改之前一动就被踢回，等于"只能看不能玩"）；只有再按 Tab 或滚轮缩放才离开。滚轮 / `-` `=` 调跟随缩放，档位 `ZOOM_STEPS=[0.35,0.5,0.75,1.0,1.25,1.5,2.0]`（`play_zoom`）。视角偏好存 `user://view.cfg`（`zoom` + `overview`），下次启动照旧；`--overview` / `--follow` / `--zoom=0.5` 可命令行覆盖，且**任何截图/自检参数（`--shot*` `--at=` `--test` `--fade-test` `--pick-test` `--canwalk=` `--blocked` `--dump-blocked`）都强制跟随视角**——那些工具都假设"画面正中是角色"。离开全景时必须把 `cam.zoom` 复原成 `play_zoom`（不是写死的 1.0，否则滚轮调过的档位全丢）。全景外接框由 `_ground_world_rect()` 取地表真正铺过的格子（`get_used_rect()` 四角 ± 半格）+ 台地土层 `PLATEAU_DEEP=86`；zoom = min(vp/外接框)*0.96，位置 = 外接框中心。⚠️ `_process()` 末尾**不能**无条件写 `cam.position = player.position`，否则跟随模式下每帧覆盖全景 → 现为 `if overview: _fit_overview() else: cam.position = player.position`。`--shot=full` 会先置 `overview=true` 再 fit（否则等待期间被 `_process` 拉回角色）。物件的红色占格框改为 `show_footprints`（默认 false，只在调试时画）。白色等距格线由 `show_grid`（默认 true）控制，命令行加 `--nogrid` 可临时关掉出对比图（如 `-- --shot --nogrid`），不影响默认行为。**游戏运行时按 G 键开关网格线（2026-11-21 加）**：`_toggle_grid()` 切 `show_grid` 并把 `DebugGrid`(白色格线,z=-10) + `DebugFootprints`(红占格框,z=1000) 两层一起 `visible` 显隐，屏幕中上 toast 提示"网格线：开/关（G 切换）"；HUD 加"G 网格"。若 `--nogrid` 启动时层没建，第一次按 G 只补建这两层（不碰 DebugBlocked，避免 `--blocked` 时重复建）。无头验证：`tools/_test_grid_toggle.gd`（已删）曾验证 开→关→开 visible 正确切换、nogrid 补建正常；三自检 fails=0。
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
  - **刷第二层（石子/耕地）**：选中 `PebbleOverlay` 图层，用 `pebble_tileset.tres` 的「石子1/2/3」或「耕地」刷；该层透明，叠在地表之上，导出写 `overlay_rows`（`o`=石子 / `f`=耕地）。同一格二选一。游戏内**没有**编辑 UI，刷图只在 Godot 编辑器做。
  - **摆 NPC（2026-12-12）**：`Npcs` 其实在 `Props` 下（节点名 `Npc_wangshe` 等、带 `npc_id` meta），选中后用移动工具(W)拖、按格吸附，和物件一样。勾 `[导出布局]` 写 `npcs` 字段 `[{id,x,y}]`；游戏读回覆盖 NPCS 默认站位。老布局无此字段 → 用默认。地上 8 处采集物已挪到新耕地 (14..18,24..28)。
  - **刷地表**：选中 `GroundTiles` 图层，用画笔刷（TileSet 瓦片已按 brush_name 命名：草1-6 / 石1-2 / 土路1-2 / 菜畦1-2 / **沙土路1-2 / 石板路1-2 / 小草1-2 / 新草1-7**）。**新草1-7（2026-11-21，用户提供）**在图集 row3、字符 `n`，是外部 JPG 瓦片按连通域 bbox 直接缩放对齐到 64×32（非程序化），鲜绿带小草纹理，忠实保留原图；已做暗描边消除（按归一化菱形距离 r>0.78 边缘带内 g<118 的像素沿法线往内取草地色替换；须覆盖菱形四角内侧，不能只处理最外一圈，否则四角交汇仍连成网格线）；再"边缘补草"：描边提亮后边缘成无草纯色带、与中央有草形成规则菱形环带（实测边缘 dark=0/中央 dark=18）——用户指出"边边和中央颜色不一样"即此，修法为中央草不动、从该块提取小草簇在边缘带按中央密度补种覆盖整个菱形，落点确定性hash、可复现diff=0），铺开连成一片、菱形环带消失、达到参考图顺滑效果；⚠️ 切勿用"四顶点反算重采样"（会把瓦片采成横条纹），bbox 本身紧贴菱形、四顶点在四边中点，直接缩放即对齐；`main.gd` 用 `NEWGRASS_TILES`、`level_editor.gd` 用 `ATLAS_NEWGRASS` 映射，导出/加载字符都是 `n`；⚠️ 凹形拼接瓦 `(1,3)` 已从游戏随机池 `NEWGRASS_TILES` 排除（导出成 `n` 变体信息丢失，游戏随机重选会选中凹形瓦露黑块，详见 HANDOFF），故游戏里 6 块完整瓦随机、无黑块。重建：`node tools/_grass_build2.js` → `assets/tiles_grass_new.png`，再 `node tools/gen_tileset.js` → 图集 row3（脚本检测素材自动附加，逐字节可复现）。后三组是参考 AI 村落图/按需求新增的**浅米黄泥土路**（`#d8bf92` + 土斑/草绿碎点/浅踩踏痕）、**碎石板路**（`cobbleTile`：3×2 抖动网格 + 中央补块共 7 块不规则鹅卵石，极坐标扰动轮廓，泥缝 `#6e6353` 占 28%，石块 `#b3afa2` 带上缘高光/下缘阴影 + 缝间草绿碎点）、**带小草的草地（2026-11-19 按参考图重做）**：`grassTile` 改成**纯色平涂** `#689050`（色值直接取自参考图），6 个草地变体底色完全一致；`grassTuftTile` 用 7~9px 宽的字符模板小草丛（`TUFT_SHAPES` 共 4 种形态 + 随机水平翻转，簇心 `#3a5f24` / 主体 `#4d7730` / 叶尖 `#6a9445`），row0 六个变体簇数 0/1/1/2/2/2，`(4,1)(5,1)` 仍是密草点缀瓦片（4/7 簇 + 2/3 朵野花）。旧的「16 个 2×2 硬块噪点 `#5b7d46` + 立起来的亮黄绿大草」已废弃——那正是"干巴巴、脏"的来源；⚠️ **同一张图集里所有草地变体的底色必须完全一致**，给每块瓦片各加色斑会在铺开时露出菱形网格边界（已实测踩到，回退成纯色）；**深色圆点（2026-11-19，第 4 轮定稿）**：`scatterPale()` 的圆点由 `grassTile` 按 seed 哈希决定数量 **0 / 1 / 2 个**（6 个变体里 2 个不放、3 个放 1 个、1 个放 2 个，铺开后自然出现"有的格子有点、有的完全没有"），直径只 **4/5px** 两档（`DOT_SHAPES` 像素掩码，4px 占 72%），颜色两档 `#5f8f42` / `#547f39`（比草地主色只深半度到一度），彼此间距 ≥10px、圆心外圈 3px 必须在菱形内。⚠️ 两个反复踩到的坑：①**不要用椭圆公式画小圆**，`dx²+dy²/0.68≤r²` 在 r=1.5 时是「＋」字形，最小直径必须 4px 且写掩码；②**不要用 `rng(seed)` 的第一个值做"放几个点"的判定**——xorshift 在种子小时前几个输出都接近 0（11/22/33 首值 0.02/0.04/0.06），会把所有变体全判成 0 个点，必须用 `hash01()` 混合后再取。历史试错：1~2px 碎点×20 会变"撒盐"，3~6px 椭圆块读成"方形硬块"，浅色点发白抢眼；
  - **地表字符表**（`ROWS` / `layout.json` rows，编辑器导出与游戏加载共用）：`g` 草、`m` 旧石板、`p` 旧土路、`v` 菜畦、`s` 沙土路(新)、`l` 石板路(新)、`w` 带小草的草地(新)、`n` 用户提供的草地瓦片(新，7 变体)。`main.gd` 的 `GRASS/STONE/DIRT/FIELD/SAND/SLAB/TUFT/NEWGRASS_TILES` 与 `level_editor.gd` 的 `ATLAS_*` 一一对应；导出只记类别（同类别变体由 `_pick_tile` 按格 hash 随机选），所以 layout 里 `s`/`l`/`w`/`n` 不区分变体是正常设计；小草瓦片在 `row1` 空位 `(4,1)(5,1)`，新草在 **`row3` col0~6**，⚠️ **图集已从 512×96 扩到 512×128**（2026-11-21 加新草），这个尺寸变更**会触发 "outside the texture" 缓存坑**，务必删 `.godot/imported/tiles_ground.png-*` 重导入（但 PNG 内容变了即使尺寸没变也要重导入，见下）；
  - **瓦片效果预览脚本**：`node tools/gen_tileset_preview.js [图集] [输出]` → `render/tileset_tuft_preview.png`（700×480：上半 8×6 等距铺地中央一片小草草地、下半两格 5 倍放大对照「普通草 vs 带小草草地」）。调完 `gen_tileset.js` 参数后先跑 `node tools/gen_tileset.js assets/tiles_ground.png` 再跑本脚本即可复现效果；另有两个通用小工具：`--script tools/preview_atlas.gd -- <图集> <输出> <宽格> <高格> [倍数] [索引csv]` 把任意瓦片按等距拼成一片（看重复感/接缝用），`--script tools/combine.gd -- <输出> <h|v> <缩放> <图...>` 把多张图拼成前后对比（都是 headless 可跑）；
  - **石板路（row2 (2,2)(3,2)）= 程序化碎石板路**：由 `gen_tileset.js` 的 `cobbleTile()` 生成（3×2 抖动网格 + 中央补块共 7 块不规则鹅卵石，泥缝 `#6e6353` 占 28%）。「外部 AI 石板图导入 / 整块大平台」方案已按用户要求全部撤销：相关原图、平台贴图、导入脚本、所有预览图与导入缓存均已删除，重跑 `gen_tileset.js` 即可复现当前图集；
  - ⚠️ **改图集尺寸后必须重新导入**：`tiles_ground.png` 从 512×64 扩到 512×96 后，`.godot/imported/*.ctex` 若仍是旧缓存，Godot 会把 row2 判为 "outside the texture" 并报 4 条 `Cannot create tile`（自检仍 fails=0 但瓦片画不出来）。处理：删 `.godot/imported/tiles_ground.png-*.ctex/*.md5` → 跑 `--headless --editor --quit` 强制重导入；已在编辑器里则关掉/重开场景刷新纹理。本次已把新缓存同步进主项目；
  - ⚠️ **画笔面板看不到新瓦片**：外部改 `ground_tileset.tres` 后，已打开的编辑器用的还是内存旧实例（还残留过 4 个 4:1~7:1 空白瓦片，误选会刷出空格）。修法：① 清掉 tres 里 4 个无 brush_name 的空白条目；② `_ensure_tileset()` 自检——tile_set 缺 `(0,2)` 瓦片即判定为过期资源，自动 `load()` 从磁盘重载。仍需关掉 `level_editor.tscn` 标签重开一次触发 `_ready`；
  - **拖物件**：`Props` 下有民居/巨石/古树/池塘/桌子/包子，移动工具拖——拖物件节点改格、拖其下 Sprite 改格内像素偏移。民居是"墙体+屋顶"两层（`民居墙体` 节点下的 `Sprite` 墙 + `Roof` 屋顶，与 house_6x2 预制体同偏移 `-217.81,-250.94`），拖墙体节点两层一起走；导出会同时写 `民居墙体` 和 `民居屋顶` 两条（同格同 xOff、屋顶 yOff=-129），保证 `--no-prefab` 模式独立屋顶跟着墙走不错位；**遮挡排序**：`Props` 已开 `y_sort_enabled`（tscn 显式设置 + `_ensure_props()` 兜底强制开），与游戏 `entity_layer.y_sort_enabled = true` 一致——锚点 y 大（靠南）的物件后画，靠北的石头会正确被南边房子的屋顶盖住；不开 y-sort 时按节点树顺序绘制，巨石会永远压在民居屋顶上（即使格子不相接），这是编辑器与游戏遮挡不一致的典型坑。
  - **网格常驻**：`GridOverlay` 节点（`scenes/editor/iso_grid_overlay.gd`，`@tool` `_draw` 画等距菱形线）夹在 GroundTiles 和 Props 之间——刷地表、拖物件时格线都在，不再像 TileMap 绘制模式那样退出就没网格。根节点 Inspector `[显示网格]` 勾掉可隐藏；GridOverlay 节点的 `[线色]/[线宽]` 可调。格线公式与 TileMap `map_to_local` 完全对齐（误差 0）。
  - **选中高亮占格**：选中 `Props` 下任一物件（或它下面的 Sprite/Roof）时，`GridOverlay` 用青色半透明菱形+亮青描边高亮该物件的 footprint 占格。占格数据 `fw/fh` 存在节点的 `meta.proto_fw/proto_fh`（与 main.gd PROPS 一致：民居 6×2、巨石 2×2、池塘 3×3、其余 1×1），锚点为 footprint **最南格**，覆盖 `(x-fw+1..x, y-fh+1..y)`；`_ensure_props()` 会给旧场景节点补 meta，Ctrl+D 副本继承。检测走 `Engine.get_singleton("EditorInterface").get_selection()`，`_owner_prop()` 把选中的精灵向上追溯到 Props 下物件节点；**只读不写位置**，绝不影响拖拽/吸附。根节点 `[显示占用格]` 可关，GridOverlay 节点的 `[占用格填充色]/[占用格线色]/[占用格线宽]` 可调。无头验证：格公式与游戏一致（巨石@(5,7)→(4..5,6..7)、民居@(13,6)→(8..13,5..6)、池塘@(15,12)→(13..15,10..12)）；选中物件节点/其 Sprite 均能识别，清空选择即消失，绘制路径无脚本错误。**拖动跟随（两次踩坑后的最终方案）**：①只按节点位置算格 → 拖 Sprite 时高亮留原地；②改用"首次见到的精灵位置"当基准 → **已经拖过的物件会把偏移误当基准**，高亮仍留在旧格（用户截图实测）。最终方案：高亮锚点 = `节点位置 + 精灵位置 + tip_offset`，其中 `tip_offset = (mox,moy)*scale` 是贴图底尖（树根/桌腿落点）的局部偏移，纯几何量、不依赖任何"基准"记录；`_process` 除选中变化外还检测锚点变化才 `queue_redraw`，拖动全程实时跟随。`meta.tip_offset` 在建节点/兼容旧节点时写入，切换 `[显示占用格]` 也会补。**关键坑：热重载后 `@onready` 的 `_props` 是 null，`_ensure_props()` 开头若直接 `if _props == null: return` 会导致补数据整个跳过**，高亮因缺 tip_offset 算到树冠左上方（用户截图：格 (-3,8)）——已改为实时 `get_node_or_null("Props")`，并让网格层选中时检测缺 meta 主动调 `_ensure_props()`，双重保险。对照验证：缺 tip → 格(-3,8) 错位；切换开关/直接选中补回 tip=(52.975,139.75) → 格(2,11)，中心(-288,208) 贴树根(-288,212)。**multi 物件偏一格（第二个坑）**：multi 物件贴图底尖落在 footprint 南顶点（格心+HH），非 multi 带 yOff 的也会抬离格心，直接用底尖当格心反算会偏一格（池塘高亮整体偏下，截图实证）。tip_offset 改为「底尖到格心的回退量」= `(mox,moy)*scale - (0,(multi?HH:0)+yOff)`，仅减 y 分量，使锚点回到格心。公式升级后旧场景里残留的旧 tip 会过期，网格层改为**选中对象变化时无条件刷一次** `_ensure_props()`（幂等，覆盖缺失和过期两种情况）。全物件验证：民居 anchor_err≈0/12格、池塘 0/9格、桌子 1.3px/1格、包子 4.5px/1格（后两者 yOff 抬升属正常，格仍对）；巨石/古树因用户拖过精灵 anchor 偏移属正确视觉落点。过期值刷新验证：池塘旧 tip→格(14,11)，选中后新 tip=(96.4046,79.8956)→格(13,10) 贴池塘。无头验证：已拖过的古树（sprite.position=(43,-152) vs 理论基准(-53,-140)）高亮落在 (2,11)=树根落点(-288,212)；再拖 (+240,-30) 高亮跟到 (5,6)，与逆投影一致；吸附回归通过。
  - **按格吸附**：根节点 Inspector `[按格吸附]`（默认开）。**关键教训：绝不能在 `_process` 里每帧改正在被拖的节点位置——会和 Godot 编辑器拖拽打架导致瞬移飞走**。现方案：拖动中只记录位置、什么都不改；物件位置静止 `SNAP_SETTLE_SEC=0.2s` 后才一次性吸附到最近格心（逆投影 round 再正投影）。拖节点、拖其下 Sprite/Roof 都支持：松手稳定后把精灵相对基准的净位移转给父节点、精灵恢复基准偏移（包子桌面中心等格内微调不丢），整物件落到格心；占地多格大物件锚点在格心整块随动。净位移用「当前位置-基准」算，不能用逐帧差值累加（seen 每帧覆盖会得 0）。要像素级微调就关掉开关。开/关和 `[重置物件]` 会 `_clear_snap_cache()` 防跳变。无头验证：拖巨石 Sprite 8 帧中 node 不动、松手后吸到 (32,240) 且精灵偏移归零；直接拖包子节点/拖民居屋顶同样通过。
  - **复制物件（多棵树等）**：在场景树选中 `Props` 下物件（如 `古树`）`Ctrl+D` 复制 → 用移动工具拖到新格（会自动按格吸附）→ 根节点勾 `[导出布局]`。副本节点名会是"古树2/@古树@2"，但 `_proto_name()` 靠 `meta.proto_name`（Ctrl+D 会继承）或名字前缀认出原型"古树"，导出成**同名多条记录**。`main.gd` 的 `_load_layout()` 改为：同名第 1 条改内置 PROPS 原项，第 2 条起克隆原始模板追加到 PROPS（模板原始 xOff/yOff 先快照，避免被第 1 条覆盖污染），后续 `_build_blocked`/`_build_entities` 按 PROPS 遍历自动多实例化。双模式一致，默认布局（无副本）零回归。验证：复制古树导出得 2 条"古树"，双模式各生成 2 棵（位置 (1,13)/(15,10)），`--test` fails=0；原项目默认布局仍 1 棵。
  - **导出**：根节点 Inspector 勾 `[导出布局]` → 写根节点 `[布局文件]` 指定的那份 json（v2 场景 = `res://assets/layout_v2.json`；旧镇场景 = `res://assets/layout.json`，已冻结不要导）（勾选后自动复位）。导出同时写 `rows` 与 `overlay_rows`（第二层；`.`=空、`o`=石子、`f`=耕地；石子三变体由游戏按格哈希挑，耕地固定第 4 格）；另有 `[重置物件]`、`[填充默认地表]` 按钮。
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

## 最新：NPC / 对话 / 任务 / 存档（2026-11-22，未提交）

补的是"玩家为什么要走"。之前所有系统都在服务"看"，没有一件在服务"做什么"。

**新增文件**
- `scripts/npc.gd`（`class_name Npc`）：站桩 NPC。动作表取第 0 帧；`face_toward()` 对话时转头；
  名字/提示标签按实测头顶像素摆（`_measure_head_top`）；脚下有影；`cell()` 用于占格。
  对外接口与 `IsoProp` 对齐（`set_prompt` / `set_name_visible` / `set_glow` 都有，后两个空实现），
  这样 `main.gd` 的交互循环可以用同一套"最近目标"逻辑同时筛物件和 NPC。
- `scripts/dialogue_ui.gd`（`class_name DialogueUI`）：CanvasLayer 30，底部木板框，逐字出字
  （45 字/秒，按一次出全），`closed(action)` 信号把"看完要结算什么"抛回 main。
- `scripts/save_game.gd`（`class_name SaveGame`）：`user://save.json`；`override_path` 供自检写临时档。

**main.gd 增量**
- 常量 `NPCS`（3 人）、`QUEST_BAOZI` / `Q0 Q1 Q2` / `QUEST_REWARD_COIN`。
- `_build_npcs()` → `_apply_npc_block()`（NPC 各占一格，写 `blocked` + `blocked_src`）。
  ⚠️ `_cell_has_blocker()` 也必须认 NPC：拾取物会重算 footprint，漏了这条会在 NPC 边上捡东西时
  把 NPC 那格悄悄解锁。
- `_update_interact()` 现在同时扫 `props` 与 `npcs`，`interact_target` 类型改成 `Node2D`。
- `_unhandled_input()`：对话中吃掉 F/空格/回车（翻页）与 Esc（中途退出）；F 按目标类型分流
  （`is Npc` → `_talk_to`，否则 `_pick_up`）；新增 `F9` 手存。
- `_process()`：对话打开时与行囊一样冻结移动。
- 任务/存档：`_npc_pages()`（台词表）、`_on_dialogue_closed()`、`_sync_quest_views()`、
  （原名 `_update_quest_hud()`；右上角旧任务条已移除，该函数现在只同步江湖事解锁 + 追踪 HUD，不画字）
  `_build_save_dict()` / `_save_game()` / `_load_save()`。
- 调试开关：`--quest=` `--give=` `--talk=` `--who`；自检 `--quest-test` `--save-test`。

**踩坑**
- 存档默认开关：任何 `--shot*` / `--dump*` / `--test` / `--pick-test` / `--fade-test` /
  `--quest-test` / `--save-test` / `--manifest` / `--bag` 都不读不写（`_save_allowed_by_cli`）。
- 读档顺序：必须在 `_build_inventory()` 与 `_build_npcs()` 之后；读档会重建 `blocked`，
  所以 `_apply_npc_block()` 要再补一次。
- NPC 站位对画面影响极大（遮挡/穿模/标签飘到屋顶），三处位置都是试出来的，见 HANDOFF 顶部。

## 名字标签配色与排布（2026-11-22）

参考用户给的样图重做了 NPC 名字：

- **颜色按身份**，定义在 `scripts/npc.gd` 的 `KIND_COLORS`：`passerby` 白 `#f4f4ee`、
  `npc` 绿 `#8ce06a`、`enemy` 红 `#f0574a`。`main.gd` 的 `NPCS` 里每人加 `"kind"` 字段
  （王婶/陈婆婆 = `npc`，树下老者 = `passerby`）；没写 `kind` 默认按绿。
- **不再压人物、也不再飘高**：`head_y = (-FEET_Y + head_top) * SCALE`，标签按底边对齐，离头顶 `NAME_GAP=2`。
  两处根因：①帧内坐标没换算到节点坐标（少了 52px）；②`Label.size` 被主题行距撑到 23（字只有 14 高），
  拿 rect 高度定位会多出半行空白 —— 字高原先改问字体 `Font.get_ascent + get_descent`（`_text_h()`）。
- `_measure_head_top()` 改成取**三个朝向里最高的头顶**，避免对话转头时名字压到发髻。
- `按 F 交谈` 改成暖黄 `#ffe9b0` 叠在名字上方，跟白色的"路人名"区分开。
- 自检 `--quest-test` 增加：每人标签颜色 == `KIND_COLORS[kind]`、标签底边高于头顶、且 `enemy` 档必须是红色。

## NPC 不穿模（2026-11-22，定稿：不做渐隐）

用户否掉了"渐隐"方案（「NPC 没必要做渐隐效果，只要不穿模就行」），`Npc.set_occluded()` 已删除。

- **真因 1：z 序**。房子会把玩家整节点抬到 `z=1`，NPC 都在 `z=0` → 玩家站在 NPC 后面时反而画在
  她身上、连她名字标签一起切断。修法经过两次试错（都留了注释在 `_update_player_layering`）：
  - 取消抬 z（`front=false`）→ 墙反过来吃人（"在房子前走动穿模"）；
  - **最终**：玩家抬 z 时，把站在他前面的 NPC 一起抬到 z=1，交回 y-sort；身后的 NPC 留 0。
- **`--quest-test` 新增 z 序一致性扫描**：遍历所有可走格，断言"谁的脚更靠下谁画在前面"。
  把 NPC 的 z 锁回 0 会立刻报 `z 序错 (4,12) npc=chenpopo`，即用户报的那个位置。
- **只挡自己一格**。先试过把屏幕正上/正下两格（格坐标 `±1,±1`）也堵上，结果玩家绕不到她身后
  （用户：「我不能从他们身后经过」），已回退。
- 剩余重叠属正常遮挡：角色实体 32×72 屏幕像素 vs 一格菱形 64×32，站在她正前/正后时两人叠在同一竖线，
  后面那个只露头顶 —— 由 z 序决定谁挡谁，不再做任何隐藏/透明处理。
- `_load_save()` 末尾 `_nearest_walkable()` 纠偏：老存档把人存在 NPC 脚下时自动挪开。
- 自检新增：NPC 正前/正后那两格必须可走 + 出生点 BFS 后每个 NPC 仍有 ≥3 个可站邻格。

## 铺子与山货：给铜钱一个去处（2026-11-22）

**起因**：送包子那条任务做完，玩家拿到 8 枚铜钱、然后没有然后了。与此同时整张 28×23 的地图
只有桌上那笼包子一件可捡的东西，走路纯粹是赶路。这一轮接的是"再玩五分钟"的理由。

实际接上的环：

```
捡山货（6 处）→ 卖给王婶 → 买草鞋（快 25%）/ 背篓（多 5 格）→ 走得更远
```

### 玩家看到的是什么

- 草地上散着野菜、柴火、山菇，走近了脚下亮一圈暖光、头上出"按 F 拾取"。
- 王婶的任务做完之后再跟她说话，第三句变成"有山货我也收，鞋帽背篓铺子里也有几样"，
  说完自动弹出菜单：`我有山货要卖` / `看看铺子里有什么` / `没事了`。
- 卖货一次把同类全出手（`卖 野菜 ×3（3 文）`）；买货只列买得起、还没买过的（`买 草鞋（6 文）`）。
- 买完当场生效：穿草鞋每格耗时 0.20 → 0.16 秒；买背篓行囊从 20 格变 25 格（5×5，界面自动重排）。
- 开局右上角不再空白：`街上有个包子铺，王婶像是想找人说句话`。

### 代码怎么落的

- `scripts/pickup_item.gd`：新的地面物件类。**没有塞进 `IsoProp`** —— IsoProp 是"贴图 + mox/moy
  锚点 + 多精灵 + 空洞 shader"的重型物件，为一株 8×8 字符画养一张贴图、量一次锚点不划算。
  这里直接拿 `ItemDB.icon()` 的 32×32 纹理当世界贴图，捡起来放进背包是同一张图。
  对外接口和 `Npc` 完全一致（`data` / `cell()` / `set_prompt` / `set_name_visible` / `set_glow`），
  所以 `_update_interact()` 只加了一个 for 就把它并进"最近目标"竞争；
  `_pick_up()` / `_play_absorb()` 的参数去掉了静态类型（鸭子类型），三种可交互物共用一条拾取链路。
- `scripts/dialogue_ui.gd`：加选项能力。`open_choices(speaker, prompt, choices)` 打开一屏，
  `chosen(index, action)` 信号把"选了哪个"抛回 main。**选完走 chosen 不走 closed** ——
  这样 main 能原地再开一屏（卖完继续卖、买完继续看），不会走"关闭→结算→重开"那一套闪一下。
  有选项时面板自动从 126 长到 158，正文区收窄到 -88，选项条贴底、出完字才显（防盲按）。
  序号 `1. ` 由 UI 统一加，main 只给纯文本；数字键 1..9 直选（主键盘 KEY_1..9 与 KP_1..9 都收）。
- `main.gd`：`PICKUPS`（6 条）/ `SHOP_STOCK` / `HARVEST_ORDER` / `INVENTORY_BASE` / `BASKET_BONUS` /
  `SHOES_SPEEDUP`；`_build_pickups()`、`_apply_wear()`、`_open_shop()` / `_open_sell_menu()` /
  `_open_buy_menu()` / `_sellable_ids()` / `_on_dialogue_chosen()`；`step_time` 取代 `const STEP` 直接参与运算。
- `scripts/item_db.gd`：新增 5 件物品 + `sell` / `harvest` / `buy` 字段 + `sell_price()` / `buy_price()`。
  `harvest: true` 是"能卖"的开关 —— 包子、旧信没有这个字段，不会被顺手卖掉。
- `scripts/inventory.gd`：`resize(n)`（买背篓扩容 / 读档还原容量）；`inventory_ui._refresh()`
  发现 `_slots.size() != capacity` 会重搭格子。

### 踩过的坑（都是实测出来的）

1. **采集物被 NPC 整个挡住**。第一版把山菇放在"古树根下 (11,7)"，那个点正对王婶 (12,8) 的腰 ——
   渲染上她被后画、又比蘑菇高 126px，蘑菇在游戏里完全看不见（只有 `--canwalk` 说"可走"，
   但"走得到"和"看得见"是两件事）。现在选位守一条：**离任何建筑/树/NPC 至少 2 格**，
   且落点必须在贴图的覆盖范围之外。验证方式是开窗口在落点旁边拍特写，不能只跑无头自检。
2. **背篓 +6 会把行囊面板撑出屏幕**。行囊是 5 列固定布局，26 格 = 6 行，面板高度超过 640×400
   逻辑视口，标题"行囊 x/26"被顶到屏幕外（截图实证）。改成 +5（25 格 = 5×5），标题和底部提示都回来了。
3. **8×8 图标在 32px 下的可读性**：`w`（米白）占比太大会读成"一团云"（第一版野菜）；
   对称的"上尖下宽"会读成小树（第二版）；伞上点深色斑点做菌盖纹理，在 32px 下只剩噪点
   （第一版山菇像一朵黄花）。终版：野菜 = 两簇散叶（亮绿心 + 暗绿边）、山菇 = 整片黄伞 +
   一条深棕下沿 + 米白柄、柴火 = 两根交叉枯枝、草鞋 = 一只侧看的鞋底。
4. **世界里的图标要再缩一号**：图标是 8×8 放大 4 倍 = 32px，直接用等于半个人高，读起来像浮空方块。
   `PIC_SCALE = 0.75` → 24px，每字符像素 3×3（整数倍，不糊）。另外脚下垫一层 alpha 0.13 的暖光椭圆，
   不然绿色小苗会糊进同样是绿的草地。
5. **读档顺序**：`clear()` → `resize(存档里的 inv_cap)` → 逐件 `add`。反过来会在容量不足时
   **静默丢物**（`Inventory.add()` 放不下只返回剩余数量，不报错）。所以 `_build_save_dict()` 必须存 `inv_cap`。
6. **`_load_save()` 早退导致任务条不刷新**：`save_enabled=false` 时它直接 `return`，
   `_update_quest_hud()` 从来没被调过。以前 Q0 是隐藏的看不出来，这轮 Q0 改成显示引导语就露馅了 ——
   现在早退分支里也调一次。
7. **右对齐贴边**：任务条 `offset_right` 只留 8 时，描边（`outline_size=3`）往外扩，
   字距屏幕边只剩两三像素。改 -14。

### 自检 `--shop-test`（九条，目标 fails=0）

采集物数量对 / 物品可卖 / 脚下可走 · 王婶 Q2 弹铺子且 Q0 仍走"接任务"分支 ·
卖 3 个野菜钱 +3 且菜单里不再列它 · 买草鞋扣 6 文、进包、`step_time` 变小 ·
已买的和买不起的都不再出现在买货菜单 · 买背篓容量 +5 且界面格数跟上 ·
`_pick_up` 全流程（入包 / 从列表移除 / 记进 `picked_names`）·
Q2 说完话真的弹出菜单 · 存档记住 `inv_cap`。
最后模拟派发一次 `KEY_1` 给 `_unhandled_input()`，验证**数字键真的接在 `choose()` 上**，
而不只是函数本身能跑。

### 调试开关

`--shop` / `--shop=buy` / `--shop=sell` 直接掀开某一层菜单（不用先做完任务），且不读不写存档。
`--give=straw_shoes,1` 之类现在会经 `_apply_wear()` 当场生效（否则是"给了但没穿上"）。
`--canwalk=x,y` 可重复传多次，一次查多个点。

### 还没做

- 山货采完不会再生（没有日循环）。目前 6 处合计 12 文，加上任务 8 文 = 20 文，
  刚好买齐草鞋 6 + 背篓 5，剩 9 文没处花 —— 货架只有两格，这是有意的，等日循环或第二个 NPC 再扩。
- 卖货只能整叠出手，没有"卖一个"的粒度；铜钱只有"总数"，没有面额。
- 王婶收山菇/柴火的理由只是台词带过（"给包子铺添个菜"），没做"她每天需要多少"这类需求系统。

## 行囊重做 + 右侧物品图标（2026-11-22 傍晚）

用户给了两张图：一张武侠 RPG 的行囊界面截图，要求"按这个来做"；一张菱形木牌 + 布囊 + 红角标
的"物品"图标，要求"放到屏幕右侧边"。

### 做了什么

- `scenes/ui/inventory_ui.tscn` 从一整棵控件树精简成单个 CanvasLayer；`scripts/inventory_ui.gd`
  在 `_ready()` 里搭出四栏结构：顶部七个页签（只有"物品"可用，其余点了给提示）、
  左侧角色卡（头像取自主角动作表正面帧）+ 铜钱/步速/行囊占用 + 三个"暂无同伴"占位、
  中间分类页签 + 5 列格子、右侧详情面板、底部状态条。
- 分类把 11 件物品分成吃喝/山货/装备/杂物；切分类隐藏不匹配的格子并清空选中。
  选中格子后详情显示名字（按类别上色）、类型与持有数、买/卖价、描述；山货额外提示"带去王婶铺子"。
- `scripts/bag_button.gd`：右侧常驻入口。`Plate` 内部类用 `_draw()` 画菱形木牌 + 布囊，
  红色角标显示 `inventory.used_slots()`，hover 高亮；点击 emit `pressed`，接到 main 的
  `_on_bag_button_pressed()` 开关行囊（和 B 键同轴，对话中点击无效）。
- `--shop-test` 第 10 条覆盖"点图标开 / 再点关 / 角标数字"，双模式全绿。

### 踩到的坑

- `TextureRect.EXPAND_FIT_SIZE` 在 Godot 4.7 不存在（正确名是 `EXPAND_FIT_SIZE_PROPORTIONAL`
  一类），写成 `EXPAND_IGNORE_SIZE` + `STRETCH_KEEP_ASPECT_CENTERED` 才能把 64×64 帧塞进头像框。
  这个解析错误会让整个 InventoryUI 退化成裸 CanvasLayer，所有方法调用都报"不存在"——
  自检一开始 `fails=0` 却满屏 SCRIPT ERROR，就是因为它不影响任务判定；看日志不能只 grep fails。
- 角色卡 100px + 格子区 5×46 + 详情 200px + 分隔 16px ≈ 610px，刚好塞进 640 逻辑视口；
  高度 352px 同理。要再塞内容得缩格子或改成滚动，别硬加。

## 行囊大容量 + 选中不放大（2026-11-22 18:12）

用户照着行囊截图提了两点：选中物品时不需要放大；容量更多、能上下滑动。

- **选中不放大**：旧代码选中态 `border_width` 1 → 2，看着像图标变大。改成只换
  `SEL_BORDER` 金色、宽度恒 1，图标 `scale` / `size` 一律不动。`--shop-test` 第 11 条断言
  选中前后 `border_width_left` 都是 1。
- **大容量可滚动**：`INVENTORY_BASE` 20 → 60（5 列 × 12 行）；`Grid` 从
  `inventory_ui._build_center()` 的 VBox 直接子节点改挂到新建的 `BagScroll`（ScrollContainer）下，
  `custom_minimum_size.y = 246`（= 5×46 + 4×4，整 5 行，底边不露半格），
  `horizontal_scroll_mode = DISABLED`，滚动条用暗金 `_box` 压色。`BASKET_BONUS` 仍是 5（玩法平衡）。
- **老存档兼容**：读档 `resize(maxi(saved_cap, INVENTORY_BASE))`，20/25 格的老档保底扩到 60，
  背篓加过的更大容量用 max 保留。
- **底部状态条**默认显示"滚轮上下翻行囊"，点页签/物品时才被具体反馈覆盖。
- 调试开关 `--bag-scroll=N` 设置 `BagScroll.scroll_vertical`，`--bag-scroll=9999` 直接到底。

### 验证
`render/bag_scroll.png`（顶部 + 选中态，金色边框但宽度不变）、
`render/bag_scroll_bottom.png`（滚到底只剩空格 + 滑块在下）——证明滚动真的生效。
双模式六套自检 12 项全 `fails=0`。未提交 git。

## 修"收起行囊"按钮点了没反应（2026-11-22 18:20）

用户反馈行囊界面里点"收起行囊"没反应。根因：`inventory_ui._on_action()` 在 `_selected >= 0`
时提前 `return` 去写底部状态条（显示物品说明），只有未选中物品才走到 `set_open(false)`。
物品说明本来就在右侧详情面板，这段抢占没有价值。改成无条件 `set_open(false)`。

`--shop-test` 新增第 12 条：直接 `inv_ui._d_action.pressed.emit()`（走真实按钮信号），
分别测"选中物品"和"未选中"两种情况都必须关闭。反向验证过：把旧 `if _selected >= 0: return`
放回去后断言立刻报 `SHOPTEST FAIL 选中物品时点收起行囊没关掉 / fails=1`，还原后双模式全绿。
未提交 git。

## 行囊改成六列小图标（2026-11-22 18:25）

用户给了一张武侠 RPG 行囊截图：一行六个小图标。按图调整密度：

- `GRID_COLS` 5→6，`SLOT_SIZE` 46→38，`ICON_SIZE` 32→24。
  图标 24px 是 8×8 字符画 ×3 的整数倍，`TEXTURE_FILTER_NEAREST` 下不糊。
- 六列总宽 `6×38+5×4=248`，和旧的 `5×46+4×4=246` 几乎一样，610px 面板不用改宽；
  角色卡 100 + 中间 248 + 详情 200 + 分隔 16 ≈ 564，余量仍够。
- `BagScroll` 可视高 246→248（`6×38+5×4`），依旧整行、底边不露半格。
- 数量角标偏移从 `(-24,-16,-3,-2)` 收到 `(-22,-13,-3,-2)`，跟着格子缩。
- `--shop-test` 第 11 条追加两条断言：`grid.columns == 6`、图标 `custom_minimum_size == (24,24)`。
  双模式 12 项全 `fails=0`；`render/bag_6col.png` 肉眼验收通过（六列、六行、无溢出、详情面板不挤）。

**注意**：HANDOFF 上方几节里的"5 列 / 46px / 246px"是当时的历史记录，别当成现状。

## 隐藏侧边滚动条（2026-11-22 18:30）

用户要求把行囊格子区那根滚动条藏起来。用 `scroll.vertical_scroll_mode =
ScrollContainer.SCROLL_MODE_SHOW_NEVER` —— **能滚但不画滚动条**；不要用
`get_v_scroll_bar().visible = false`（ScrollContainer 布局时会按 scroll_mode 把它重新显示），
也不要用 `SCROLL_MODE_DISABLED`（那就彻底不能滚了）。`_style_scrollbar()` 改名为
`_hide_scrollbar()`，旧的暗金滚动条样式代码删除。`--shop-test` 第 11 条加断言
`vertical_scroll_mode == SHOW_NEVER`。

**踩坑**：Godot 4 的属性叫 `vertical_scroll_mode`（与已有的 `horizontal_scroll_mode` 对应），
不是 `v_scroll_mode` —— 后者会报 `Invalid assignment of property`，且自检 grep 只看 fails 时会
漏掉满屏 SCRIPT ERROR，这次是先看到错误才修的。

验证：`render/bag_nobar_top.png`（无滚动条）、`render/bag_nobar_bottom.png`（滚到底物品全消失，
证明滚轮仍生效）；双模式 12 项全 `fails=0`。未提交 git。

## 修"图标溢出格子边框"（2026-11-22 18:50）

用户截图反馈石头图标右/下边缘顶在金色边框上（量化：图标 96×96、框 120×120，
图标 x 最大 128 == 框 x 最大 128，y 同理）。
根因：`_build_slots()` 里图标用 `STRETCH_KEEP_CENTERED` —— 这是"保持纹理原始尺寸居中"，
32×32 的 ItemDB 纹理压根没缩，塞进 38px 格子自然溢出（上一轮把 SLOT_SIZE 46→38 放大了这个问题）。

改成 `expand_mode = EXPAND_IGNORE_SIZE` + `stretch_mode = STRETCH_KEEP_ASPECT_CENTERED`，
纹理才真缩到 24×24（和头像框同一组合）。`--shop-test` 第 11 条加断言这两个模式，防退化。
截图 `render/bag_icon_scaled.png`：石头四周有留白，六个图标都不贴边。双模式 12 项全 `fails=0`。

**教训**：`custom_minimum_size = 24` 只是控件尺寸，不代表纹理会缩到 24 ——
`STRETCH_KEEP*` 系列全部保持原图，要真缩放必须 `EXPAND_IGNORE_SIZE` 配 `KEEP_ASPECT_CENTERED`。

## 行囊分类改成参考图的六类（2026-11-22 19:00）

用户给了分类栏截图（装备/秘籍/消耗品/材料/地图/其他），要求按这个分类物品。
从旧的「全部/吃喝/山货/装备/杂物」五类换成六类：

- `CATEGORIES` 六项，顺序照参考图；`CATEGORY_OF` 重新映射 11 件物品：
  装备=草鞋/背篓，消耗品=包子/干粮/止血草，材料=野菜/柴火/山菇/青石碎片，
  其他=铜钱/旧信。**秘籍、地图暂无物品**，点了是空栏 —— 不为凑分类造不存在的道具。
- 没有"全部"这一类了：默认打开停在"装备"（参考图的高亮项）。调试 `--bag-cat=material`
  可切到材料（旧 id `harvest` 失效）。
- 标签栏 6 个按钮：42px×6 + 2px×5 = 262，塞进中间栏；选中态底色+字色都高亮，
  且 `disabled=true` 防重复点。`_refresh()` 里同步 stylebox —— 之前调试开关切分类时
  只换字色不换底色，会出现"字金底暗"的错位。
- 自检第 13 条：标签数==6、id 顺序、11 件物品都归到六类之一、装备只显示 2 件、
  空类不显示物品。注意空格子是容量占位**一直可见**，断言要数"有物品且可见"的格子。

截图 `render/bag_categories6.png`（六标签+装备类）、`render/bag_cat_material.png`（材料类筛选）；
双模式 12 项全 `fails=0`。未提交 git。

## 修"点当前分类按钮没反应"（2026-11-22 19:05）

用户反馈点"装备"标签没反应。根因：六类分类那轮为了防重复点，在 `_refresh()` 里设了
`b.disabled = on`（当前分类禁用），结果当前分类的按钮 `pressed` 信号根本不触发。
去掉两处 disabled（构建处 + `_refresh` 处），所有标签都可点；`_on_category()` 里
若点的是当前分类，在 `_refresh()` 之后写状态条"「装备」已是当前分类"给出反馈
（必须在 `_refresh` 之后，否则会被它重置的默认提示覆盖）。

`--shop-test` 第 13 条追加：当前分类按钮 `disabled == false` + `pressed.emit()` 后
`_cat` 不变且 `_status.text` 含"当前分类"。反向验证过：把 `b.disabled = on` 放回去
立刻报 `SHOPTEST FAIL 当前分类按钮被禁用 / fails=1`。双模式 12 项全绿。未提交 git。

**教训**：想"防重复点"不要用 `disabled` —— 那会让按钮看起来能点、实际无事件，
用户只能报"按钮坏了"。要防重复就在 handler 里早退并给一句反馈。

## 物品品质重排 + 改名 + 毛笔改武器 + 秘籍甲乙丙（2026-11-26 21:5x）

用户自己在 `docs/物品数值待填清单.md` 上批复了品质和名字，本轮照批复落进数据层。
**这一轮一条战斗数值都没填**（用户明确说数值下轮再给），只落"标签层"。

### 1) 改名（只改 `name`，描述未动）
| id | 原名 | 新名 |
|---|---|---|
| `dagger` | 匕首 | 铁匕首 |
| `manual` | 秘籍卷轴 | 养元诀（原误写"决"，2026-11-26 已正） |
| `external_manual` | 外功秘籍 | 青石拳 |
| `internal_manual` | 内功秘籍 | 踏草步 |
| `yellow_scroll` | 黄纸秘籍 | 碎石剑法 |

### 2) 品质重排（`quality_db.gd` 的 `ITEM_QUALITY`）
- 降为**凡品**（从表里删掉，走默认 white）：木剑、折扇、粗布手套、水壶、布钱袋、铜钱串、毛笔。
- **良品·中**：铁匕首、玉佩、古铜镜、金疮药、药酒、古铜锁、竹编筐。
- **良品·下**：柴刀、油纸伞、煤油马灯、酒。
- **良品·上**：佳酿、玉平安扣、石臼与杵。
- **优品**只剩金元宝、碎银子、青铜香炉 —— 用户是有意让"前期没有优品兵器"。

### 3) 毛笔 `writing_brush` 改成武器（复用原 id，不新增）
- `CATEGORY_OF` other→equip、`SUB_OF` misc→weapon、`equipment.ITEM_SLOT` 加 `weapon`。
- **副作用**：毛笔在 `STARTER_BATCH4` 里（开局直发），所以**开局背包里就有一把能穿的武器**；
  商店也卖 10 文。若要"开局无武器"，把它从 STARTER_BATCH4 摘掉即可。

### 4) 秘籍单独一套等第：天/地/玄/黄/甲/乙/丙 × 上中下
- `quality_db.gd` 新增 `BOOK_TIERS`（7 档，颜色与器物七档一一对应：
  天=金 地=红 玄=橙 黄=紫 甲=蓝 乙=绿 丙=灰白）和 `BOOK_TIERS_MAP`（四本秘籍都是丙）。
- 取值逻辑**共用**：`_tier_info()` 两张表都查；`_raw()` 按品类分流；
  `_fallback_tier()` 让"没登记的秘籍"退回丙、器物退回凡品。
- 关键差异：**丙是真档位**，不像凡品那样省略阶 —— 所以界面显示「丙·中」，
  商店/行囊名字后带「·中」小字。`has_quality()` 对已登记的秘籍返回 true（原来是 false）。
- `--cat-demo` 新增 `=book` / `=weapon` 两个分支，方便截图验分类。

### 5) 新增「轻功」子类
`item_meta.gd` 的 `SUBGROUPS["book"]` 在「拳掌」后插 `{"id":"lightfoot","label":"轻功"}`，
`internal_manual`（踏草步）的 `SUB_OF` 从 internal → lightfoot。

### 自检与踩坑
- `--test` 里"武器槽按品质上边框色"原本拿**木剑**验，木剑降成凡品后凡品不染品质色 →
  断言必然失败。改用**柴刀**（良品·下）验品质色，木剑那档由草鞋那条"凡品穿着用浅棕边"代表。
- `--shop-test` 第 13 条秘籍小分类标签串要加「轻功」，否则必炸。
- 新增第 16b 条：品质重排 16 项 / 阶 3 项 / 凡品不拼阶 / 良品·中显示 / 四本秘籍丙档且拼阶 /
  改名 5 件 / 毛笔三处（分类·子类·槽位）/ 踏草步归轻功。
- 六套 `fails=0`。截图 `render/物品页_秘籍_轻功与丙档.png`、`render/秘籍详情_丙中等第.png`、
  `render/物品页_武器_含毛笔.png`、`render/商店_秘籍带等第.png`。

### 6) 文案收尾（2026-11-26 21:5x，用户批的三点）
- `manual` 改名手误修正：**养元诀**（原写"决"）。同步 `main.gd` 的改名断言、`quality_db.gd`
  注释、`docs/物品数值待填清单.md`。教训：改名要 grep 全仓，断言里也硬编码了名字。
- `external_manual`（青石拳）描述去掉"拳脚兵刃"，改成拳谱话术：
  「手绘的拳谱，一路路拳架都画着人形小图，旁注「沉肩、坠肘」。页角被人翻得起了毛。」
- `internal_manual`（踏草步）描述去掉"吐纳养气"（内功话术），改成步法话术：
  「羊皮卷轴，画着落脚换步的图样，一张接一张，像在草尖上踩出的路。看不懂，但看着就值钱。」
- `writing_brush`（毛笔）描述补一句武器用途：「……武人也有拿它点穴的——笔杆硬，点得准。」
- 顺手修 `yellow_scroll`（碎石剑法）描述里残留的「（普通品质·白）」——旧品质体系的尾巴，
  与现在的丙·上自相矛盾；同时把"武功秘籍"收窄成"剑谱，剑式画得歪斜"。
- 六套自检 `fails=0`。截图 `render/养元诀_详情.png`、`render/青石拳_新描述.png`、
  `render/踏草步_新描述.png`、`render/毛笔_点穴描述.png`。

## 补漏：18 件"永远拿不到"的物品进开局背包（2026-11-26 22:0x）

用户问「是不是还有什么东西没放进我的行囊里」。一查：全库 67 件，**18 件既不在背包、
也不在 `SHOP_STOCK`、还没有任务会给** —— 根源是上一轮把 `PICKUPS` 整表清空，
而这批东西原本全靠"去地里捡"。用户定：**全部各发 1 件**；收购单先不动。

### 补漏名单 `STARTER_LEFTOVERS`（18 件）
- 山货 9：野菜、柴火、山菇、灵芝、老山参、兽皮、蜂巢、山栗、鸟蛋
- 装备 4：斗笠(head)、蓑衣(outer)、柴刀(weapon)、油纸伞(weapon)
  —— head / outer 两个槽**从来没有任何物品能穿**，这两件是头一份
- 杂物 5：竹筒、回气丹、药酒、药方、铁钥匙
- 开局背包 21 件 → **39 件**（60 格容量够，无溢出）

### 测试（两条都是新加的，且都做过反向验证）
- **1d 全库无孤儿**：把"开局常备 + 第四批 + 补漏批 + 铺子在卖 + 场景 PROPS 里 pickup +
  QuestDB 全部 reward"合成一个可达集合，`ItemDB.ITEMS` 里每件都必须落在里面。
  → 反向验证：从名单里删掉 `prescription`，立刻 `FAIL 这件物品没有任何获取途径 prescription 药方`。
  以后加物品忘了接线，这条会直接报名字。
- **1e 补漏的装备真能穿**：`slot_of()` 对得上 + `equip()` 后 `item_at()` 拿到，
  穿完用 `to_dict()/from_dict()` 还原，不影响后续装备断言。
  → 反向验证：把斗笠的期望槽改成 `necklace`，报 2 条 FAIL。
- 六套 `fails=0`。

### 踩坑
- `var worn_backup := equipment.to_dict()` 直接**解析期报错**（无类型返回值推断不出来），
  必须写 `var worn_backup: Dictionary = ...`，否则整个 main.gd 加载失败、测试静默 SIGTERM。
- `qi_pill`（回气丹）是**全库唯一没有 `assets/icons/*.png` 的一件**，补了 8×8 字符画顶着
  （黄褐小方块），真图放进 `icons/qi_pill.png` 会自动替换。

### 仍然悬着的（用户说先不动）
- 灵芝/老山参/兽皮/蜂巢/山栗/鸟蛋/干花枝 7 件有卖价，但 `HARVEST_ORDER` 收购单里没有 → 卖不掉。
- 王婶收购单 12 样里的野菜/柴火/山菇，采集点下线后玩家自己采不到（这轮靠补漏件才又有了）。
- 回气丹/药酒/药方/竹筒/铁钥匙 都还只是"物件"，没有任何使用效果。

## 文档对齐：清单 + 交接页补齐（2026-11-26 22:15）

用户问「之前的 md 文件也完善了吗」。把 `docs/物品数值待填清单.md` 与代码逐行对了一遍，
又发现 `HANDOFF.md` 停在 11/25。都补了。

### `docs/物品数值待填清单.md`
- 毛笔那行原来只剩 `| 毛笔 | | weapon | 凡品 | |` 空壳 → 补全 `writing_brush` / 10 文 / 线索。
  武器 5 → **6 件**，装备 18 → **19 件**（两处正文同步）。
- 第三节「秘籍不标品质」是旧口径（当时秘籍确实不标）→ 改成「单独一套天地玄黄甲乙丙」。
- **数字算错一处**：上一版写"不用填 32 件"，其实把石臼与杵重复计数了（既在第四节「工具件」、
  又被算进"纯杂物 14 件"）。实为需填 36 / 不用 31，加总正好 67。表里"纯杂物"也 14 → 13
  （列举的 13 个名字本来就是这个数）。
- 新增**第七节「来源现状」**：来源分布对账（39+35−9+2=67）、补漏 18 件明细、
  7 件有卖价却卖不掉、收购单里 3 样采不到、回气丹无 PNG。
- 坑 1 补充：`head`/`outer` 已被斗笠/蓑衣填上，真正没救的是 `inner`/`acc1`/`acc2`。
- 坑 3 补充：装备已无优品（blue 只剩金银铜三件）+ 秘籍另一套等第别混用。

### 代码顺带清理
`item_db.gd` 里 `fine_wine` 的 `"quality": "green"` 与 `yellow_scroll` 的 `"quality": "white"`
两处废弃字段删掉 —— `quality_db.gd` 从来不读它，留着只会误导后来人。

### `HANDOFF.md`
- 顶部"最新"原来停在 11/25，补 11/26 三条（20:35 详情卡/立绘、21:55 品质重排、22:15 补漏）。
- **旧数字修正**：`BUST_MAX_H=208` → 实际 230（内容区 240 减卡片内边距）。
- 「一句话」里"捡山货 → 卖王婶"的"捡"已不成立（采集点清空），补一句说明。

六套自检 `fails=0`（删字段没影响任何断言）。

## 六篇设计文档落地（2026-11-26 22:4x → 23:xx）

用户给了 `D:/像素小游戏/.../qingshi/` 下六篇设计文档（README / 战斗数值与机制 / 天赋与属性 /
装备数值表 / 招式数值表 / 物品数值填写），两句"有问题问我"，连问四轮定了口径。

### 用户拍板的口径
1. **六维**：上限 30、开局均值 10（README/战斗文档为准）。代码原为上限 20 / 初始 5，已改。
2. **三槽补齐**：玉佩→**白玦佩**挪 `acc1`、玉平安扣挪 `acc2`，新增**青布软甲**(`inner`)
   和**安绳佩链**(`necklace`)，两件新物品开局各发一件，图标先用字符画占位。
3. **背包**：一步到位改成每分类独立 18 格，背篓每类 +6（24）。
4. **草鞋**：保留走路加速，从 `SHOES_SPEEDUP` 硬编码迁成 `walk_speed` 字段。
5. **青布软甲**：hp+52 / mp+18（按内甲良品·上 45×1.15、16×1.15）。
6. **古铜镜**：**待鉴定物品**，现在归「消耗品→其他」，带 `identify_to:"relic"` 和
   `identify_stats`（鉴定后 reduce+3/resist+5）；鉴定系统以后做。
7. **未定字段**：散寒 cure、青石拳/碎石剑法招式倍率、火折子/马灯 light —— 都先写进数据。
8. **装备 18 格装得下**：我一度误把"全库 20 件装备"当成"开局发 20 件"，经用户质疑后纠正 ——
   开局实际 12 件（含两件新的），不摘任何物品。

### 代码改动
- **`scripts/item_stats.gd`（新增）**：36+2 件物品的字段表（`atk/def/hp/mp/crit/...`），
  另有 `walk_speed`（草鞋 0.8）、`identify_to`/`identify_stats`（古铜镜）、
  `skill_mul/skill_mp/skill_cd`（两本技能类秘籍，按丙档绝招 2.5×0.55≈1.4）。
- `scripts/inventory.gd`：重写为 6 类分区（每类预留 24 格、当前开放 18），
  `add/remove/compact/count_of` 只在自己分类区间内操作；新增 `cat_range()`。
- `scripts/inventory_ui.gd`：格子数改为 `cat_cap`，可视格 i 映射到全局 `cat_range(_cat).x+i`。
- `main.gd`：`INVENTORY_BASE` 60→18（每类）、存档 `inv_cap` 改存每类格数（老档 >24 自动迁移）、
  草鞋/背篓改读物品数据、`STARTER_GEAR_UPGRADE` 发两件新装备。
- `scripts/attributes.gd`：BASE 5→10、MAX 20→30。

### 踩坑
- **新 `class_name` 不刷全局类缓存**：`ItemStats` 直接以 class_name 引用会报
  "Identifier not declared" → 改成 preload 常量 `ITEM_STATS`（和 attributes.gd 同套路）。
- `var sid := equipment.item_at(...) if ... else ""` 推断不出类型 → 显式 `var sid: String = ...`。
- `inventory.resize()` 参数从"总容量"改成"每类格数"，所有断言和存档读写要一起改。
- 测试里"卖掉中间物品后压实"原按全局 0/1 格断言，分区后要按 `cat_range()` 各自区间验。

### 验证
六套 `fails=0`。截图 `render/分类背包_装备18格.png` / `_消耗品18格.png` / `_材料18格.png`。
**字段写进数据 ≠ 系统已实现**：战斗、照明、鉴定、状态(cure)、招式系统都还没做，
这些字段目前没人读，等对应系统上线再接。

---

## 2026-11-27 · 武学页（招式数值表落地）

用户看了《招式数值表.md》后要求做武学页。动手前先问清三件事（用户定）：
① 只列"已习得四门武学"（不列招式表里的示例套路）；
② 倍率/真气/CD **全部显示**；
③ 做**技能槽装配**。

### 口径
- 四门武学 = 四本秘籍：养元诀(心法)、青石拳(拳掌)、踏草步(轻功)、碎石剑法(剑法)。
  开局全习得（四本秘籍本来就直发背包），学会是永久的，卖掉秘籍不撤销。
- 槽位按招式表 §1/§5：技能槽×3、绝招槽×1、公共槽×2（放被动心法/轻功）。
  绝招槽留空（四门里没绝招）。技能只能进技能槽、被动只能进公共槽，界面给拒绝原因。
- **装配只记录状态，不接战斗效果**（战斗系统还没做，和六维加点同一口径）。
- 被动两门（养元诀/踏草步）没有倍率/真气/CD——招式表只给了"吐纳术/草上飞"这些
  **示例武学**的数值，没给这两本秘籍定具体值，所以如实显示"— / 数值待定"，
  绝不把示例数值硬套上去。技能两门 ×1.4 / 15 / 0 来自 item_stats。

### 改动
- `scripts/martial.gd`（新增）：数据 + 装配状态。MARTIALS 表 key 复用秘籍 id，
  品质走 quality_db 同一张表；`SLOTS` 定 6 槽；`equip/unequip/can_equip/equip_hint`；
  `to_dict/from_dict`。不声明 class_name，直接 preload 两个静态表（避缓存坑）。
- `scripts/inventory_ui.gd`：新增武学页（左侧四门列表 + 右侧详情 + 底部 6 槽），
  点列表选中、点槽装配/卸下；`martial.changed` 接 `_refresh`。
- `main.gd`：注入 martial；存档 `martial` 字段（老档缺则默认四门已习得、槽空）；
  新增 `--martial-test` 自检；`--shot-name=<文件名>` 让截图不覆盖 game.png；
  `--martial-demo` 演示装配效果。

### 验证
七套自检全 `fails=0`（原六套 + martial-test）。截图 `render/武学页_初始.png`、
`render/武学页_装配后.png`。

### 踩坑
- `martial` 是 untyped 变量 → `var cur := martial.skill_at(...)` 推不出类型，
  必须显式 `var cur: String = ...`（同 `equipment.to_dict()` 那个坑）。
- 6 个槽位按钮不设 `size_flags_horizontal = SIZE_EXPAND_FILL` 会挤成一小坨、文字重叠。
- headless 下 `--shot` 卡在 `frame_post_draw`，截图要用**非 headless** console 版 Godot。

---

## 2026-11-27（二）武学页按参考图重排 + 江湖历练升级

用户给了逸剑风云决的武学界面截图，要求按那个模块做。动手前问清三处：
①右侧槽位**保留六槽、只换圆形大槽样式**（不照搬参考图的三槽）；
②升级资源**新建"江湖历练"**独立经验池（不动六维点数），
  每升一层倍率 **+0.1**、重数 +1（正式接进战斗数值）；
③**遗忘后可重学**（退回未习得、卸下所有槽、层数归 1，背包有对应秘籍就能重学）。
另：武学图标先空着（自绘圆环占位）；介绍通过**悬停 tooltip** 展现。

### 布局（inventory_ui.gd）
- 中间左大块：标题"已学习武功" + 右上"江湖历练：N"；两列武功格
  （空圆图标 + 名字/第几重 + ＋升级 + 遗忘 + 内/外角标）；下方"已领悟绝招"空区。
- 右侧竖条：三组圆槽 —— 出战技能×3 / 绝招×1 / 公共（心法·轻功）×2。
- 圆槽和图标都是 `scripts/circle_icon.gd` 自绘（_draw 画圆+环+＋），零素材。
- 悬停武功格 → tooltip 显示名字/品质/第几重/类型/倍率/真气/CD/门槛/耗时/效果。
- "＋"升级消耗 = 10×当前层数，开局江湖历练 30；满 9 重封顶。

### 数据（scripts/martial.gd）
- 新增 `exp`（江湖历练）、`levels`（每门重数）、`upgrade()` / `forget()` / `relearn()` /
  `level_text()`（"第二重"）、`mul_of()` 按层数 +0.1。存档字段加 levels/exp，老档兼容。
- 遗忘会卸下所有槽里的这门武学；重学要背包有对应秘籍（UI 的 `_maybe_relearn` 判定）。

### 调试开关 / 验证
- `--martial-demo` 演示升级+遗忘+装配；`--martial-tip` 打印悬停文案；`--martial-test` 自检
  （加了升级/遗忘/重学/存档断言）。
- 七套全绿。截图 `render/武学页_参考图布局.png`、`render/武学页_升级遗忘装配.png`。

### 踩坑
- `circle_icon.gd` 的圆槽按钮必须 `MOUSE_FILTER_STOP`，否则透明 Control 吞点击，装配点不动。
- 武功格 Panel 的 `gui_input` 选中和子按钮 pressed 会同时传；子按钮 STOP + 格内判断，
  遗忘态点格走 `_maybe_relearn` 而不是选中。

---

## 2026-11-27（三）武学悬停介绍弹窗改成行囊画风

用户指出引擎默认 tooltip（半透明黑气泡 + 大白字）和行囊画风不搭，要求统一。
改为**自绘弹窗**：`scripts/inventory_ui.gd` 的 `_build_custom_tip()`，深底 `SLOT_BG` +
金边 `SEL_BORDER` + 米色字 `TEXT` + 12 号字，和详情卡同一套常量。

### 实现要点
- 弹窗挂在 **root**（MainPanel 外层）：`module.clip_contents=true` 会把弹窗裁掉。
- 用**普通 Panel** 而非 PanelContainer：后者作为 root 子级每帧自动布局，实测被拉到 1151 高
  （内容只要 106）；普通 Panel 由 `_sync_tip_size()` 手动定死 360×(内容高+14)。
- Label 定宽 340px + `AUTOWRAP_WORD_SMART` 防长行冲出视口；`MOUSE_FILTER_IGNORE` 不吞点击。
- `_place_tip()` 跟随鼠标并避让视口边界；0.28s 延迟显示，`_tip_token` 防快速划过串台；
  关面板时一并收掉。
- **坑**：逻辑视口是 640×400（截图放大 2 倍到 1280×800），调试固定位置得按逻辑坐标给，
  (430,180) 会出屏，改 (120,100)。
- 悬停文案抽成 `_martial_tip_text()`，界面/自检/调试开关共用。`--martial-tip-shot` 直接弹窗截图。
- 七套自检全 `fails=0`。截图 `render/武学介绍_最终.png`。

---

## 2026-11-27（四）二级属性落地到角色页第二屏

用户问"二级属性做进页面了吗"→ 查证只在设计文档/char-preview.html，项目里空着（角色页
"其他属性"卡写着"暂无其他属性"）。用户说"可以"→ 按其建议落地：**20 项全上、只按六维
公式算基准值（不接装备/武学加成）、填进角色页第二屏**。

### 实现
- 新增 `scripts/derived_stats.gd`：按《战斗数值与机制设计.md》§3 公式从六维算 20 项，
  六维=10 时逐项对上文档参考值（血 220 / 真气 70 / 攻 40 / 防 19 / 闪避 16% …）。
  `ORDER` / `LABELS` / `PERCENT_IDS` / `REFERENCE` / `value()` / `display()`。
  preload 注入，不声明 class_name（避缓存坑）。
- `inventory_ui.gd`：`_build_other_attributes()` 从空占位改成二级属性表（两列 20 行），
  新增 `_derived_rows` + `_refresh_derived()`，接进 `attributes.changed → _refresh` 链，
  加点实时联动。卡片小字标注"装备/武学加成待接"，避免被当最终战斗数值。
  （2026-11-27 晚些时候装备加成已接入，见文末"装备加成并进二级属性总和"一节。）
- `main.gd`：注入 derived，新增 `--derived-test` 自检（基准值/显示格式/加点联动/真气下限/
  UI 行数与实时变化），加入测试白名单。

### 口径与取舍（需要时回头改）
- 文档 §2.2 列 20 项（此前口头说 21 项是口误），§3 有 19 条公式 + 武学常识无公式。
- **武学常识取基准 20**：文档给六维=10 时闪避 16%，公式 `3+敏×0.5+福×0.4+常识×0.2`
  反推常识项要贡献 4 → 常识=20。项目还没有秘籍派生数据，先固定 20，等修炼系统再接真值。
- 属性伤害/属性抗性固定 0%（文档说靠装备/天赋/心法加成，本期不接）。
- 真气上限有下限 20（低定力高悟性时）。

### 验证
八套自检全 `fails=0`（原七套 + derived-test）。截图 `render/角色页_二级属性.png`：
两列 20 项完整、数值正确、无裁切重叠，和行囊画风一致。

---

## 2026-11-27（五）兵器熟练度并进二级属性表

用户要求"武器熟练度也做在二级属性表里"。动手前问清三处（用户定）：
①**并进同一张表**（不是设计稿那种独立区块+进度条），所以不做进度条；
②开局值**照 char-preview.html 演示值**：刀10/剑30/拳掌15/长兵5，其余0；
③**存档**（独立数据层 + 字段，预留后续接战斗）。

### 口径
- 兵器熟练度是设计文档 §2.3 的**独立养成轴**（8 类各 0~100，靠战斗使用累积），
  **不是六维公式派生**。本期只展示 + 存档，不接伤害乘区/装备门槛/武学学习门槛。
- 表从 20 项扩到 28 项两列 14 行；行距压到 0、字号各降 1 号，仍锁在原来的一屏内
  （截图验证底部未裁切）。熟练度段紧跟在 20 项派生之后，不加分隔标题（用户要并进同一张表）。

### 改动
- 新增 `scripts/weapon_mastery.gd`：`ORDER` 8 类 / `LABELS` / `OPENING` 演示值 /
  `value/set_value/clamp 0~100` / `to_dict/from_dict` / `changed` 信号。preload 注入，无 class_name。
- `main.gd`：注入 mastery；存档字段 `mastery`（老档缺字段则用演示开局值）；
  save-test 加熟练度往返断言；derived-test 加开局值/截断/往返/UI 行断言；
  `--mastery-opening` 截图时回到演示值（不写档）。
- `inventory_ui.gd`：`_derived_rows` 加 `source` 字段区分 derived/mastery，
  `_append_derived_row()` 统一建行，`_refresh_derived()` 按 source 取数；卡片小字改口径。

### 验证
八套自检全 `fails=0`。截图 `render/角色页_二级属性_含熟练度.png`：28 项完整、数值正确、
无裁切重叠，和行囊画风一致。

### 坑
- save-test 会写存档（sword 改成 77），所以 derived-test 的 UI 断言不能硬编码开局值，
  要跟当前注入的 `mastery.display()` 比对；截图加 `--mastery-opening` 回到演示值。

---

## 2026-11-27（六）二级属性表右边空余修复

用户问"为什么二级属性模块右边这么大空余"。实测（`call_deferred` 打印控件链）：
`GridContainer` 只有 170 宽，两列各 80 + 间距 10 正好塞满，而卡片有 370 宽——
表格按"内容最小宽"算列宽，只占左半边。

### 根因
`_append_derived_row()` 里每行的 `HBoxContainer` 没设 `size_flags_horizontal`；
Godot 的 GridContainer 遇到不带填充标志的子控件就按最小宽算列宽，不会自动拉宽铺满容器。

### 修法（用户选"两列铺满卡片"）
- 每行加 `row.size_flags_horizontal = SIZE_EXPAND_FILL` → 两列平分卡片宽度铺满。
- 铺满后左列数值贴上右列名（"220 真气上限"易误读），把 grid 的 `h_separation`
  从 10 拉到 48 做中缝，左右两列数值各贴自己那列右边缘，读起来清楚。
- 八套自检全 `fails=0`。截图 `render/角色页_二级属性_铺满.png`。

---

## 2026-11-27（七）详情卡「主要属性」接上物品数值

用户说"装备数值貌似没有填写"。查证：**数据层早就填了**（item_stats.gd 20 件装备数值、
装备数值表.md 七阶表格都全），空的是行囊详情卡那块"主要属性"——`_refresh_detail()`
从没把数值写进去，一直是空占位。

### 口径（动手前问清，用户定）
- 显示范围：**装备 + 消耗品**都显示各自数值；秘籍仍只在武学页看，不重复。
- 机制类字段（背包格数/走路加速/照明/解状态）：**用文字说明**列在战斗数值下面。

### 实现
- `scripts/item_stats.gd` 加显示元数据 + `display_rows(id)`：
  `NUM_FIELDS`（23 个数值字段，含 % 标记）/ `TEXT_FIELDS`（6 个机制字段）/ `CURE_LABELS`（bleeding→流血、chill→散寒）。
  铜钱区间 money_min+max 合成 "+20~30"；秘籍/工具/待鉴定返回空数组。
- `inventory_ui.gd`：preload ITEM_STATS；`_fill_detail_stats(id)` 把数值行填进 `_d_stats`
  （名字左、值右，和二级属性表同画风）；空态也清属性区；`_refresh_detail()` 末尾调用。
- `main.gd`：shop-test 加 display_rows 断言（木剑/金疮药/背篓/钱袋/秘籍空）。

### 验证
八套自检全 `fails=0`。截图 `render/详情卡_装备数值.png`（铁匕首 攻击+15/会心+3%）、
`render/详情卡_消耗品数值.png`（金疮药 回复气血+60/解除流血）、
`render/详情卡_草鞋机制.png`（闪避+2%/集气+5/每格耗时×0.8）。

### 坑
- `--bag-pick=wooden_sword` / `basket` 拍不到：木剑和背篓是**开局穿在身上**的（STARTER_GEAR），
  不在背包里。截图要给一件再选（`--give=dagger,1 --bag-pick=dagger`）。

---

## 2026-11-27（八）装备加成并进二级属性总和

用户问"穿上装备后为什么我的属性没有增加"。查证：装备数值在 item_stats.gd 里全都填了、详情卡也能看到，
但 `derived_stats.gd` 的 `value()` 当时只算六维公式、不读装备栏——这是 11-27 早些时候定的"装备待接"口径。
用户要求接上；动手前问了两点，用户定：**只显示总和**（不分段显示基础/加成/总数）+ **只接二级属性**
（不动六维、不动武学倍率与熟练度）。

### 实现
- `scripts/derived_stats.gd`：
  - 新增 `EQUIP_FIELD` 映射表（item_stats 字段名 → 二级属性 id，处理 crit_dmg/crit_damage、
	reduce/damage_reduce、speed/qi_speed、resist/status_res、crit_resist/crit_res 的异名）。
  - `setup_equipment(equipment)` 注入装备栏；`equip_bonus(id)` 遍历 14 槽累加映射字段。
  - `value(id)` = `base_value(id)`（原六维公式）+ `equip_bonus(id)`；`base_value()` 留作自检基准。
  - 机制字段（福缘/定力/背包格/照明/走路倍率）不进表；六维本身不吃装备加成。
- `scripts/inventory_ui.gd`：`_ready()` 里 `derived.setup_equipment(equipment)`；
  卡片副标题改"六维派生 + 已穿装备 · 武学/战斗累积待接"；`_refresh_derived()` 照旧读 `display()`。
  穿脱装备走 `equipment.changed → _refresh → _refresh_derived`，实时刷新。
- `main.gd`：`--derived-test` 新增装备加成段（穿木剑/布衣/草鞋后攻50/防25/血235/会心16%/闪避18%/集气185、
  卸下回落、机制字段不误入）；UI 加点断言改成比对加点前后差值（存档可能穿装备，不再硬编码 232）。
  新增 `--equip-stat-demo` 截图参数（直接改装备对象，不写存档）。

### 验证
八套自检全 `fails=0`。截图 `render/角色页_二级属性_装备加成.png`。

---

## 2026-11-27（九）四门武学被动属性按文档填写

用户要求"根据文档给那四本武学填写属性"。查证：《物品数值填写.md》秘籍表早给了两门被动的具体数值
（养元诀 真气上限+20、踏草步 移动力+1），但 martial.gd 的 effect 里还写着"数值待定"——漏看了这份表。
动手前问了两点，用户定：**弹窗展示 + 数据层**（不改二级属性数值）+ **技能两门保持推算倍率**。

### 实现
- `scripts/item_stats.gd`：四本秘籍 STATS 补 `passive_mp: 20`（养元诀）、`passive_move: 1`（踏草步）。
  技能两门 skill_mul 1.4 / skill_mp 15 / skill_cd 0 保持不变（文档没给专门值，按招式表 §8 丙档推算）。
- `scripts/martial.gd`：新增 `PASSIVE_FIELDS` 映射 + `passive_text_of(id)` 拼文案（"真气上限 +20"）；
  effect 去掉"数值待定"后缀，只留描述。
- `scripts/inventory_ui.gd`：`_martial_tip_text()` 被动分支改读 `martial.passive_text_of()`，
  有数值就显示"被动效果：xxx"，没有才退回旧文案。
- `main.gd`：martial-test 加断言（被动数值、技能无被动、弹窗文案带数值且无"待定"）；
  `--martial-tip-shot=<id>` 支持指定武学（不传仍默认青石拳）。

### 验证
八套自检全 `fails=0`。截图 `render/武学介绍_养元诀被动数值.png`（真气上限 +20）、
`render/武学介绍_踏草步被动数值.png`（移动力 +1）。
按用户选择，被动数值只做展示，不接进二级属性表。

---

## 2026-11-27（十）品质细分拉开技能倍率（丙·下 vs 丙·上）

用户指出青石拳（丙·下）和碎石剑法（丙·上）加成一样不合理。查证：《招式数值表》§8 说
"上/中/下在区间内微调"，但丙档只给单值 2.5、没给区间。动手前问了两点，用户定：
**按文档区间推**（丙档补 2.4~2.6 区间，×0.55 得 1.32/1.38/1.43）+ **真气/CD 不动**。

### 实现
- `scripts/martial.gd`：新增 `ULTIMATE_MUL_RANGE`（七档绝招倍率区间 [下,中,上]，丙档 2.4/2.5/2.6
  为本次补的区间，其余照 §8）+ `SKILL_SLOT_RATIO=0.55` + `base_mul_of(id)` 按 quality_db 的
  档/阶取区间值 ×0.55；`mul_of()` 改用它（被动仍返回 0）。
- `scripts/item_stats.gd`：删掉两门写死的 `skill_mul: 1.4`（避免两份数据漂移），真气/CD 15/0 保留。
- `scripts/inventory_ui.gd`：弹窗与升级提示的倍率显示从 `%.1f` 改 `%.2f`（否则 1.32/1.43 会被吃掉）。
- `main.gd`：martial-test 加品质细分断言（1.32 < 1.43）、弹窗格式断言改 1.32。

### 验证
八套自检全 `fails=0`。截图 `render/武学介绍_青石拳丙下倍率.png`（×1.32）、
`render/武学介绍_碎石剑法丙上倍率.png`（×1.43）。升级仍每层 +0.1，差距保持。

---

## 2026-11-27（十一）照明副手去掉攻击/招架

用户定："火折子和煤油马灯的属性不要加攻击力和格挡率，只保留照明范围。"

### 实现
- `scripts/item_stats.gd`：`firestarter` 改为 `{"light": 1}`、`oil_lamp` 改为 `{"light": 2}`
  （原来还有 atk 5/7、parry 2）。装备加成与详情卡都只吃照明字段。
- 设计文档 `物品数值填写.md` 副手表同步：删掉 atk/parry 两列，加注说明只保留照明。
- `main.gd` shop-test 加断言：两件 display_rows 只有一行「照明范围」，
  不出现攻击/招架，防回退。

### 验证
八套自检全 `fails=0`。截图 `render/详情卡_火折子只照明.png`（+1 格）、
`render/详情卡_煤油马灯只照明.png`（+2 格）。

---

## 2026-11-27（十二）秘籍详情卡补上武学属性

用户截图指出物品页秘籍的「主要属性」区还是空的（碎石剑法）。查证：`_fill_detail_stats()` 只读
`item_stats.display_rows()`，而武学数值在 martial.gd（倍率按品质推算、被动字段在 item_stats），
详情卡没接。按最小改动补齐，不另抄数据。

### 实现
- `scripts/martial.gd`：新增 `detail_rows(id)` —— 技能输出「倍率/真气/冷却」三行（倍率含当前重数加成），
  被动输出 PASSIVE_FIELDS 里有值的行（真气上限 +20 / 移动力 +1）；新增 `has_martial(id)` 供 UI 判定。
- `scripts/inventory_ui.gd`：`_fill_detail_stats()` 遇到秘籍改读 `martial.detail_rows()`，
  与武学页悬停弹窗共用同一数据源；工具/待鉴定仍留空。
- `scripts/item_stats.gd`：注释说明秘籍武学数值不从这里读。
- `main.gd` martial-test 加断言：技能/被动行数与数值、详情卡实际渲染出倍率行。

### 验证
八套自检全 `fails=0`。截图 `render/详情卡_碎石剑法属性.png`（×1.43 / 15 / 0 次行动）、
`render/详情卡_养元诀属性.png`（真气上限 +20）。按现有口径：只是展示，被动数值不接进属性表。

---

## 2026-11-27（十三）地图/材料/其他不显示属性区

用户定："地图、材料、其他就不用写属性了。"这三类本来就没有数值字段，此前详情卡仍空着
「主要属性」标题 + 一大块留白，观感像漏排版。按"整块属性区不显示、介绍直接顶上来"处理。

### 实现
- `scripts/inventory_ui.gd`：新增 `NO_STAT_CATEGORIES = ["map","material","other"]` 与
  `stat_block_visible_for(cat)`；保存标题 `_d_stat_title` 和下方细线 `_d_stat_divider` 引用，
  `_set_stat_block_visible()` 同时控制标题/条目/细线；`_refresh_detail()` 按大类切换，
  `_fill_detail_empty()` 恢复显示。装备/秘籍/消耗品照旧显示属性区。
- `main.gd` martial-test 加断言：三类隐藏、其余三类显示、隐藏时三个节点都不可见。

### 验证
八套自检全 `fails=0`。截图 `render/详情卡_材料无属性区.png`、`_地图无属性区.png`、
`_其他无属性区.png`（均只剩名字/分类/介绍），`render/详情卡_装备属性区保留.png`（攻击 +10 / 会心率 +2% 正常）。

---

## 2026-11-27（十四）土豆/胡萝卜/紫薯/止血草改归材料

用户定："土豆、胡萝卜、紫薯、止血草都放在材料里面。"

### 实现
- `scripts/item_meta.gd`：`CATEGORY_OF` 把 `purple_yam`/`carrot`/`potato`/`herb` 从 consum 改到 material；
  `SUB_OF`  correspondingly：三样食材 → `food`（食材），止血草 → `herb`（药材）。
- `main.gd` shop-test：第二批分类期望值同步改 material；加断言校验这四件的大类与小类。
- `item_stats.gd` 里三样食材的 `stamina` 数值**保留**（数据层留给以后料理/使用），
  但按上一条口径，材料大类详情卡不显示属性区。止血草本来就没有数值字段。

### 验证
八套自检全 `fails=0`。截图 `render/材料页_土豆胡萝卜紫薯止血草.png`（材料→食材，土豆详情无属性区）、
`render/材料页_止血草.png`（材料→药材）。

---

## 2026-11-27（十五）删除三样食材的残留数值

用户回"删了"，指上一条说明里保留的 stamina 数值。

### 实现
- `scripts/item_stats.gd`：删掉 `purple_yam`/`carrot`/`potato` 三条 STATS（stamina 20/10/25），
  消耗品计数 12 → 9；留一行注释说明改归材料、不再给数值。
- 设计文档《物品数值填写.md》：消耗品标题 12 → 9，"吃食/饮水" 8 → 5，删三行并加注。
- `main.gd` shop-test 加断言：这三年 `of()` 与 `display_rows()` 都必须为空，防回退。

### 验证
八套自检全 `fails=0`。界面观感不变（材料大类本来就不显示属性区）。

---

## 2026-11-27（十六）古铜镜改成秘宝并定属性

用户定："把古铜镜做成秘宝吧，品质不变，顺便给它设计属性。"品质维持良品·中；
属性方向用户选了**护身向**：免伤 +3%、状态抗性 +5%（沿用原待鉴定预留值）。
待鉴定流程（identify_to/identify_stats）不再需要，一并删除。

### 实现
- `scripts/item_meta.gd`：`bronze_mirror` 分类 consum→equip，小类 misc→relic。
- `scripts/equipment.gd`：`ITEM_SLOT` 补 `"bronze_mirror": "relic"`，现在真能穿。
- `scripts/item_stats.gd`：删待鉴定字段，改成正式 `{"reduce": 3, "resist": 5}`；
  头注释同步（不再有待鉴定字段）。
- `scripts/item_db.gd`：删 `identify_to`，介绍文案去掉"找人掌掌眼"，改成已可用的秘宝。
- `main.gd`：原先"待鉴定不能穿"的断言改成"能穿进 relic、分类 equip/relic、无 identify 字段、
  属性 3/5、详情卡两行"；`--relic-demo` 继续可用。
  `--derived-test` 新增断言：穿上后免伤 4→7、状态抗性 10→15。

### 验证
八套自检全 `fails=0`。截图 `render/详情卡_古铜镜秘宝属性.png`（装备·秘宝 / 良品·中 / 免伤 +3% / 状态抗性 +5%）、
`render/角色装备栏_古铜镜.png`（秘宝槽已穿上）。

---

## 2026-11-27（十七）老档补齐开局直发物品

用户反馈"你做的物品在背包里看不到"。查证：存档建于三批开局直发名单（第四批 16 / 补漏 18 / 补槽 2）
添加之前；启动时 `_build_inventory()` 先按新档发一遍、`_load_save()` 再把背包整体覆盖成存档内容，
所以后加的 26 件从未进过背包（图鉴却因发新档时扫过而显示已发现）。用户选：**一次性补进现有存档**。

### 实现
- `main.gd`：新增 `STARTER_GRANT_VERSION=1`、`starter_grant` 字段（存进 `_build_save_dict`，
  老档读到 0）。`_ready` 在 `_apply_wear()` 之后调用 `_grant_missing_starters()`（容量重算后再补，
  避免分类格不够）；补完写存档并打一条日志，之后不再重复。
- `_top_up_starters(inv, eq)`：三批名单里"背包没有、身上也没穿"的各补 1 件；分类格满了扩一格。
  注意 `equipment.slot_of()` 只是"能穿哪"的映射，不能当"正穿着"用——必须再查 `item_at` 相等。
- `--grant-starters` 调试开关：执行补齐后打印并退出，用于一次性迁移。
- `save-test` 加断言：36 件里已有 2 件（包里葫芦、身上青布软甲）时补 34 件、不重复补；
  版本闸门落后才补、补完再调不再发。

### 执行
先备份存档为 `save.json.bak-20261127-1355`，再用 `--grant-starters` 跑真档：
补进 26 件（gourd/coin_pouch/writing_brush/coin_string/cloth_gloves/bamboo_basket/stone_mortar/
dried_flower/bronze_lock + 补漏 15 件 + blue_soft_armor/cord_pendant），`starter_grant=1`。
截图 `render/背包_补齐后_材料页.png`、`render/背包_补齐后_消耗品药物.png`。
八套自检全 `fails=0`。

---

## 2026-11-27（十八）补齐三件图标 + 13 张备用皮色图入位

用户交来手抠图 `D:/像素小游戏/DIYsucai/good5-export.png`（181×179，4×4 共 16 格），问"能用吗"。

### 结论：能用
- 投影切分 4 列 × 4 行，格间干净无粘连；alpha 通道完好（全透明底）。
- 每格内容 27~35 px；5 张需缩 1~3 px，其余原尺寸，统一居中进 32×32 画布（NEAREST）。
- 导入参数与现有 66 张图标逐行一致（只差 source_file/dest_files 两行）。
- 画风比现有图标细节密、对比略高，但 24px 实机显示下协调，不重画。

### 已换上（3 件，原来是 8×8 字符画）
`blue_soft_armor`（青布软甲）、`cord_pendant`（安绳佩链）、`qi_pill`（回气丹）。
qi_pill 的字符画 px 保留作缺图兜底；item_db 里"全库唯一没有 PNG"的注释已更新。

### 13 张备用图（用户选"先存进 icons/ 备用"）
`pouch_space` 空间储物袋、`bandit_bandana` 山贼头巾、
`book_green/blue/red/yellow/purple`（5 本秘籍书）、`book_blue_alt`（多出的第 7 本，青蓝皮）、
`book_purple_alt`（第二本紫皮）、`scroll_green/blue/red/yellow`（4 个卷轴）。
**文件名即预留物品 id**，日后建条目用同名 id 自动挂图。`assets/ASSETS.md` 已加注。
→ 这 13 件目前**没有物品条目**，背包里看不到，属正常。

### 对不上的两处（已与用户确认）
- 清单里有"生锈的砍刀"，但图上没有这把刀；实际是 7 本书 + 4 卷轴 + 5 件杂项。
  用户定：砍刀他补导，多出的那本书当蓝皮书备选留着（`book_blue_alt`）。
- 回气丹图标是药瓶、介绍写"丸药含一颗"→ 按用户选**改介绍**：
  "赭红的丸药装在一只粗陶小瓶里，塞子是旧布卷的……倒一颗含着。"

### 验证
八套自检全 `fails=0`；`assets/icons/` 82 张 PNG（66 + 3 + 13）。
截图 `render/图标映射_16格_32px.png`（带中文名的映射表）、`新图标_青布软甲.png`、
`新图标_安绳佩链.png`、`新图标_回气丹_新文案.png`。

---

## 2026-11-27（十九）补上生锈的砍刀图标

用户补导 `D:/像素小游戏/DIYsucai/dao1-export.png`（124×125）。与上一批不同：这张是**高分辨率图**
（刀身内容 68×67，自相关只有 25~29%，不是整数倍放大），按 30px BOX 缩到 32×32。

### 处理
- 右下角有**水印残字**（5 个浅灰连通块，y≈119~122）→ 按连通区域剥掉，只留最大块（刀身）。
- 缩法对比 LANCZOS / BOX：BOX 边缘更干净，采用 BOX；再 alpha 二值化（≥128→255），
  与现有图标一致（现有全为硬边、半透明像素 0%）。
- 成品 32×32、269 个不透明像素、0 个半透明。

### 落位
`assets/icons/rusty_cleaver.png`（备用图，暂无物品条目；命名按用户清单"生锈的砍刀"）。
与 `bandit_bandana`（山贼头巾）同属一批，猜是给山贼系装备预留。
`assets/ASSETS.md` 的备用图清单已从 13 张改为 14 张。

### 验证
八套自检全 `fails=0`；`assets/icons/` 共 83 张。截图 `render/新图标_生锈的砍刀.png`（与柴刀、铁匕首并排）。

## 2026-11-27（二十）三件配饰的福缘各降一档

用户问「配饰给的属性是否太慷慨」。逐个对表后结论：**单件不慷慨，慷慨的是「三槽同穿」。**

### 核查结论（降档前）
| 物品 | 槽 | 品质 | 数值 | 对表 |
|---|---|---|---|---|
| 白玦佩 `jade` | acc1 | 良品·中 | 福缘 +3 | 配饰良品 +3 ×1.0，无偏离 |
| 玉平安扣 `jade_pendant` | acc2 | 良品·上 | 福缘 +4、会心抗性 +2% | 福缘 4/3=×1.33 超 ×1.15 上限；会心抗性 2/3=×0.67 低于 ×0.85，一上一下净额≈平 |
| 安绳佩链 `cord_pendant` | necklace | 凡品 | 福缘 +2、真气 +10 | 项链凡品 +2/+10，无偏离 |

三槽（acc1 / acc2 / necklace）互不冲突，合计 **福缘 +9**。福缘是六维：硬上限 30、开局 10、
每级 +1 → 9 点等于 **9 个等级的自由加点**，占 10→30 成长空间的 45%；且福缘一条维同时喂
会心/闪避/招架/连击/反击五条公式（各 0.4/点），25 点还有「福至心灵：连击+15%、反击+15%」阈值。
当前 `derived_stats.gd` 的 `EQUIP_FIELD` 不收 `fuyuan`、掉落系统未做，所以纸面上完全空转 —— 一旦
接公式会一次性膨胀。

### 改动
用户定：**三件福缘各降一档、品阶标注不变**。

- `scripts/item_stats.gd`：`jade` 3→2、`jade_pendant` 4→3、`cord_pendant` 2→1，合计 +6。
- 副属性（会心抗性 +2%、真气 +10）本就是凡品档最低值、无更低档可降，保留不动。
- `D:/像素小游戏/2026-11-11-10-44-33/qingshi/物品数值填写.md` 表格同步改 + 加注理由。

### 验证
`--derived-test` / `--shop-test` / `--codex-test` 全 `fails=0`（自检没有写死这三个数）。
截图 `render/配饰_降档后_玉平安扣.png`：详情卡显示「会心抗性 +2% / 福缘 +3」，品质仍为 [良品·上]。

## 2026-11-27（二十一）青布软甲改良品·上并降数值

### 查到的坑
`quality_db.gd` 的 `ITEM_QUALITY` 里**没有登记 `blue_soft_armor`**，按"未列出默认凡品·中"的规则，
它在界面上一直显示成**凡品·中**，而 `item_stats.gd` 的注释却按"良品·上 ×1.15"写着 52/18 —— 两边对不上。

### 改动
用户定：**品质改良品·上、数值再降一降**（取良品·中折算值）。
- `quality_db.gd`：良品·上组新增 `"blue_soft_armor": "green:上"`。
- `item_stats.gd`：`{"hp": 52, "mp": 18}` → `{"hp": 45, "mp": 16}`（= 内甲良品·中基准 45 / 16）。
- 口径：**标上等、给中档数**，属于刻意的例外，折算表不能反推回去；两处注释都写明了原因。
- `D:/…/qingshi/物品数值填写.md`：表格改 45/16，表下补注这条例外。

### 自检
- `--shop-test` 新增三条断言：`tier_of=green`、`grade_of=上`、`full_label="良品·上"`、`hp=45 / mp=16`。
- `shop / derived / save / codex` 四套全 `fails=0`。
- 截图 `render/青布软甲_良品上_45_16.png`：标题右侧 `[良品·上]`、槽位边框转绿、主要属性 `+45 / +16`。

## 2026-11-27（二十二）图标显示改 32px 1:1 + 换用 good6 重抠图

### 一、先查清"图标没抠干净"的真因
用户质疑青布软甲那批图像是没抠干净。逐像素核对结论：**抠图没问题，是显示环节在毁图**。
- 源图 `good5-export.png` 的 alpha 只有 0/255，无半透明边；`blue_soft_armor.png` 与源格
  **逐像素完全一致**（27×30 直拷，无缩放）；全库 83 张图标各只有 1 个连通块，无游离碎点。
- 真因：背包格把 32×32 纹理**缩到 24px 显示**（`ICON_SIZE=24`，0.75 倍最近邻）。非整数倍
  最近邻会丢掉 1/4 的行列，把 1px 描边打碎成断点 —— 细描边、满身格纹的软甲/佩链最明显。
- 用户定的方向：像素画只用整数倍。`ICON_SIZE` 24 → **32**（格子 38，左右各留 3px）；
  `_wear_grid` 的 26 → 32（按钮 38 放得下）。shop-test 的"图标尺寸没缩到 24"断言同步改成 32。
- 仍未改：角色页 14 装备槽（26px 方框装 22px 图）、商店 30px、图鉴 28px —— 都属于非整数倍，
  但要动得先放大各自的槽位，另议。

### 二、换用 good6.png（用户重抠的一版）
`D:/像素小游戏/DIYsucai/good6.png`：208×220，4×4，格 52×55，内容 33~43px（比旧版大，需缩）。
做法：逐格 trim → 最大边缩到 30px（BOX 采样）→ 颜色吸附回该格原调色板 → alpha 二值化（≥128）
→ 居中贴进 32×32。落在 `assets/icons/`：
- 3 件在用的：`blue_soft_armor`、`cord_pendant`、`wine`
- 12 张备用：`pouch_space`、`book_green/blue/red/yellow/purple`、`bandit_bandana`、
  `rusty_cleaver`、`scroll_green/blue/red/yellow`
- 新增 1 张：`scroll_purple`（旧版没有紫色卷轴）。备用图 14 → 15，icons/ 共 84 张。
- `book_blue_alt` / `book_purple_alt` 这版没对应格，保留未动（旧图备份在
  `render/_icons_backup_20261127/`）。
- 回气丹 `qi_pill` 新图用户还在做，**本次没换**，仍是旧图。

### 三、酒改名「望禾酒」
- `item_db.gd`：name 酒 → **望禾酒**，介绍按新图（坛口扎红布的米酒）重写；id 仍是 `wine`，
  商店/存档/掉落不受影响。
- `quality_db.gd`：`wine` 良品·下 → **良品·中**。
- `item_stats.gd`：stamina 15 / mood 5 → **18 / 6**（按 ×1.0 折算，介于佳酿 20/10 与药酒 15+散寒之间）。
- `物品数值填写.md` 吃食表同步 + 加注。

### 验证
八套自检全 `fails=0`。截图：`render/新图标_衣甲页.png`、`render/望禾酒_18_6.png`、
`render/新一批图标_16张.png`（联系表）。

## 2026-11-27（二十三）青石拳图标换成 good6 的绿皮书

### 定位
用户说「第二行第一个的绿色秘籍用这个图替换，那个物品没扣干净」。查下来游戏里**绿色封面的书只有一件**：
`external_manual`（青石拳，外功·拳掌），图标来自 11-22 22:10 那批老图。

### 核查老图
- 技术上不算"没抠干净"：alpha 只有 0/255、无半透明边、单连通块、外圈无邻近背景色的灰底残留。
- 但它的画法本身杂：左侧边缘一串灰白色圆点、左下与右侧各一块灰褐色暗斑，缩到 32×32 后看着像脏。
  另一件 `manual`（养元诀，墨绿斜放书）也是同批老图，边缘有毛刺与垂下的细线，**本次未动**。

### 改动
- 源：`good6.png` 第 2 行第 1 格（37×43，trim 后）。
- 处理：BOX 缩到最大边 30（→ 26×30）→ 颜色吸附回该格原调色板 → alpha≥128 二值化 → 居中 32×32。
  试过三版（BOX+吸附 / BOX 原色 / NEAREST），NEAREST 会把 1px 描边打断，**取 BOX+吸附**。
- 落位 `assets/icons/external_manual.png`；同格的 `book_green.png`（备用图）一并更新，保持一致。
  旧图备份在 `render/_icons_backup_20261127/`。
- 顺带修掉上一版 `book_green` 里的一个白色针孔点 (237,239,236) —— 该色不在源调色板内，属处理瑕疵。

### 验证
六套自检全 `fails=0`。截图 `render/青石拳_新绿书图标.png`：秘籍页首格显示绿皮书，边缘干净、米色书页条清楚。

## 2026-11-27（二十四）灵芝、老山参改归「材料 → 药材」

### 改动
用户定：两件都放进材料里。它们本来就只有 `harvest: true` + `sell`，没有食用/药用效果，
放在「消耗品 → 药物」里连点用都没得点，归材料才对。

- `scripts/item_meta.gd`：
  - `CATEGORY_OF`：`lingzhi` / `ginseng` 从 `consum` 挪到 `material` 行。
  - `SUB_OF`：从消耗品的 `medicine` 挪到材料的 `herb`（药材）。
- `main.gd` `--shop-test`：新增一条断言，两件必须 `category_of == "material"` 且 `sub_of == "herb"`。
- 没有数值要删：`item_stats.gd` 里本来就没有这两件（不像之前的紫薯/胡萝卜/土豆残留 stamina）。

### 验证
七套自检全 `fails=0`。截图：
- `render/材料_药材页_灵芝老山参.png`：药材页现在 4 件（止血草 / 干花 / 灵芝 / 老山参），
  详情卡「材料 · 药材」、属性区已隐藏（材料类不出属性）。
- `render/消耗品_药物页_已移出.png`：药物页只剩回气丹。

> 小坑记录：灵芝的图标是赤褐色扇盖，第一眼看着像蘑菇，一度误判成"灵芝没进药材页"。
> 用 `tools/probe_meta.gd`（临时脚本，已删）打印 `category_of/sub_of` 才确认数据层早就是对的。

## 2026-11-27（二十五）新增「劣质储物袋」（pouch_space）

用户定：把空间储物袋放进背包，品质良品·中，名字叫**劣质储物袋**；扩容方案选**每分类 +12**。

### 数据
| 项 | 值 | 依据 |
|---|---|---|
| id | `pouch_space` | 沿用 icons/ 里一直没条目的备用图同名 id，不用挪文件 |
| 名称 | 劣质储物袋 | 用户定（名字"劣质"，品质却是良品·中，别按名字反推数值） |
| 品质 | 良品·中（`green:中`） | 用户定 |
| 分类 | 装备 → 佩饰 | 和背篓同槽，语义都是"能穿的容器" |
| 槽位 | `bag` | equipment.ITEM_SLOT |
| 数值 | `bag +12`（每分类） | 《装备数值表》§6：凡品 6 / 良品 12 / 珍品 18 |
| 买价 | 16 文 | 背篓 5 文（凡品 +6）的对照价 |

- `scripts/item_db.gd` 新增条目（描述按图写：灰绿粗麻抽绳袋、袋底补丁）。
- `scripts/item_meta.gd`：`CATEGORY_OF = equip`、`SUB_OF = accessory`。
- `scripts/quality_db.gd`：良品·中组。
- `scripts/item_stats.gd`：`{"bag": 12}`。
- `scripts/equipment.gd`：`ITEM_SLOT["pouch_space"] = "bag"`。
- 与背篓**二选一不叠加**：同占 bag 槽，穿哪件按哪件算（`_bag_bonus()` 只读槽里那件）。

### 进背包
- `main.gd` 新增 `STARTER_BATCH5 := ["pouch_space"]`，`_build_inventory()` 直发一件。
- `STARTER_GRANT_VERSION` 1 → **2**。为避免把前三批名单重扫一遍（玩家卖掉的会"复活"），
  `_grant_missing_starters()` 加了分支：`starter_grant >= 1` 时只补第五批；
  顺手把补件循环抽成 `_top_up_ids(ids, inv, eq)`，`_top_up_starters()` 负责组装名单后调它。
- `reachable[]`（"这件物品有没有获取途径"自检用）补上 STARTER_BATCH5。

### 迁移
真档已跑 `--grant-starters`：备份 `save.json.bak-20261127-1600` → 补 1 件 → `starter_grant=2`、
背包 66 → 67 件，存档里已含 `pouch_space`。

### 自检
- `--shop-test` 新增 4 条：分类 `equip/accessory`、`slot_of == bag`、`bag == 12`、`full_label == "良品·中"`。
- `--save-test` 的补齐期望 34 → 35，并加断 `count_of("pouch_space") == 1`。
- 七套全 `fails=0`。
- 截图：`render/劣质储物袋_详情.png`（详情卡 `[良品·中]`、`背包每类扩容 每类 +12 格`）、
  `render/角色页_穿上劣质储物袋.png`（背包槽已装绿布袋）、`render/_对比_容量_已穿储物袋.png`
  （材料页从 3 行变 4 行可见格）。

## 2026-11-27（二十六）修「穿上劣质储物袋不加格子」

### 根因
`scripts/inventory.gd` 的 `MAX_PER_CAT` 写死 **24**（注释就写着"18 + 背篓 bag=6"），
`resize()` 里 `clampi(per_cat, 18, MAX_PER_CAT)`。劣质储物袋 `bag=12` 要 18+12=**30**，
被静默截到 24 —— 玩家之前若穿着背篓（也是 24），就完全看不出变化。

顺带挖出同一条链上的第二个 bug：`main.gd::_apply_wear()` 传的是**总格数**
`(18+加成)*6`，以前靠"144 会被 clampi 截成 24"这种巧合才对；上限放宽到 90 后
144 被截成 90，背包直接爆到每类 90 格。已改成按每类传 `per_cat`、比较 `cat_cap`。

### 改动
- `inventory.gd`：`MAX_PER_CAT` 24 → **90**。依据《装备数值表》§6：容器按品阶
  每类 +6/+12/+18/+30/+42/+54/+72，神品封顶 90 格/分类（15 行），18+72=90 才是数组预留长度。
- `inventory.gd::resize()`：缩容前先 `_compact_for_shrink()` —— 把可见区外的物品
  搬回前 N 格（同 id 并堆），真塞不下的分类保住它的最小格数。**以前卸下容器时，
  物品可能掉进看不见的格子里**（24→18 缩容没有任何保护）。
- `main.gd::_apply_wear()`：改成 `resize(INVENTORY_BASE + _bag_bonus())`。
- `main.gd::_load_save()`：
  - 存档新增 `inv_per_cat`（明确的"每类格数"），读档优先用它；
	老键 `inv_cap` 历史上存过总格数，只在没有 `inv_per_cat` 时兜底，
	并且闸门写死 24（历史值，**不能跟着 MAX_PER_CAT 放大**，否则老档 60/65 会被当成每类 60 格）。
  - 读档前还按 `equipment.bag` 反推一个容量下限，存档格数没跟上时也不会把物品挤丢。
- `main.gd::_ready()`：加一行 `[背包] 每类 N 格 · 共 M 格` 启动日志，这类问题一眼可见。

### 自检
`--shop-test` 新增两条：
- 穿 `pouch_space` 后 `cat_cap == INVENTORY_BASE + 12`（=30）；
- 把一件东西放到第 25 格（可见区外）再卸下容器，`count_of` 必须仍为 1（缩容压实）。

七套全 `fails=0`。真档启动输出 `[背包] 每类 30 格 · 共 180 格`。
截图 `render/储物袋_30格材料页.png`：材料页 5 行 × 6 列 = 30 格。

## 2026-11-27（二十七）钱袋/钱串移出装备槽，竹编筐升格为背包装备

用户发现「行囊装备」里混着竹编筐、布钱袋、铜钱串："它们不是装备"。

### 根因
`inventory_ui.gd::_wearable_in_bag()` 的判据只有一条 —— **物品有没有槽位映射**
（`equipment.slot_of(id)` 非空）。而 `equipment.gd` 的 `ITEM_SLOT` 里躺着 2026-11-25 登记的
`coin_pouch / coin_string → waist`、`bamboo_basket → bag`，于是这三件都进了"可穿"清单。
它们的实际数值：
- `coin_pouch`：只有 `money_min/money_max`（点开得 20~30 文）
- `coin_string`：只有 `money`（点开得 10 文）
- `bamboo_basket`：**item_stats 里根本没有这一条**，穿上等于白占一个背包槽

### 改动（用户定：竹编筐留作背包装备）
- `equipment.gd`：从 `ITEM_SLOT` 删掉 `coin_pouch` / `coin_string` 两行 →
  行囊装备里消失、也穿不上；点开照样得铜钱（效果走 item_stats，和槽位无关）。
- `item_stats.gd`：新增 `"bamboo_basket": {"bag": 6}`。
- `item_meta.gd`：`bamboo_basket` 从「其他→杂物」挪到「装备→佩饰」——
  能穿的东西不该躺在杂物页；`CATEGORY_OF` 与 `SUB_OF` 两处都改。
- `inventory_ui.gd`：`EQUIP_SLOTS_LEFT` 的腰间配饰候选清空（现在没有真腰饰）；
  `EQUIP_SLOTS_RIGHT` 的背包候选补上 `pouch_space`（之前漏了，三个容器现在都列全）。
- 品质当时标良品·中、数值取凡品档 +6，属"标上等、给中档数"的刻意例外（和青布软甲同例）。
  **2026-11-27 晚些时候用户把它改成凡品**（见 §二十九），这一条已作废，
  现在只有青布软甲还留着这个例外。
- 老档无需迁移：用户存档的 `equipment` 里本来就没有 waist 件；
  万一有，`equipment.from_dict()` 会把"已不可穿"的物品退回背包（这条早就有了）。

### 自检
`--shop-test` 新增一段 5c：
- `coin_pouch` / `coin_string` 的 `slot_of()` 必须为空；
- `bamboo_basket` 的 `bag == 6`、分类为 `equip/accessory`；
- 把三件都塞进背包后 `_wearable_in_bag()` 不得含钱袋钱串、必须含竹编筐。

九套（test/shop/save/codex/derived/martial/quest/day/pick）全 `fails=0`。
截图 `render/行囊装备_去掉钱袋钱串.png`（只剩真装备）、
`render/竹编筐_背包装备.png`（详情卡 `[良品·中]`、装备·佩饰、每类 +6 格）。

## 2026-11-27（二十八）行囊装备格加悬停介绍

用户在武学页悬停弹窗之后要同一套东西：「行囊装备的装备也加上介绍，鼠标悬停时出现」。

### 做法：不新建弹窗，复用武学那一块
`inventory_ui.gd` 里原本给武学格用的自绘 `Panel`（深底 / 金边 / 米色字，`_build_custom_tip`）
直接改成两处共用，节点名 `MartialTip` → **`HoverTip`**：
- 新增 `_on_item_hover(id)`：只是 `_tip_token += 1` 再 `_show_tip_later(_item_tip_text(id), token)`，
  和武学格同一套 0.28 秒延迟 + 快速划过不闪的逻辑。
- 新增 `_hide_tip()`：收弹窗 + token 自增（让还在等延迟的那次显示作废）。
  `_on_martial_hover_exit()`、`_refresh_equip()` 开头、`ask_wear()`、`set_open()`
  全部改调它 —— 以前 `set_open` 里是手抄的三行，现在只有一份。
- 新增 `_slot_label(slot_id)`：槽位 id → 中文名（`inner` → 内甲），
  映射只认 `EQUIP_SLOTS_LEFT/RIGHT` 的 `label`，不另抄一份。

### 文案口径（`_item_tip_text(id)` 是唯一出处）
```
青石软甲 · 良品·上
装备 · 衣甲　→ 内甲
气血上限 +45　真气上限 +16

靛青细布纳的软甲，贴身穿不压人。针脚密，护得住肋下。
```
- 名字 + 品质：`ItemDB.display_name` + `QualityDB.full_label`（凡品也写"凡品"）。
- 分类行：大分类 · 小分类，口径与物品页详情卡一致；能穿的再补「→ 槽位名」——
  行囊装备那栏最想知道的正是"穿上会占哪一格"。
- 主要属性一行：`ITEM_STATS.display_rows()`（秘籍改走 `martial.detail_rows()`），
  label 与 value 用一个全角空格连起来；与详情卡**同源**，不另写数值文案。
- 空行后接 `ItemDB.description()`，和物品页右侧详情是同一份 desc。
- 顺手改了一处显示标签：`item_stats.gd` 的 `TEXT_FIELDS` 里 `bag` 的 label
  「背包每类扩容」→「背包扩容」。原来在两列表格里读着没问题，拼成一行就成了
  "背包每类扩容 每类 +12 格"，重复。存档/测试只认 value（`每类 +12 格`），不受影响。

### 触发与收掉时机（都容易踩）
- 格子仍**不挂** `tooltip_text`：引擎那个半透明黑气泡和画风不搭。
  改挂 `mouse_entered → _on_item_hover(id)` / `mouse_exited → _hide_tip`
  （`shop-test` 断言每格两个信号都接着，且 `tooltip_text` 必须为空）。
- `_refresh_equip()` 一进来先 `_hide_tip()`：格子整批重建时旧节点不会发 `mouse_exited`，
  不收的话穿脱/整理一次就留一张卡浮在屏上。
- `ask_wear()` 先收卡再弹确认层，两层叠一起像卡死。
- 弹窗 `mouse_filter` 仍是 `IGNORE`，绝不吞鼠标，否则遮住的格子点不动。

### 自检与验证
- `--shop-test` 新增：
  - 每格 `mouse_entered/mouse_exited` 有连接；
  - 青布软甲文案含 `青布软甲 / 良品·上 / 装备 · 衣甲 / → 内甲 / 气血上限 +45 / 靛青`；
  - 储物袋文案含 `劣质储物袋 / 良品·中 / → 背包 / 每类 +12 格`；
  - `HoverTip` 默认不可见、`mouse_filter == IGNORE`。
- 真鼠标验证：临时加 `--hover-probe`（把鼠标 `Input.warp_mouse` 到第一格，0.8 秒后打印弹窗状态）
  → `弹窗可见=true 首行=草鞋 · 凡品`，确认走的是真 hover 不是只有信号连接。验证完已删掉该开关。
- 九套自检全 `fails=0`。截图：`render/行囊装备_悬停介绍.png`（青布软甲）、
  `render/行囊装备_悬停介绍_储物袋.png`（最长文案，验证换行不被边框切）。
- 调试开关：`--item-tip`（打印三件文案）、`--item-tip-shot=<id>`（不传默认青布软甲）。

### 追加：装备栏的已穿槽位也换成这张卡（用户 15:40 点头）
原来已穿的槽只弹引擎小气泡写「外甲 · 粗布上衣」。现在：
- `_build_equip_column` 里给每个槽挂 `mouse_entered → _on_equip_slot_hover(slot_id)` /
  `mouse_exited → _hide_tip`；处理函数**当场读** `equipment.item_at(slot)` 再弹 `_item_tip_text`，
  因为槽里的东西会换，不能把 id 绑死在信号上。
- `_refresh_equip` 里**已穿**的槽把 `tooltip_text` 清空（两个气泡一起弹会一个压一个）；
  **空槽**保留引擎气泡写槽位名（那里没别的东西可介绍，也是 11/25 用户要的"悬停问出这格是什么"）。
- `_on_char_tab` 切子视图时先 `_hide_tip()`：切走时鼠标不会发 `mouse_exited`，不收就留在屏上。
- 槽位名不再丢：物品卡的分类行本来就带「→ 内甲」。
- `shop-test` 加断言：已穿槽 `tooltip_text` 必须为空、两个鼠标信号都接着。
- 真鼠标验证（临时 `--hover-slot-shot`，`Input.warp_mouse` 到内甲槽）：
  `弹窗可见=true 首行=青布软甲 · 良品·上 引擎气泡=`（空），验证完已删。
  截图 `render/装备栏_悬停介绍.png`（鼠标停在内甲槽，卡片在光标右侧）。

### 未做 / 待定
物品页格子没加这张卡 —— 那一页右侧本来就有常驻详情卡，悬停再弹一张是重复信息。

## 2026-11-27（二十九）竹编筐品质改凡品

用户一句话："竹编筐品质改为凡品"。改完刚好把 §二十七 留下的那个例外解掉了 ——
它的 `bag +6` 本来就是《装备数值表》§6 的**凡品档**，之前标良品·中才需要
"标上等、给中档数"的说明。

### 改动
- `quality_db.gd`：从良品·中那组删掉 `"bamboo_basket": "green:中"`。
  这张表**不写就是凡品**（`_raw` 兜底 `white:中`，凡品不分上中下，`full_label` 显示"凡品"），
  所以在"其余未列出的器物 = 凡品"那段注释里补一行说明，防止日后有人按"漏登记"又加回去。
- 注释同步：`item_stats.gd`（去掉"标上等、给中档数"的说法，写明 +6 就是凡品档）、
  `equipment.gd`（背包槽那段的说明）。
- 数值、分类、槽位映射一律没动：仍是 `bag +6`、装备·佩饰、和背篓/储物袋同槽三选一。

### 自检
- `--shop-test` 16b 的 `want_tier` 加 `"bamboo_basket": "white"`；
  另加一条 `QualityDB.full_label("bamboo_basket") == "凡品"`（防止再被登记回良品）。
- 九套自检全 `fails=0`。
- 截图 `render/竹编筐_凡品_详情.png`（详情卡 `[凡品]`、背包扩容 每类 +6 格）、
  `render/竹编筐_凡品_悬停卡.png`（行囊装备格悬停卡 `竹编筐 · 凡品`）。

### 目前唯一的"标上等、给中档数"
只剩青布软甲（良品·上，数值取良品·中 45/16）。以后要再出现这类例外，
必须在 `quality_db.gd` 与 `item_stats.gd` 两处都写清楚原因。

## 2026-11-28（三十）四门武学技能图标（圆形槽专用）

武学页那四个"自绘空圈"填上了真图。**这是新增的一套图标，不是替换秘籍书封面**：
行囊/详情卡/商店露的仍是 `assets/icons/` 里的四本书，武学页露的是"招式"。

### 提示词与出图
- 提示词落在 `docs/prompts_skills_circle.md`。口径（用户 11/28 定）：**器物/符号化**而不是人形招式；
  **一张 2×2 图集**出四格（额度省、风格统一）。
- 四个意象：养元诀=陶香炉+一缕回旋青烟、青石拳=缠麻布拳、踏草步=草鞋底+两片压弯的草叶、
  碎石剑法=剑斜插裂石。
- 用户出图 `D:/像素小游戏/DIYsucai/wugong1.png`（160×166，**已带二值 alpha**，四格不贴边）。

### 切图：`tools/split_skills_2x2.js`
- 2×2 分格 → bbox → 最长边缩到 28 → 居中进 32×32。
- **缩小走 box 面积平均 + 量化到本源色彩板 + alpha 二值（阈值 140）**，不是最近邻：
  源图是 1px 细节（不是 2px 像素块），最近邻会把剑刃、草编纹路切成碎点、左右不对称。
  `split_user_icons.js`（4×4 版）仍只适合"已经是像素块"的图。
- 结果：`manual` 40×61→18×28、`external_manual` 42×55→21×28、
  `internal_manual` 41×62→19×28、`yellow_scroll` 47×62→21×28。

### 落位
- `assets/icons_skill/<武学 id>.png`（32×32）。**新目录**，`assets/icons/` 一张都没动。
- 圆形安全区实测（相对 r=15）：前三张 **0 px 越界**，`yellow_scroll` 4 px（1.5%，剑柄尖角）。

### 代码
- `circle_icon.gd`：原来"有 texture 就只画纹理、不画圆"，改成
  **暗底 + 外环恒画、图标 1:1 居中贴**——否则图标直接贴在木纹面板上，深土色配深木底发脏。
  画序：暗底 → 内环虚线（**只在 `texture == null` 时画**）→ 图标 → 外环。
  内环虚线必须跳过：实测它正好横穿拳头底部和草鞋下缘，像一道脏线。
  外环最后画，压住图标的近黑描边，圆边才干净。`_ready` 里设 `TEXTURE_FILTER_NEAREST`。
- `inventory_ui.gd`：新增 `_skill_icon(id)`（`ResourceLoader.exists` 判空、缺图返回 null
  → 退回空圈，不会报错）；武功格图标 34→**36**（34 的环半径只有 15，香炉青烟会贴环）；
  遗忘的武学**保留图标但 `modulate` alpha 0.35**，比换成空圈更能认出"就是这门、暂时废了"。
- `main.gd`：新增 `--martial-icons`（开武学页 + 把四门按 kind 装进 skill1/skill2/common1/common2，
  四个图标一次看全，不写档）。`--martial-demo` 没动。

### 自检与截图
- 九套自检全 `fails=0`（图标不参与数值，纯 UI 改动）。
- 截图 `render/武学技能图标_四门.png`：四格 + 四个圆槽图标同时就位。

### 留着没做的
- 四张图**带近黑描边**（提示词要求过"不要黑边"，AI 没听）。没有去描边：
  它们只在深色圆底（`#14130f`）上出现，描边正好融进底色变成剪影。
  以后若要用到浅底（商店/图鉴），必须先去描边或重出。
- `yellow_scroll` 的剑刃缩到 32px 后只剩约 2px 宽，偏细——源图本身就是细刃，不是切图问题。
- 绝招槽（ultimate）仍空：目前没有 ultimate 类武学，槽里没有图标可用。

### 追加（同日）武功格改固定大小方框 + 品质色边框

用户反馈：升级时方框会变。根因不是"升级"本身，而是**格子从来没定过宽**——
`PanelContainer` 宽度跟着内容跑，`遗忘` 后名字变成"未习得 · 碎石剑法"、字数一多就把方框撑宽，
连带另一列跟着挪。实测（`MartialGrid` 208 宽 / 两列）每格只有 102px，
而内容最少要"图标 36 + 名字 48 + 按钮 34"，**本来就装不下**，所以它一直在溢出。

- 方框：`custom_minimum_size = (0, 54)` 固定高 + `SIZE_EXPAND_FILL` 两列等宽 +
  `clip_contents` 裁溢出；名字/重数两个 Label 加 `clip_text`，文字再长也不撑框。
- 边框：`_martial_cell_box(border)` = 底 `#26221a` + 1px 品质色描边 + 圆角 3 +
  内边距 3（StyleBoxFlat 默认按描边宽算，不加内边距图标会贴着框线）。
  边框色走 `_quality_border(id, SLOT_BORDER)`，和行囊装备格/商店卡片同一处判断。
  **遗忘后描边退回槽位灰**，重学再回到品质色。
- 腾宽度：右侧圆槽栏 `232 → 176`（三只 48 圆槽 + 间距只要 164），左侧 224 → 280，
  每格 102 → **130**。按钮 34 → 30 宽。图标仍 36。
- 遗忘态文案压缩：名字只留武学名 + 重数行写"未习得"，
  "点格子重学"的说明挪进悬停卡（`_on_martial_hover` 对未习得的格子也弹卡了）。
  原来那句"未习得 · 碎石剑法 / 点格重学（需背包有秘籍）"在 130px 里必被裁。
- 九套自检全 `fails=0`。截图 `render/武学格_固定方框.png`、`render/武学格_遗忘态.png`。

**注意**：四门武学现在都是丙档（上/中/下），丙档色是 `c9c2b0`，所以四个方框描边看着同色。
以后加了乙/甲档武学，描边会自动分色——不用再改代码。

### 追加（同日）武功格方框改用页面木框色

用户给了参考图（武学页木框截图），要求**方框颜色适配页面风格**，并明确
「图标圈环不用换，仍按武学品质色」——即品质色只留在圆环一处，方框不再承载品质信息。

- 新常量：`M_CELL_BG = 211d19`（框内底）、`M_CELL_BORDER = 5f533a`（暖褐描边）、
  `M_CELL_BORDER_OFF = 443a2b`（遗忘态压暗一档）。
  三个值都是从参考图采样得出（描边实测 `rgb(95,83,58)`）。
- `_martial_cell_box(border := M_CELL_BORDER)`：参数改成带默认值，
  建格 / 重学都直接 `_martial_cell_box()`，只有遗忘态传 `M_CELL_BORDER_OFF`。
  三处调用不再走 `_quality_border()`，方框彻底与品质解耦。
- `_quality_border()` 本身没删，行囊装备格、商店卡片仍在用。
- 圆环不动：`cell_icon.ring_color = martial.quality_color(id)` 原样保留。
- 九套自检全 `fails=0`。截图 `render/武学格_木框色.png`、`render/武学格_木框色_遗忘态.png`
  （旧的 `武学格_固定方框.png` / `武学格_遗忘态.png` 已删）。

**参考图里还有一处没做**：方框四角的小角标（四角各一个短"回"形标记）。
用户这次只提了颜色，没做角标——要加的话是给 `_martial_cell_box` 换成自绘
（`StyleBoxFlat` 画不出角标），成本比换色高，等确认。

### 追加（同日）武功格压到 44 高，＋ 挪到遗忘左边，并修掉"升级后框变大"

**用户反馈**：升级后等级文字一变，方框大小就跟着变；另外要求把 ＋ 放到遗忘左边、让格子不要那么高。

**"升级后框变大"的真凶不是文字**：`_mini_button()` 从前只给 normal / hover 两套
StyleBox，**没给 disabled**。青石拳升到第九重后 `＋` 变 `up.disabled = true`，
这时按钮回落到 Godot 默认 Button 主题——默认框的内边距比我们自绘的大，
按钮长高一截，把整格顶高。视觉上就是"等级字一变灰，框就变大"。
（顺带把 `pressed` 也自家画了，以前点下去也是默认样式在闪。）

- `_mini_button(text, size, box_size := Vector2(30,16))`：
  normal / hover / pressed / disabled **四套 stylebox 全部自绘、`set_content_margin_all(1)` 统一**，
  补 `font_hover_color / font_pressed_color / font_disabled_color`，`size_flags_vertical = SHRINK_CENTER`。
  实测满级态 `＋` = 18×16、`遗忘` = 28×15，与升级前逐像素一致。
- 布局：原来的「图标 | 名字＋等级 | 内/外＋＋＋遗忘（竖排）」改成
  「图标 | 名字＋内/外角标 / 重数＋＋＋遗忘（横排）」。
  第二行是 `等级(EXPAND) + ＋(18) + 遗忘(28)`，间距 2 —— 宽度刚好塞进 130 格，
  名字和等级都不用裁字。`M_CELL_H` **54 → 44**（= 图标 36 + 上下内边距 3×2 + 边框 1×2）。
- `card` 内部：`name_row`（HBox：名字 EXPAND + 内/外 9px 右贴）、
  `act_row`（HBox：重数 EXPAND + 两个按钮），`info` / `icon` 均 `SHRINK_CENTER` 竖直居中。
- 实测四格升级前/满级后均为 **130×44，min 96×44**，不再有任何尺寸抖动。
- 遗忘态仍 `M_CELL_BORDER_OFF` 描边 + 图标 35% 不透明度，格子高度不变；遗忘时两个按钮隐藏。

截图 `render/武学格_紧排.png`、`render/武学格_紧排_遗忘态.png`（旧的 `武学格_木框色*.png` 已删）。

### 追加（同日）左栏铺 10 个武学位，空位画空槽

用户要求"给空格位补几个空槽，像参考图那样"。参考图测下来是 **2 列 × 5 行 = 10 位**：
已学的占位，其余是同样的方框 + 一个空圆（**不写字、不画＋**），框线比已学格更暗。

- `MARTIAL_SLOTS := 10`、`M_CELL_BORDER_EMPTY := 3b3224`（比遗忘态 `443a2b` 再暗一档）。
- `_build_empty_martial_cell()`：`PanelContainer` 同 M_CELL_H 44、同 `_martial_cell_box()`
  但传空位描边；里面只有一个 `circle_icon`（texture=null、`plus_color` 全透明、`ring_color = 3f392e`）。
  `mouse_filter = IGNORE` —— 空位没有交互，不抢悬停。
- 建格循环后补 `maxi(0, MARTIAL_SLOTS - STARTER_LEARNED.size())` 个空槽，当前 4 门 → 6 个空槽，
  正好铺满 5 行到"已领悟绝招"分隔线，不留大片空白。
- 空圆沿用 `circle_icon` 空槽画法（外环 + 0.78 半径的暗内环，即双圈"凹槽"感）；
  参考图是单圈，但双圈和本页"出战技能/公共"那几个空圆的画法一致，没单独改。
- 九套自检全 `fails=0`。截图 `render/武学格_空槽.png`。

**已知局限**：格子仍按 `martial.STARTER_LEARNED` 建（4 门）。以后若学到第 5 门武学，
得把建格列表改成"已学 + 未学"再重建，否则新武学不会出现在格子里。目前没有第 5 门，未处理。

## 2026-11-28（三十一）武学改成"读秘籍习得"，遗忘即消失，被动接进属性

用户要求：①遗忘的武学在武学页**消失**、连属性加成一起掉；②物品页给秘籍加「学习武功」按钮，
学会了才出现在武学页并带来属性。三处口径由用户当场定（都选了推荐项）：
**开局不预置武学**、**学习不消耗秘籍**、**加成按现有数据表**（只有两门被动有数值）。

### 1. 开局不再送武学
- `martial.gd` 的 `STARTER_LEARNED` **置空**（常量留着，改一行就能恢复赠送）。
  四本秘籍本来就在背包/铺子里，现在要自己去物品页读。
- 旧存档不受影响：`from_dict` 按存档里的 `learned` 还原。
- **顺手修了一个会吃掉存档进度的 bug**：`from_dict` 恢复重数时遍历的是 `STARTER_LEARNED`，
  置空后所有武学层数都会退回一重。改成遍历 `learned`。
  （这个 bug 是新旧口径切换时最容易漏的一处，`--save-test` 没覆盖到，靠读代码发现。）

### 2. 武学被动接进二级属性（`derived_stats.gd`）
- 新增 `setup_martial(m)` + `martial_bonus(id)`：
  `MARTIAL_FIELD = {passive_mp → mp, passive_move → move}`，
  **只累加 `martial.learned` 里的武学** —— 遗忘把 id 移出 learned，加成自动归零，
  不需要任何"撤销加成"的额外代码。
- `value(id) = base_value + equip_bonus + martial_bonus`。
  不注入 martial 时按"一门没学"算，所以 `--derived-test` 的 REFERENCE 比对不受影响。
- 实测：学养元诀 真气上限 70 → 90；遗忘 → 回 70。
- 主动武学（青石拳/碎石剑法）在数据表里没有 passive 字段，学了不加属性 —— 这是文档口径，
  它们的价值在战斗倍率（战斗还没做）。

### 3. 物品页「学习武功」（`inventory_ui.gd`）
- 详情卡底部新增 `_d_learn`（`LearnMartial`），只对秘籍显形：
  未学 → "学习武功"可点；已学 → "已习得"禁用；非秘籍 → 整颗藏掉。
  四种状态 stylebox 全自绘、尺寸一致（沿用 `_mini_button` 那次的教训：不给 disabled 就会回落默认主题）。
- `_on_learn_pressed()` 学的是**当前选中的那本书**，不绑死 id。
- 统一入口 `_learn_martial(id)`：校验 `MARTIALS` 里有、`learned` 里没有、背包有书，
  然后 `martial.relearn(id)`；**不扣书**（书留在包里，遗忘后可以再学）。
- 反馈走新的 `_hint()`：在武学页写 `_m_hint`，其它页写底部 `_status`
  （学习按钮在物品页点，反馈必须出现在物品页）。

### 4. 遗忘 = 格子消失（`_sync_martial_grid`）
- 武学页格子从"固定按 STARTER_LEARNED 建"改成**按 `martial.learned` 动态建**：
  `_sync_martial_grid()` 比较 `_m_grid_ids` 与 learned 决定是否重建，重建时先 `remove_child` 再
  `queue_free`（只 queue_free 会本帧残留一套、布局抖一下）。
- 格数不足 `MARTIAL_SLOTS = 10` 时补空槽，所以学会一门 = 多一格、遗忘 = 少一格，
  10 个位始终铺满。
- 删除的东西：`_refresh_martial` 里的"未习得残格"分支、`_on_martial_cell_input` 的"点格重学"、
  `_maybe_relearn()`、悬停卡的"未习得"文案、死常量 `M_CELL_BORDER_OFF`。
- `_m_grid` 存引用而不是 `find_child`：构建阶段页面还没入树，find_child 找不到（会一个格子都不建）。

### 5. 自检与调试开关的连带修改
- `--martial-test` 第 1 步：原来断言"开局已习得四门"，改成"开局为空 + 四门都学得进"。
- `--save-test`：装配前先 `martial.relearn("external_manual")`，否则 equip 被"未习得"挡掉。
- `--shop-test`："详情卡里不许有按钮"改成只数**可见**按钮（学习按钮默认隐藏）。
- 新演示参数：`--learn-demo`（物品页选中秘籍看按钮）、`--learn-flow`（学完跳武学页）、
  `--forget-flow`（学完立即遗忘）。新档背包没有养元诀（铺子卖），这几个参数会先 `add` 一本。
- 九套自检全 `fails=0`，真档 `save.json` 仍未读写（11/27 16:13）。
- 截图：`render/学习武学_物品页.png`、`render/学习武学_武学页.png`、
  `render/学习武学_遗忘后.png`、`render/武学页_四门全学.png`。

**已知局限（下一步若要扩武学再看）**：`MARTIAL_SLOTS` 固定 10 位、左栏不是滚动区，
学到第 11 门时格子会超出左栏被裁。现在全库只有 4 门武学，暂时碰不到；
真要扩，把 10 改成按行数自动算，或给 `lcol` 套 ScrollContainer。

## 2026-11-28（三十二）主角加待机动作（NPC 不动）

用户要求"把待机动作加入我的主角动作里，NPC 先不动"。

### 先辨行动画
免费包那张 384×832 表有 13 行，包自带说明**只写了尺寸、没写行名**。逐行量了帧间差异 +
不透明像素质心：行 7/8/9 质心随步幅漂移（x 31.2~32.0 来回）→ 行走；
行 10/11/12 质心恒定（x 31.5/31.9/31.6 全程不动）、只有呼吸起伏 → **原地待机**。
所以接的是 10/11/12，不是把行走行重播一遍。

### 改动（只在 `main.gd`）
- 新常量 `PLAYER_IDLE_ROWS = {down:10, left:11, up:12}`、`IDLE_FRAME_TIME = 0.16`（6 帧≈1 秒，比行走慢）。
- `_slice_player_frames()` 同时切出行走与待机两套 AtlasTexture，仍是同一张贴图、只换 region。
- `_set_player_frame(idx, idle := false)` 加一个 `idle` 开关选帧池；所有老调用不传参，行为不变。
- `_process()`：走动时仍按 `mt` 播 6 帧行走；**站定后** `idle_t += delta`，
  按 `int(idle_t / 0.16) % 6` 播同朝向待机帧；起步时 `idle_t = 0`、走完一步先回待机第 0 帧。
  `flip_h` 沿用 `player_flip`，侧面向右仍镜像。
- `_build_player()` 开局改显待机第 0 帧（原来是行走第 0 帧）。
- **`scripts/npc.gd` 一行没动**：NPC 继续只取行走行第 0 帧站桩（它本来就没动画，播待机会变呼吸）。

### 自检与截图
- 九套自检全 `fails=0`，真档 `save.json` 未读写。
- 验证方式：临时加 `--idle-lock=N` 锁帧截了 f0/f3 两张，主角区域逐像素差异 15588px，
  放大后确认 f0 双臂下垂、f3 单臂抬起——确实在轮换。验证完开关已删除，代码里无残留。
- 截图 `render/主角待机.png`（游戏内实际站姿）、`render/主角待机_帧对比.png`（f0/f3 放大并排）。

**背景**：截图时残留一个 10:50 启动的图形版 Godot 编辑器进程（用户自己开的），全程未触碰。

## 2026-12-01 消耗品「使用」按钮

用户："给消耗品加上使用的按钮"。动手前问清了口径（药品没有当前气血）。

### 口径（用户拍板）
- 有真效果的（体力 / 心情 / 铜钱）→ 当场结算并扣 1 件。
- 要**气血 / 真气 / 解状态**的（金疮药、回气丹、药酒）→ 战斗系统没接、玩家身上没这些消耗，
  **只给提示、不扣件**（用户选"先用提示型按钮"，不新增隐藏的当前气血/真气）。
- 一点效果都没有的（药方）→ 同样只提示、不扣件。
- 满值也不浪费：体力已满再啃干粮 → 提示"眼下用不上"，不扣件。

### 实现
- 数值全读 `item_stats.gd` 的 `STATS`（stamina / mood / money / money_min+max），**没有另写一份**。
- `main.gd` 新增 `_on_use_item(id) -> {ok, msg}`：结算 + `inventory.remove(id,1)` + `_on_state_changed()` + `_save_game()`；
  `_build_inventory` 里注入 `inv_ui._use_callback`。
- `inventory_ui.gd`：详情卡底部新增 `_d_use`（`name="UseItem"`），只对 `consum` 显形；
  与「学习武功」共用新抽出的 `_detail_action_button(text, cb)`（样式/尺寸一处维护）。
  `_on_use_pressed()` 点完先 `_refresh()` 再 `_hint(msg)`（先刷会重写底部状态条，顺序不能反）。
- 调试：`--use-demo`（塞干粮/金疮药/钱袋并选中干粮，截图用）。
- 自检：新增第 15 套 `--use-test`（真效果/满值/双效果/钱袋区间/提示型不扣件/非消耗品拒绝/按钮显隐）。

### 验证
15 套自检全 `fails=0`。截图 `render/物品页_使用按钮.png`（干粮：回复体力+40，底部「使用」）。

## 2026-12-01 伐木小游戏（树 + 斧 + 抖动 + 5 格收获）

用户给了参考图（左树右斧、体力条、下方 5 个收获格），问"斧头砍树、树晃动的动态效果能不能做"。
动手前问清四件事，用户全选推荐项：**全自动循环** / **每砍一刀扣体力** / **树留着能反复砍** / **新建「木材」**。

### 玩法
- 靠近圆冠树按 F 打开；**进界面不扣体力**，界面里按 F（或空格）开始/停止，其余全自动。
- 每 0.85 秒一刀：斧头挥一下、砍中时树抖、扣 `STAMINA_PER_CHOP=5` 体力、掉 1 份木材进格子。
- 5 刀砍满 → 树放倒（整棵绕树根旋转）→ 停 1.4 秒展示收获 → 木材入包 + 存档 → 树复位可再砍。
- 一棵树 5 刀共 25 体力、5 份木材；体力不够自动停手并提示（打坐 M / 歇息 R）。
- 中途 Esc 关界面也会把已砍到的木材结算进行囊（不让玩家白砍）。

### 实现
- `scripts/chop_ui.gd` 重写：面板 520×316，左 `ChopView`（纯 `_draw` 画的树 + 斧），
  右"砍伐进度条 / 体力条"，下面 5 个 34×34 收获格，底部一行 Esc 说明。
  内部类 `ChopView`：`chop_t` 单刀进度驱动斧头角度（200°举 → 235°最高 → 160°劈到树干），
  `shake` 衰减正弦 × 每层不同权重做树抖（树干 0.35 / 冠 0.55 / 0.8 / 1.0），
  `fall` 整棵绕树根旋转（`draw_set_transform`）做放倒。
- `main.gd`：`_try_chop()` 不再预扣 20（`CHOP_COST` 常量删除，改 `STAMINA_PER_CHOP=5`）；
  新增 `_chop_stamina()` / `_on_chop_hit()` / `_on_chop_collect()`，注入 `chop_ui` 的
  `stamina_provider` / `chop_hit_callback` / `chop_collect_callback`（界面不持有真值）。
  伐木界面开着时 F/空格 → `toggle_run()`，Esc → close。
- 新物品 `wood`「木材」：`item_db` 字符画（两根叠放木条）、`item_meta` 材料·木材、可卖 3 文；
  只能从伐木界面得到，所以 shop-test 的"获取途径"表里显式登记。
- 调试：`--chop`（开界面）、`--chop-run`（开砍）、`--chop-pose=0.78`（定格斧头）、
  `--chop-loot=3`（预置收获）、`--chop-shake=1.0`（定格树抖）。

### 验证
15 套自检全 `fails=0`；`chop-test` 新增：进界面不扣体力、按刀扣 5、5 刀攒 5 份、关界面入包、
树不离场、体力不足不开界面、砍到一半停手、树抖会衰减、开跑 1.2 秒真的砍出一刀。
演出用 Godot 电影模式录帧合成 GIF：`render/伐木_动画.gif`（90 帧 / 4.5 秒）。
截图：`render/伐木_举斧.png`、`render/伐木_劈下.png`、`render/伐木_砍中抖动.png`。

---

## 主角等级与自动成长（2026-12-01 深夜）

### 口径
- 依据《战斗数值与机制设计.md》§10：等级自动成长，每级 **+30 气血 / +6 真气 / +5 攻击 / +3 防御**，
  另发 **1 点**自由加点。
- 其余二级属性（命中/会心/闪避/招架/连击/反击/免伤/状态抗性/会心抗性/集气/移动）**不吃等级固定加值**，
  仍只随六维加点成长 —— 文档明确要求，用来保留 build 差异。
- 文档没写的两处，本项目暂定并收在常量里：**等级上限 30**、**升级经验 `100 + 50 × (L−1)`**。
- 经验来源尚未接（打怪/任务奖励都还没往里加），`add_exp()` 已就绪；
  调试参数 `--exp=N` 可先手动验证升级链。

### 实现
- 新增 `scripts/level.gd`：`level` / `exp` / `need_exp()` / `add_exp()` / `bonus(id)` / 存档往返。
  自动成长不存数，只按当前等级现算，由 `derived_stats.level_bonus()` 并入二级属性总和。
- `derived_stats.value()` = 六维公式 + **等级成长** + 装备 + 武学被动 + 武道节点。
- `main.gd`：`level` 由 main 持有并注入 `inv_ui`；`leveled_up` → `_on_level_up()` 发 1 点加点、
  弹提示、静默存档；存档新增 `level` 字段，老档缺字段回落 L1/0 经验。
- 角色页六维卡："加点只作记录"那行换成 `Lv.X · 经验 A / B`（满级显示"已满级"）；
  二级属性副标题改为"六维派生 + 等级成长 + 装备 / 武学 / 武道加成"。

### 验证
19 套自检全 `fails=0`，新增 `--level-test`：开局零加成 / 99 经验不升 / L2 四项数值 /
非成长项不变 / 连升两级 / 满级收口 / 存档往返（含老档缺字段与脏档）/ 升级真发加点 /
同级平衡落点。实测同级气血比 **杂兵 68% · 精英 100% · 头目 127%**。
头目达不到 §11 的 ≈150%（§1 六维 ×1.5 经 §3 公式只有 ~1.27 倍），未擅自改，待定。
截图：`render/角色页_等级.png`、`render/角色页_二级属性_等级4.png`。

---

## 敌人数据编排：职能 / 经验 / 掉落 / 遭遇 / 三种定级 / 角色型（2026-12-01 深夜）

### 口径
- **role 与 tier 分开**：tier（杂兵/精英/头目/妖/角色）表示强度档，role 表示战斗职能
  （前排 / 肉盾 / 游斗 / 控制 / 远程 / 首领）。遭遇编排按 role 配平，按 tier 定难度。
- **三种定级方式**（同一只怪在不同场景用不同函数取）：
  - `make(id)`：用 DEFS 写死的等级，适合剧情岗与固定关。
  - `make_for(id, 玩家等级)`：只有 `scaling=player` 的野怪跟随主角等级（现实场景）；
	**按 5 级一档分段跟随**，取档首（1~5→1、6~10→6、11~15→11…），档内不变、跨档才跳。
	档位规则由 `FOLLOW_STEP` + `follow_level()` 唯一定义，`encounter()` 的跟随型遭遇也走它。
  - `make_in_dungeon(id, 秘境等级)`：秘境里一切怪按秘境等级走，玩家多少级进来都一样。
- **角色型单位走六维公式链**，不套杂兵模板：六维公式 + 等级成长 + 装备加成，
  再乘一个只作用于 hp/atk/def 的剧情倍率。理由：数值连续（当队友/当敌人同一面板）、
  成长同步、玩家可预测。走"妖/异类"独立成长的必须在设定上明确，不混用。
- **经验** `20 + 10×(L−1)`，精英 ×3、头目 ×10；与升级曲线配平（5 只 L1 杂兵 = 升 2 级）。

### 实现
- `scripts/enemy_db.gd` 扩展：ROLE / SCALE 常量、`exp_of()`、`make_for()`、`make_in_dungeon()`、
  `FOLLOW_STEP` / `follow_level()`（分段跟随）、
  `ENCOUNTERS` + `encounter()`、`reward_of()`、`roll_loot()`、`actor_unit()`；
  DEFS 每项补 role / scaling / loot，野狗补 `mods` 做游斗差异化。
- 4 场遭遇：官道劫道（跟随）/ 采石场工地（L3）/ 码头清场（L4）/ 山寨前哨（L2 三波）。

### 验证
20 套自检全 `fails=0`。新增 `--encounter-test`（职能/经验/掉落 id/波次/三种定级/角色型同源/
剧情倍率/掷骰可重放），新增 `--encounter-demo` 打印编排与角色型对照。

---

## 收编外部棚屋素材：民居 B 型「棚屋」（2026-12-01 深夜）

### 来源与验收
- 用户提供 `D:/像素小游戏/DIYsucai/house1-export.png`（260×226 等距房屋），选定「直接收编」。
- 收编前实测四项：视角斜率 0.487 / −0.522（标准 2:1）；80 色、alpha 仅 0/255、零半透明
  （真硬边像素，比原有 `cottage2` 更"像素"）；门洞实心；裁边后缩到 128×111（= 2×2 格菱形宽）。

### 调色口径
- 逐项对比 `cottage2` 的分位后确认：**饱和度、色相、暗部亮度三项本就一致**，
  唯一超标的是高位亮度（p90 0.64 vs 0.52）。
- 因此只压 `L > 0.32` 那段（K=0.72），暗部与饱和度不动，调后 p90=0.55。
- **不要用"整体乘系数"**：`S×0.70 / L×0.90` 会让画面发灰、丢草顶暖度（早先那版已废弃）。

### 落地（2026-12-02 尺寸改版，用户两次要求放大后定为 4×3 占地）
- 贴图两张：`assets/shed_long.png`（128×111，原始等比基准）、`assets/shed_long_tall.png`
  （128×123，**加高墙身**版，游戏实际用这张）。都是 69 色、纯二值 alpha。
- 缩放 `msx=msy=**1.75**` → 显示 224×215.25，横向正好等于 (4+3)×32，与 footprint 菱形宽严丝合缝。
- ⚠️ **等距房子加高只能改素材，不能把 msy 调大**：地基菱形是 2:1，纵向放大 k 倍就把底边斜率
  从 0.5 变成 0.5k；4 格长的边会累积 7px 偏差，底边离开网格线（2026-12-02 用户报的 bug，
  当时用的 `msy=1.95`，已废弃）。
- 现做法（`tools/taller_walls.py`，可复现）：以地面线（南顶点 (80.5,110)、斜率 ±0.5）为基准，
  **只把墙身竖向拉高 12 art px（45→57，+26%），屋顶整体平移 12px 不拉伸，地基一行不动**
  → 底边仍是 ±0.5 斜率、南顶点仍落格点。选这个做法是因为草顶是全图最细的纹理（不能碰），
  墙是竖木板（拉长几乎看不出）。
- 效果：檐下墙高 1.09 → **1.39 倍人高**，总高 215px ≈ 之前那版 216px，但底边归位。
  `delta` 别超过 20：墙上的横向压条/窗台会出现重复横纹。
- 人物比例核对（回答"是不是人太高"）：主角 36 art px ×2 = **72px ≈ 1.7m**（一格 64px 按 1.5m 算），
  是标准值 —— 显得小的是房子不是人，缩人会让角色比门洞还矮，且牵连 `npc.gd SCALE`、
  `iso_prop CHAR_H=74`、空洞半径 60。
- 锚点 = 最低点南角 **(81.5,122)**（新图比原图高 12px，南顶点下移）；缩放变化时
  `position=(-mox*msx, HH-moy*msy)` 自动跟随。
  `fw=4 fh=3`：地基实测 2.3×1.4 格 × 1.75 = 4.03×2.45 → 长边给 `fw`（长墙朝东南＝fw 方向），
  **写成 fw=3/fh=4 会让 4.03 格的地基越过 fw 边 1 格**（东南墙悬空露假空）。
- 位置 **(9,9)**，覆盖 (6..9, 7..9)。不能用原 (8,9)：4 宽会吃掉 x5，与手工新民居 (3..5)
  抢同一列。东移 1 格后西离 1 格、北离民居高墙 (8..13, 5..6) 1 行、树下老者 (10,7) /
  王婶 (12,8) / 桌子·包子 (9,10) 全在框外。
- 四处同步：`main.gd PROPS` / `assets/layout_v2.json`（`sx=-142.625, sy=-197.5`，`x=9`）/
  `level_editor.gd DEFAULT_PROPS` / `level_editor_v2.tscn`（节点 `(0,288)`、精灵
  `(-142.625,-197.5)`、`scale=(1.75,1.75)`、`proto_fw/fh=4/3`、`ext_resource` 指向 tall 版）。
- 新增贴图先跑 `--import` 生成 `.import`，否则 `iso_prop.gd:105` 报 null。

### 验证
20 套自检全 `fails=0`；截图 `render/棚屋_成品_改素材加高.png`（成品）、
`render/棚屋_对位红线.png`（红线占格 + 墙脚对位）、`render/棚屋_加高档位对比.png`（原图/Δ12/Δ16 三档）。
已知遗留：原图无自带投影，未补阴影（与 `tb_house_6x4` 同处理）。

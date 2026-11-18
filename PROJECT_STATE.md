# 青石镇 · 项目交接单

> 给"新会话里的自己"看的一页纸。读完这份 + `git log --oneline -15`，就能接手。
> 最后更新：2026-11-18 11:05

## 0. 一句话现状

Godot 4.7.2 等距像素小游戏，2D 预制体（`.tscn`）路线。已完成：地形/碰撞/深度遮挡/渐隐、背包、拾取交互、桌上摆件（桌子+桌上包子）。
分支 `prefab-props`（`master` 是迁移前的旧版本，别动）。当前 HEAD 干净，无未提交改动。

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

# 截图：必须开窗口！--headless 下 frame_post_draw 永不触发，会永久卡住
"$Godot" --path . -- --at=11,4 --shot          # 输出固定为 render/game.png
"$Godot" --path . -- --shot-absorb             # 抓拾取吸附动画中间帧
"$Godot" --path . -- --shot-pick               # 拾取后状态
"$Godot" --path . -- --bag                     # 开局打开背包
"$Godot" --path . -- --manifest                # 重新生成 assets/manifest.json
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
| `scenes/editor/level_editor.tscn` + `.gd` | **关卡搭图编辑器**（`@tool`，主用）：编辑器里刷地表+拖物件，一键导出 `assets/layout.json`，见第 6 节 |
| `scenes/editor/baozi_positioner.tscn` + `.gd` | 早期单物件定位工具（`@tool`）：拖包子打印等效参数。已被 level_editor 覆盖，保留备用 |
| `assets/ground_tileset.tres` | 真实 TileSet 资源（等距 DIAMOND_DOWN，16 瓦片，含 brush_name），供 level_editor 画笔刷地 |
| `assets/layout.json` | 关卡布局（rows 地表字符 + props 物件 x/y/xOff/yOff）。main.gd 启动可选加载；不存在则走内置数据 |
| `assets/` | 素材；`raw/` 是 AI 原图，`manifest.json` 是导出文档 |
| `tools/` | 28 个 Node/GDScript 工具：生成、测量、修复、比对、截图裁剪 |

## 3. 等距约定

- `HW=32, HH=16, TH=32`，`MAPW=MAPH=16`；屏幕坐标 `sx=(gx-gy)*HW`，`sy=(gx+gy)*HH`
- 深度 = `gx+gy`；物件 footprint 从锚点 (x,y) 向西北展开（占位格 `x-fw+1..x`）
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
- **做地图 / 调物件位置 → 用关卡搭图编辑器，全程鼠标不碰代码**：在 Godot 编辑器左下文件系统双击 `scenes/editor/level_editor.tscn`（`@tool`）打开——**打开即显示完整等距地图**（`_ready` 检测地表全空时自动铺内置默认地图，用户刷地后 Ctrl+S 存进 tscn 就不再重铺）。注意：主场景 `main.tscn` 是空的（地图由代码运行时生成），别打开它找地图。像搭积木一样编辑：
  - **刷地表**：选中 `GroundTiles` 图层，用画笔刷草/土路/石/菜畦（TileSet 瓦片已按 brush_name 命名：草1-6/石1-2/土路1-2/菜畦1-2）；
  - **拖物件**：`Props` 下有民居/巨石/古树/池塘/桌子/包子，移动工具拖——拖物件节点改格、拖其下 Sprite 改格内像素偏移。民居是"墙体+屋顶"两层（`民居墙体` 节点下的 `Sprite` 墙 + `Roof` 屋顶，与 house_6x2 预制体同偏移 `-217.81,-250.94`），拖墙体节点两层一起走；导出会同时写 `民居墙体` 和 `民居屋顶` 两条（同格同 xOff、屋顶 yOff=-129），保证 `--no-prefab` 模式独立屋顶跟着墙走不错位；
  - **导出**：根节点 Inspector 勾 `[导出布局]` → 写 `res://assets/layout.json`（勾选后自动复位）；另有 `[重置物件]`、`[填充默认地表]` 按钮。
  - 游戏 `main.gd` 启动 `_load_layout()`：文件存在则用 rows 覆盖 ROWS、props 覆盖对应物件 x/y/xOff/yOff；**文件不存在 → 走内置数据，行为与改造前完全一致**。预制体模式 yOff 烘在 .tscn 里，布局增量存 `layoutDX/layoutDY`，由 `IsoProp.setup` 对预制体精灵叠加，双模式位置一致。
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

## 9. 待办 / 未决

- 左端檐角"悬出量"是否再截短一点（用户尚未拍板；现形态已与右端封檐板一致）
- 进屋交互：已论证**不需要重做预制体**，只需门标记 + 交互 → 切场景 + 室内素材
- 调整地图/物件位置：用第 6 节关卡搭图编辑器（level_editor.tscn）刷地拖物件并导出 layout.json，勿改代码坐标、勿截图猜坐标
- 后续方向见 `output/srs-1116/stage3/青石镇等距像素游戏需求规格说明书.docx`（剧情冒险，43 条 FR）

## 10. 用户偏好（写代码前先记住）

- 要求"严丝合缝""居中""字号不要太大""体型不要太大"——量化的、逐像素的，不接受"看起来差不多"
- 对齐类问题喜欢说"**仿照右边那个来做**"——即拿一个已正确的样本当模板，而非从零推导
- 文档**不要表格**（要复制到学习通），纯文字
- 每轮改完要截图给他看，不是只报"改好了"
- 在意积分消耗，长会话成本高，适合阶段性开新会话

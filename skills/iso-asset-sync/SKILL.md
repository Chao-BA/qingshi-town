---
name: iso-asset-sync
version: "1.0.0"
author: 青石镇 · 等距 项目维护者
project: "青石镇 · 等距 (Godot 4.7.2)"
description: 新增或替换等距素材（建筑、物件、地表瓦片、树、室内家具、NPC/敌人立绘）时，完成尺寸与画风核验、transform 推导、布局四处同步、配套 CLI 自检与截图核对的可复用流程。
scope:
  - assets/
  - scenes/editor/
  - main.gd
  - tools/
triggers:
  - 加贴图树 / 换树素材 / 补建筑 / 加物件 / 加家具
  - 换室内木板或石板 / 改地表图集 / 新增地形字符
  - 编辑器摆好了但游戏里位置不对
  - 新素材接入后角色遮挡、门层、格线异常
tools:
  - Python 3（Pillow，离线切图与 BOX 降采样）
  - Node.js（tools/gen_tileset.js 等图集脚本）
  - Godot 4.7.2 CLI（--headless 逻辑自检 / 带窗口截图）
inputs:
  - 用户提供的原始 PNG 绝对路径，或项目内 assets/ 已有素材
  - 目标地图的 assets/layout_*.json 与 scenes/editor/level_editor_*.tscn
outputs:
  - 符合项目画风与 64×32 等距格的 assets/ 成品 PNG
  - 四处同步后的布局、编辑器场景与 main.gd 常量
  - 0 失败的配套自检与 render/ 下的核对截图
complexity: multi-step-with-branches
---

# 等距新素材接入与四处同步

本 skill 只服务「青石镇 · 等距」的真实素材管线。项目为 640×400 逻辑视口、64×32 等距格、单场景 `main.gd` + `@tool` 地编，任何素材接入漏掉一处同步就会出现「编辑器对、游戏错」或「新档缺字段」。

## 0. 动手前必读

按顺序读根目录 `AGENTS.md`、`assets/AGENTS.md`、`scenes/AGENTS.md`、`docs/skill_guardrails.md`。其中 `docs/skill_guardrails.md` 是外部 skill 的使用红线：项目现有约定高于 skill 建议，不允许借接入素材发起分层重构、替换自检或引入新框架。

## 1. 硬约束（违反即回退）

- **画风**：手抠 32×32 系、无黑描边、低饱和土色。禁止用 AI 批量出图加描边替换已有图标；`pixel-search-zh` 的 16×16 CC0 西式奇幻图与本项目画风不兼容，禁止写入 `assets/icons/`、`assets/icons_spare/`、`assets/portraits/`（仅在用户明确点名时可用于敌人占位或风格参考，输出落 `render/`）。
- **禁止覆盖用户素材**：不改写用户提供的原图；所有衍生图另存 `assets/` 新文件名，原图留 `assets/raw/` 或 `tools/_backup_*`。
- **等距房子只能改素材，不能调 `msy`**：`msy/msx=k` 会把菱形底边斜率变成 `0.5k`，四格边累积几像素偏差导致墙脚离网格线。拉高墙身用 `tools/taller_walls.py`（只拉墙身、屋顶整体平移）。
- **茅屋唯一合法 transform**：`assets/house_thatch.png` 与同画布门层 `assets/house_thatch_door.png` 必须 `msx=msy=0.2266`、`mox=851`、`moy=1407`、`fw=fh=5`；布局快照 `sx=-192.8366, sy=-302.8262`，主场景摆 `(40,16)`；`doorCells=[[-3,1],[-2,1],[-1,1]]`；门层 `z_index` 恒 `0`（设 1 会让门前角色被门板压住）。`iso_prop._build_sprite` 在 `msx≠msy` 时写入仿射剪切，整块重建无剪切 `Transform2D` 并跑 `--hut-test` 断言 `x.y/y.x=0`。
- **树素材白名单**：保留 `assets/tree.png`（古树，11-13）、`assets/tree_round.png`（圆冠树，11-29，砍树入口）与 `tree_tall_1..2.png`、`tree_wide_1..3.png`（`msx=msy=0.65`）。12-25 引入后已删除的三棵像素树（青冠/团冠/厚冠）勿再引入。
- **v2 贴图区白名单**：`assets/v2_vista_frozen.json` 固化 2302 格；`V2_VISTA_EXCLUDES` 含 `Rect2i(54,10,11,5)` 青色 55 格，散落单格 `(47,14)` 已补入。用户换瓦片时不得顺手删掉已有贴图树或改动白名单。
- **备份后缀**：项目内 GDScript 备份一律 `.gd.bak`，禁止 `tools/_backup_*/*.gd` 含 `class_name IsoProp`，否则 Godot 扫描出第二个全局类导致主程序加载失败。

## 2. 决策分支：先判断属于哪一类

1. **新增独立物件/建筑/家具** → 走步骤 3、4、5、6、7。
2. **替换或新增地表瓦片** → 走步骤 3（BOX 2× 到 64×32）、步骤 4 的图集与字符分支、步骤 6（必跑 `--tileset-test`）。
3. **新增实体树（绿色、无砍树交互）** → 只加 `PROPS` 与编辑器原型，先核对第 1 节树白名单，不触碰伐木入口 `tree_round.png`。
4. **新增室内墙/家具/空地表/传送格** → 除四处同步外，还须确认空地表字符 `"."` 与 `teleport_tiles`，以及 `level_editor_hut.tscn` 是否已加对应节点（`level_editor_*.tscn` 是编辑器真相源，只改 json 会被导出冲掉）。
5. **新增 NPC/敌人立绘或战斗帧** → 只改 `assets/` 与引用路径，不改 `data/` 真值；战斗帧需核对脚底对齐与攻击后吸附格心（主角按待机纹理 `_opaque_bounds_of()` 定位）。

## 3. 步骤一：素材核验与离线处理

- 用绝对路径读取原图，检查尺寸、透明通道、实心像素边界与画风；记录原始尺寸到日志。
- 地表瓦片统一 64×32：128×64 原图用 BOX 2× 降采样（如 `D:/像素小游戏/DIYsucai/muban2.png`）；256×128 先切 4 块 128×64 再 BOX 2×（如 `shiban1.png` → `assets/raw/tiles_shiban_1..4.png`）。
- 建筑/物件导出时同时产出同画布交互层（如门层），两者保持完全一致的 transform；导出前先在纸上算南角锚点与 `msx=msy`，禁止靠游戏里肉眼试 `msy`。
- 全部衍生 PNG 若要被 Godot 直接读取而未生成 `.import`，先跑一次 `godot --headless --path . -- --import`。

## 4. 步骤二：四处同步（缺一不可）

按顺序修改并在每处核对同一组坐标、名称与自定义字段：

1. `main.gd` 的 `PROPS` 常量（游戏运行真源）。
2. `assets/layout_*.json` 的 `props` 数组（布局数据）。
3. `scenes/editor/level_editor.gd` 的 `DEFAULT_PROPS` 与 `EXTRA_PROP_KEYS`（编辑器原型与自定义字段保真，含 `mode`/`path`/`dungeon_level`/`target`/`landing`/`encounter_id`/`item`）。
4. 对应 `scenes/editor/level_editor_*.tscn`（编辑器场景真相源，新增物件必须加节点，否则打开编辑器即被覆盖）。

附加同步条件：

- 修改地表字符时，同步 `main._load_layout()`（短行 `rpad(w,".")`）、`_atlas_for_char()`（`"."` 返回 `(-1,-1)` 跳过铺砖）、`main._build_blocked()`（`"."` 置 `blocked=true / blocked_src="空地"`）、编辑器 `_fill_missing_ground()` 的 `intentional_empty`，以及 `tools/gen_tileset.js`。
- 重跑 `tools/gen_tileset.js` 会重建图集，**必须**紧跟 `--tileset-test`。
- 切图统一走 `main._switch_map_with_loading()`：先亮加载过场等 50ms 渲染，再做同步重建，避免「先卡一下再进过场」。

## 5. 步骤三：导出布局前的关键动作

**先重开搭图编辑器**。旧窗口会把已删除的室内「储物箱」重新导出到主场景（12-25、12-26 各发生一次），或把 `riverbed_rows` 清空导致游戏里河流消失。导出后比对编辑器 tscn 与 `layout_v2.json` 的 `RiverMask` 格数一致；若河流消失，按 `tools/riverbed_handoff/riverbed_water_v1_handoff/` 的 `bake_map_water.py` 重烘 32 帧并刷新 `.import`。

## 6. 步骤四：配套自检与真档保护

- 自检前记录真档 md5：`C:/Users/Nitongle/AppData/Roaming/Godot/app_userdata/青石镇 · 等距/save.json`（当前基准 `2c670ca16266f6046250284bffee7a7f`）。
- 按素材类别单跑对应自检，**一次只跑一套**（`--` 分隔符必须带）：
  - 茅屋 / 门层 / 剪切：`--hut-test`
  - 图集 / 地表字符：`--tileset-test`
  - 遮挡与层次：`--fade-test`、`--layer-test`
  - 岩壁：`--rock-scan`（0 失效）
  - 河床水体：`--riverbed-test`
  - v2 贴图区：`--v2-vista-test`
  - 地图切换：`--map-switch-test`
- 全部自检命令带 `--nosave` 或确认 `_save_allowed_by_cli()` 生效；跑完复核 md5 未变。若变化，立即从 `.bak` 恢复并定位写真档入口。

## 7. 步骤五：截图核对与交付

- 截图**必须用带渲染窗口的 Godot**（`godot --path . -- --shot ... --nosave`）。`--headless` 下 `_capture()` 的 `await RenderingServer.frame_post_draw` 不会推进，会挂死不出图。
- `--shot` 与 `--shot=full` 只能传一个；跟随视角可加 `--at=x,y`、`--nogrid`；截图落 `render/`，自定义名用 `--shot-name=xxx.png`。
- 用看图工具核对：物件是否贴网格、门层是否只泛白描边、角色是否被压住、河流与贴图树是否仍在。交付给用户时给**完整绝对路径**。

## 8. 故障速查

- **编辑器位置对、游戏里歪 ~5°**：`iso_prop` 残留 `msx≠msy` 仿射剪切，重建无剪切 `Transform2D`。
- **门前角色被门板整个压住**：门层 `z_index` 被设成 1，三处（iso_prop、`_add_door_to`、tscn）同步回 0。
- **`Class "IsoProp" hides a global script class`**：备份 `.gd` 被 Godot 扫描，改后缀 `.gd.bak`。
- **导出后河流消失**：tscn `RiverMask` 与 `layout_v2.json.riverbed_rows` 不一致，按第 5 节修复并重烘。
- **自检全部失败但代码只改了素材**：先跑 `godot --headless --path . -- --import` 刷新 `.import`。

## 9. 已验证的真实案例

- 茅屋（12-25）：`assets/house_thatch.png` + `house_thatch_door.png` 同 transform 接入、`doorCells` 门前触发、独立室内 `layout_hut.json` 与 `hut_return`，`--hut-test` 断言零剪切与门层 `z_index=0`。
- 室内石板（12-25）：`shiban1.png` 切 4 → BOX 2× → 字符 `S` + `SHIBAN_TILES` 按格 hash 种子 37 混搭，`gen_tileset.js` 追加段落保重跑不丢。
- 后山秘境样板（12-26）：`layout_bandit_trail.json` + `level_editor_bandit_trail.tscn` + `world_enemy.gd` 的 `mode=chase|guard|patrol` + `--trail-test`。

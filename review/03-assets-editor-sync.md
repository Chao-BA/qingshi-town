# 03 — 素材接入与编辑器同步评审

适用文件：`assets/`、`scenes/editor/`、`main.gd` 的 `PROPS`、`tools/`。加载时机：任何新增/替换贴图、图集、布局或编辑器场景。关联规约：`assets/AGENTS.md`、`scenes/AGENTS.md`、`tools/AGENTS.md`、`skills/iso-asset-sync/SKILL.md`。

## R-E1 画风与素材禁区（P0）

检查新素材是否符合 32×32 手抠系、无黑描边、低饱和土色；是否覆盖用户原图。

通过标准：衍生图另存新文件名，原图留 `assets/raw/` 或 `tools/_backup_*`；禁止批量 AI 出图替换已有图标；`pixel-search-zh` 的 16×16 CC0 西式奇幻图不得写入 `assets/icons/`、`assets/icons_spare/`、`assets/portraits/`（仅用户点名时作敌人占位或参考，输出落 `render/` 并标注来源）。

## R-E2 等距 transform 与门层（P0）

检查建筑/物件是否按南角锚点与等比缩放接入，特别是茅屋与门层。

通过标准：`assets/house_thatch.png` 与 `assets/house_thatch_door.png` 同 transform、`msx=msy=0.2266`、`mox=851`、`moy=1407`、`fw=fh=5`、布局快照 `sx=-192.8366, sy=-302.8262`、主场景摆 `(40,16)`；`doorCells=[[-3,1],[-2,1],[-1,1]]`；门层 `z_index=0`。`iso_prop._build_sprite` 重建无剪切 `Transform2D`（`x.y/y.x=0`）；门泛白着色器设 `fill=0 / wide=1.0 / edge_span=2 / halo=0.50`，仅约 1 逻辑像素细白边。
反例：调 `msy` 拉高房子使四格边斜率变 `0.5k` 墙脚离网格；或门层 `z_index=1` 让门前角色被门板压住；或只设 scale 残留 `a12=msx-msy` 剪切导致竖柱歪 ~5°。
判定命令：`godot --headless --path . -- --hut-test`。

## R-E3 树素材与 v2 贴图区白名单（P1）

检查树素材与 2302 格贴图区是否被误删或混入禁用树。

通过标准：保留 `tree.png`（古树，11-13）、`tree_round.png`（圆冠树，11-29，砍树入口）及 `tree_tall_1..2.png`、`tree_wide_1..3.png`（`msx=msy=0.65`）；12-25 已删除的三棵像素树（青冠/团冠/厚冠）不得再引入；`assets/v2_vista_frozen.json` 固化 2302 格，`V2_VISTA_EXCLUDES` 含 `Rect2i(54,10,11,5)` 青色 55 格，散落单格 `(47,14)` 已补入；用户换瓦片时不得顺手删掉贴图树。
判定命令：`godot --headless --path . -- --v2-vista-test`。

## R-E4 布局四处同步（P0）

检查每个新增物件/传送格/自定义字段是否四处齐全。

通过标准：`main.gd` 的 `PROPS` → `assets/layout_*.json` 的 `props` → `scenes/editor/level_editor.gd` 的 `DEFAULT_PROPS` 与 `EXTRA_PROP_KEYS` → 对应 `scenes/editor/level_editor_*.tscn` 节点；四处名称、坐标、`mode/path/dungeon_level/target/landing/encounter_id/item` 一致。
反例：只改 json 不加 tscn 节点，打开编辑器导出即把新物件冲掉。

## R-E5 编辑器真相源与导出前重开（P0）

检查 `level_editor_*.tscn` 是否与导出布局一致，导出前是否重开编辑器。

历史事故：旧窗口把已删除的室内「储物箱」重新导出到主场景（12-25 在 `(19,12)`、12-26 又出现在 `(28,12)`，已从 `layout_v2.json` 与 `level_editor_v2.tscn` 双处删除，室外「工作台 `(29,13)`」保留）；或把 `riverbed_rows` 清空导致河流消失（12-25 编辑器 tscn `RiverMask` 280 格、json 却是 `[]`）。
通过标准：导出前重开编辑器；导出后核对 tscn `RiverMask` 与 json `riverbed_rows` 一致；若河流消失按 `bake_map_water.py` 重烘 32 帧并刷新 `.import`。

## R-E6 地表字符与室内传送格（P1）

检查新地表字符是否全链路同步，空地表是否防踏空。

通过标准：短行 `rpad(w,".")`、`_atlas_for_char(".")=(-1,-1)` 跳过铺砖、`_build_blocked()` 把 `"."` 置 `blocked=true / blocked_src="空地"`、编辑器 `_fill_missing_ground()` 读 `"."` 建 `intentional_empty`；`tools/gen_tileset.js` 追加段落保重跑不丢；自定义传送格走 `teleport_tiles` 与 `_try_auto_teleport()`，优先于固定入口格；室内 `hut_return` 出门回门前原格。
判定命令：重跑 `gen_tileset.js` 后必跑 `--tileset-test`。

## R-E7 handoff 原包只读与配套自检（P1）

检查 `tools/riverbed_handoff/riverbed_water_v1_handoff/` 与 `tools/rock_wall_handoff/rock_wall_tileset_iso_v3/` 是否被修改。

通过标准：两个原包只读；水体真源 `scripts/riverbed_common.gd` 的 `T=(a,b),R=(a+1,b),B=(a+1,b+1),L=(a,b+1)`，`load_water_frame()` 直读未导入 PNG，`_build_blocked()` 把 `'1'` 格标 `blocked_src="水面"`；岩壁 13 件实心件带径向空洞渐隐，`_update_player_layering()` 排除 `player_layer()==1`。
判定命令：`--riverbed-test`、`--rock-scan`（0 失效）、`--fade-test`、`--layer-test`。

## R-E8 截图核对与导入刷新（P2）

检查新增 PNG 是否生成 `.import`，并在游戏模式带窗口截图核对物件贴格、遮挡与河流。

通过标准：`godot --headless --path . -- --import` 后 `godot --path . -- --shot --shot-name=xxx.png --nosave`（禁止 headless 截图，禁止同时传 `--shot` 与 `--shot=full`）；核对结果落 `render/` 并以完整绝对路径交付。

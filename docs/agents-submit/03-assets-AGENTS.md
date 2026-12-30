# assets/ 规约

本目录存放运行时贴图、图标、立绘、字体、布局数据与贴图区白名单。
美术风格口径：**32×32 手抠、无黑描边、低饱和土色**；与本项目画风不符的外部素材不得直接入库。

## 目录分工

- `icons/`（241 张）、`icons_skill/`、`icons_slots/`、`icons_status/`：游戏内图标。
- `icons_spare/`：备用皮色与待用户确认画风的外部候选图，不直接替换 `icons/`。
- `portraits/`（11 张）、`portraits_battle/`、`portraits_backup/`：对话与战斗立绘，全部向右看（头 + 脖子）。
- `fonts/`：霞鹜文楷 LXGW WenKai（SIL OFL 1.1，许可文件同目录）。
- `raw/`：生成素材的中间件与参考图，约 20MB，`.gitignore` 排除不入库；`tools/` 部分重建链依赖它。
- `riverbed/`：32 帧河床水体烘焙 PNG；`rock_wall/`：岩壁 v3 的 14 件等距件。
- `layout_*.json`：12 份地图布局（v1 冻结、v2 新镇、室内、四间茅屋、后山、秘境与测试图）。
- `v2_vista_frozen.json`：2302 格 v2 边界贴图区白名单，按行压缩存储，含 `excludes` 与 `cells_by_row`。

## 硬约束

- **等距房子加高只改素材，不能调 `msy`**。地基为 2:1 菱形，`msy/msx=k` 会把底边斜率变成 `0.5k`，墙脚脱离网格线。
- 5×5 茅屋 `assets/house_thatch.png` 与门层 `house_thatch_door.png` 必须同 transform、等比 `msx=msy=0.2266`；
  `Door` 泛白着色器设 `fill=0 / wide=1.0 / edge_span=2 / halo=0.50`，门层 `z_index` 必须为 0。
- 树素材只保留古树 `tree.png`、圆冠树 `tree_round.png` 与 `fivetrees.png` 等比裁缩的
  `tree_tall_1..2.png` / `tree_wide_1..3.png`（`msx=msy=0.65`，原色未调）；12-25 删除的三棵像素树不得再引入。
- `assets/v2_vista_frozen.json` 是防删白名单：`main._compute_v2_vista_cells()` 末尾并入它，
  水面与 `V2_VISTA_EXCLUDES`（含 `Rect2i(54,10,11,5)` 青色 55 格）始终优先；用户换瓦片时不得因此删掉已有贴图树。
- 河床水体按 `scripts/riverbed_common.gd` 的 `T/R/B/L` 格序烘焙 32 帧；改完刷新 `.import`。
- 岩壁 v3 原包 `tools/rock_wall_handoff/rock_wall_tileset_iso_v3/` 只读，14 件重导出结果落 `assets/rock_wall/`。

## 禁止事项

- 禁止脚本覆盖用户提供的图片素材；禁止把外部 skill 产出（含 16×16 CC0 图库）写入 `assets/icons/` 或 `assets/portraits/`。
  外部图仅落 `render/`、`pixel-out/` 或 `assets/icons_spare/`，经用户确认画风后再手工收编。
- `pixel-search-zh` 默认禁用，仅用户当前消息明确点名时可用。
- 不修改 `.import` 之外的 Godot 缓存目录 `.godot/`；不在 `assets/` 放 `.gd` 备份。

## 验证命令

```bash
GODOT --headless --path . --import
GODOT --headless --path . -- --tileset-test
GODOT --headless --path . -- --fade-test
GODOT --headless --path . -- --rock-scan
GODOT --headless --path . -- --v2-vista-test
```

# scenes/ 规约

本目录存放 Godot 场景资源，分 `editor/`、`props/`、`battle/`、`ui/`、`test/` 五块。
场景只是呈现与搭图载体，**数据真源在 `main.gd`、`assets/layout_*.json` 与 `data/*.json`**。

## 目录分工

- `editor/`：12 个 `level_editor*.tscn` 地图编辑器场景及 1 个包子定位器场景与脚本，其中 `level_editor_v2.tscn` + `level_editor.gd` 是 v2 新镇真相源；
  `level_editor_hut*.tscn`、`level_editor_houshan.tscn`、`level_editor_bandit_trail.tscn` 等对应室内与秘境。
  `level_editor.tscn`（v1）冻结只读。
- `props/`：可复用物件预制体（`baozi.tscn`、`house_6x2.tscn`、`house_wall.tscn`）。
- `battle/`：演武场场景 `battle_field.tscn` 与 `battle_test.tscn`，棋盘 22×20。
- `ui/`：行囊界面场景 `inventory_ui.tscn`；其余 UI 多为 `scripts/*_ui.gd` 纯代码构建。
- `test/`：单题试验田场景（双网格、房屋约束、河床演示），不接主流程。

## 可执行约束

- **新增/修改地图物件必须四处同步**：`main.gd` 的 `PROPS`、`assets/layout_*.json`、
  `scenes/editor/level_editor.gd` 的 `DEFAULT_PROPS`、对应 `level_editor_*.tscn` 节点与资源。
  新增室内物件若只改 JSON 会被编辑器导出冲掉。
- 导出布局前**先重开搭图编辑器**，否则旧窗口会把已删物件重新导出、或把 `riverbed_rows` 清空；
  切图统一走 `main._switch_map_with_loading()`。
- `assets/layout_v2.json` 的 `spawn` 为 `(25,25)`（青石镇内、不在 2302 格贴图区）；
  后山回镇自动传送格 `(51,10)/(52,10)`，编辑器导出的旧 spawn 保留逻辑已覆盖全模式。
- 空地表字符 `"."` 跳过铺瓦片且 `blocked=true`；自定义 `teleport_tiles` 由 `_try_auto_teleport()` 触发，
  四间新茅屋多出两格走 `target="hut_return"` 回进屋前原格。
- 地形字符、锚点与 `iso_prop.gd` 的 transform 必须一致；茅屋门层 `z_index=0`，
  否则门前角色会被门板压住。

## 禁止事项

- 不编辑冻结的 `level_editor.tscn` 与 `assets/layout.json`（v1 旧镇）。
- 不在 `.tscn` 中硬编码与 JSON 矛盾的位置、缩放或剪切；`iso_prop.gd` 必须输出无剪切 `Transform2D`（`x.y=y.x=0`）。
- 不把 `.gd` 备份放进 `scenes/editor/`（改用 `.gd.bak`）。

## 验证命令

```bash
GODOT --headless --path . -- --test
GODOT --headless --path . -- --hut-test
GODOT --headless --path . -- --hut-pair-test
GODOT --headless --path . -- --auto-portal-test
GODOT --headless --path . -- --map-switch-test
```

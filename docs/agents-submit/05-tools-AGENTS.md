# tools/ 规约

本目录是离线素材处理、烘焙、对齐与验证工具（已入库 138 个 Node.js + 43 个 Python，另有若干 GDScript 审计脚本），
**不参与游戏运行时**。工具产出的图片或布局要生效，必须按正式链路收编到 `assets/` 并刷新 `.import`。

## 目录分工

- `gen_tileset.js`：程序化生成地表图集，可独立运行（不依赖 `assets/raw/`）。
- `_build_7grass_refcolor.js`、`taller_walls.py` 等重建链：依赖本地 `assets/raw/` 中间件。
- `bake_map_water.py`：把编辑器 `RiverMask` 烘成 32 帧河床水体 PNG；`_audit_visible.gd`、`_audit_occlusion.gd`：
  渲染级遮挡与可见性判据，是渐隐/对齐问题的唯一可信验证。
- `tools/riverbed_handoff/riverbed_water_v1_handoff/`、`tools/rock_wall_handoff/rock_wall_tileset_iso_v3/`：
  外部交付原包，**只读勿改**；`import_rock_wall.py` 负责按东南角 `(max_u,max_v)` 重导出到 `assets/rock_wall/`。
- `tools/_backup_*`：一次性改动备份目录，仅供回滚，不作为运行时资源。

## 可执行约束

- 任何重跑 `gen_tileset.js` 之后必须跑 `--tileset-test`；新增手工瓦片须同步 `ground_tileset.tres` 与布局字符。
- 编辑器选 `RiverMask` 刷完后，[烘焙水体] 与 [导出布局] 均调用 `bake_map_water.py` 烘 32 帧并刷新 `.import`；
  若河流消失，先比对 `assets/layout_v2.json` 的 `riverbed_rows` 与 `level_editor_v2.tscn` 的 RiverMask 格数。
- 备份目录中的 GDScript **必须用 `.gd.bak` 后缀**。Godot 会扫描项目内所有 `.gd`，
  若备份含 `class_name IsoProp` 之类的声明，会报 `Class "IsoProp" hides a global script class` 并使主脚本加载失败。
- 工具脚本不得直接写用户真档；涉及存档恢复时先备份再操作。

## 禁止事项

- 不修改上述两个 handoff 原包。
- 不把离线工具的临时输出直接覆盖 `assets/icons/`、`assets/portraits/` 或 `docs/screenshots/` 中的展示图。
- 不把 `_backup_*` 目录里的脚本当正式代码引用。

## 验证命令

```bash
# 工具修改后按实际链路单跑对应自检，逐个串跑，不同进程混跑
GODOT --headless --path . -- --tileset-test
GODOT --headless --path . -- --riverbed-test
GODOT --headless --path . -- --rock-scan
GODOT --headless --path . -- --fade-test
```

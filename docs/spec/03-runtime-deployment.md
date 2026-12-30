# 03 — 运行环境及部署步骤

对应评分项「运行环境及部署步骤（5 分）」。所有路径与命令均按当前工程实测，证据见 `project.godot`、`README.md`、`AGENTS.md` §6、`.codebuddy/commands.json`。

## 1. 环境要求

- **操作系统**：Windows 10/11（当前开发与验证环境 win32；Godot 工程本身跨平台）。
- **引擎**：Godot 4.7.2 stable（GL Compatibility 渲染后端），本机可执行文件：
  `D:/像素小游戏/2026-11-11-10-44-33/tools/godot/Godot_v4.7.2-stable_win64_console.exe`
  Git Bash 写法：`/d/像素小游戏/2026-11-11-10-44-33/tools/godot/Godot_v4.7.2-stable_win64_console.exe`
- **工程根目录**：`C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game`
- **运行时依赖**：无。仅 Godot 4.7.x 自带模块、GDScript 与 JSON；无第三方插件、无外部框架、无网络请求。
- **离线工具（仅重新生成素材时需要，不参与游戏运行）**：Python 3 + Pillow（切图/BOX 降采样/水体烘焙）、Node.js（`tools/gen_tileset.js` 等图集脚本）。部分重建链需要本地 `assets/raw/` 原始素材（该目录约 20MB，由 `.gitignore` 排除，不入库；出图提示词见 `docs/素材提示词总集.md`）。

## 2. 配置说明

- `project.godot`：项目名「青石镇 · 等距」，`run/main_scene="res://title_screen.tscn"`；视口 `640×400`、窗口 `1280×800`、`stretch/mode="canvas_items"`、`stretch/aspect="expand"`、`renderer/rendering_method="gl_compatibility"`。
- 真档位置：`C:/Users/Nitongle/AppData/Roaming/Godot/app_userdata/青石镇 · 等距/save.json`（Godot `user://save.json`）；建卡中间结果写 `user://newchar.json`。
- 运行时数据：`data/` 下 13 个 JSON 配表（209 件物品、21 门武学、72 项天赋、7 NPC、11 家商店、5 类敌人原型等），本地另有 3 份 `.bak` 历史备份不入库、不参与读取。
- 地图与白名单：`assets/layout_*.json` 12 份布局；`assets/v2_vista_frozen.json` 固化 2302 格贴图区白名单，防用户换瓦片时误删贴图树。
- `.gitignore`：排除 `.godot/`、`render/`、`assets/raw/`、`*.bak*`、`*_backup*/`、临时日志；README 展示图放 `docs/screenshots/`（入库）。

## 3. 部署与启动步骤

1. **获取源码**：克隆或解压本仓库（保留 `.git` 可核查提交历史；`.godot/` 导入缓存不入库存，首次打开由 Godot 重建）。
2. **首次导入**：若新贴图未生成 `.import`（表现为 `get_width() on a null value`），先执行一次：
   ```bash
   godot --headless --path . --import
   ```
3. **编辑器启动**：用 Godot 4.7.2 打开 `project.godot`，按 `F5` 运行，进入独立全屏标题场景（`title_screen.tscn`），此时不加载青石镇。
4. **命令行启动**：
   ```bash
   godot --path .
   ```
   标题页三按钮（继续 / 新游戏 / 删除存档）按存档有无置灰；新游戏进单屏建卡页，完成后切青石镇并发新手礼包。
5. **自检启动**：参数必须放在 `--` 之后，**一次只跑一套**：
   ```bash
   godot --headless --path . -- --test
   ```
   完整 67 个入口与 8 组分类见 `README.md`「自检清单」；串跑用 shell `for` 循环逐进程执行，详见 `skills/cli-selfcheck-guard/SKILL.md`。
6. **截图启动**：截图必须走带渲染窗口，不可加 `--headless`：
   ```bash
   godot --path . -- --shot --shot-name=xxx.png --nosave
   godot --path . -- --shot=full --shot-name=overview.png --nosave
   ```
   `--shot` 与 `--shot=full` 互斥；截图落 `render/`，交付时使用完整绝对路径。

## 4. 存档保护与恢复

- 所有 CLI 自检与截图入口由 `main.gd:14208 _save_allowed_by_cli()` 禁止写真档；跑前跑后校验真档 md5，当前基准为 `2c670ca16266f6046250284bffee7a7f`。
- 装备防丢：`main.gd` 的 `eq_backup: Dictionary = equipment.to_dict()` 在测试后 `from_dict()` + `_apply_wear()` 还原；历史恢复备份 `save.json.bak-20261229-2040-eq-loss`。
- 改代码后需重开游戏窗口才生效；手动操作真档前先复制带时间戳 `.bak`。

## 5. 常见故障与处理

- `get_width() on a null value` / 贴图空白 → 跑 `--import` 刷新 `.import`。
- `Class "IsoProp" hides a global script class` → 项目内 GDScript 备份误用 `.gd` 后缀被 Godot 扫描，改名为 `.gd.bak`（见 `tools/AGENTS.md`、`review/01-architecture-gdscript.md` R-A7）。
- 截图命令长时间无输出 → 误用了 `--headless --shot`，`await RenderingServer.frame_post_draw` 不推进；去掉 `--headless`。
- 河流消失 → 比对 `scenes/editor/level_editor_v2.tscn` 的 `RiverMask` 与 `assets/layout_v2.json.riverbed_rows` 是否一致，再按 `bake_map_water.py` 重烘 32 帧并刷新 `.import`（见 `review/03-assets-editor-sync.md` R-E5）。
- 编辑器摆好了但游戏里位置错/物件消失 → 导出前未重开搭图编辑器，或四处同步漏一处（见 `review/03-assets-editor-sync.md` R-E4/R-E5）。

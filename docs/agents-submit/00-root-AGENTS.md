# AGENTS.md — 青石镇 · 等距

本文件是根目录可执行规约。进入本仓库修改代码、素材或文档前先读本文件，再按需读对应子目录的 `AGENTS.md`、
`README.md`、`HANDOFF.md` 与 `docs/skill_guardrails.md`。本文件与代码实际结构同步维护。

各级规约清单：根 `AGENTS.md`；子目录 `scripts/AGENTS.md`、`data/AGENTS.md`、`assets/AGENTS.md`、
`scenes/AGENTS.md`、`tools/AGENTS.md`。

## 1. 项目身份与技术栈

- 项目名「青石镇 · 等距」，Godot 4.7.2（GL Compatibility）+ 纯 GDScript，无第三方插件、无外部框架。
- 逻辑视口恒 `640×400`（`project.godot`：`canvas_items` + `expand`，GL Compatibility），窗口 `1280×800`（2×）；全屏只放大倍率，不多露地图。
- 等距格 `64×32`，地形、物件、角色、UI 与全部 67 个 CLI 自检入口都在本仓库内可复现。
- 默认地图为 `v2` 新镇；`v1` 旧镇已冻结，只作回归对照。

## 2. 目录分工

- `main.gd`：世界、数据真源、67 个 CLI 自检入口与切图调度（单场景架构，约 2.9 万行）。
- `scripts/`：86 个系统脚本，负责数值、数据分派、UI 组件、战斗棋盘与世界实体。见 `scripts/AGENTS.md`。
- `data/`：13 个 JSON 配表（本地另有 3 份 `.bak` 备份不入库），物品/武学/敌人/NPC/商店/配方/品质/天赋数据。见 `data/AGENTS.md`。
- `assets/`：贴图、图标、立绘、字体、12 份 `layout_*.json` 布局与 `v2_vista_frozen.json`。见 `assets/AGENTS.md`。
- `scenes/`：编辑器和游戏场景（12 个 `level_editor*.tscn`、props、battle、ui、test）。见 `scenes/AGENTS.md`。
- `tools/`：离线素材处理与验证工具（138 个 Node.js + 43 个 Python）。见 `tools/AGENTS.md`。
- `docs/`：设计文档、素材提示词、坑清单、`skill_guardrails.md` 与 `docs/spec/` 规格基线（需求/计划/环境/架构）。
- `skills/`：本项目自编 skill（`iso-asset-sync`、`cli-selfcheck-guard`），索引见 `skills/README.md`；外部第三方 skill 不放此处。
- `review/`：分模块工程评审规范与记录模板，索引见 `review/README.md`。
- `.codebuddy/`：CodeBuddy 规则、上下文配置与命令白名单，见 `AGENTS.md` §6 与 `.codebuddy/context.json`。
- `render/`：运行截图与临时产物，已被 `.gitignore` 忽略；README 展示图放在 `docs/screenshots/`。
- `HANDOFF.md` / `PROJECT_STATE.md`：交接流水，按时间追加；较早章节可能落后于代码，以代码与最新日志为准。

## 3. 架构与编码硬约束

- **UI 不持有真值**。数据在 `main.gd`，界面通过注入的回调 / provider 取数；改数据回 `main.gd`，不在 UI 里写业务真值。
- **组合优于继承**。不为「消耗品/装备/秘籍」建继承树，用 `item_meta.gd` 这类分类函数分派；跨系统通信用信号。
- **能力闸门收成一个函数**。消耗、限制、门槛统一走单一判定函数（如 `_can_chop()`），禁止散落在多个入口重复写。
- **新增存档字段必须缺省可跑**。先 `d.has("x")` 再读，老档缺字段回落开局值；不许清档、不许报错、不许改存档结构。
- **全屏面板统一外观**：实底 `#171512`、右上角 28×26「×」、调用 `register_modal_ui(ui)` 接入四层隔绝；悬停卡统一 `ItemTipCard`；所有头像向右看（头 + 脖子）。
- **切图统一走 `main._switch_map_with_loading()`**：先亮加载过场等渲染，再做同步重建；不要绕过它直接换场景。
- **编辑器同步是四处**：`main.gd` 的 `PROPS`、`assets/layout_*.json`、`scenes/editor/level_editor.gd` 的 `DEFAULT_PROPS`、对应 `level_editor_*.tscn`。漏一处即位置漂移或新档缺字段。

## 4. 八条铁律（渲染与层次）

1. 逻辑视口恒 `640×400`，看全镇只能降 `cam.zoom`。
2. 物件按整张贴图「南角锚点」y-sort；玩家 `z_index` 平时 0，仅 `player_layer==1` 且 `pixel_overlap≥0.15` 抬到 1，**永不压 -1**。
3. 遮挡判定按实心像素的 alpha 掩膜，禁止用包围矩形（民居贴图含大片透明天空）。
4. 渐隐梯度只在 `radius→radius+edge`，洞内恒 `hole_alpha`，洞心 `HOLE_LIFT=36`。
5. 廊下 `openCells`（遮挡/层级剔除）与 `blockCells`（家具通行）不可混用。
6. 验证必须渲染级：`tools/_audit_visible.gd` 是唯一可信判据；截图前关相机平滑并硬设 `cam.position`。
7. 渐隐/对齐不靠肉眼，逐格算覆盖率，给量化结果。
8. 改地图只开 `level_editor_v2.tscn` 拖物件导 `layout_v2.json`，不改代码坐标、不截图猜坐标。

## 5. 禁止事项

- 不重构 `main.gd` 分层、不引入 Autoload 单例/组件化改写、不替换或重写 67 套自检体系、不引入新框架或依赖。
- 不修改用户已有素材与存档；不脚本覆盖 `assets/icons/`、`assets/portraits/` 下文件。
- 外部 skill 产出的美术资源不得直接进 `assets/icons/`；`pixel-search-zh` 默认禁用，仅用户当前消息点名时可用。
- 项目内脚本备份一律用 `.gd.bak` 后缀；禁止把含 `class_name` 的备份存成 `.gd`（Godot 会扫成第二个全局类并导致主程序加载失败）。
- 自检、截图、调试参数不得写真档（由 `main._save_allowed_by_cli()` 统一拦截，新增入口须加入白名单）。
- 文档不使用表格（用户需复制粘贴）；参考图/素材/截图路径一律给完整绝对路径。

## 6. 命令说明

Godot 可执行文件：`D:/像素小游戏/2026-11-11-10-44-33/tools/godot/Godot_v4.7.2-stable_win64_console.exe`
（下称 `GODOT`）。`--` 分隔符必须带，其后才是游戏自己的参数。

```bash
# 首次运行或新增贴图后导入（避免 get_width() on a null value）
GODOT --headless --path . --import

# 无 UI 逻辑自检：一次只跑一套，用 shell 循环串跑，禁止同进程多套串状态
GODOT --headless --path . -- --test
GODOT --headless --path . -- --battle-test

# 游戏截图：必须走实际渲染窗口，不能加 --headless
GODOT --path . -- --shot --shot-name=xxx.png --nosave
GODOT --path . -- --shot=full --shot-name=overview.png --nosave
```

67 个自检入口的完整清单、分组与当前遗留旧断言见 `README.md`「自检」节。

## 7. 协作口径

- 指令模糊、涉及视觉/布局或会改动用户已有内容时，先用 2~4 个具体选项（含推荐与后果）向用户确认，不自行脑补。
- 每轮改完截图给用户看；对齐类需求参照已正确的样本来做。
- 更长的历史决策与踩坑见 `HANDOFF.md` 与工作区 `.workbuddy/memory/` 日志。

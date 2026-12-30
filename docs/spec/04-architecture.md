# 04 — 项目架构及技术选型

对应评分项「项目架构及技术选型（5 分）」。本文件描述当前代码的实际架构、目录分工与选型权衡；所有结论以 `project.godot`、`main.gd`、`scripts/`、`AGENTS.md` 为证据。

## 1. 总体架构图

```text
  启动：title_screen.tscn（独立全屏标题 + 单屏建卡）
           │  user://newchar.json / user://save.json
           ▼
  ┌──────────────────────────────────────────────────────────────┐
  │  main.gd（唯一世界与数据真源，单场景架构，约 2.9 万行）          │
  │  · 地图加载 / 布局与白名单 / 传送与 _switch_map_with_loading()  │
  │  · 存档读写与 _save_allowed_by_cli() / 67 个 CLI 自检入口       │
  │  · 全局状态：时间/经济/任务/关系/敌录/装备备份 eq_backup         │
  │  · 依赖注入：register_modal_ui() 与各 UI 的回调 / provider      │
  └────┬──────────────┬──────────────┬───────────────┬────────────┘
       │ 注入数据      │ 读配表        │ 驱动          │ 编辑器同步
       ▼              ▼              ▼               ▼
  scripts/*_ui.gd   data/*.json   scripts/*_core.gd   scenes/editor/
  *hud.gd           (13 份)       battle_field.gd     level_editor*.tscn
  (不持真值)                      world_enemy.gd     + level_editor.gd
                                  iso_prop.gd        + assets/layout_*.json
       │                                  │
       ▼                                  ▼
  UI 组件层                           世界实体与渲染层
  ItemTipCard / BagHoverTip           64×32 等距瓦片 + 南角锚点 y-sort
  全屏面板 #171512 + 28×26 ×          GDShader 遮挡渐隐 / 河床 32 帧 / 岩壁 v3
```

数据流向：**真值只在 `main.gd` 与 `data/*.json`**，UI 通过注入的回调/provider 取数并显示（`register_modal_ui(ui)` 统一四层隔绝）；二级属性唯一合成入口 `scripts/actor_profile.gd:202 build_unit()`，物品分类唯一真源 `scripts/item_meta.gd` 的 `SUB_OF` / `TAG_OF` / `sub_of()` / `tag_of()`。

## 2. 目录结构与职责

- `project.godot`：640×400 视口、1280×800 窗口、`canvas_items`+`expand`、GL Compatibility、主场景 `title_screen.tscn`。
- `main.gd`：世界、数据真源、67 个 CLI 自检入口与切图调度（单场景架构，28,694 行）。
- `scripts/`：86 个系统脚本（42,932 行），按数据/战斗/世界/生活/社交/UI 分组；详见 `scripts/AGENTS.md`。
- `data/`：13 个 JSON 配表（本地另有 3 份 `.bak` 不入库）；详见 `data/AGENTS.md`。
- `assets/`：贴图、241 张图标、11 张立绘、字体、12 份 `layout_*.json`、`v2_vista_frozen.json`；详见 `assets/AGENTS.md`。
- `scenes/`：编辑器、props、battle、ui、test 场景；12 套地图布局对应 12 个 `level_editor*.tscn`（另有 `baozi_positioner.tscn`）；详见 `scenes/AGENTS.md`。
- `tools/`：离线素材管线（已入库 138 个 Node.js + 43 个 Python），两个 handoff 原包只读；详见 `tools/AGENTS.md`。
- `docs/`：设计文档、素材提示词、`skill_guardrails.md` 与 `docs/spec/` 规格基线。
- `skills/`、`review/`、`.codebuddy/`：自编工作流、分模块评审规范、CodeBuddy 规则与命令白名单。
- `render/`：运行截图与临时产物（`.gitignore` 排除）；README 展示图入库于 `docs/screenshots/`。

有效源码合计 75,305 行（排除空行与纯注释；GDScript 60,478 / JavaScript 10,334 / Python 4,411 / GDScript Shader 82，按 `README.md` 统计口径，范围为 `git ls-files` 中已跟踪的源码文件，不含备份、缓存与生成物）。

## 3. 技术选型与理由

1. **单场景 `main.gd` + provider 注入 UI，不用 Autoload 单例或 Component 化**
   - 理由：界面层不持有真值，改数据只需回 `main.gd`；避免单例互相引用造成的循环依赖，零框架成本。
   - 权衡：主脚本规模达 2.9 万行，须靠常量分组、单一能力闸门与 67 个 CLI 自检维持秩序；因此 `docs/skill_guardrails.md` 明确禁止借外部 skill 建议发起分层重构。
2. **JSON 配表驱动（13 份），不用内联大表或数据库**
   - 理由：数值与文案可 diff、可直接校对（如 `docs/物品总表.md`），不引入运行时依赖。
   - 权衡：弱类型且需处理老档缺字段，故规定「新增存档字段必须 `d.has()` 缺省可跑」，并由 `review/04-data-balance.md` 校验分类与数值真源。
3. **动态 layout JSON + `@tool` 编辑器（12 套），不用场景继承/预制体**
   - 理由：v2 地编核心，刷地表、摆物件、导出布局闭环；自定义字段（`mode/path/dungeon_level/target/landing/encounter_id/item`）随 `EXTRA_PROP_KEYS` 保真。
   - 权衡：存在四处同步成本（`main.gd PROPS` / `layout_*.json` / `level_editor.gd DEFAULT_PROPS` / `level_editor_*.tscn`），且导出前须重开编辑器，否则旧窗口会覆盖布局；由 `review/03-assets-editor-sync.md` R-E4/R-E5 守护。
4. **64×32 等距瓦片 + 南角锚点 y-sort + alpha 实心像素遮挡渐隐**
   - 理由：民居贴图含大片透明天空，用包围矩形会误挡角色；按实心像素 alpha 掩膜渐隐更准确。
   - 权衡：每帧判定开销与贴图规范绑定；玩家平时 `z_index=0`，仅 `player_layer==1` 且 `pixel_overlap≥0.15` 才抬到 1、永不压 -1；岩壁 v3 13 件实心件配径向空洞渐隐，由 `--fade-test`、`--layer-test`、`--rock-scan` 守护。
5. **零第三方测试框架的自检套件（67 个入口 / 2298 处断言）**
   - 理由：与游戏同进程共享真值、可 `--headless` 离线跑、无额外依赖，适合快速验证布局/数值/UI 约束。
   - 权衡：单例场景导致多套自检不能塞进同一进程，须 shell 逐进程串跑；4 套历史断言（`--trail-test`、`--shop-test`、`--map-switch-test`、`--economy-test`）仍待同步到现行口径，见 `review/05-cli-selfcheck.md` R-T3/R-T4。
6. **GL Compatibility 渲染后端 + 单个 GDShader**
   - 理由：兼容低配与 headless 自检；遮挡渐隐与门泛白统一走洞参数 shader，门专属 `fill=0 / wide=1.0 / edge_span=2 / halo=0.50` 只留约 1 逻辑像素细白边。
   - 权衡：茅屋门层 `z_index` 必须为 0（与房子同层按子节点顺序绘制），设 1 会让门前角色被门板压住；`--hut-test` 同时断言门层与无仿射剪切。

## 4. 关键扩展路径

- **新增地图/秘境**：按 `assets/layout_bandit_trail.json` + `scenes/editor/level_editor_bandit_trail.tscn` + `main.gd` 入口/出口 + `world_enemy.gd` 模式 + `--trail-test` 执行；详见 `skills/iso-asset-sync/SKILL.md`。
- **新增素材**：画风与 transform 核验 → 四处同步 → 重开编辑器导出 → 配套自检 → 带窗口截图核对；详见 `review/03-assets-editor-sync.md`。
- **新增 UI 面板**：实底 `#171512` + 右上 28×26「×」+ `register_modal_ui(ui)` 一次接入四层隔绝；悬停卡复用 `ItemTipCard`；详见 `review/02-ui-save-compat.md`。

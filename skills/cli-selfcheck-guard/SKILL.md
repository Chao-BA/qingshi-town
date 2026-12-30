---
name: cli-selfcheck-guard
version: "1.0.0"
author: 青石镇 · 等距 项目维护者
project: "青石镇 · 等距 (Godot 4.7.2)"
description: 在「青石镇 · 等距」中串跑无 UI 的 CLI 自检、截图与导入命令，并在前后保护 user://save.json 真档不被测试写入的可复用流程。
scope:
  - main.gd
  - scripts/
  - data/
  - scenes/
  - render/
triggers:
  - 改完代码要跑自检 / 回归全套 CLI 自检
  - 批量串跑多个 --xxx-test
  - 截游戏模式新图给评审或 README 用
  - 自检报告 fails>0，需判断是新引入还是历史旧断言
  - 发现存档被自检改写 / 装备丢失
tools:
  - Godot 4.7.2 stable win64 console
  - Bash / PowerShell（顺序串跑单进程）
  - md5sum（存档一致性校验）
inputs:
  - 工程绝对路径与存档绝对路径（见第 1 节真值）
  - 待跑的自检入口列表（README「自检清单」8 组共 67 个）
outputs:
  - 每个自检的 fails 数与失败明细
  - 跑前/跑后一致的存档 md5
  - render/ 下按 --shot-name 命名的当前游戏模式截图
complexity: multi-step-with-branches
---

# CLI 自检串跑与真档保护

本项目 67 个自检入口全部由 `main.gd` 分发，零第三方测试框架、支持 `--headless`。因为 `main.gd` 是单例场景且持有真档读写，串跑方式和存档保护必须按固定流程，否则会出现状态串染或玩家装备被清空。

## 0. 环境真值（不要用记忆猜路径）

- 工程：`C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game`
- Godot 4.7.2：`D:/像素小游戏/2026-11-11-10-44-33/tools/godot/Godot_v4.7.2-stable_win64_console.exe`（Git Bash 写作 `/d/像素小游戏/2026-11-11-10-44-33/tools/godot/Godot_v4.7.2-stable_win64_console.exe`）
- 真档：`C:/Users/Nitongle/AppData/Roaming/Godot/app_userdata/青石镇 · 等距/save.json`，基准 md5 `2c670ca16266f6046250284bffee7a7f`
- 逻辑视口 640×400、窗口 2×；改代码后须重开游戏窗口才生效

## 1. 决策分支

1. **只改了一个模块** → 单跑对应的 1~2 个自检，不跑全套。
2. **改了 `main.gd` 全局逻辑 / 存档 / 布局** → 按第 3 节顺序串跑核心自检组。
3. **需要截图** → 走第 4 节带窗口命令，禁止 `--headless`。
4. **出现 `fails>0`** → 先按第 5 节核对 4 套已知旧断言残留，再定位是否本轮引入。
5. **存档 md5 变化 / 玩家装备丢失** → 立即执行第 6 节恢复流程。

## 2. 命令白名单与禁止模式

允许：

- `godot --headless --path . -- --import`（PNG 缺 `.import` 时刷新）
- `godot --headless --path . -- --<flag>`（单个逻辑自检，带 `--` 分隔符）
- `godot --path . -- --shot ... --nosave`（带窗口截图）
- `godot --path . -- --shot=full --shot-name=... --nosave`（俯瞰全镇）
- `godot --headless --path . -- --tileset-test`（重跑 `tools/gen_tileset.js` 后必跑）

禁止：

- `--headless` 加 `--shot`：`await RenderingServer.frame_post_draw` 不推进，挂死不出图
- 同一条命令传两个 `--shot`（`--shot` 与 `--shot=full` 互斥）
- 多个 `--xxx-test` 塞进同一个进程（单例场景状态串染）
- 任何会写 `user://save.json` 的自检；`_save_allowed_by_cli()` 必须拦住 CLI 写真档
- 项目内 `.gd` 备份文件含 `class_name`，会触发全局类冲突

## 3. 步骤一：串跑前的存档快照与串跑方式

先取 md5，再用 shell `for` 循环**逐进程**串跑，每个进程只带一个自检入口：

```bash
cd "C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game"
SAVE="C:/Users/Nitongle/AppData/Roaming/Godot/app_userdata/青石镇 · 等距/save.json"
GODOT="/d/像素小游戏/2026-11-11-10-44-33/tools/godot/Godot_v4.7.2-stable_win64_console.exe"
md5sum "$SAVE"
for t in --test --save-test --derived-test --level-test --day-test --bag-test --battle-test --v2-vista-test; do
  echo "### $t"
  timeout 120 "$GODOT" --headless --path . -- "$t" 2>&1 | grep -iE "fails=|ERROR|SCRIPT ERROR"
done
md5sum "$SAVE"
```

自检入口清单见 `README.md`「自检清单」，按基础与存档、成长与数值、时间与经济、任务与社交、采集与制作、战斗与敌人、场景构件、界面与反馈 8 组分类，已与 `main.gd` 逐个核对一致（67 个）。

## 4. 步骤二：截图（当前游戏模式）

截图一律带渲染窗口且带 `--nosave`：

```bash
"$GODOT" --path . -- --shot --shot-name=README_town_closeup.png --at=29,25 --nogrid --nosave
"$GODOT" --path . -- --shot=full --shot-name=README_town_overview.png --nosave
```

面板截图可直接组合入口：`--bag`、`--bag-tab=关系 --rel-all --rel-sel=wangshe`、`--shop-ui=wangshe`、`--battle-bag`、`--battle-punch-shot=left|right`。截图落 `render/`，交付时用完整绝对路径；README 展示图放 `docs/screenshots/`。

## 5. 步骤三：失败判定（已知的 4 套旧断言）

以下自检存在历史遗留断言，与当前实现不一致，**不是本轮改动引入**，在报告里如实标注，不要为了凑 `fails=0` 去回退功能或改业务口径：

- `--trail-test`：仍按旧 16×18 尺寸断言，当前山寨后山秘境已扩展。
- `--shop-test`：旧 27 项掉落断言。
- `--map-switch-test`：旧 2 项 v2 野狗 / 进门牌断言。
- `--economy-test`：旧 4 项行囊 / 天赋断言。

其余核心自检应以 `fails=0` 为通过标准。看到 `SCRIPT ERROR` 时优先检查 `.import` 是否刷新、备份 `.gd` 是否造成全局类冲突、动态 `get()` 是否用了 `String()` 构造（Godot 4.7 需 `str()`）、`Vector2i` 是否误调不存在的 `dot()`。

## 6. 步骤四：真档保护与恢复

- `main.gd` 的 `_save_allowed_by_cli()` 负责拦住 `--test` / `--shot` / `--fade-test` 等入口写真档；老档槽位迁移曾调用 `equipment.reset()` 清空主角装备，现由 `eq_backup: Dictionary = equipment.to_dict()` 在测试后 `from_dict()` + `_apply_wear()` 还原。
- 每次自检或截图前后各记一次 md5。若不一致：
  1. 停止后续自检，避免二次覆盖。
  2. 从最近备份恢复（`save.json.bak-*` 或用户自存），核对 9 个装备槽齐全。
  3. 定位是哪个 CLI 入口绕过了 `_save_allowed_by_cli()`，修复后再继续。
- 任何涉及真档的手动操作前先复制一份带时间戳的 `.bak`。

## 7. 交付口径

报告每个入口的 `fails` 数、存档 md5 是否一致、截图完整绝对路径；不要笼统写「全部通过」而掩盖第 5 节的 4 套旧断言。本流程与 `.codebuddy/commands.json` 的命令白名单、`AGENTS.md` 的禁止事项同源，改命令口径须三处同步。

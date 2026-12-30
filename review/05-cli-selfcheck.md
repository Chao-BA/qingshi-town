# 05 — CLI 自检套件与真档保护评审

适用文件：`main.gd` 的自检分发段、`scripts/` 各测试函数、`.codebuddy/commands.json`、`skills/cli-selfcheck-guard/SKILL.md`、`README.md` 自检清单。加载时机：新增/修改自检入口、CI 配置或截图命令时。关联规约：`skills/cli-selfcheck-guard/SKILL.md`、`AGENTS.md`。

## R-T1 自检入口清单与代码一致（P1）

检查 `README.md`「自检清单」「.codebuddy/context.json」中记录的自检入口数是否与 `main.gd` 一致。

通过标准：当前 67 个 CLI 自检入口、8 个领域分组、2298 处 `fails += 1` 断言，集合与 `main.gd` 逐个比对 0 差异；新增入口须同步 README 与 context.json。
判定命令：`python -c` 提取 `re.findall(r'"(--[a-z0-9-]+)', main.gd)` 中 `-test|-scan` 结尾项，与 README 集合做对称差，应为 `[]`。

## R-T2 断言实质性与禁止占位（P0）

检查每个自检是否真的校验行为，而非空测试文件或 `assert True` 占位。

通过标准：每个入口有明确覆盖对象、断言带实际状态比较（数量、坐标、存档字段、属性公式、面板尺寸等）；无复制粘贴的同质化假断言。
反例：新增 `--foo-test` 只打印 `OK` 或 `fails += 0`。

## R-T3 单进程单套与 `--` 分隔符（P1）

检查新增自检分发与调用方式是否避免串状态。

通过标准：自检参数在 `--` 之后传给游戏；一次只跑一套，多套用 shell `for` 循环逐进程串跑；零第三方测试框架、可 `--headless` 执行。
反例：`godot --headless --path . -- --test --shop-test --day-test` 塞进同一进程（`main.gd` 是单例场景，会互相串状态）。

## R-T4 历史旧断言的如实判定（P1）

检查评审报告是否把 4 套已知旧断言误判为本轮引入，或反过来掩盖 failures。

已知残留（与当前实现不一致，非本轮改动）：
- `--trail-test`：旧 16×18 尺寸断言；
- `--shop-test`：旧 27 项掉落断言；
- `--map-switch-test`：旧 2 项 v2 野狗 / 进门牌断言；
- `--economy-test`：旧 4 项行囊 / 天赋断言。

通过标准：其余核心自检应 `fails=0`；报告如实列出旧断言，不为了凑全绿回退功能或改业务口径；后续应把 4 套断言更新到现行口径。

## R-T5 截图链路正确性（P1）

检查截图自检与交付是否走带渲染窗口的 Godot。

通过标准：`godot --path . -- --shot ... --nosave` 或 `--shot=full --shot-name=... --nosave`；`--headless` 只用于逻辑自检（`_capture()` 的 `await RenderingServer.frame_post_draw` 在 headless 下不推进会挂死）；`--shot` 与 `--shot=full` 互斥；截图落 `render/`，README 展示图放 `docs/screenshots/`。
反例：用 `--headless --shot` 跑批量截图并等待出图。

## R-T6 真档 md5 保护（P0）

检查自检前后是否核对存档 md5，且 `_save_allowed_by_cli()` 未被绕过。

通过标准：真档 `C:/Users/Nitongle/AppData/Roaming/Godot/app_userdata/青石镇 · 等距/save.json` 跑前跑后均为 `2c670ca16266f6046250284bffee7a7f`；所有 CLI 入口受 `save_enabled = _save_allowed_by_cli()` 保护；有 `.bak` 恢复路径与 `eq_backup` 装备还原。
反例：自检里直接调 `save_game()` 覆盖玩家真档。

## R-T7 CI 与覆盖率佐证（P2）

检查是否有 CI 配置串跑核心自检、是否产出覆盖率或测试报告文件。

当前状态：仓库尚无 CI 配置与覆盖率报告（评分第 (2) 项档内取上限的缺口）。建议加 `.github/workflows/selfcheck.yml`，按 R-T3 逐进程串跑核心自检并校验存档未被写出；此项属增量改进，不阻断现有评审。

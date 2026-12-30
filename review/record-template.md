# 评审记录模板

每次评审复制本模板到 `review/records/YYYY-MM-DD-<主题>.md` 填写；没有文件路径或命令输出佐证的条目写「未找到证据」，不得按通过计。

## 1. 输入与范围

- 评审日期：
- 输入形式：本地 Git 仓库 / 含 `.git` 压缩包 / 纯压缩包
- 提交号与工作区状态：
- 本次改动范围（文件列表）：
- 加载的分模块规范：`01-architecture-gdscript.md` / `02-ui-save-compat.md` / `03-assets-editor-sync.md` / `04-data-balance.md` / `05-cli-selfcheck.md`
- 真档 md5（跑前 / 跑后）：

## 2. 检查项结论

对每条命中的检查项按格式记录，只写本次加载过的模块：

- 编号 `R-xx`｜等级 `P0/P1/P2`｜结论 `通过 / 需改 / 未找到证据`
  - 证据：文件路径 + 行号，或命令输出摘要
  - 问题与改法（若需改）：具体位置、期望行为、建议修改

示例（取自本项目已核实的口径，仅示范写法）：

- `R-A3`｜P0｜通过
  - 证据：`scripts/actor_profile.gd:202 static func build_unit()`，`:10` 注释明确 mob/elite/boss 全部走六维公式；`scripts/AGENTS.md:29` 同步该约束。
- `R-E4`｜P0｜需改
  - 证据：`assets/layout_v2.json` 新增物件 X，但 `scenes/editor/level_editor_v2.tscn` 无对应节点。
  - 改法：补 tscn 节点并同步 `main.gd PROPS` 与 `level_editor.gd DEFAULT_PROPS`，导出前重开编辑器。

## 3. 文档与代码一致性核验

逐项核对并列出不一致处（不得作为有效证据）：

- `README.md` 规模数字、自检清单、目录分工、截图
- `AGENTS.md` 与子目录 `AGENTS.md`
- `.codebuddy/context.json` 与 `.codebuddy/commands.json`
- `HANDOFF.md` / `PROJECT_STATE.md`（较早章节可能落后于代码，以代码和最新日志为准）
- `skills/README.md` 与 `review/README.md` 索引指向的文件是否齐全

## 4. 汇总

- P0 阻断项数：
- P1 必改项数：
- P2 建议项数：
- 结论：通过 / 需改后重审
- Top 3 改进建议（按提分或降风险排序，写明文件路径证据）：

## 5. 与课程设计评分项的对应

评审规范本身对应评分提示词第 (6) 项「评审」：`review/` 有工程评审规范得 5 分，分模块/分场景拆分 + 索引文件 + 可操作检查项/判定标准/示例得满 10 分。本目录不代替其他评分项的证据；涉及代码工作量、测试覆盖、规格文档、skills、AI 代理配置、安全扫描时，仍按各自真实文件给证据。

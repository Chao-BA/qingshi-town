# 项目自编 Skill 索引

本目录存放「青石镇 · 等距」项目专属的可复用工作流，遵循 `skills/<skill-name>/SKILL.md` 命名约定，带 YAML 元信息、适用目录、触发词、工具编排、条件分支与故障排查。内容全部取自本仓库真实代码、布局、路径与硬约定，不是泛化模板；与 `AGENTS.md`、`.codebuddy/rules/`、`docs/skill_guardrails.md` 同源。

- `iso-asset-sync/SKILL.md` — 等距新素材接入与四处同步：画风与 transform 硬约束、按素材类型的决策分支、离线处理、`main.gd PROPS` / `layout_*.json` / `level_editor.gd DEFAULT_PROPS` / `level_editor_*.tscn` 四处同步、编辑器重开、配套自检与渲染截图核对。
- `cli-selfcheck-guard/SKILL.md` — CLI 自检串跑与真档保护：环境真值、命令白名单与禁止模式、单进程串跑、带窗口截图、4 套已知旧断言判定、存档 md5 前后校验与恢复。

新增自编 skill 时，先确认内容与本项目实际文件一致，再在本索引补一行；外部第三方 skill 不放入本目录。

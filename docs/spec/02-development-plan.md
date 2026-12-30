# 02 — 开发计划与进度看板

对应评分项「开发计划（5 分）」。本文件给出基于仓库 `git log` 的真实里程碑、迭代节奏、任务拆解与当前看板状态；不虚构甘特图或未来排期承诺。状态与 `README.md`「未实现 / 待办」一致。

## 1. 里程碑（证据：`git log --format="%h %ad %s" --date=short`）

- **M1 原型与版本库建立（11-21 前）**：建立 Godot 工程、等距地图与基础角色/物件；提交 `53c7dfa`（遮挡改按贴图实心像素判定）、`61936a8`（墙根穿模修复）；11-21 新增 `HANDOFF.md`（`8777f4c`）并将 `render/` 与导入缓存移出版本库（`ae697f1`）。
- **M2 公开仓库基线（12-02）**：`69aa172` 建立基线；`1ed8ac2` 收纳成品贴图/图标/立绘/字体；`c14d57c` 补齐全部游戏逻辑与 UI 源码；`85e5278` 纳入素材管线与调试脚本；`ad54f1b` 补 README / LICENSE / 截图与设计文档；`f689988` 说明 `assets/raw` 不入库；`0091df5`、`928142c` 完善 `.gitignore`。累计 74 次提交。
- **M3 世界扩展与地编体系（12 月上中旬，工作区迭代）**：v2 新镇 2302 格贴图区白名单、12 套 `layout_*.json` 与 12 个地图编辑器、河床 32 帧水体、岩壁 v3、5×5 茅屋房门一体与 4 间独立室内、遮挡渐隐与层次铁律。证据：`assets/v2_vista_frozen.json`、`assets/layout_*.json`、`scenes/editor/level_editor*.tscn`、`AGENTS.md` §4、`README.md`「已实现」。
- **M4 数值、经济与生活闭环（12 月中下旬）**：209 件物品三级标签、7 NPC 圆盘交互与私物偷窃、秤式交易、伐木/采矿/采药/捕鱼、锻造/制衣/烹饪/炼丹；`docs/物品总表.md`。证据：`data/*.json`、`scripts/item_meta.gd`、`scripts/fishing_ui.gd`、`scripts/craft_db.gd`。
- **M5 地图、战斗与秘境样板（12 月下旬）**：沧澜州 13 节点古地图与黑风寨↔青石镇快速传送、22×20 真瓦片战场与真敌人 AI、朱瑶左右对称挥拳、战斗背包图标格、主界面两行状态牌与圆形时辰钟、山寨后山 L15 自由探索秘境。证据：`scripts/map_ui.gd`、`scripts/battle_field.gd`、`scripts/clock_hud.gd`、`scripts/world_enemy.gd`、`assets/layout_bandit_trail.json`、`README.md`「已实现」。
- **M6 工程规范与评审材料补齐（12-30）**：按《软件工程课程设计》评分提示词逐项补齐 README 同步、5 张实机截图、根与子目录 `AGENTS.md`、`.codebuddy/rules/`、2 份自编 skill、`review/` 分模块规范与规格文档。证据：`README.md`、`docs/screenshots/`、`AGENTS.md`、`.codebuddy/context.json`、`skills/README.md`、`review/README.md`、本目录。

> 说明：M3~M6 的日常工作发生在当前工作区，尚未逐次提交到 Git（工作区有大量未提交文件）；里程碑以文件、配置和日志的实际内容为证据，提交号仅用于 M1/M2 已入库部分。

## 2. 迭代节奏

项目采用「**横向扩内容 → 纵向打磨**」的迭代顺序，每轮固定四步：

1. 用户提出具体视觉/玩法需求；涉及视觉或布局歧义时先用 2~4 个具体选项澄清（见 `docs/skill_guardrails.md`、`skills/iso-asset-sync/SKILL.md`）。
2. 按真源改动：`main.gd` 数据真源 → `data/*.json` → `scripts/` 系统模块 → `assets/` 与 `scenes/editor/` 四处同步。
3. 跑对应 CLI 自检（单进程单套，前后核对真档 md5）并用带窗口 Godot 截图核对效果。
4. 交付时给用户完整绝对路径的截图，记录变更到工作日志与 `AGENTS.md` / `README.md`（口径变化同步）。

## 3. 任务拆解与当前看板

### 已完成

- 标题场景与建卡、单存档与老档迁移、自检禁写真档（`--title-test`、`--save-test`）
- v2 新镇与 2302 格贴图白名单、12 套地图与编辑器同步、河床水体与岩壁 v3
- 主界面两行状态牌、圆形时辰钟、五枚图标与追踪 HUD；全屏面板统一与 `ItemTipCard`
- 人物属性公式链、行囊七页、商店/交易/偷窃、好感与关系页、任务与记事页
- 伐木/采矿/采药/捕鱼与四类合成、沧澜州地图与两处已开放快速传送
- 22×20 战斗棋盘与真敌人、G 键隐格线、朱瑶对称挥拳、战斗背包图标格
- 山寨后山 L15 秘境样板（`chase / guard / patrol` + 视野半平面 + 锁级）
- 工程规范材料：README 与实机截图、AGENTS 六份、CodeBuddy 五规则、自编 skill 两份、review 七份

### 进行中 / 近期优先

- 废弃矿洞 L25 / 码头货栈 L40 按「山寨后山 L15」样板改造（替换三石碑多波次临时实现）
- 4 套历史自检旧断言同步到现行口径：`--trail-test`（旧 16×18）、`--shop-test`（旧 27 项掉落）、`--map-switch-test`（旧 2 项 v2 断言）、`--economy-test`（旧 4 项断言）
- 补 CI 配置串跑核心自检并校验真档 md5（评分项 (2) 档内取上限佐证）

### 待办（对齐 `README.md`「未实现 / 待办」）

- 沧澜州地图其余 11 个节点尚未开放快速传送
- 招募、拜师、情缘、势力声望页、江湖手札；淮陵城与八大势力（大地图层面）
- 人物素材缺口 4 张：沈观澜 `enemy_shenguanlan.png`、`enemy_shenguanlan_sheet.png`、`portraits_battle/shenguanlan_right.png`；陈大山 `portraits/dashan.png`
- 安全扫描工具真实输出（SAST / SCA / 密钥 / 提示词注入）

## 4. 计划与需求的对应

- M1~M2 覆盖 FR-01、FR-02、NFR-03/04；
- M3 覆盖 FR-02、FR-03、NFR-01/02；
- M4 覆盖 FR-04~FR-08、FR-12；
- M5 覆盖 FR-09~FR-11、FR-10 与秘境样板；
- M6 覆盖 NFR-05、NFR-06。

逐条需求证据见 `docs/spec/01-requirements.md`。

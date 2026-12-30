# 01 — 需求分析

对应评分项「需求分析（5 分）」。本文档记录「青石镇 · 等距」当前版本的用户故事、用例、功能需求、非功能需求与需求追溯矩阵；每条需求都指向仓库内可核查的实现文件与 CLI 自检入口。

## 1. 项目定位

单玩家等距武侠 RPG，以「青石镇」为起点，围绕人物养成、市井交易、生活采集、社交关系与回合战斗展开。逻辑视口 640×400（窗口 2× 为 1280×800），等距格 64×32，默认地图为 `v2` 新镇；`v1` 旧镇冻结只作回归对照。

## 2. 用户故事

- **US-01（新玩家）**：作为玩家，我希望从独立标题页建卡开始，按六维、武器、天赋与道具决定开局流派，进入青石镇后能立刻拿到新手礼包，不必读说明就能用 WASD 移动、F 交互。
  - 证据：`scenes/ui/title_screen.tscn`、`scripts/title_screen.gd`、`main.gd` 建卡与新游戏礼包分发。
- **US-02（成长玩家）**：作为玩家，我希望打怪、做任务与采集都能带来可感知成长，属性与二级数值由统一公式推导，加点与装备立刻反映到面板与战斗。
  - 证据：`scripts/level.gd`、`scripts/actor_profile.gd:202 build_unit()`、`scripts/derived_stats.gd`、`scripts/equipment.gd`。
- **US-03（市井玩家）**：作为玩家，我希望与 7 位 NPC 闲聊、送礼、秤式议价、买卖、查看关系，甚至在特定条件下偷取私物，并让好感、声望与铜钱互相影响。
  - 证据：`main.gd _ring_actions_for()`、`scripts/trade_ui.gd`、`scripts/shop_db.gd`、`scripts/relationship.gd`、`scripts/steal_ui.gd`、`data/npc_bags.json`。
- **US-04（生活玩家）**：作为玩家，我希望伐木、采矿、采药、捕鱼与锻造/制衣/烹饪/炼丹形成生活循环，捕鱼还受打猎等级、鱼竿品质与浅滩/深水鱼种池影响。
  - 证据：`scripts/chop_ui.gd`、`scripts/mine_ui.gd`、`scripts/herb_ui.gd`、`scripts/fishing_ui.gd`、`scripts/craft_db.gd:412 evaluate()`、`scripts/alchemy_db.gd:380 evaluate()`。
- **US-05（探索玩家）**：作为玩家，我希望在青石镇、后山、独立茅屋室内与山寨后山秘境之间自由穿行，在沧澜州古地图上查看势力阵营并花少量体力与铜钱快速传送到已开放节点。
  - 证据：`main.gd _switch_map_with_loading()`、`assets/layout_*.json`、`scripts/map_ui.gd`、`TRAVEL_TARGETS`。
- **US-06（战斗玩家）**：作为玩家，我希望在 22×20 真等距战场与真敌人交手，能选技能、走位、用背包药物、按 G 隐藏格线，且朱瑶左右挥拳动作对称并始终停在格心。
  - 证据：`scripts/battle_field.gd`、`scripts/battle_core.gd`、`scripts/enemy_ai.gd`、`scripts/status_effects.gd`、`assets/player_attack_left.png`、`assets/player_attack_sym.png`。
- **US-07（维护者）**：作为项目维护者，我希望改动后能用零依赖 CLI 自检快速回归，且所有自检与截图绝不覆盖玩家真档；新增素材能按固定四处同步流程接入而不出现「编辑器对、游戏错」。
  - 证据：`main.gd` 67 个自检入口、`_save_allowed_by_cli()`、`skills/iso-asset-sync/SKILL.md`、`skills/cli-selfcheck-guard/SKILL.md`。

## 3. 关键用例

- **UC-01 新游戏建卡**：进入标题页 → 选「新游戏」→ 分配 15 点六维（主角单项 ≤6）→ 选武器（熟练 +10）→ 天赋三选二 → 道具 10 选 2 → 写 `user://newchar.json` → 进青石镇发新手礼包。主路径见 `--title-test`。
- **UC-02 城镇探索与传送**：出生在 `(25,25)` → 行至青石镇↔后山传送格 `(51,10)/(52,10)` → 走 `_switch_map_with_loading()` 过场 → 落点后山；地图 UI 选黑风寨 → 判体力 ≥10、铜钱 ≥20 → 扣费并切 `bandit_trail (7,15)`，不足则不扣不切。见 `--map-switch-test` 与 `--map-ui-test`。
- **UC-03 茅屋进出**：在 v2 `(40,16)` 茅屋门前 `doorCells=[[-3,1],[-2,1],[-1,1]]` 按 F → 进独立室内 `layout_hut.json` → 踩 `(4,10)/(5,10)` 传送格或出门牌 → 经 `hut_return` 回门外原格。
- **UC-04 捕鱼结算**：岸边 8 渔点按 F → 抛竿等咬钩 → 绿区提竿 → 鱼落 8 个收获格（不入包）→ 满 8 格或按 × 一次性入包、给 `hunt` 经验、解锁鱼菜、存档。见 `--fishing-test`、`--fishing-zone=deep|shallow`。
- **UC-05 秘境探索与战斗**：后山 `(7,6)` 山寨后山碑 → 进 `bandit_trail (7,15)` → 避开 patrol 守卫正面视野或从背后绕行 → 贴身/guard/F 触发锁定等级战斗 → 胜后记录 `enemy_seen`/`enemy_kills` → 出口 `(7,16)` 回后山 `(7,5)`。见 `--trail-test`。
- **UC-06 读老档兼容**：加载缺新字段的历史 `save.json` → 按 `d.has("x")` 回落开局值 → 不报错、不清档、不丢装备槽；自检前后存档 md5 一致。见 `--save-test`。

## 4. 功能需求（FR）与追溯矩阵

每条格式为「需求 → 实现证据 → 验证入口」。

- **FR-01 标题、建卡与单存档**：`scenes/ui/title_screen.tscn`、`scripts/title_screen.gd`、`scripts/save_game.gd`、`main.gd` → `--title-test`、`--save-test`
- **FR-02 等距世界与遮挡层次**：`main.gd`、`scripts/iso_prop.gd`、`assets/tiles_ground.png`、`assets/v2_vista_frozen.json` → `--fade-test`、`--layer-test`、`--v2-vista-test`
- **FR-03 地图布局与编辑器同步**：`assets/layout_*.json`、`scenes/editor/level_editor*.tscn`、`scenes/editor/level_editor.gd` → `--map-switch-test`、`--tileset-test`、`--hut-test`
- **FR-04 人物属性与成长**：`scripts/actor_profile.gd`、`scripts/derived_stats.gd`、`scripts/level.gd`、`scripts/profile.gd`、`data/actor_profiles.json` → `--derived-test`、`--level-test`、`--profile-test`
- **FR-05 物品、行囊与七页 UI**：`scripts/item_db.gd`、`scripts/item_meta.gd`、`scripts/inventory.gd`、`scripts/inventory_ui.gd`、`scripts/item_tip_card.gd`、`data/items.json` → `--kind-test`、`--use-test`、`--quota-test`
- **FR-06 商店、交易与偷窃**：`scripts/shop_db.gd`、`scripts/shop_ui.gd`、`scripts/trade_ui.gd`、`scripts/steal_ui.gd`、`data/shops.json`、`data/npc_bags.json` → `--shop-test`、`--trade-test`、`--steal-test`
- **FR-07 好感、关系、任务与记事**：`scripts/relationship.gd`、`scripts/quest_db.gd`、`scripts/journal.gd`、`scripts/journal_ui.gd`、`scripts/journal_log.gd` → `--relationship-test`、`--quest-test`、`--journal-test`、`--killquest-test`
- **FR-08 生活采集与合成**：`scripts/chop_ui.gd`、`scripts/mine_ui.gd`、`scripts/herb_ui.gd`、`scripts/fishing_ui.gd`、`scripts/craft_db.gd`、`scripts/alchemy_db.gd`、`data/craft.json` → `--chop-test`、`--mine-test`、`--herb-test`、`--craft-test`、`--fishing-test`
- **FR-09 武学、武道与天赋**：`scripts/martial.gd`、`scripts/wudao.gd`、`scripts/talent_db.gd`、`data/martials.json`、`data/talents.json` → `--martial-test`、`--wudao-test`
- **FR-10 真敌人战斗与状态 AI**：`scripts/battle_field.gd`、`scripts/battle_core.gd`、`scripts/enemy_db.gd`、`scripts/enemy_ai.gd`、`scripts/status_effects.gd`、`data/enemies.json` → `--battle-test`、`--battle-ui-test`、`--ai-test`、`--encounter-test`
- **FR-11 沧澜州地图与快速传送**：`scripts/map_ui.gd`、`main.gd TRAVEL_TARGETS` → `--map-ui-test`、`--map-switch-test`
- **FR-12 河床水体与岩壁 v3**：`scripts/riverbed_common.gd`、`assets/rock_wall/`、`tools/riverbed_handoff/`、`tools/rock_wall_handoff/` → `--riverbed-test`、`--rock-scan`

## 5. 非功能需求（NFR）

- **NFR-01 真档安全**：任何 CLI 自检与截图不得写 `user://save.json`，由 `main.gd _save_allowed_by_cli()` 统一拦截，前后 md5 校验一致。证据：`main.gd:14208`、`review/05-cli-selfcheck.md` R-T6。
- **NFR-02 老档向前兼容**：新增存档字段一律 `d.has()` 保护并回落开局值。证据：`review/02-ui-save-compat.md` R-U5。
- **NFR-03 零运行时依赖**：仅 Godot 4.7.x 自带模块、GDScript 与 JSON，无第三方插件、无外部框架、无网络请求。证据：`project.godot`、`README.md`「运行」。
- **NFR-04 固定视口与等比呈现**：逻辑 640×400、窗口 1280×800（`canvas_items` + `integer`），全屏只放大倍率不多露地图。证据：`project.godot`、`AGENTS.md` §1、八条铁律第 1 条。
- **NFR-05 可离线复现与回归**：67 个 CLI 自检零框架依赖，单进程单套 `--headless` 可跑，截图走带窗口命令。证据：`README.md`「自检清单」、`review/05-cli-selfcheck.md`。
- **NFR-06 可维护的文档与工程痕迹**：规约、评审规范、自编 skill 与代码同步，文档与代码不符须列为无效证据。证据：`AGENTS.md`、`review/README.md`、`skills/README.md`、本目录。

# 04 — 配表与数值口径评审

适用文件：`data/*.json`、`scripts/item_meta.gd`、`scripts/actor_profile.gd`、`scripts/craft_db.gd`、`scripts/alchemy_db.gd`、`main.gd` 的商店/委托/交易逻辑。加载时机：改物品、武学、天赋、 NPC、商店、掉落、配方或战斗数值时。关联规约：`data/AGENTS.md`、`scripts/AGENTS.md`。

## R-D1 配表分工与消费方一致（P1）

检查 `data/` 下 JSON 是否各归其位、无重复真源。

真源对照：`items.json` 物品主表（约 199+ 件）、`item_stats.json` 装备/属性数值、`actor_profiles.json` 人物与 `six_table` 建卡制、`enemies.json` 敌人库与编队、`martials.json` 武学、`talents.json` 天赋、`npcs.json` 与 `npc_interact.json` NPC 与交互、`npc_bags.json` NPC 私物、`shops.json` 商店、`craft.json` 配方、`quality.json` 品质档；`.bak-*` 仅作历史备份，不被运行时读取。
反例：在 `main.gd` 内联写一张物品价格表，与 `shops.json` 冲突。

## R-D2 物品三级标签与分类真源（P0）

检查物品用途、大类、细类是否只由 `scripts/item_meta.gd` 决定，行囊/图鉴/战斗背包/商店三处同步。

通过标准：`SUB_OF`（:230）、`TAG_OF`（:381）、`sub_of()`（:651）、`tag_of()`（:684）是唯一分类真源；配方道具按细类共用图，工作台/烹饪/炼丹列表用 `ItemDB.icon(out_id)` 产出物自身图；禁止脚本覆盖用户素材。
历史口径：小型飞刀、毒液针管与四张符纸已改「消耗品·其他」，战斗 UI 删暗器按钮、图鉴同步；4 把鱼竿全归「其他·其他」。
反例：新增符纸时在 UI 硬写 `tag="暗器"`。

## R-D3 属性与成长口径（P0）

检查人类角色与 NPC 的属性合成是否统一。

通过标准：人类（含人类敌人）一律「15 点起手 + 每级 1 点」；主角单项上限 6、L20 NPC 放宽 10；二级属性全部经 `actor_profile.build_unit()` 合成，禁止另写派生公式；经验来源接入等级系统，杀敌委托 `{"kill":id,"count":n}` 读 `enemy_kills`。
反例：给山贼头目手工填一套脱离六维公式的血量。

## R-D4 NPC 交互与偷窃口径（P1）

检查 NPC 圆盘与交互优先级是否按现行口径。

通过标准：树下老者只 F 对话（`LOW_TIER_NPCS`）；其余 6 人圆盘固定 `1闲聊 → 2秤式交易 → 3送礼 → 4查看 → 5商店 → 6+额外`，真源 `main._ring_actions_for()`；私物 `data/npc_bags.json`，5 人按天补货（`npc_bags_last_day` 缺字段视为需补）；偷窃按 E、绿 1 / 金 2、收手冷却 `STEAL_COOLDOWN_DAYS=2`、被发现禁偷 `STEAL_CAUGHT_DAYS=7`、每次点击警觉 `STEAL_ALERT_PER_ATTEMPT=1`。
反例：为某个 NPC 单独写一份圆盘动作列表，绕过 `_ring_actions_for()`。

## R-D5 交易与经济联动（P1）

检查秤式交易与地图快速传送是否按既定数值。

通过标准：交易占便宜 > 对方估值 30% 直接拒绝；让利每 10 估值 +1 好感（单笔封顶 +10）；占便宜每 10 估值 -1 好感、每 15 -1 声望；地图传送 `TRAVEL_COST_STAMINA=10`、`TRAVEL_COST_COIN=20`，`TRAVEL_TARGETS` 中 `qingshi→v2(51,51)`、`heifeng→bandit_trail(7,15)`。
反例：只改 UI 上显示的费用，不改 `TRAVEL_COST_*` 常量。

## R-D6 战斗与敌人数值（P1）

检查敌人抗性、状态与招式数值是否与配表一致。

通过标准：8 敌人五行抗性 ×1.2 / 0.8；`actor_profiles.json.six_table` 建卡制；头目转阶段、精英回撤、招式 cd；敌人录按势力+实力，`enemy_seen` / `enemy_kills` 入档；`world_enemy.gd` 的 `mode=chase|guard|patrol` 缺省 chase 保证后山原版零回归，patrol 沿 `path` 往返、`vision_range` 正面半平面视野，超出 `lose_range` 回巡逻，`dungeon_level` 锁级经 `_start_enemy_battle(..., forced_level)` 生效。
反例：在秘境里直接给巡逻兵改血量而不走 `dungeon_level`。

## R-D7 合成与捕鱼判定（P2）

检查生产与小游戏的判定是否符合现行设计。

通过标准：锻造/制衣/烹饪 `craft_db.gd evaluate()` 精确优先 + 自由搭配，炼丹炼药一炉两用按产出分技能（`alchemy_db.gd evaluate()`）；捕鱼三因素为打猎等级（鱼种 Lv0/2/5/7 + 绿区 0.20→0.28）、鱼竿品质硬上限（`_best_fish_rod()` 取竹凡/青竹良/乌木优/银丝珍最高档）、水域鱼种池（浅滩=河鲫鱼+青草鱼，深水=河鲫鱼+黄颡鱼+银鲂鱼）；8 个收获格一次性结算，不耗饵、每竿 8 体力，经验并入 `hunt`。

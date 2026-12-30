# data/ 规约

本目录是纯数据配表层，入库 13 个 JSON（本地另有 3 份 `.bak` 历史备份，不入库、不参与运行时读取）。
本目录只放数据与配置，业务规则与判定逻辑归 `main.gd` 与 `scripts/*.gd`。

## 文件分工

- `items.json`：209 件物品基础数据；分类/三级标签由 `scripts/item_meta.gd` 统一分派，不在此写子类逻辑。
- `item_stats.json`：物品属性展示与数值。
- `actor_profiles.json`：角色基础档案，`six_table` 建卡制与人类 15 点起手口径在此。
- `enemies.json`：5 类敌人原型（数值、抗性、掉落、编队入口由 `scripts/enemy_db.gd` 读取）。
- `npcs.json` / `npc_interact.json` / `npc_bags.json`：7 名 NPC 基础信息、圆盘交互与私物包（5 人按天补货）。
- `shops.json`：11 家商店货单与收购白名单。
- `martials.json`：21 门武学与招式倍率/耗气；`talents.json`：72 项天赋。
- `craft.json`、`quality.json`：配方与品质档位。

## 可执行约束

- 改任何 JSON 字段前，先定位 `scripts/` 下的消费脚本与 `main.gd` 对应常量，确认读写口径一致。
- 新增字段必须「缺省可跑」：消费方先 `d.has("x")` 再读，老档/老配表缺字段回落开局值。
- 物品图鉴、行囊、商店筛选、战斗背包共用 `scripts/item_meta.gd`；改一件物品的分类只改 `SUB_OF`/`TAG_OF`，
  禁止在单个 UI 里特判覆盖。
- 数值更改后必须跑对应无 UI 自检，不得仅凭肉眼验证；`data/*.bak-*` 只作本地回滚，不入库、不加载。

## 禁止事项

- 不在 JSON 中写表达式、脚本片段或运行时状态。
- 不直接改用户真档（`C:/Users/Nitongle/AppData/Roaming/Godot/app_userdata/青石镇 · 等距/save.json`）
  来「修数据」；确需恢复时先备份再按 `eq_backup` 等既有机制操作。
- 不手工编造不存在的掉落 id 或物品 id；敌人掉落、配方产出须能在 `items.json` 查到。

## 验证命令

```bash
GODOT --headless --path . -- --derived-test
GODOT --headless --path . -- --codex-test
GODOT --headless --path . -- --encounter-test
GODOT --headless --path . -- --shop-test
```

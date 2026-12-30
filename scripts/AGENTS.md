# scripts/ 规约

本目录含 86 个 `.gd` 系统脚本（42,932 行）。所有游戏真值由根目录 `main.gd` 持有，
本目录脚本负责纯逻辑、数据分派与 UI 呈现；具体架构与八条铁律见根目录 `AGENTS.md`。

## 目录职责分组

- 数据与成长：`actor_profile.gd`（`build_unit()` 是二级属性唯一合成入口）、`derived_stats.gd`、
  `attributes.gd`、`level.gd`、`equipment.gd`、`inventory.gd`、`item_db.gd`、`item_meta.gd`
  （物品三级标签唯一真源）、`item_stats.gd`、`quality_db.gd`、`talent_db.gd`、`power_rating.gd`、`weapon_mastery.gd`。
- 战斗与敌人：`battle_core.gd`、`battle_field.gd`（22×20 等距棋盘、背包图标格、G 键隐格线、
  朱瑶左右对称挥拳）、`battle_tiers.gd`、`battle_test.gd`、`battle_unit_info.gd`、`battle_detail_panel.gd`、
  `enemy_db.gd`、`enemy_ai.gd`、`status_effects.gd`、`skill_range.gd`、`world_enemy.gd`（`chase|guard|patrol`）、
  `companion_db.gd`、`companion_sheet.gd`。
- 世界与渲染：`iso_prop.gd`（房门泛白着色器、门层 `z_index` 必须为 0）、`npc.gd`、`riverbed_common.gd`
  （水体真源 `T/R/B/L` 格序）、`prop_kinds.gd`、`loading_overlay.gd`。
- 生活与制造：`chop_ui.gd`、`mine_ui.gd`、`herb_ui.gd`、`fishing_ui.gd`、`craft_db.gd`、`craft_ui.gd`、
  `alchemy_db.gd`、`alchemy_ui.gd`、`cook_ui.gd`、`shop_db.gd`、`shop_ui.gd`、`trade_ui.gd`、`npc_bag_ui.gd`、`steal_ui.gd`。
- 社交与任务：`relationship.gd`、`relation_ui.gd`、`quest_db.gd`、`quest_ui.gd`、`journal.gd`、
  `journal_ui.gd`、`journal_log.gd`、`journal_log_ui.gd`、`dialogue_ui.gd`、`gift_ui.gd`、`ring_menu.gd`、
  `ring_canvas.gd`、`npc_interact_db.gd`。
- UI 公共件：`inventory_ui.gd`（行囊七页）、`status_hud.gd`（两行横排状态牌）、`clock_hud.gd`（圆形时辰钟）、
  `map_ui.gd`（沧澜州地图与快速传送）、`bag_button.gd`、`item_tip_card.gd`、`circle_icon.gd`、
  `page_scroll.gd`、`stat_radar.gd`、`breakthrough.gd`、`title_screen.gd`、`home_ui.gd`、`save_game.gd`。

## 可执行约束

- 属性口径：人类（含人类敌人）一律「15 点起手 + 每级 1 点」，主角单项上限 6、L20 NPC 放宽 10；
  二级属性全部经 `actor_profile.build_unit()` 合成，禁止在 UI 或脚本里另写派生公式。
- 物品分类按 `item_meta.gd` 的 `SUB_OF` / `TAG_OF` 统一；行囊、图鉴、商店筛选与战斗背包共用。
- 全屏面板实底 `#171512`、右上 28×26「×」、调用 `main.register_modal_ui(ui)`；
  `Esc` 吃键关闭；悬停提示统一 `ItemTipCard`，禁止各自新画一套 tooltip。
- 行囊七页 `PRESET_FULL_RECT` 只放字号；图鉴固定 620×358、长文滚动；所有头像向右看（头 + 脖子）。
- Godot 4.7 注意：`Vector2i` 无 `dot()`；对动态 `get()` 返回的 Variant 用 `str(x)`，不可用 `String(x)` 构造。
- 存档反序列化一律 `d.has(...)` 先判再读，缺字段回落开局值；测试/截图不得写用户真档。
- 新增 CLI 自检入口时，在 `main.gd` 分发并加入 `_save_allowed_by_cli()` 禁写盘列表。

## 禁止事项

- 不把界面改造成 Autoload 单例或继承基类；不替换 `main.gd` 的自检体系，不引入 GUT/gdUnit4。
- 不在脚本中覆盖用户素材或改写 `assets/layout_*.json` 坐标来「修对齐」。
- 备份文件一律 `.gd.bak`，禁止在 `scripts/` 内留下带 `class_name` 的 `.gd` 备份。
- 不新增 `class_name IsoProp` 等与现有全局类重名的声明。

## 验证命令

```bash
GODOT --headless --path . -- --test
GODOT --headless --path . -- --derived-test
GODOT --headless --path . -- --battle-test
GODOT --headless --path . -- --map-ui-test
```

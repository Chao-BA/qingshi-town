# 01 — 单场景架构与 GDScript 工程规范

适用文件：`main.gd`、`scripts/*.gd`、`project.godot`。加载时机：修改任何 GDScript 逻辑前。关联规约：`AGENTS.md` §3、`scripts/AGENTS.md`、`.codebuddy/rules/gdscript.mdc`。

## R-A1 UI 不持有真值（P0）

检查所有 UI 脚本是否只通过注入的回调 / provider 显示数据，不自建业务真值、不直接读写存档文件。

通过标准：数据源唯一落在 `main.gd`，UI 只接收 `Dictionary` / `Array` 或调用回调；改数据回 `main.gd`。
反例：在 `scripts/*_ui.gd` 里复制一份背包字典当展示真值，或自行拼 `save.json` 路径写盘。
正例：`main.gd:1267` 的 `register_modal_ui(ui)` 统一注册全屏面板，时钟、移动、键盘兜底、鼠标/滚轮四层隔绝由 `main.gd` 注入，UI 不重复接四套输入。

## R-A2 能力闸门收成单一函数（P1）

检查体力、金钱、次数、冷却、等级门槛是否集中判定，而非散落在多个入口。

通过标准：同一能力的所有入口调用同一个判定函数，例如伐木走 `_can_chop()`，偷窃冷却走 `STEAL_COOLDOWN_DAYS` + `steal_cooldown_until`。
反例：地图移动、快捷键、按钮三处各写一遍 `if stamina >= 8`，日后改消耗必漏一处。
判定命令：`grep -n "stamina >=" main.gd` 后核对体力扣减是否都经过统一闸门。

## R-A3 二级属性派生公式唯一入口（P0）

检查气血、真气、攻防、身法等二级属性是否只由 `scripts/actor_profile.gd:202 build_unit()` 合成。

通过标准：人类（含人类敌人）一律「15 点起手 + 每级 1 点」，主角单项上限 6、L20 NPC 放宽 10；所有 mob/elite/boss 也走 `build_unit()`，UI 与战斗脚本只读结果。
反例：在 `battle_field.gd` 或 `status_hud.gd` 里另写 `max_hp = 100 + vit * 12`。
正例：`scripts/actor_profile.gd:10` 的文件头注释明确「杂兵也走六维公式」，`:301` 的包装函数同样回落到 `build_unit()`。

## R-A4 分类与组合优先于继承树（P1）

检查物品细类、标签与跨系统分派是否走函数表，不为「消耗品 / 装备 / 秘籍」建继承链。

通过标准：分类真源为 `scripts/item_meta.gd` 的 `SUB_OF`（:230）、`TAG_OF`（:381）与 `sub_of()`（:651）、`tag_of()`（:684）；行囊、图鉴、战斗背包三处同步引用。
反例：在战斗背包里硬写一份暗器 ID 清单绕开 `ItemMeta.sub_of()`（12-23 已因此造成图鉴与战斗分类不一致）。

## R-A5 单场景与切图入口唯一（P0）

检查跨地图切换是否全部走 `main.gd:2103 _switch_map_with_loading()`，没有绕过它直接换场景。

通过标准：切图先亮加载过场、等 50ms 渲染再做同步重建，避免「先卡一下再进过场」；`main.gd` 的 `TRAVEL_TARGETS` 与传送格常量是传送目的地真源。
反例：在任务回调里直接替换 `world_root` 子节点或改 `current_map` 字符串。

## R-A6 Godot 4.7 API 兼容（P1）

检查是否用了当前版本不存在的 API。

已知禁忌：
- `Vector2i` 无 `dot()`，须展开分量自行点乘；
- `Rect2i.has()` 不存在，用 `has_point()`；
- 滚动容器常量为 `SCROLL_MODE_AUTO`，不是 `SCROLL_MODE_SHOW_AUTO`；
- 动态 `get()` 拼出的值要转字符串时写 `str(...)`，不要写 `String(...)` 构造（报 `Nonexistent 'String' constructor`）。

## R-A7 脚本备份后缀（P0）

检查仓库内所有 `.gd` 备份文件后缀。

通过标准：一律 `.gd.bak`（如 `scripts/status_hud.gd.bak-20261229-rowhud`），Godot 不扫描。
反例：`tools/_backup_*/iso_prop.gd` 含 `class_name IsoProp`，Godot 扫描出第二个全局类，报 `Class "IsoProp" hides a global script class`，主程序脚本加载全部失败。
判定命令：`find . -path "*_backup*" -name "*.gd"` 应为空。

## R-A8 脚本归属与职责边界（P2）

检查新脚本是否放在 `scripts/AGENTS.md` 规定的分组目录，且未与现有脚本重复全局类名；`main.gd` 保持世界与数据真源，不把纯展示逻辑堆进主脚本。

正例：`scripts/clock_hud.gd` 仅负责圆形时辰钟的 `_draw()`，`set_time(day, minutes, sky_override)` 由 `main.gd` 调用。

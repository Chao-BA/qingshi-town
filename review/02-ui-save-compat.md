# 02 — UI 一致性与存档兼容评审

适用文件：全屏 UI 面板、`scripts/*hud*.gd`、`scripts/*ui.gd`、`battle_field.gd`、`save.json` 读写处。加载时机：改动界面、面板布局、存档字段或战斗 HUD 时。关联规约：`AGENTS.md` §3、`scripts/AGENTS.md`、`.codebuddy/rules/ui.mdc`。

## R-U1 全屏面板四层隔绝统一注册（P0）

检查新增全屏面板是否只调用 `register_modal_ui(ui)` 一次，而不再四处手接时钟、移动、键盘兜底、鼠标/滚轮。

通过标准：实底 `#171512`、右上角 28×26「×」关闭、调用 `register_modal_ui(ui)`；关闭后四层隔绝正确释放。
反例：复制旧面板的四处输入拦截代码，导致战斗或时钟仍在面板后运行。
正例：`main.gd:4957 register_modal_ui(steal_ui)`、`main.gd:12130 register_modal_ui(map_ui)`。

## R-U2 悬停提示与头像口径统一（P1）

检查行囊、图鉴、商店、战斗背包、技能页是否全处复用 `ItemTipCard`（战斗背包用同风格 `BagHoverTip`）；所有人物头像向右看（头 + 脖子）。

通过标准：同一物品在各处提示卡样式与分类文案一致；分类文案以 `scripts/item_meta.gd` 为唯一真源。
反例：战斗背包继续显示「暗器」栏而图鉴已把小型飞刀归「消耗品·其他」。

## R-U3 主 UI 布局口径（P1）

检查主界面状态牌与右上图标是否维持既定紧凑比例，不被后续改动撑大。

通过标准：`status_hud.gd` 为两行横排（第一行体力/心情细条 + 铜钱/灵石图标 + 声望文字；第二行气血/真气文字与细线，字号 7、图标 10、细条 2px，约占屏宽 29.5%）；`clock_hud.gd` 圆形时辰钟在右上角，十二地支环 + 中央木牌 + 金色指针 + 下方天数牌；家园/图鉴/任务三枚横排 `anchor_top=8.0`，物品/地图右侧竖排 `anchor_top=112/162`，追踪 `TrackedHUD` 左上 x=10 位于状态牌下方；已删除「M打坐，R歇息」提示。
反例：把状态条改回大字号竖排，或把追踪任务移回右上角压住时钟。

## R-U4 战斗界面口径（P1）

检查战斗棋盘与按钮布局。

通过标准：`battle_field.gd` 棋盘 `MAPW=22, MAPH=20`；`HERO_START=[9,13]`、`ENEMY_START=[12,12]`、`ALLY_START=[10,13]`；背景纯黑不加立绘；`KEY_G` 隐藏地面菱形格线与台地横纹；右侧按钮 y=70/106/142 留 8px 真实间隙（不得回到 70/96/122 压边）；战斗背包 4 列图标格 + 数量 + 悬浮提示，药物与其他混排，无暗器按钮；朱瑶攻击帧左右对称且播完吸附格心（主角定位按待机纹理 `_opaque_bounds_of()`）。

## R-U5 新增存档字段缺省可跑（P0）

检查所有读档路径是否先 `d.has("x")` 再读取，老档缺字段回落开局值。

通过标准：不因新字段报错、不清档、不改存档结构；NPC 私物每日补货记账 `npc_bags_last_day` 缺字段视为需补；多出的室内传送格用 `hut_return` 记录回门前原格，避免 `BACK_PORTAL_TARGET="v2"` 强制落 `(39,0)`。
反例：直接 `d["new_field"]` 或 `save["equipment"]` 无条件索引，导致 12 月前的老档进不去游戏。

## R-U6 测试与截图禁写真档（P0）

检查 CLI 自检与截图入口是否受 `main.gd:14208 _save_allowed_by_cli()` 约束。

通过标准：`save_enabled = _save_allowed_by_cli()`（:2752），`--test` / `--shot` 等不改变 `user://save.json`；测试涉及装备变更时由 `eq_backup: Dictionary = equipment.to_dict()` 在函数末尾 `from_dict()` + `_apply_wear()` 还原。
历史事故：老档槽位迁移调用 `equipment.reset()` 清空主角朱瑶 9 个装备槽，现已修复并加真档备份 `save.json.bak-20261229-2040-eq-loss`。
判定标准：自检前后 md5 恒 `2c670ca16266f6046250284bffee7a7f`。

## R-U7 展示图与当前实机一致（P2）

检查 `README.md`、`docs/screenshots/` 的截图是否来自当前游戏模式实拍，而非早期旧版界面。

通过标准：五张展示图均为 1280×800、含新版状态牌/时钟/五枚图标与 v2 新镇；复现命令写在 README 截图节；原始图另留 `render/README_*.png`。

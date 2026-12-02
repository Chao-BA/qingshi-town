# 计划与实现文档（Plan + Implementation）· 青石镇「铺子闭环」

| 项 | 内容 |
|---|---|
| 阶段 | RePPIT 第 3 步：计划 + 第 4 步：实现 |
| 日期 | 2026-11-22 |
| 上游 | `proposal.md`（采纳方案 A） |
| 下游 | `test.md`（六套自检 + 双模式） |

---

## 1. 任务拆解（五步）

实施按依赖顺序分五步，每步都有可验证的产出：

| 步 | 内容 | 涉及文件 | 完成标志 |
|---|---|---|---|
| 1 | 物品表扩容 | `scripts/item_db.gd` | 5 件新物品 + 价格/字段 + 查询函数 |
| 2 | 背包可扩容 | `scripts/inventory.gd` / `inventory_ui.gd` | `resize()` 生效，界面格数自动重搭 |
| 3 | 地面可拾取物 | `scripts/pickup_item.gd`（新）/ `main.gd` | 6 处采集物可走近、可拾取、可存档 |
| 4 | 对话选项能力 | `scripts/dialogue_ui.gd` | `open_choices()` + `chosen` 信号 + 数字键 |
| 5 | 商店接线 | `main.gd` + 存档/HUD | 三层菜单 + 买卖结算 + 装备生效 |

## 2. 执行记录

### 2.1 步 1：物品数据

在 `item_db.gd` 新增 5 件物品：

| id | 名称 | sell | buy | 其他 |
|---|---|---|---|---|
| `wild_veg` | 野菜 | 1 | — | harvest |
| `firewood` | 柴火 | 2 | — | harvest |
| `mushroom` | 山菇 | 3 | — | harvest |
| `straw_shoes` | 草鞋 | — | 6 | wear |
| `basket` | 背篓 | — | 5 | wear |

新增 `sell_price()` / `buy_price()`；`sell_price()` 内先判 `harvest`，确保任务道具不可卖。图标仍为 8×8 字符画，经多次实机辨认后定稿：

- 野菜 = 两簇散叶（亮绿心 + 暗绿边；画成米白"白菜"远看像云，对称"上尖下宽"像小树）。
- 山菇 = 整片黄伞 + 深棕下沿 + 米白柄（伞上点斑点只剩噪点）。
- 柴火 = 两根交叉枯枝（"方框 + 两条腿"会被读成小桌子/人脸）。
- 草鞋 = 一只侧看的鞋底。

### 2.2 步 2：背包扩容

- `inventory.gd` 加 `resize(new_cap)`：保留已有物品，多出的格子留空，发出 `changed`。
- `inventory_ui._refresh()` 检测 `_slots.size() != inventory.capacity` 时重搭格子；容量从 `INVENTORY_BASE = 20` 提到 25。
- 存档写入 `inv_cap`，读档顺序固定为 `clear() → resize(cap) → add()`。

### 2.3 步 3：地面采集物

`scripts/pickup_item.gd`（新，130 行）：

- 图标_texture 直接取 `ItemDB.icon(id)`，`PIC_SCALE = 0.75`（32px → 24px，每字符像素 3×3 整数倍不糊）。
- 脚下垫 alpha 0.13 的暖光椭圆，避免绿色小苗糊进绿色草地。
- 走近时脚下亮暖色光圈 + 头顶"按 F 拾取"。
- 接口与 `Npc` 鸭子类型对齐；`_pick_up()` / `_play_absorb()` 去静态类型，三种可交互物共用链路。

6 处选点（`PICKUPS`）：

| id | 物品 | 格坐标 | 位置意图 |
|---|---|---|---|
| `veg_mid` | 野菜 | (10,9) | 出生点→王婶路上偏西 |
| `wood_path` | 柴火 | (9,12) | 石板路上（掉在路当中） |
| `veg_south` | 野菜 | (8,14) | 去陈婆婆的路上 |
| `wood_west` | 柴火 | (5,16) | 陈婆婆南边三格 |
| `shroom_rock` | 山菇 | (12,4) | 巨石南脚，往北绕才拿得到 |
| `shroom_back` | 山菇 | (21,8) | 工坊民居东侧，最偏 |

按 id 记入 `picked_names`，重开不再长出；`--give=` 注入的物品也走 `_apply_wear()` 当场生效。

### 2.4 步 4：对话选项

`dialogue_ui.gd` 加选项能力：

- `open_choices(speaker, prompt, choices)` 打开一屏，选项出完字才显示（防盲按）。
- `chosen(index, action)` 信号；选完原地再开一屏，不走"关闭→结算→重开"。
- 有选项时面板从 126 高到 158，正文区收窄，选项条贴底。
- 数字键 1..9 直选（主键盘与 KP 都收）；序号 `1. ` 由 UI 统一加。

### 2.5 步 5：商店接线

`main.gd` 关键实现：

- `SHOP_STOCK = ["straw_shoes", "basket"]`；`HARVEST_ORDER` 决定卖货列表顺序。
- 三层菜单：`_open_shop()` → `_open_sell_menu()` / `_open_buy_menu()` → 结算后原地回上一层。
- 卖货整叠出手（`卖 野菜 ×3（3 文）`）；买货只列买得起且没买过的。
- `_apply_wear()`：`step_time = STEP * (0.8 if 有草鞋 else 1.0)`；`basket` 触发 `resize(25)`。
- 王婶 Q2 台词第三句改为"有山货我也收，鞋帽背篓铺子里也有几样"，说完自动弹菜单；任务完成 toast 额外提示铺子开张。
- Q0 任务条开局显示"街上有个包子铺，王婶像是想找人说句话"。

## 3. 实现中的偏差与纠偏

以下都是实机发现的真实问题，逐条修正并固化成断言：

| # | 问题 | 根因 | 修正 |
|---|---|---|---|
| D1 | 山菇放在"古树根下"完全看不见 | 落点正对王婶的腰，被后画且高 126px 的 NPC 整块遮住；`--canwalk` 却报可走 | 全部采集点移到离建筑/树/NPC ≥2 格、贴图覆盖之外 |
| D2 | 背篓 +6 → 26 格撑出屏幕 | 行囊 5 列固定，26 格 = 6 行，超出 640×400 逻辑视口，标题被顶掉 | 改 +5（25 格 = 5×5） |
| D3 | 读档后物品丢失 | `resize` 放不放得下只返回剩余数量、静默丢物 | 存档存 `inv_cap`，读档 `clear→resize→add` |
| D4 | 开局右上角引导语不显示 | `save_enabled=false` 时 `_load_save()` 早退，`_update_quest_hud()` 从未被调用 | 早退分支也调一次 |
| D5 | 任务条文字贴屏幕边 | 描边 `outline_size=3` 向外扩 | `offset_right` 从 -8 改 -14 |
| D6 | 新脚本类型报"不存在" | `class_name` 未进全局类缓存 | 编辑器模式扫描一次再跑自检 |

## 4. 完成状态

- 五步全部完成；默认与 `--no-prefab` 两种模式、六套自检全绿（结果见 `test.md`）。
- 未提交 git（用户未授权）；分支 `prefab-props`。
- 后续迭代：行囊改为四栏界面 + 屏幕右侧"物品"图标（本次 RePPIT 作业范围之外，见 `PROJECT_STATE.md`）。

# 测试文档（Test）· 青石镇「铺子闭环」核心功能

| 项 | 内容 |
|---|---|
| 阶段 | RePPIT 第 5 步：测试 |
| 日期 | 2026-11-22 |
| 上游 | `plan.md`（五步实现 + 6 条纠偏） |
| 结论 | **全部通过**：双模式 × 六套自检 12 项 `fails=0` |

---

## 1. 测试策略

三层验证，从逻辑到视觉逐级收口：

| 层 | 手段 | 覆盖 |
|---|---|---|
| L1 逻辑自检 | 无头模式跑 `--*-test`，打印 `fails=N` | 数据、状态机、结算、存档、按键接线 |
| L2 双模式矩阵 | 默认（预制体）+ `--no-prefab`（运行时构建）各跑一遍 | 两条渲染路径都不回归 |
| L3 实机视觉 | 开窗口截图 + 人工判读 | 遮挡、可读性、布局溢出、点击反馈 |

> 重要教训：`fails=0` 不等于没问题。D6 期间 `fails=0` 却满屏 `SCRIPT ERROR`——脚本解析失败不影响任务判定，但界面已退化成空壳。因此**日志须同时 grep `fails=` 与 `ERROR/Parse/SCRIPT ERROR`**。

## 2. 测试环境

```
Godot = D:/像素小游戏/2026-11-11-10-44-33/tools/godot/Godot_v4.7.2-stable_win64.exe
命令  = "$Godot" --headless --path . -- <自检开关> [--no-prefab]
逻辑视口 640×400，截图 1280×800（2×）
```

## 3. 六套自检

| 开关 | 覆盖范围 |
|---|---|
| `--test` | 地形/碰撞/寻路等基础 |
| `--pick-test` | 拾取与物件移除 |
| `--fade-test` | 遮挡渐隐 |
| `--quest-test` | NPC 数量/占格/可走邻格/BFS 连通/z 序穷举/名字颜色/标签底边 |
| `--save-test` | 写档→打乱内存→读回比对 + 反例纠偏 |
| `--shop-test` | 铺子闭环（10 条，详见 §4） |

## 4. `--shop-test` 逐条

| # | 断言 | 验证失败时的典型信号 |
|---|---|---|
| 1 | 6 个采集物数量对、都能卖、脚站在可走格 | 数量/可卖/坐标错 |
| 2 | 王婶 Q2 弹商店、Q0 仍走"接任务"分支 | 主线被商店顶掉 |
| 3 | 卖 3 野菜钱 +3，菜单里不再列它 | 结算或重绘错 |
| 4 | 买草鞋扣 6 文、进包、`step_time` 变小 | 装备未生效 |
| 5 | 已买/买不起的不再出现在买货菜单 | 菜单过滤错 |
| 6 | 买背篓容量 +5、界面格数跟上 | D2/D3 复现 |
| 7 | `_pick_up()` 全流程：入包 / 从列表移除 / 记入 `picked_names` | 拾取链断 |
| 8 | Q2 说完话真的弹出菜单 | action 只改名没接线 |
| 9 | 存档记住 `inv_cap` | D3 复现 |
| 10 | 模拟 `KEY_1` 真能选单；模拟点右侧"物品"图标开关行囊、角标数字对 | 按键/点击只是函数能跑，没接上 |

> 第 10 条刻意派发**真实的 `InputEventKey` / `InputEventMouseButton`** 给 `_unhandled_input()` / `_on_input()`，而不直接调函数——避免"函数本身能跑、但没接上输入"的假通过。

## 5. 测试结果

双模式 × 六套自检，12 项全部 `fails=0`：

| 开关 | 默认 | `--no-prefab` |
|---|---|---|
| `--test` | SELFTEST fails=0 | SELFTEST fails=0 |
| `--pick-test` | PICKTEST fails=0 | PICKTEST fails=0 |
| `--fade-test` | FADETEST fails=0 | FADETEST fails=0 |
| `--quest-test` | QUESTTEST fails=0 | QUESTTEST fails=0 |
| `--save-test` | SAVETEST fails=0 | SAVETEST fails=0 |
| `--shop-test` | SHOPTEST fails=0 | SHOPTEST fails=0 |

**有效性反证**：曾故意把 NPC 的 `z_index` 锁回 0，自检立刻报
`QUESTTEST FAIL z 序错 (4, 12) npc=chenpopo dy=32.0 player_z=1 npc_z=0`——证明断言不是摆设。

## 6. 视觉验收

开窗口截图人工判读，记录并修掉的问题：

| 图 | 判读结论 |
|---|---|
| `render/shop_pickup.png` | 初版野菜像"一团云"、偏大 → 重画图标、`PIC_SCALE=0.75` |
| `render/shop_overview.png` | 数散落物件的位置，确认不压房子/树 |
| `render/shop_tree_mush.png` / `shop_house_mush.png` | 树下蘑菇被王婶整个挡住 → 触发 D1 全部改点 |
| `render/shop_rock.png` | 巨石旁蘑菇伞盖/柄可分辨，定稿 |
| `render/shop_menu.png` / `shop_shopsell.png` / `shop_shopbuy.png` | 三层菜单文字完整、无重叠/裁切；面板底部留白与任务条贴边微调 |
| `render/shop_bag.png` | 26 格时标题被顶出屏幕 → 触发 D2 改 +5 |
| `render/shop_start.png` | 开局引导语缺失 → 触发 D4；贴边过紧 → D5 |

## 7. 缺陷记录汇总

| ID | 严重度 | 一句话 | 状态 |
|---|---|---|---|
| D1 | 高 | 采集物被 NPC/建筑遮挡，`--canwalk` 却报可走 | 已修（改点 + 两格原则） |
| D2 | 高 | 26 格行囊溢出视口、标题被顶掉 | 已修（+5 = 5×5） |
| D3 | 高 | 读档容量不足静默丢物 | 已修（`inv_cap` + 固定顺序） |
| D4 | 中 | 开局引导语不显示 | 已修（早退分支也刷 HUD） |
| D5 | 低 | 任务条文字贴屏幕边 | 已修（偏移 -8 → -14） |
| D6 | 高 | `EXPAND_FIT_SIZE` 不存在导致脚本解析失败、`fails=0` 假绿 | 已修（改 `EXPAND_IGNORE_SIZE`） |

## 8. 已知限制 / 未覆盖

- 山货采完不再生（无日循环）；6 处合计 12 文 + 任务 8 文 = 20 文，买齐装备剩 9 文，货架仅两格——有意的留白。
- 卖货只能整叠出手，无"卖一个"粒度；铜钱只有总数、无面额。
- 王婶收山菇/柴火只由台词带过，没有"每日需求"系统。
- 未做人机/手柄输入、无障碍、多语言；未做性能压测（场景规模小，暂不需要）。

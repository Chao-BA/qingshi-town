# 外部 Skill 使用红线（2026-12-01 定）

> 用户问「装 skill 会不会让项目冲突」。结论：运行层面不会，判断层面会。
> 这份文档就是约束那一层。**新会话动手前读一遍**，尤其准备装或调用外部 skill 的时候。

## 一、四条红线（优先级从高到低）

### 1. 项目现有约定 > skill 的通用建议

冲突时**一律以项目为准**，不因 skill 说了什么就改口径。

典型会被 skill 否定的项目约定：

| 项目现状 | skill 可能会说 | 处理 |
|---|---|---|
| `main.gd` 集中式 + provider 向 UI 注入数据 | 拆成 Autoload 单例、Component 化 | **不拆**。注入这套是为了界面层不持有真值，已经达到同一目的 |
| 15 套自检，`--` 传参，逐个单跑 | 用 GUT / gdUnit4 重写 | **不换**。现有自检零依赖、能跑 headless，够用 |
| 动态 layout + `@tool` 编辑器快照 | 用场景继承 / 预制体 | **不动**。这是 v2 地编的核心，换掉等于重做 |
| 手抠 32×32、无黑描边、低饱和土色 | 批量 AI 出图、加描边提可读性 | **不批量**。见第 3 条红线 |

### 2. skill 不得触发重构

skill 只能用来**补判据、查错误、想方案**，不能用来发起结构改动。

禁止由 skill 建议直接驱动的事：

- 改 `main.gd` 的分层与职责边界
- 替换或重写自检体系
- 引入新框架 / 新插件 / 新依赖
- 改存档格式的**结构**（加字段可以，见第 4 条）

要重构就单独开一轮，说清收益、影响面、回归方案，用户点头再动。

### 3. skill 产出的美术资源不得直接进 `assets/icons/`

沿用 `pixel-search-zh` 那条老规则（16×16 CC0 图库画风与本项目 32×32 手抠土色不兼容，已明确禁用）。

外部生成的图只能落 `render/`、`pixel-out/` 或 `assets/icons_spare/`，**必须用户确认画风后再手工收编**。
禁止替换 `assets/icons/`、`assets/portraits/` 下已有文件。

### 4. 新增存档字段必须「缺省可跑」

这是 skill 最可能带偏的地方——它会写 `d["journal"]` 这种直读。

项目做法（已落地，照抄）：

```gdscript
if relationship != null and d.has("relationship"):
    relationship.from_dict(d["relationship"])
# 老档缺字段保持开局值（70 / 150 / 0 / 0）
```

规则：`d.has(...)` 先判，缺字段回落到开局值，**不许因为老档没这个键就报错或清空**。

## 二、从 Godot 架构范式里取的 4 条判据（项目版）

原 skill 是 Godot 4.6.2 教学项目提炼的，这里是按本项目改写后的可用版本。

### 判据 A：能力闸门要收成一个函数

已有的正确实例——体力不足**禁采集、不禁锻造**（用户 11-30 拍板）：

```gdscript
# 有害的写法：闸门散在多个入口，改规则要改好几处
if stamina < 5: return
...
if stamina < 5: return

# 项目写法：一个闸门，谁要判都调它
func _can_chop() -> bool:
    return stamina >= STAMINA_PER_CHOP
```

新增任何"消耗 / 限制 / 门槛"时，先建闸门函数，再让所有入口调它。

### 判据 B：组合优于继承

不为单个系统建继承链。项目已有的正确做法：

- 界面拿数据靠**注入**（`inv_ui._use_callback`、`status_hud` 的 provider），不继承基类。
- 跨系统通信靠**信号**（`inventory.changed`、`life_skills.changed` → `_refresh`）。

反面：为「消耗品 / 装备 / 秘籍」建 `ItemBase → Consumable → Potion` 继承树。**不要**，本项目用 `category_of()` 分派。

### 判据 C：中文输入法下的按键要手测

`_unhandled_input` 里判 `event.keycode` 这套现在可用（`KEY_ESCAPE` / `KEY_F` / `KEY_B` 都验过），
但**开着中文输入法时新增快捷键必须手测一次**——输入法可能吞键或改写键值。

自检里模拟的 `InputEventKey` **测不出这个**，它是纯逻辑注入，绕过 IME。所以这条只能人肉验。

### 判据 D：编辑器同步是四处，不是一处

这是 skill 完全不知道、但最容易漏的项目约定。改一个地图物件的属性要同时改：

1. `main.gd` 的 `PROPS`
2. `assets/layout_v2.json`
3. `scripts/level_editor.gd` 的 `DEFAULT_PROPS`
4. `scenes/editor/level_editor_v2.tscn`

漏一处 = 编辑器里看不到 / 位置漂移 / 新档缺字段。

## 三、什么时候才允许装新 skill

- **一次只装一个**，装完这个任务阶段结束再考虑下一个。宽口径「总入口型」skill（同时覆盖多引擎、多领域的）最容易抢路由，优先不装。
- 装之前先问：这建议是在解决项目真实问题，还是在套模板？
- 用完即弃也可以——真要动着色器/音频时临时装 `game-development-pro`，做完卸掉。

## 四、当前状态

- 已安装且默认禁用：`pixel-search-zh`（仅用户点名可用，规则见用户级 MEMORY）。
- `godot-12-level-architectures`：**搜得到但装不上**（安装返回 `not in the marketplace catalog`）。
  其判据已按项目口径改写进本文档第二节，不再依赖该 skill。
- `game-development-pro`（含 Godot 着色器/技术美术/音频）、`zxh-game-designer`（GDD/数值平衡）、
  `game-art-prompt-pack`（批量出图提示词）：**均未装**，需要时再临时装，且受本文档红线约束。

# 青石镇 · 等距

一个用 **Godot 4.7.2 + 纯 GDScript** 写的等距（isometric）像素风武侠生活模拟原型。
没有第三方插件、没有外部框架，全部逻辑与素材管线都在本仓库内可复现。

- 逻辑分辨率 640×400，默认窗口 1280×800（整数倍放大）
- 单场景架构：`main.gd` 负责世界与数据，`scripts/*.gd` 负责各系统，UI 只通过注入的回调取数据显示
- **20 套无 UI 自动化自检**，`godot --headless` 直接跑，当前全部 `fails=0`

![城镇](docs/screenshots/town_overview.png)

## 截图

| 近景（民居与 NPC） | 背包（分类 / 二级属性） |
|---|---|
| ![近景](docs/screenshots/town_closeup.png) | ![背包](docs/screenshots/ui_bag.png) |

| 关系页 | 商店 |
|---|---|
| ![关系](docs/screenshots/ui_relation.png) | ![商店](docs/screenshots/ui_shop.png) |

## 运行

需要 **Godot 4.7.x（GL Compatibility）**。

```bash
# 编辑器：用 Godot 打开 project.godot，F5
# 命令行：
godot --path .
```

首次运行前若贴图为空，先跑一次导入（新贴图没生成 `.import` 会报 `get_width() on a null value`）：

```bash
godot --headless --path . --import
```

## 自检

项目里所有可变的规则（成长、掉落、AI 决策、商店定价、时间推进、存档兼容）都写成了**不依赖 UI 的纯逻辑**，
所以能在无头模式下断言。这是这个项目最主要的开发方式：改完逻辑先跑测试，再去看画面。

```bash
# 注意 -- 分隔符必须带，它后面才是游戏自己的参数
godot --headless --path . -- --test
godot --headless --path . -- --level-test
```

| 自检 | 覆盖内容 |
|---|---|
| `--test` | 基础：场景加载、NPC 生成、移动阻挡 |
| `--quest-test` | 任务状态机、追踪上限 |
| `--save-test` | 存档写入/读回、**老档缺字段回落开局值** |
| `--shop-test` | 商店买卖、价格、库存 |
| `--day-test` | 时辰推进、体力恢复、打坐 |
| `--codex-test` | 图鉴解锁 |
| `--martial-test` | 武学学习、秘籍等第 |
| `--wudao-test` | 六派武道线点 |
| `--derived-test` | 六维 → 二级属性的唯一公式链 |
| `--skill-test` | 生活技能 3×3 |
| `--economy-test` | 金钱/时间/心情联动 |
| `--chop-test` | 伐木小游戏、体力闸门 |
| `--relationship-test` | 好感度与关系页层级 |
| `--journal-test` | 记事页（任务/见闻/线索） |
| `--use-test` | 物品「使用」效果 |
| `--level-test` | 等级、经验曲线、每级成长 |
| `--encounter-test` | 敌人编队、三种定级、掉落 |
| `--fade-test` | 遮挡渐隐（按贴图实心像素判定） |
| `--pick-test` | 拾取判定 |
| `--ai-test` | 敌人 AI 四档决策、状态效果 |

> ⚠️ **一次只跑一套**。多套塞进同一个进程会互相串状态（`main.gd` 是单例场景），
> 六个一批用 shell 循环串跑最稳。

## 目录结构

```
project.godot          Godot 工程配置（640×400，GL Compatibility）
main.gd                世界与全部游戏数据（~9100 行，单场景架构）
scripts/               39 个系统脚本（~14300 行）
  enemy_db.gd            敌人数值/职能/编队/三种定级
  enemy_ai.gd            AI-0~3 四档行为、走位、集火
  status_effects.gd      8 种状态、定力抗性
  level.gd / derived_stats.gd  等级成长与六维派生公式（唯一来源）
  inventory.gd / equipment.gd / martial.gd / wudao.gd ...
scenes/                UI 与编辑器场景
assets/                贴图、图标、立绘、字体
  raw/                   生成素材的中间件与参考图
docs/                  设计文档、素材提示词、本项目的坑清单
tools/                 素材处理与一次性脚本（Node.js / Python / GDScript）
HANDOFF.md             一页纸交接：当前进度、硬约定、踩过的坑
PROJECT_STATE.md       系统级状态与实现细节
```

## 已实现

- **世界**：等距地图、草地/土路/石板路图集、建筑与遮挡渐隐、缩放与全景视角、截图/录屏调试开关
- **角色**：六维 → 二级属性派生链、等级与每级成长（上限 30 级）、加点、装备与武学加成
- **生活**：金钱/时间/心情/体力四数值、时辰推进、打坐歇息、伐木小游戏、采集点、商店
- **社交**：NPC 好感度、关系页（层级联动）、对话、记事页（任务/见闻/线索 + 追踪 HUD）
- **战斗（仅逻辑层）**：敌人库（六职能/经验/掉落/4 场遭遇/3 个秘境）、8 种状态、四档 AI、头目集火指挥

## 未实现

- **战棋战场本体**：战斗循环、战场格、主角侧接入（逻辑层已就绪，等战场壳子）
- 经验来源（击杀/任务）尚未接入等级系统
- 采矿/采药/锻造的消耗链
- 招募、拜师、情缘、势力声望页、江湖手札
- 淮陵城与八大势力（大地图层面）

## 素材与许可

- **代码**：MIT，见 `LICENSE`
- **字体**：霞鹜文楷 LXGW WenKai，SIL Open Font License 1.1，见 `assets/fonts/LICENSE-LXGWWenKai.txt`
- **美术资源**：项目自绘 + AI 生成后人工收敛（调色、去描边、对齐等距网格）。
  `assets/raw/`（出图中间件与参考图，约 20MB）**不入库**，只在本地留档；
  `docs/素材提示词总集.md` 记录了全部出图提示词、尺寸与验收标准。
  ⚠️ 因此 `tools/` 里几条重建链（如 `_build_7grass_refcolor.js`、`taller_walls.py` 的输入）
  需要先有本地 `assets/raw/` 才能跑；`tools/gen_tileset.js` 是纯程序化生成，可独立运行。

## 开发约定（也是踩坑记录）

几条硬规矩写在 `HANDOFF.md` 与 `docs/skill_guardrails.md` 里，最有用的三条：

1. **等距房子要加高，只能改素材，不能调 `msy`**。地基是 2:1 菱形，`msy/msx=k` 会把底边斜率变成 `0.5k`，
   四格长的边累积几像素偏差，墙脚就离开网格线。工具：`tools/taller_walls.py`（只拉高墙身、屋顶整体平移）。
2. **UI 不持有真值**。数据在 `main.gd`，界面靠注入的回调/provider 取；改数据一律回 `main.gd`。
3. **新增存档字段必须缺省可跑**。先 `d.has("x")` 再读，老档缺字段回落开局值，不许清档也不许报错。

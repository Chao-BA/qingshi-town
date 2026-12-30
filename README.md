# 青石镇 · 等距

一个用 **Godot 4.7.2 + 纯 GDScript** 写的等距（isometric）像素风武侠生活模拟原型。
没有第三方插件、没有外部框架，全部逻辑与素材管线都在本仓库内可复现。

- 逻辑分辨率 640×400，默认窗口 1280×800（整数倍放大）
- 单场景架构：`main.gd` 负责世界与数据，`scripts/*.gd` 负责各系统，UI 只通过注入的回调取数据显示
- **67 个无 UI CLI 自检入口**（2298 处断言），`godot --headless` 直接跑；核心套件当前 `fails=0`，另有少量历史遗留旧断言待同步（见下文「自检」）

![城镇](docs/screenshots/town_overview.png)

## 截图

以下 5 张均为当前游戏模式实拍（1280×800，v2 新镇、新版 HUD）；复现方式：
`godot --path . -- --shot --shot-name=xxx.png`（截图需实际渲染帧，**不要用 `--headless`**），
俯瞰全镇加 `--shot=full`。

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
godot --headless --path . -- --battle-test
```

自检入口全部在 `main.gd` 分发，按领域分为 8 组（共 67 个）：

| 领域 | 自检入口 | 覆盖内容 |
|---|---|---|
| 基础与存档 | `--test` `--save-test` `--title-test` `--codex-test` `--profile-test` `--rating-test` | 场景加载/NPC/移动阻挡与右下图标布局、老档迁移、建卡落档、图鉴解锁、人物属性与评分 |
| 成长与数值 | `--derived-test` `--level-test` `--martial-test` `--wudao-test` `--skill-test` `--skill-key-test` `--kind-test` `--quota-test` | 六维→二级属性公式链、经验曲线与每级成长、武学学习/秘籍等第、六派武道、9 项生活技能、物品/材料三级标签 |
| 时间与经济 | `--day-test` `--economy-test` `--shop-test` `--use-test` `--trade-test` | 时辰推进与圆形时钟、状态牌两行横排、商店买卖库存、使用效果、秤式交易 |
| 任务与社交 | `--quest-test` `--journal-test` `--journal-log-test` `--relationship-test` `--killquest-test` `--steal-test` `--leinning-test` `--party-test` | 任务链与追踪上限、记事页、好感度与关系树、杀敌委托、NPC 偷窃、伙伴招募与队伍 |
| 采集与制造 | `--chop-test` `--mine-test` `--herb-test` `--pick-test` `--craft-test` `--alchemy-test` `--fishing-test` | 伐木/采矿/采药/拾取、锻造制衣/炼丹、捕鱼三因素（打猎等级·鱼竿品质·水域鱼种）与 8 格结算 |
| 战斗与敌人 | `--battle-test` `--battle-ui-test` `--encounter-test` `--ai-test` `--enemy-state-test` `--enemy-mech-test` `--enemy-ai-battle-test` `--snake-align-test` `--snake-victory-test` `--turn-test` `--dungeon-test` | 22×20 真瓦片战场、背包图标格+悬浮提示、G 键隐格线、朱瑶左右挥拳、敌人编队与 8 状态四档 AI、蛇战与多波次秘境 |
| 地图与传送 | `--auto-portal-test` `--map-switch-test` `--map-ui-test` `--map-travel-test` `--v2-vista-test` `--vista-test` `--hut-test` `--hut-pair-test` `--trail-test` `--bandit-hut-test` `--bandit-hut2-test` | 自动传送格、沧澜州地图缩放与快速传送、2302 格贴图区白名单、茅屋室内与 `hut_return`、山寨后山秘境样板 |
| 场景构件 | `--fade-test` `--layer-test` `--tileset-test` `--light-test` `--fence-test` `--field-fence-test` `--fence-tool-test` `--wood-wall-test` `--brazier-test` `--riverbed-test` `--rock-scan` | 遮挡渐隐与层次、图集、照明、篱笆/木围墙、火盆、32 帧河床水体、岩壁 v3 扫描 |

另有 220 余个 `--xxx` / `--xxx=参数` 调试、演示与截图入口（如 `--shot`、`--map`、
`--ai-demo`、`--battle-bag`、`--battle-punch-shot=left|right`、`--canwalk=x,y`、`--dump-props`），
不跑断言；所有全屏面板统一实底 `#171512` + 右上 28×26 关闭 × + `register_modal_ui()`。

> ⚠️ **一次只跑一套**。多套塞进同一个进程会互相串状态（`main.gd` 是单例场景），
> 用 shell 循环逐个串跑最稳。自检参数一律不写真档（`_save_allowed_by_cli()` 已禁用写盘）。
>
> 当前状态：核心套件 `--test` / `--battle-test` / `--battle-ui-test` / `--map-ui-test` /
> `--map-travel-test` / `--v2-vista-test` / `--hut-test` / `--hut-pair-test` / `--fishing-test` 等均 `fails=0`；
> 以下历史断言尚未随后续改动同步（非近期回归）：`--trail-test`（仍断言旧 16×18，秘境已扩至 53×56）、
> `--shop-test`（27 项部分掉落缺获取途径）、`--map-switch-test`（2 项 v2 野狗/进门牌错位）、
> `--economy-test`（4 项天赋存档与旧底栏文案）。

## 目录结构

```
project.godot          Godot 工程配置（640×400，GL Compatibility）
main.gd                世界、全部游戏数据与 67 个自检入口（28,694 行，单场景架构）
scripts/               86 个系统脚本（42,932 行；含 enemy_db / enemy_ai / status_effects /
                       level / derived_stats / actor_profile / item_meta / battle_field /
                       fishing_ui / map_ui / clock_hud / status_hud / item_tip_card 等）
data/                  13 个 JSON 配表（本地另有 3 份 .bak 不入库；209 件物品、21 门武学、72 项天赋、
                       7 NPC 与私物包、11 家商店、5 类敌人原型、配方/品质/属性数值）
scenes/                UI 与 12 套地图编辑器场景（v1/v2/室内/四间茅屋/后山/秘境等）
assets/                贴图、241 张图标、11 张立绘、字体、12 份 layout_*.json 布局
  raw/                   生成素材的中间件与参考图（20MB，不入库）
  v2_vista_frozen.json   2302 格贴图区白名单，防用户换瓦片时误删贴图树
docs/                  设计文档、素材提示词、坑清单；spec/ 为需求/计划/环境/架构规格基线
skills/                2 份项目自编 skill 与索引（iso-asset-sync / cli-selfcheck-guard）
review/                分模块工程评审规范、检查项与记录模板（索引见 review/README.md）
.codebuddy/            CodeBuddy 规则、上下文配置与命令白名单
tools/                 素材处理与一次性脚本（已入库 138 个 Node.js + 43 个 Python 离线工具）
HANDOFF.md             一页纸交接（最后同步 12-09，部分章节已落后于代码）
PROJECT_STATE.md       系统级状态与实现细节（最后同步 11-27，以 HANDOFF 与日志为准）
```

有效源码共 75,305 行（排除空行与纯注释；GDScript 60,478 / JavaScript 10,334 / Python 4,411 / GDScript Shader 82，
对应已入库的 135 / 138 / 43 / 1 个源码文件；统计范围为 `git ls-files` 中的 `.gd` `.js` `.py` `.gdshader`，不含场景/配表/素材/备份/缓存）。

## 已实现

- **开局与存档**：独立全屏标题场景（`title_screen.tscn`）+ 单屏建卡页（六维 15 点起手单项≤6 / 武器 8 选 1 熟练+10 / 天赋三选二可刷新 / 道具 10 选 2），新游戏发「新手礼包」。单存档 `user://save.json`，含老档字段迁移、开局物品补齐与装备备份恢复；**所有 CLI 自检禁止写真档**（`_save_allowed_by_cli()`）
- **行囊与主 HUD**：行囊七页、单格堆叠上限 999、全库统一 `ItemTipCard` 悬停卡；主界面状态牌两行横排——第一行体力/心情细条 + 铜钱/灵石图标 + 声望成语，第二行气血/真气文字数值 + 细线；右上角圆形十二地支时辰钟（金色指针 +「N 天」牌），家园/图鉴/任务三枚横排在时钟左侧，物品/地图竖排贴右，追踪任务在状态牌下方；已删「M 打坐，R 歇息」HUD 提示（按键仍有效）
- **角色**：人类一律「15 点起手 + 每级 1 点」，主角单项上限 6、L20 NPC 放宽 10；二级属性全由 `actor_profile.build_unit()` 合成；等级上限 30、加点、装备与武学加成、天赋卡按真实建卡结果显示
- **世界**：12 套地图布局（v1 已冻结、默认 v2 新镇），v2 边界贴图区 **2302 格白名单**（`assets/v2_vista_frozen.json`，用户换瓦片不丢树）、55 格排除区、青石镇↔后山自动传送格 `(51,10)/(52,10)`；河床 32 帧烘焙水体、岩壁 v3 14 件径向渐隐、5×5 茅屋房门一体与 4 间独立茅屋室内（`hut_return` 回进屋前原格）、遮挡渐隐、缩放与全景视角
- **生活**：伐木、采矿、采药、**捕鱼小游戏**（8 收获格一次结算，打猎等级 × 鱼竿品质上限 × 浅滩/深水鱼种池）、锻造/制衣/烹饪/炼丹合成、采集点、商店、NPC 圆盘交互（闲聊/秤式交易/送礼/查看/商店/额外）与私物包偷窃（E 键、2 天冷却）
- **社交**：NPC 好感度、关系页层级联动、对话、记事页（任务/见闻/线索 + 追踪 HUD）、杀敌委托读 `enemy_kills`；NPC 头顶感叹号指示可接/可交付任务
- **沧澜州地图与快速传送**：羊皮纸古地图 13 节点三阵营（友好/中立/敌对）、1×~3× 滚轮/按钮缩放、≥1.45× 显示深红竖排名牌、可拖拽平移、金白罗盘玩家图标叠在所在节点中心；已开放「黑风寨↔青石镇」快速传送（每次 10 体力 + 20 文，体力/铜钱不足不扣费不切图）
- **战斗**：真敌人（山贼/野狗/精英/头目）与多波次遭遇已接入 22×20 真等距瓦片战场——集气行动、逐格走路动画、技能倍率/耗气、8 种状态四档 AI、头目转阶段/精英回撤、敌人录与击杀统计；HUD 顶部行动条、左侧头像血条、右侧功能木牌（含背包图标格 + `ItemTipCard` 悬浮提示，药物/其他混排）、底部技能圆钮；**`G` 键隐藏地面格线**、朱瑶左右对称两套挥拳帧与挥拳后格心修正；`K` 键 / `--battle[=beast|bandit|boss]` 可直接进
- **秘境样板**：山寨后山·秘境（L15，自由探索）——`world_enemy.gd` 支持 `chase / guard / patrol` 与视野半平面、锁定等级，后山山贼/黑大风已迁入；`main._switch_map_with_loading()` 统一切图过场

## 未实现 / 待办

- 沧澜州地图其余 11 个节点尚未开放快速传送
- 废弃矿洞 L25 / 码头货栈 L40 仍是三石碑多波次临时实现，待按「山寨后山 L15」样板重做
- 招募、拜师、情缘、势力声望页、江湖手札；淮陵城与八大势力（大地图层面）
- 人物素材缺口 4 张：沈观澜 `enemy_shenguanlan.png`、`enemy_shenguanlan_sheet.png`、`portraits_battle/shenguanlan_right.png`；陈大山 `portraits/dashan.png`
- 上文列出的 4 套历史自检旧断言待同步

## 素材与许可

- **代码**：MIT，见 `LICENSE`
- **字体**：霞鹜文楷 LXGW WenKai，SIL Open Font License 1.1，见 `assets/fonts/LICENSE-LXGWWenKai.txt`
- **美术资源**：项目自绘 + AI 生成后人工收敛（调色、去描边、对齐等距网格）。
  `assets/raw/`（出图中间件与参考图，约 20MB）**不入库**，只在本地留档；
  `docs/素材提示词总集.md` 记录了全部出图提示词、尺寸与验收标准。
  ⚠️ 因此 `tools/` 里几条重建链（如 `_build_7grass_refcolor.js`、`taller_walls.py` 的输入）
  需要先有本地 `assets/raw/` 才能跑；`tools/gen_tileset.js` 是纯程序化生成，可独立运行。

## 开发约定（也是踩坑记录）

几条硬规矩写在 `HANDOFF.md` 与 `docs/skill_guardrails.md` 里，最有用的四条：

1. **等距房子要加高，只能改素材，不能调 `msy`**。地基是 2:1 菱形，`msy/msx=k` 会把底边斜率变成 `0.5k`，
   四格长的边累积几像素偏差，墙脚就离开网格线。工具：`tools/taller_walls.py`（只拉高墙身、屋顶整体平移）。
2. **UI 不持有真值**。数据在 `main.gd`，界面靠注入的回调/provider 取；改数据一律回 `main.gd`。
3. **新增存档字段必须缺省可跑**。先 `d.has("x")` 再读，老档缺字段回落开局值，不许清档也不许报错。
4. **项目内脚本备份一律用 `.gd.bak` 后缀**。若备份成 `.gd` 且含 `class_name`，Godot 会扫描成第二个全局类，
   报 `Class "IsoProp" hides a global script class` 并导致主程序脚本加载失败；切图统一走
   `main._switch_map_with_loading()`（先亮加载过场再同步重建），编辑器布局真相源是对应的 `level_editor_*.tscn`。

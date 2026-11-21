# 青石镇 · 新会话开头读这一页

> 给"刚开新对话的自己"看。读完这一页 + `PROJECT_STATE.md` + `git log --oneline -15`，就能直接动手。
> 最后更新：2026-11-21 16:40

## 一句话

Godot 4.7.2 等距像素小游戏，2D 预制体路线。地形/碰撞/深度遮挡/渐隐/背包/拾取/第三人称行走都已完成。
分支 `prefab-props`（`master` 是迁移前旧版，**别动**）。默认跑新镇 v2，**旧镇 v1 已冻结**（只当回归对照）。

## 环境

```
Godot  = D:/像素小游戏/2026-11-11-10-44-33/tools/godot/Godot_v4.7.2-stable_win64.exe
项目根 = C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game
自检   = "$Godot" --headless --path . -- --test          （目标 fails=0）
截图   = "$Godot" --path . -- --shot --at=x,y --zoom=1.5  （输出 render/game.png）
穿模审计 = "$Godot" --path . --script res://tools/_audit_visible.gd -- --all   （目标 0 处）
```

细节、全部调试开关、文件地图见 `PROJECT_STATE.md`（唯一事实来源）。每日结论见
`C:\Users\Nitongle\WorkBuddy\2026-11-17-19-39-31\.workbuddy\memory\MEMORY.md` 与同名目录下的日报。

## 当前状态（2026-11-21 收尾）

三条线全部修完并提交，自检全绿：

- `83e3194` 视角：Tab 全景常驻（边走边看）、滚轮分档缩放、`user://view.cfg` 记偏好。
- `45768e0` + `cae9054` 渐隐：洞梯度写反（洞只有一个点）；玩家 z 被远处房子拉成 -1 而沉底。
- `004559b` 穿模：`player_layer==1` 只关了渐隐、没落到画面上，人被整栋楼压住。
- `d07880f` 清理：`render/` 截图与导入缓存移出版本库。

`--test` / `--fade-test` / `--pick-test` 全 `fails=0`；`_audit_visible` v2 491 格、v1 127 格均 **0 处**。

## 别动这两处（用户自己的改动，未提交）

- `assets/layout_v2.json` —— 巨石挪到了 (12,3)
- `scenes/editor/level_editor_v2.tscn` —— GroundTiles 加了 `texture_filter = 1`

不要覆盖、不要顺手 `git add`，等他确认。

## 下一步

**NPC**：`assets/` 里还有 18 个同规格角色动作表（64×64、6 帧行走），可做站桩/游走 NPC
（名字标签、碰撞、交互对话）。动手前先问：要几个、放在哪、要不要对话内容。
其余候选：进屋交互（不需重做预制体）、渐隐手感微调（`holeRadius` / `fadeAlpha`）、相机边界钳制。

## 八条铁律（踩坑换来的，别重犯）

1. 逻辑视口**恒 640×400**（`canvas_items` + `integer`）。全屏只放大倍率、不多露地图；想看全镇只能降 `cam.zoom`。
2. 物件是**一整张贴图按"南角锚点"y-sort**。玩家 `z_index` 平时 0；只有 `player_layer==1` 且
   `pixel_overlap≥0.15` 才抬到 1。**永不压 -1**（会沉到所有物件下面）。
3. 遮挡判定按**实心像素**（降采样 alpha 掩膜），不许用包围矩形——民居贴图 460×561 含大片透明天空。
4. 渐隐：梯度只在 `radius→radius+edge`，洞内恒 `hole_alpha`；洞心 `HOLE_LIFT=36`。
5. 廊下两件事别混：`openCells` = 廊下地面格（管遮挡/层级剔除），`blockCells` = 家具（管能不能走）。
6. 验证**必须渲染级**：`_audit_visible.gd` 是唯一可信判据；截图前关相机平滑并硬设 `cam.position`。
7. 判断渐隐/对齐不能靠肉眼"看着差不多"，要逐格算覆盖率——他要量化、逐像素。
8. 改地图只开 `level_editor_v2.tscn` 拖物件导 `layout_v2.json`，别改代码坐标、别截图猜坐标。

## 与他协作

- 每轮改完**必须截图给他看**，不能只报"改好了"。
- 对齐类问题他常说"**仿照右边那个来做**"——拿已正确的样本当模板。
- 文档**不要表格**（他要复制到学习通），纯文字。
- 他常开编辑器"**嵌入游戏**"按 F5：嵌入模式 F11 无效，且编辑器里的 `.tscn` 内存副本会覆盖磁盘改动。
- 他在意积分、长会话贵：阶段性开新对话，靠这几份交接文件续接。

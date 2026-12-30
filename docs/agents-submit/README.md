# 各级 AGENTS.md 提交副本索引

本目录是为课程设计结课提交准备的六份带层级前缀副本，内容与工程内对应位置的 `AGENTS.md` **逐字节一致**（可用文末 md5 核对）。交作业时提交本目录下 `00-` ～ `05-` 六个文件即可，文件名自带层级与目录归属，脱离目录结构也不会混淆。

## 为什么工程里都叫 AGENTS.md

`AGENTS.md` 是分级规约的约定文件名：AI 编码工具按目录逐层查找这个固定名字来自动加载，根目录一份全局生效，各子目录一份在进入该目录工作时生效。若改成 `scripts-AGENTS.md` 之类的名字，自动加载会失效，规约也就形同虚设。因此**工程内保持原名不动**，只在此处另出便于提交的命名副本。

## 六份文件对应关系

- `00-root-AGENTS.md` ← `AGENTS.md`（根级，85 行）：项目身份与目录分工、架构硬约束、八条铁律、禁止事项、命令说明与协作口径，开头列出各级规约清单。
- `01-scripts-AGENTS.md` ← `scripts/AGENTS.md`（二级，52 行）：86 个 GDScript 的分组、属性与分类口径、Godot 4.7 API 坑、`.gd.bak` 备份规矩。
- `02-data-AGENTS.md` ← `data/AGENTS.md`（二级，39 行）：13 个 JSON 配表的分工与消费方对照、老存档缺省可跑约束。
- `03-assets-AGENTS.md` ← `assets/AGENTS.md`（二级，44 行）：32×32 手抠土色画风红线、茅屋 transform 与门层、树素材白名单、2302 格贴图白名单。
- `04-scenes-AGENTS.md` ← `scenes/AGENTS.md`（二级，44 行）：编辑器四处同步、导出前重开编辑器、空地表与 `hut_return` 传送格。
- `05-tools-AGENTS.md` ← `tools/AGENTS.md`（二级，39 行）：离线素材管线、两个 handoff 原包只读、重跑图集后的配套自检与备份冲突坑。

## 不必提交的同类文件

工程内另有 `tools/torch_brazier_v1/AGENTS.md`，它是外部火盆交付包自带的英文集成契约，不是本项目自编的分级规约，不计入这六份。

## 内容一致性校验（md5）

- `00-root-AGENTS.md`：`691181deca14706890f0872d4e50760a`
- `01-scripts-AGENTS.md`：`ba39fa43e653133cb9fe128c4ee5fb50`
- `02-data-AGENTS.md`：`8d95292ee890ce2cf21d3534a74472c1`
- `03-assets-AGENTS.md`：`11e7d8dc9c800bb434461f74874088a1`
- `04-scenes-AGENTS.md`：`4bd788eb4fd5d72f47ad5a9d1b41a050`
- `05-tools-AGENTS.md`：`9c40e993963895f090a8c7ec2005d80f`

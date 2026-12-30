# -*- coding: utf-8 -*-
"""把 good10.png 的 11 件新物品登记进 data/items.json 与 data/quality.json。
8~12 号（wood_chip/dried_sinew/quenched_sand/cold_steel_ingot/starwood）
是已有突破材料，只换图标（assets/icons 下同名 PNG 自动覆盖字符画），数据不动。
"""
import json, io, collections

BASE = "data/"
new_items = {
    "darkwind_token": {
        "name": "黑风腰牌", "sell": 60, "harvest": True,
        "desc": "黑风裹着的一块旧腰牌，皮革发亮，牌面刻着看不清的门派记号。山里的老物件，识货的人才收。",
    },
    "mountain_stone_heart": {
        "name": "山魈石心", "sell": 45, "harvest": True,
        "desc": "深山石缝里挖出的石心，纹路一圈圈绕着，握久了竟有些温热。据说山魈出没的地方才有。",
    },
    "puppeteer_soulthread": {
        "name": "傀师魂线", "sell": 55, "harvest": True,
        "desc": "一团绕得极细的灰线，凑近看像有淡淡的人影缠在里头。傀儡师用来牵动木偶的邪门东西。",
    },
    "frost_ape_sinew": {
        "name": "霜猿筋", "sell": 40, "harvest": True,
        "desc": "雪线以上霜猿的筋，冻得发硬，韧得像铁丝。武人拿它练臂力，药铺拿它泡酒。",
    },
    "dark_chi_core": {
        "name": "玄螭灵核", "sell": 90, "harvest": True,
        "desc": "玄螭体内凝出的灵核，旋纹流转，贴着耳边能听见低低的水声。是可遇不可求的至宝。",
    },
    "qingming_tassel": {
        "name": "青冥剑穗", "sell": 70, "harvest": True,
        "desc": "一束青冥色的剑穗，丝缕在暗处泛着幽光。系在剑柄上，出鞘时随风轻扬。",
    },
    "jiao_heart_scale": {
        "name": "蛟心鳞", "sell": 75, "harvest": True,
        "desc": "蛟龙心口的一片鳞，边缘泛着淡金，坚不可摧。水族传说里能辟水火。",
    },
    "qingcui_grass": {
        "name": "青萃草", "sell": 8, "harvest": True,
        "desc": "叶色青翠的一丛小草，掐断有清苦的汁液。药铺常见，捣碎了能清热。",
    },
    "vein_ore": {
        "name": "纹岩矿", "sell": 20, "harvest": True,
        "desc": "石面天然生着一圈圈水纹的矿石，敲开里头是层层的纹路。匠人喜欢拿它做摆件。",
    },
    "ancient_cypress": {
        "name": "古柏残片", "sell": 30, "harvest": True,
        "desc": "老柏树上剥落的一块残木，纹理扭曲，年轮细密。数百年才长成这样的料。",
    },
    "frost_reishi": {
        "name": "玄霜灵芝", "sell": 85, "harvest": True,
        "desc": "崖壁阴面长出的灵芝，菌盖凝着一层白霜。服之神清气爽，是难得的灵药。",
    },
}

new_quality = {
    "darkwind_token": "blue:中",
    "mountain_stone_heart": "green:上",
    "puppeteer_soulthread": "blue:下",
    "frost_ape_sinew": "green:中",
    "dark_chi_core": "purple:中",
    "qingming_tassel": "blue:上",
    "jiao_heart_scale": "blue:中",
    "qingcui_grass": "white:中",
    "vein_ore": "green:下",
    "ancient_cypress": "green:中",
    "frost_reishi": "purple:下",
}

items = json.load(io.open(BASE + "items.json", encoding="utf-8"), object_pairs_hook=collections.OrderedDict)
added, skipped = [], []
for k, v in new_items.items():
    if k in items:
        skipped.append(k)
        continue
    items[k] = v
    added.append(k)
io.open(BASE + "items.json", "w", encoding="utf-8").write(
    json.dumps(items, ensure_ascii=False, indent=2) + "\n")

q = json.load(io.open(BASE + "quality.json", encoding="utf-8"), object_pairs_hook=collections.OrderedDict)
qt = q["ITEM_QUALITY"]
for k, v in new_quality.items():
    if k not in qt:
        qt[k] = v
io.open(BASE + "quality.json", "w", encoding="utf-8").write(
    json.dumps(q, ensure_ascii=False, indent=2) + "\n")

print("items added:", len(added), added)
print("items skipped (already exist):", skipped)
print("quality total:", len(qt))

# -*- coding: utf-8 -*-
"""修正 good10 登记：1~5、7 号是已有突破材料（拼音 id），
撤销误加的英文重复 id，并把切好的图标改挂到已有拼音 id 上。
"""
import json, io, os, collections

# 误加的英文 id -> 已有拼音 id
DUPES = {
    "darkwind_token": "heifeng_token",
    "mountain_stone_heart": "shanxiao_heart",
    "puppeteer_soulthread": "kuishi_thread",
    "frost_ape_sinew": "shuangyuan_tendon",
    "dark_chi_core": "xuanchi_core",
    "jiao_heart_scale": "jiaoxin_scale",
}

# 1) 图标改名：错误 id 的 png -> 已有拼音 id（覆盖占位图）
for wrong, right in DUPES.items():
    src = "assets/icons/%s.png" % wrong
    dst = "assets/icons/%s.png" % right
    if os.path.exists(src):
        if os.path.exists(dst):
            os.remove(dst)
        os.rename(src, dst)
        print("icon:", wrong, "->", right)
    # 同名 .import 也清掉，让 Godot 重新导入
    for suffix in (".png.import",):
        p = "assets/icons/%s%s" % (wrong, suffix)
        if os.path.exists(p):
            os.remove(p)
            print("  removed stale", p)

# 2) items.json / quality.json 撤销误加的英文 id
for path, root in (("data/items.json", None), ("data/quality.json", "ITEM_QUALITY")):
    d = json.load(io.open(path, encoding="utf-8"), object_pairs_hook=collections.OrderedDict)
    target = d[root] if root else d
    for wrong in DUPES:
        if wrong in target:
            del target[wrong]
            print(path, "removed", wrong)
    io.open(path, "w", encoding="utf-8").write(
        json.dumps(d, ensure_ascii=False, indent=2) + "\n")

print("done")

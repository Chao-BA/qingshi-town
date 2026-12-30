extends RefCounted
## 武道路线 + 各派行迹节点数据（武道页）。
##
## 口径（2026-11-28 用户定）：
##   · 行囊顶部已有「武道」页签，点开是六个竖排长方形格子：风林火山阴雷（12-11 改序）。
##   · 点一格 = 选这条路线；六格保留，选中那格高亮。
##   · 加点顺序：沿连线顺序解锁，不能跳点；前置节点「点亮即可（≥1 级）」；
##     大节点要求所有直接前置都点亮，不要求满级（《武道加点树.md》§5）。
##   · 风、山、火、林、雷、阴六派均已做成可加点（山/火/林/雷 11-29，阴 11-29）。
##   · 领悟点先给固定测试值 20，真实来源（升级/奇遇）后接。
##
## 数据由 main 持有并注入 inventory_ui。老存档没有 wudao 字段就保持未选，
## 不声明 class_name（新全局类要刷缓存，踩过 QualityDB 的坑）。

signal changed

## 顺序固定：界面六格、存档往返都按这个来；Dictionary 顺序不稳，别依赖遍历。
## 用户 2026-12-11 定：六门按《孙子兵法》「其疾如风，其徐如林，侵掠如火，
## 不动如山，难知如阴，动如雷震」顺序摆，即 风林火山阴雷（原 风山火林雷阴）。
const PATHS := ["风", "林", "火", "山", "阴", "雷"]
## 六门底部状态字：每门那一句四字诀，替换原「点击进入\n行迹」。
## 用户 2026-12-11 定，字体颜色沿用原状态字（GOLD 底 + DIM modulate），不改。
const PHRASE := {
	"风": "其疾如风",
	"林": "其徐如林",
	"火": "侵掠如火",
	"山": "不动如山",
	"阴": "难知如阴",
	"雷": "动如雷震",
}
## 流派定位文案取自《武道加点树.md》§2，界面格右侧的小字。
const STYLE := {
	"风": "迅捷 · 闪避 / 连击 / 多动",
	"山": "坚厚 · 防御 / 免伤 / 气血",
	"火": "刚猛 · 攻击 / 会心 / 溅射",
	"林": "生机 · 恢复 / 吸血 / 反伤",
	"雷": "破势 · 增伤 / 破防 / 会心",
	"阴": "玄秘 · 抗性 / 真气 / 免死",
}

## 风派 18 节点：10 小 / 5 中 / 3 大。pos 是预览里的归一化坐标，
## 节点树控件按自身尺寸缩放绘制；prereq 是真实前置（连线只画这些，不能跳点）。
## 大节点数值按文档：风隐无踪闪避+12%；追风掣电集气速度+40% 按 180 基准折算 +72；
## 项目暂时没有"连击伤害"字段，风卷残云先借 crit_damage +40 展示，等该字段做出来再挪。
## desc 是《武道加点树.md》§2 风派的效果文案，右侧属性面板直接显示。
## 大节点多一个 glyph：圆内极简符号（speed 速度线 / veil 隐身环 / combo 连击弧），
## 只用于节点树绘制，不参与数值。
## 构图（2026-11-28 用户定）：大节点收在中心附近、小节点往外圈铺，三条前置链各占 120° 扇区，
## 从中心「轻身」出发绕一圈回到近中心的大节点；线画成三个互不相交的花瓣，避免线线重叠。
## 中心 (0.5,0.5)：小节点 r≈0.34~0.40，中节点 r≈0.22，大节点 r≈0.15。
const WIND_NODES := [
	# 中心起点
	{"id":"轻身", "name":"轻身", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.500, 0.500), "prereq":[], "bonus":{"move":1}, "desc":"移动 +1"},
	# 链一（右下 → 下 → 左下，扇区 15°~105°）
	{"id":"疾行", "name":"疾行", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.828, 0.588), "prereq":["轻身"], "bonus":{"qi_speed":8}, "desc":"集气 +8"},
	{"id":"顺风", "name":"顺风", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.783, 0.783), "prereq":["疾行"], "bonus":{"qi_speed":8}, "desc":"集气 +8"},
	{"id":"快意", "name":"快意", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.604, 0.886), "prereq":["顺风"], "bonus":{"qi_speed":30}, "desc":"先手集气 +30"},
	{"id":"眼疾", "name":"眼疾", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.412, 0.828), "prereq":["快意"], "bonus":{"hit":1}, "desc":"命中 +1%"},
	{"id":"连环", "name":"连环", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.500, 0.720), "prereq":["眼疾"], "bonus":{"combo":2}, "desc":"连击 +2%"},
	{"id":"追风掣电", "name":"追风掣电", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.575, 0.630), "prereq":["连环"], "bonus":{"qi_speed":72}, "desc":"集气速度 +40%", "glyph":"speed"},
	# 链二（左下 → 左 → 左上，扇区 135°~225°）
	{"id":"连击", "name":"连击", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.260, 0.740), "prereq":["轻身"], "bonus":{"combo":1}, "desc":"连击 +1%"},
	{"id":"迅捷", "name":"迅捷", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.114, 0.604), "prereq":["连击"], "bonus":{"counter":1}, "desc":"反击 +1%"},
	{"id":"腾挪", "name":"腾挪", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.114, 0.396), "prereq":["迅捷"], "bonus":{"hp":20}, "desc":"气血 +20"},
	{"id":"身轻如燕", "name":"身轻如燕", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.260, 0.260), "prereq":["腾挪"], "bonus":{"move":1}, "desc":"移动 +1"},
	{"id":"踏雪无痕", "name":"踏雪无痕", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.310, 0.390), "prereq":["身轻如燕"], "bonus":{"dodge":2}, "desc":"闪避 +2%"},
	{"id":"风隐无踪", "name":"风隐无踪", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.350, 0.500), "prereq":["踏雪无痕"], "bonus":{"dodge":12}, "desc":"闪避率 +12%", "glyph":"veil"},
	# 链三（左上 → 上 → 右上，扇区 255°~345°）
	{"id":"追风", "name":"追风", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.412, 0.172), "prereq":["轻身"], "bonus":{"dodge":1}, "desc":"闪避 +1%"},
	{"id":"神行", "name":"神行", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.604, 0.114), "prereq":["追风"], "bonus":{"move":1}, "desc":"移动 +1"},
	{"id":"健步如飞", "name":"健步如飞", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.783, 0.217), "prereq":["神行"], "bonus":{"qi_speed":15}, "desc":"集气 +15"},
	{"id":"一骑绝尘", "name":"一骑绝尘", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.828, 0.412), "prereq":["健步如飞"], "bonus":{"qi_speed":15}, "desc":"集气 +15"},
	{"id":"风卷残云", "name":"风卷残云", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.575, 0.370), "prereq":["一骑绝尘"], "bonus":{"crit_damage":40}, "desc":"连击伤害 +40%", "glyph":"combo"},
]

## 山派 18 节点：10 小 / 5 中 / 3 大，名字与每次效果取自《武道加点树.md》§2「山 · 坚厚」。
## 构图（2026-11-29 用户手绘定，第三版「中央峰起、三路收山脚」）：
##   · 起点「壮体」立于中央主峰峰顶。左路沿左坡下到鞍部、折上左山尖、再沿左坡落到左下角，
##     末端向右折到山脚（泰山崩）；右路是它的镜像（金刚不坏）。
##   · 第三路（硬功 → 万夫莫开）从主峰沿山脊竖直下行到底部，落在两只山脚中间。
##   · 三路末端都压在山脚，整座山的轮廓被包一圈；山脚中间留白，像山门。
## 大节点 glyph：shield 盾（免伤）/ peak 山峰（气血）/ wall 砖墙（防御）。
## 数值口径：
##   · 泰山崩「气血上限 +30%」按基准 220 折算 +66；万夫莫开「防御 +30%」按基准 19 折算 +6。
##   · 铜墙铁壁「被会心伤害 -20%」项目里没有该字段，先按免伤 +12 记（避免和金刚不坏 +20 叠太高）。
const MOUNTAIN_NODES := [
	# 中央主峰峰顶：三条链的根
	{"id":"壮体", "name":"壮体", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.500, 0.150), "prereq":[], "bonus":{"hp":30}, "desc":"气血 +30"},
	# 右路（防御链）：主峰 → 右坡鞍部 → 折上右山尖 → 右坡下行 → 右下角折回山脚
	{"id":"铁壁", "name":"铁壁", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.588, 0.240), "prereq":["壮体"], "bonus":{"def":3}, "desc":"防御 +3"},
	{"id":"磐石", "name":"磐石", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.670, 0.360), "prereq":["铁壁"], "bonus":{"damage_reduce":1}, "desc":"免伤 +1%"},
	{"id":"强身", "name":"强身", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.762, 0.252), "prereq":["磐石"], "bonus":{"hp":30}, "desc":"气血 +30"},
	{"id":"金身", "name":"金身", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.804, 0.430), "prereq":["强身"], "bonus":{"def":3}, "desc":"防御 +3"},
	{"id":"积甲如山", "name":"积甲如山", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.832, 0.640), "prereq":["金身"], "bonus":{"def":8}, "desc":"防御 +8"},
	{"id":"金刚不坏", "name":"金刚不坏", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.732, 0.782), "prereq":["积甲如山"], "bonus":{"damage_reduce":20}, "desc":"免伤 +20%", "glyph":"shield"},
	# 左路（气血链）：镜像
	{"id":"稳如泰山", "name":"稳如泰山", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.412, 0.240), "prereq":["壮体"], "bonus":{"damage_reduce":1}, "desc":"免伤 +1%"},
	{"id":"厚重", "name":"厚重", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.330, 0.360), "prereq":["稳如泰山"], "bonus":{"hp":20}, "desc":"气血 +20"},
	{"id":"守株", "name":"守株", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.238, 0.252), "prereq":["厚重"], "bonus":{"counter":1}, "desc":"反击 +1%"},
	{"id":"横练", "name":"横练", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.196, 0.430), "prereq":["守株"], "bonus":{"crit_res":1}, "desc":"会心抗性 +1%"},
	{"id":"金钟罩", "name":"金钟罩", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.168, 0.640), "prereq":["横练"], "bonus":{"damage_reduce":2}, "desc":"免伤 +2%"},
	{"id":"泰山崩", "name":"泰山崩", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.268, 0.782), "prereq":["金钟罩"], "bonus":{"hp":66}, "desc":"气血上限 +30%", "glyph":"peak"},
	# 第三路（硬功链）：沿山脊竖直下到底，落在左右山脚之间
	{"id":"硬功", "name":"硬功", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.512, 0.336), "prereq":["壮体"], "bonus":{"def":2}, "desc":"防御 +2"},
	{"id":"铜墙铁壁", "name":"铜墙铁壁", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.474, 0.470), "prereq":["硬功"], "bonus":{"damage_reduce":12}, "desc":"被会心伤害 -20%"},
	{"id":"不动如山", "name":"不动如山", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.516, 0.600), "prereq":["铜墙铁壁"], "bonus":{"hp":60}, "desc":"气血 +60"},
	{"id":"铁骨", "name":"铁骨", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.486, 0.725), "prereq":["不动如山"], "bonus":{"crit_res":3}, "desc":"会心抗性 +3%"},
	{"id":"万夫莫开", "name":"万夫莫开", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.502, 0.880), "prereq":["铁骨"], "bonus":{"def":6}, "desc":"防御 +30%", "glyph":"wall"},
]

## 火派 18 节点：10 小 / 5 中 / 3 大，名字与每次效果取自《武道加点树.md》§2「火 · 刚猛」。
## 构图（2026-11-29 用户定）：直接沿用山派上一版「三峰并立」的坐标——山脚那格换成起点「刚力」，
## 三条链各收成一座火头：中峰最高（力拔千钧 · 攻击），左峰 焚天（会心伤害），右峰 燎原（溅射）。
## 数值口径：
##   · 力拔千钧「攻击 +35%」按攻击基准 40 折算 +14。
##   · 破甲 / 破坚「无视 3% 防御」项目没有破防字段，先按攻击 +2 记，等破防做出来再挪。
##   · 乘胜追击「会心后增伤 +10%」借 crit_damage，同为会心方向。
##   · 排山倒海 / 一鼓作气 / 燎原 是机制节点（溅射、开场集气），暂无对应字段，bonus 先留空，
##     desc 照文档显示；等战斗系统接溅射再补数值。
## 大节点 glyph：up 上行箭头（攻击）/ flame 火苗（会心伤害）/ burst 放射（溅射）。
const FIRE_NODES := [
	# 山脚正中：三条链的根
	{"id":"刚力", "name":"刚力", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.500, 0.870), "prereq":[], "bonus":{"atk":4}, "desc":"攻击 +4"},
	# 中峰（主峰，最高）：攻击线，之字上行
	{"id":"神力", "name":"神力", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.500, 0.700), "prereq":["刚力"], "bonus":{"atk":4}, "desc":"攻击 +4"},
	{"id":"猛火", "name":"猛火", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.530, 0.600), "prereq":["神力"], "bonus":{"atk":4}, "desc":"攻击 +4"},
	{"id":"孔武有力", "name":"孔武有力", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.470, 0.500), "prereq":["猛火"], "bonus":{"atk":8}, "desc":"攻击 +8"},
	{"id":"气力", "name":"气力", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.530, 0.400), "prereq":["孔武有力"], "bonus":{"mp":12}, "desc":"真气 +12"},
	{"id":"战意", "name":"战意", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.472, 0.300), "prereq":["气力"], "bonus":{"qi_speed":8}, "desc":"集气 +8"},
	{"id":"力拔千钧", "name":"力拔千钧", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.500, 0.180), "prereq":["战意"], "bonus":{"atk":14}, "desc":"攻击 +35%", "glyph":"up"},
	# 左峰（会心线）：先向左铺开再折回收尖
	{"id":"会心", "name":"会心", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.348, 0.838), "prereq":["刚力"], "bonus":{"crit":1}, "desc":"会心 +1%"},
	{"id":"暴击", "name":"暴击", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.270, 0.742), "prereq":["会心"], "bonus":{"crit_damage":2}, "desc":"会心伤害 +2%"},
	{"id":"烈焰", "name":"烈焰", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.208, 0.650), "prereq":["暴击"], "bonus":{"crit_damage":4}, "desc":"会心伤害 +4%"},
	{"id":"乘胜追击", "name":"乘胜追击", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.135, 0.562), "prereq":["烈焰"], "bonus":{"crit_damage":10}, "desc":"会心后增伤 +10%"},
	{"id":"灼热", "name":"灼热", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.180, 0.455), "prereq":["乘胜追击"], "bonus":{"elem_damage":2}, "desc":"属性伤害 +2%"},
	{"id":"焚天", "name":"焚天", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.240, 0.360), "prereq":["灼热"], "bonus":{"crit_damage":30}, "desc":"会心伤害 +30%", "glyph":"flame"},
	# 右峰（破防 / 溅射线）：比左峰少一个节点，最后一段线放长
	{"id":"破甲", "name":"破甲", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.652, 0.838), "prereq":["刚力"], "bonus":{"atk":2}, "desc":"无视 3% 防御"},
	{"id":"破坚", "name":"破坚", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.730, 0.742), "prereq":["破甲"], "bonus":{"atk":2}, "desc":"无视 3% 防御"},
	{"id":"排山倒海", "name":"排山倒海", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.792, 0.650), "prereq":["破坚"], "bonus":{}, "desc":"溅射相邻敌人"},
	{"id":"一鼓作气", "name":"一鼓作气", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.838, 0.520), "prereq":["排山倒海"], "bonus":{}, "desc":"开场集气 +150"},
	{"id":"燎原", "name":"燎原", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.766, 0.360), "prereq":["一鼓作气"], "bonus":{}, "desc":"溅射伤害 +40%", "glyph":"burst"},
]

## 林派 18 节点：10 小 / 5 中 / 3 大，名字与每次效果取自《武道加点树.md》§2「林 · 生机」。
## 构图（2026-11-29 用户手绘第二版定，「沿叶缘包形」）：
##   · 三条链同根：起点「调息」在叶柄底，从这一点分出三路。
##   · 中路沿叶片中轴竖直上行到叶尖，末端落大节点「万木回春」。
##   · 左右两路沿**叶子外缘**走：先贴着下缘向外鼓、到叶片最宽处，再向内折回侧瓣缺口，
##     然后沿侧瓣内缘向上，末端各落一个大节点（血河 / 反噬）。
##   · 走的是外形不是叶脉：节点中心压在叶缘上（内缩约 12px），线包住整片叶子。
## 大节点 glyph：leaf 嫩叶（恢复）/ drop 血滴（吸血）/ rebound 回旋箭头（反伤）。
## 数值口径（林派的三个大节点都是百分比质变，项目里没有吸血/反伤字段）：
##   · 恢复类 → recover（基准 6），按「基准 × 百分比」折算：万木回春 40% ≈ +2。
##   · 吸血类暂借 recover（同为续航），1% 记 1 点；血河 20% 记 +8（按比例应 1.2，取大让面板有感觉）。
##   · 反伤类暂借 counter（基准 7）：还其彼身 +5、反噬 25% ≈ +2。
##   · 低血免伤借 damage_reduce、气血借 hp、真气借 mp，均为直给。
## 林派 18 节点：10 小 / 5 中 / 3 大，名字与每次效果取自《武道加点树.md》§2「林 · 生机」。
## 构图（2026-11-29 用户手绘第二版定，「三路同根 · 沿叶缘包形」）：
##   底图实测是一片三裂叶——顶部一个裂尖、下方左右各一个上翘的侧裂尖，三尖之间各有深缺口。
##   · 三条链同根：起点「调息」在叶柄底，从这一点分出三路。
##   · 中路沿叶片中轴竖直上行，到顶部裂尖落大节点「万木回春」。
##   · 左右两路贴着**底裂外缘**向外鼓、再向上收，末端落在左右侧裂尖，各一个大节点（血河 / 反噬）。
##   · 走外形不走叶脉：节点中心一律压在自己那侧的叶缘上（内缩 8px，圆一半在叶外），
##     三路合起来把整片叶子包一圈；叶缘的缺口由轮廓本身表达，不再额外画折返。
## 大节点 glyph：leaf 嫩叶（恢复）/ drop 血滴（吸血）/ rebound 回旋箭头（反伤）。
## 数值口径（林派的三个大节点都是百分比质变，项目里没有吸血/反伤字段）：
##   · 恢复类 → recover（基准 6），按「基准 × 百分比」折算：万木回春 40% ≈ +2。
##   · 吸血类暂借 recover（同为续航），1% 记 1 点；血河 20% 记 +8（按比例应 1.2，取大让面板有感觉）。
##   · 反伤类暂借 counter（基准 7）：还其彼身 +5、反噬 25% ≈ +2。
##   · 低血免伤借 damage_reduce、气血借 hp、真气借 mp，均为直给。
const FOREST_NODES := [
	# 主干（恢复线）：叶柄底 → 顶部裂尖，8 个节点
	{"id":"调息", "name":"调息", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.503, 0.930), "prereq":[], "bonus":{"recover":2}, "desc":"恢复 +2"},
	{"id":"养气", "name":"养气", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.505, 0.815), "prereq":["调息"], "bonus":{"recover":2}, "desc":"恢复 +2"},
	{"id":"疗伤", "name":"疗伤", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.508, 0.693), "prereq":["养气"], "bonus":{"recover":4}, "desc":"恢复 +4"},
	{"id":"回春", "name":"回春", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.512, 0.585), "prereq":["疗伤"], "bonus":{"recover":4}, "desc":"气血低于 50% 时恢复 +4"},
	{"id":"绵长", "name":"绵长", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.518, 0.480), "prereq":["回春"], "bonus":{"mp":12}, "desc":"真气 +12"},
	{"id":"生生不息", "name":"生生不息", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.525, 0.375), "prereq":["绵长"], "bonus":{"recover":2}, "desc":"恢复 +2"},
	{"id":"枯木逢春", "name":"枯木逢春", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.535, 0.268), "prereq":["生生不息"], "bonus":{"recover":2}, "desc":"濒死时回血 30%"},
	{"id":"万木回春", "name":"万木回春", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.548, 0.108), "prereq":["枯木逢春"], "bonus":{"recover":2}, "desc":"恢复 +40%", "glyph":"leaf"},
	# 左路（吸血线）：起点 → 沿底裂左外缘上行 → 左侧裂尖
	{"id":"吸血", "name":"吸血", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.430, 0.845), "prereq":["调息"], "bonus":{"recover":1}, "desc":"吸血 +1%"},
	{"id":"噬血", "name":"噬血", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.308, 0.745), "prereq":["吸血"], "bonus":{"recover":1}, "desc":"吸血 +1%"},
	{"id":"血海", "name":"血海", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.249, 0.640), "prereq":["噬血"], "bonus":{"recover":3}, "desc":"吸血 +3%"},
	{"id":"护体", "name":"护体", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.234, 0.535), "prereq":["血海"], "bonus":{"hp":30}, "desc":"气血 +30"},
	{"id":"血河", "name":"血河", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.249, 0.418), "prereq":["护体"], "bonus":{"recover":8}, "desc":"吸血 +20%", "glyph":"drop"},
	# 右路（反伤线）：起点 → 沿底裂右外缘上行 → 右侧裂尖
	{"id":"借力打力", "name":"借力打力", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.565, 0.845), "prereq":["调息"], "bonus":{"counter":2}, "desc":"反伤 +2%"},
	{"id":"以柔制刚", "name":"以柔制刚", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.688, 0.745), "prereq":["借力打力"], "bonus":{"counter":2}, "desc":"反伤 +2%"},
	{"id":"还其彼身", "name":"还其彼身", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.751, 0.640), "prereq":["以柔制刚"], "bonus":{"counter":5}, "desc":"反伤 +5%"},
	{"id":"百折不挠", "name":"百折不挠", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.766, 0.535), "prereq":["还其彼身"], "bonus":{"damage_reduce":8}, "desc":"低血时免伤 +8%"},
	{"id":"反噬", "name":"反噬", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.750, 0.418), "prereq":["百折不挠"], "bonus":{"counter":2}, "desc":"反伤 +25%", "glyph":"rebound"},
]

## 雷派 18 节点：10 小 / 5 中 / 3 大，名字与每次效果取自《武道加点树.md》§2「雷 · 破势」。
## 构图（2026-11-29 定，配合底图「中央折角闪电 + 两侧对称云头回纹」）：
##   · 中路（破防线，8 个）就是那道闪电本身：从顶端斜劈而下 → 中部一个急折向右 → 再斜劈到底，
##     折角处单独一个节点「势」，末端的「破军」落在闪电的落点上。
##   · 左路（攻击线，5 个）走左下侧方折回纹：上 → 左 → 上 → 右，收成一道雷纹勾脚，末端「万钧」。
##   · 右路（会心线，5 个）是它的镜像，末端「天雷引」。
## 大节点 glyph：up 上行箭头（攻击）/ spark 四角星（会心伤害）/ bolt 闪电（增伤）。
## 数值口径（雷派是六派里字段覆盖最差的一派，先按下面的借法记，等战斗系统出字段再挪）：
##   · 攻击类直给 atk：拔山扛鼎 +4、力拔山兮 +8、万钧「攻击 +35%」按基准 40 折 +14。
##   · 会心类直给：雷霆 会心 +1%、天雷 会心率 +2%、雷霆万钧 会心伤害 +4%、天雷引 +30%。
##   · **破防类借 atk**：项目没有破防字段，沿用火派「无视 3% 防御 ≈ atk 2」的口径——
##     破防 / 滴水穿石 atk +2、裂甲（破甲 1%）atk +1、跬步千里（破防 8%）atk +3。
##   · **增伤类借 crit_damage**：同为伤害倍率，且单位都是百分点，1% 记 1 点——
##     蓄力 +1、斗志昂扬 +1、势如破竹 +5、破军「增伤 +25%」+25。
##   · 稳扎稳打「力量每高目标 1 点 增伤 +1%」是条件型，数值随目标浮动，bonus 先留空。
##   · 势 = 真气 +12、迅雷 = 集气 +8，直给。
const THUNDER_NODES := [
	# 中路（破防线）：闪电主干，顶端 → 急折 → 落点
	{"id":"破防", "name":"破防", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.596, 0.062), "prereq":[], "bonus":{"atk":2}, "desc":"无视 3% 防御"},
	{"id":"滴水穿石", "name":"滴水穿石", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.532, 0.192), "prereq":["破防"], "bonus":{"atk":2}, "desc":"无视 3% 防御"},
	{"id":"裂甲", "name":"裂甲", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.468, 0.322), "prereq":["滴水穿石"], "bonus":{"atk":1}, "desc":"破甲 +1%"},
	{"id":"稳扎稳打", "name":"稳扎稳打", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.404, 0.452), "prereq":["裂甲"], "bonus":{}, "desc":"力量每高目标 1 点 增伤 +1%"},
	{"id":"势", "name":"势", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.532, 0.492), "prereq":["稳扎稳打"], "bonus":{"mp":12}, "desc":"真气 +12"},
	{"id":"跬步千里", "name":"跬步千里", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.500, 0.628), "prereq":["势"], "bonus":{"atk":3}, "desc":"破防 +8%"},
	{"id":"势如破竹", "name":"势如破竹", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.452, 0.760), "prereq":["跬步千里"], "bonus":{"crit_damage":5}, "desc":"增伤 +5%"},
	{"id":"破军", "name":"破军", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.404, 0.892), "prereq":["势如破竹"], "bonus":{"crit_damage":25}, "desc":"增伤 +25%", "glyph":"bolt"},
	# 左路（攻击线）：左下侧方折回纹，上 → 左 → 上 → 右
	# 2026-11-29：左右两路整体上移 0.20（原 0.560~0.870 沉在底部），落在 0.360~0.670，
	# 嵌进底图两侧方折回纹的高度带，同时避开中路中段的「稳扎稳打 / 势」。
	{"id":"拔山扛鼎", "name":"拔山扛鼎", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.268, 0.670), "prereq":[], "bonus":{"atk":4}, "desc":"攻击 +4"},
	{"id":"蓄力", "name":"蓄力", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.268, 0.515), "prereq":["拔山扛鼎"], "bonus":{"crit_damage":1}, "desc":"增伤 +1%"},
	{"id":"斗志昂扬", "name":"斗志昂扬", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.112, 0.515), "prereq":["蓄力"], "bonus":{"crit_damage":1}, "desc":"增伤 +1%"},
	{"id":"力拔山兮", "name":"力拔山兮", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.112, 0.360), "prereq":["斗志昂扬"], "bonus":{"atk":8}, "desc":"攻击 +8"},
	{"id":"万钧", "name":"万钧", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.252, 0.360), "prereq":["力拔山兮"], "bonus":{"atk":14}, "desc":"攻击 +35%", "glyph":"up"},
	# 右路（会心线）：镜像
	{"id":"雷霆", "name":"雷霆", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.732, 0.670), "prereq":[], "bonus":{"crit":1}, "desc":"会心 +1%"},
	{"id":"迅雷", "name":"迅雷", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.732, 0.515), "prereq":["雷霆"], "bonus":{"qi_speed":8}, "desc":"集气 +8"},
	{"id":"天雷", "name":"天雷", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.888, 0.515), "prereq":["迅雷"], "bonus":{"crit":2}, "desc":"会心率 +2%"},
	{"id":"雷霆万钧", "name":"雷霆万钧", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.888, 0.360), "prereq":["天雷"], "bonus":{"crit_damage":4}, "desc":"会心伤害 +4%"},
	{"id":"天雷引", "name":"天雷引", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.748, 0.360), "prereq":["雷霆万钧"], "bonus":{"crit_damage":30}, "desc":"会心伤害 +30%", "glyph":"spark"},
]

## 阴派 18 节点：10 小 / 5 中 / 3 大，三路对应派系定位「玄秘 · 抗性 / 真气 / 免死」。
## 构图（2026-11-29 二次定稿，配合底图「弯月 C 形 + 圆球」）：节点坐标全部取自底图实测——
##   外弧是以 (0.50,0.50) 为心、rx=ry=0.33 的 270° 弧（y=0.5 处 x≈0.17，x=0.5 处 y≈0.17/0.83）；
##   内弧 rx=0.17、ry=0.245（y=0.5 处 x≈0.33，上下端 y≈0.24/0.73）；圆球心 (0.613,0.548)、r≈0.063。
##   · 外弧路（真气线，8 个）走外弧 θ=60°→315°，从右下尖端绕左侧到右上尖端，末端「归元」。
##   · 内弧路（抗性线，5 个）走内弧 θ=90°→270°，末端「玄阴不灭」落在内弧上端。
##   · 右路（免死线，5 个）走月牙开口的右侧留白，向内汇聚，末端「九转还魂」落在圆球中心。
##   三个大节点分散在右上 / 内弧顶 / 球心，互不挤占；两颗弧尖和球之间的留白给标签用。
## 2026-11-29 用户微调：外弧上段「小还丹 / 气海 / 归元」径向外扩 0.06（连线拉长、不必贴弧），
##   「敛息」下移 0.06；「凝神」改三路总起点（服气、摄魂的前置都指向它），底部成 Y 形。
## 数值口径：真气直给 mp；抗性直给 def / damage_reduce / crit_res；
##   免死没有对应字段，「九转还魂」暂借 hp +35（按「气血 +35%」折算，同火派借法），
##   「还阳」借 recover +4。等战斗系统出免死字段再挪。
## 注：本地没有《武道加点树.md》原文，阴派节点名与数值是按 STYLE 定位拟的占位版，
##   拿到原表后按 name / desc / bonus 逐条替换即可，pos 与 prereq 不用动。
const YIN_NODES := [
	# 外弧路（真气线）：θ=60° → 315°，绕左侧一整圈
	{"id":"凝神", "name":"凝神", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.665, 0.786), "prereq":[], "bonus":{"mp":8}, "desc":"真气 +8"},
	{"id":"敛息", "name":"敛息", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.463, 0.888), "prereq":["凝神"], "bonus":{"mp":6}, "desc":"真气 +6"},
	{"id":"沉气", "name":"沉气", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.276, 0.742), "prereq":["敛息"], "bonus":{"qi_speed":8}, "desc":"集气 +8"},
	{"id":"玄泉", "name":"玄泉", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.176, 0.561), "prereq":["沉气"], "bonus":{"mp":6}, "desc":"真气 +6"},
	{"id":"周天", "name":"周天", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.202, 0.361), "prereq":["玄泉"], "bonus":{"qi_speed":8}, "desc":"集气 +8"},
	# 2026-11-29 用户要求：外弧上段三个节点径向外扩 0.06，连线拉长、不必贴弧
	{"id":"小还丹", "name":"小还丹", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.317, 0.156), "prereq":["周天"], "bonus":{"mp":20}, "desc":"真气 +20"},
	{"id":"气海", "name":"气海", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.558, 0.147), "prereq":["小还丹"], "bonus":{"mp":25}, "desc":"真气 +25"},
	{"id":"归元", "name":"归元", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.776, 0.224), "prereq":["气海"], "bonus":{"mp":40}, "desc":"真气 +40", "glyph":"moon"},
	# 内弧路（抗性线）：θ=90° → 270°。服气前置改凝神，底部与外弧路连成 Y 形
	{"id":"服气", "name":"服气", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.500, 0.730), "prereq":["凝神"], "bonus":{"def":2}, "desc":"防御 +2"},
	{"id":"辟邪", "name":"辟邪", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.380, 0.658), "prereq":["服气"], "bonus":{"damage_reduce":2}, "desc":"免伤 +2%"},
	{"id":"静心", "name":"静心", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.330, 0.485), "prereq":["辟邪"], "bonus":{"crit_res":2}, "desc":"抗会心 +2%"},
	{"id":"磐心", "name":"磐心", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.380, 0.312), "prereq":["静心"], "bonus":{"def":8}, "desc":"防御 +8"},
	{"id":"玄阴不灭", "name":"玄阴不灭", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.500, 0.240), "prereq":["磐心"], "bonus":{"damage_reduce":8}, "desc":"免伤 +8%", "glyph":"shield"},
	# 右路（免死线）：月牙开口右侧留白，向圆球汇聚
	{"id":"摄魂", "name":"摄魂", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.780, 0.780), "prereq":["凝神"], "bonus":{"hp":8}, "desc":"气血 +8"},
	{"id":"幽遁", "name":"幽遁", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.840, 0.690), "prereq":["摄魂"], "bonus":{"dodge":2}, "desc":"闪避 +2%"},
	{"id":"影遁", "name":"影遁", "tier":"s", "cost":1, "max":3, "pos":Vector2(0.840, 0.590), "prereq":["幽遁"], "bonus":{"dodge":2}, "desc":"闪避 +2%"},
	{"id":"还阳", "name":"还阳", "tier":"m", "cost":2, "max":2, "pos":Vector2(0.770, 0.520), "prereq":["影遁"], "bonus":{"recover":4}, "desc":"恢复 +4"},
	{"id":"九转还魂", "name":"九转还魂", "tier":"b", "cost":4, "max":1, "pos":Vector2(0.613, 0.548), "prereq":["还阳"], "bonus":{"hp":35}, "desc":"气血 +35%", "glyph":"drop"},
]

## 派 → 节点表。新增派只在这里挂一条，nodes_for / edges_for / bonus_total 都跟着通。
const NODES := {
	"风": WIND_NODES,
	"山": MOUNTAIN_NODES,
	"火": FIRE_NODES,
	"林": FOREST_NODES,
	"雷": THUNDER_NODES,
	"阴": YIN_NODES,
}

## 山体轮廓装饰线（不是前置关系，只为把外形勾出来）：归一化折线，绘制时用暗色压在线下面。
## 2026-11-29 火派接上 AI 火焰底图后，原来那两条「内坡」暗线会横穿火焰，已全部撤掉；
## 机制留着，林/雷/阴 出图后如果符号撑不起轮廓，再按派挂折线。
const RIDGES := {}

var path := ""              # 空串 = 尚未选择；否则是 PATHS 中的一格
var points := 20            # 测试用领悟点，真实来源后接
var node_levels := {}       # {"节点名": 当前等级}；各派共用一个表（节点名不重复）


func select(id: String) -> bool:
	if not PATHS.has(id) or path == id:
		return false
	path = id
	changed.emit()
	return true


## 返回六门：清空当前路线但保留已点节点（再回来还在）。
## 注意：界面上的按钮已改成「重修」，这个保留给存档/测试用，不再由按钮触发。
func clear_path() -> void:
	if path.is_empty():
		return
	path = ""
	changed.emit()


## 重修：清空当前派的已点节点，按 cost×等级 全额退还领悟点，然后退回六门页。
## node_levels 虽是六派共用一张表，但这里只遍历当前派的节点，其他派不动。
## 返回本次退还的点数，界面据此显示「返还 N 点」。
func respec() -> int:
	if path.is_empty():
		return 0
	var refund := 0
	for n in nodes_for(path):
		var id := String(n["id"])
		var lv := level(id)
		if lv <= 0:
			continue
		refund += int(n["cost"]) * lv
		node_levels.erase(id)
	points += refund
	path = ""
	changed.emit()
	return refund


## 当前派若重修可退还多少领悟点（按钮高亮与状态栏提示用，不改任何状态）。
func respec_refund() -> int:
	if path.is_empty():
		return 0
	var refund := 0
	for n in nodes_for(path):
		var lv := level(String(n["id"]))
		if lv > 0:
			refund += int(n["cost"]) * lv
	return refund


func style_of(id: String) -> String:
	return String(STYLE.get(id, ""))


func is_valid(id: String) -> bool:
	return PATHS.has(id)


## 该派是否已经有节点数据（没有就是"路线图制作中"）。
func has_tree(which: String) -> bool:
	return NODES.has(which)


func nodes_for(which: String) -> Array:
	if not NODES.has(which):
		return []
	return (NODES[which] as Array).duplicate()


## 连线 = 前置关系，只画这些边；格式 [[前置id, 节点id], ...]。
func edges_for(which: String) -> Array:
	var out: Array = []
	if not NODES.has(which):
		return out
	for n in NODES[which]:
		for p in n["prereq"]:
			out.append([String(p), String(n["id"])])
	return out


## 山体轮廓装饰线：只是画面骨架，不参与加点与可达性判断。
func ridges_for(which: String) -> Array:
	if not RIDGES.has(which):
		return []
	return (RIDGES[which] as Array).duplicate()


## 节点定义：优先在当前派里找，找不到再全派搜一遍（存档里可能留着别的派的节点）。
func node_def(id: String) -> Dictionary:
	for n in nodes_for(path):
		if String(n["id"]) == id:
			return n
	for which in NODES:
		for n in NODES[which]:
			if String(n["id"]) == id:
				return n
	return {}


func level(id: String) -> int:
	return int(node_levels.get(id, 0))


## 返回空串 = 可加点；非空 = 不能加的具体原因（界面直接拿去显示）。
func allocate_block_reason(id: String) -> String:
	if not has_tree(path):
		return "该派路线图制作中"
	var def := node_def(id)
	if def.is_empty():
		return "没有这个节点"
	if level(id) >= int(def["max"]):
		return "「%s」已满级" % id
	if points < int(def["cost"]):
		return "领悟点不足（需 %d，剩 %d）" % [int(def["cost"]), points]
	for p in def["prereq"]:
		if level(String(p)) < 1:
			return "前置「%s」未点亮" % p
	return ""


func can_allocate(id: String) -> bool:
	return allocate_block_reason(id).is_empty()


func allocate(id: String) -> bool:
	if not can_allocate(id):
		return false
	var def := node_def(id)
	points -= int(def["cost"])
	node_levels[id] = level(id) + 1
	changed.emit()
	return true


## 二级属性加成总额：derived_stats.gd 通过 setup_wudao 读这里。
## 只统计**当前所选派**的节点 —— 一个角色只吃一条板块（换派后旧派不再加）。
func bonus_total(field: String) -> float:
	var total := 0.0
	for n in nodes_for(path):
		var lv := level(String(n["id"]))
		if lv <= 0:
			continue
		var b: Dictionary = n["bonus"]
		if b.has(field):
			total += float(b[field]) * float(lv)
	return total


func to_dict() -> Dictionary:
	return {"path": path, "points": points, "levels": node_levels.duplicate()}


## 老档兼容：levels 里可能只有风派，也可能混着多派；按各派节点的 max 夹一下再收。
func from_dict(d: Dictionary) -> void:
	var v := String(d.get("path", ""))
	path = v if PATHS.has(v) else ""
	points = maxi(0, int(d.get("points", 20)))
	node_levels.clear()
	var lv: Variant = d.get("levels", {})
	if lv is Dictionary:
		for which in NODES:
			for n in NODES[which]:
				var id := String(n["id"])
				var got := clampi(int(lv.get(id, 0)), 0, int(n["max"]))
				if got > 0:
					node_levels[id] = got
	changed.emit()

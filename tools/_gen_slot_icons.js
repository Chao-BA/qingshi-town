// 装备槽"空槽占位标识"生成器：32×32 像素图，低饱和土色 + 深棕描边，
// 和 assets/icons 里的实物图标同一套画风，但整体半透明、细节更少，
// 一眼能看出"这个位置放什么"，又不会被误认成已经穿上了东西。
// 用法：node tools/_gen_slot_icons.js [slot ...]   不带参数 = 全部 14 格一起重出。
const fs = require('fs');
const path = require('path');
const { readPNG, writePNG } = require('./_pnglib');

const OUT = path.join(__dirname, '..', 'assets', 'icons_slots');
const S = 32;

const C = {
  line: [43, 36, 28, 220],   // 描边：深棕，略透
  main: [109, 96, 73, 210],  // 主体土黄
  dark: [87, 76, 58, 210],   // 暗部
  lite: [132, 117, 86, 210], // 亮部
  gold: [154, 138, 104, 215],// 簪/金属件
};

function canvas() {
  return new Uint8Array(S * S * 4);
}
function put(px, x, y, col) {
  if (x < 0 || y < 0 || x >= S || y >= S) return;
  const i = (y * S + x) * 4;
  px[i] = col[0]; px[i + 1] = col[1]; px[i + 2] = col[2]; px[i + 3] = col[3];
}
function rect(px, x0, y0, x1, y1, col) {
  for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) put(px, x, y, col);
}
function hline(px, x0, x1, y, col) { rect(px, x0, y, x1, y, col); }

// 给不透明像素的四邻域描一圈边（外描边，不侵入形状内部）
function outline(px, col) {
  const src = px.slice();
  const a = (x, y) => (x < 0 || y < 0 || x >= S || y >= S) ? 0 : src[(y * S + x) * 4 + 3];
  for (let y = 0; y < S; y++) for (let x = 0; x < S; x++) {
    if (a(x, y) !== 0) continue;
    if (a(x - 1, y) || a(x + 1, y) || a(x, y - 1) || a(x, y + 1)) put(px, x, y, col);
  }
}

// 头冠：一顶帽子的品类剪影（圆顶 + 帽檐 + 帽带）。
// 格子实际只有 22px 显示，细节画多了会糊成一团 —— 这里只保留最能识别的三块面。
// 头冠槽能穿的就是草帽这类戴头上的东西，用帽子当标识语义也正好。
function head() {
  const px = canvas();
  // 帽冠（三级圆顶）
  hline(px, 13, 18, 9, C.lite);
  rect(px, 11, 10, 20, 10, C.lite);
  rect(px, 10, 11, 21, 14, C.main);
  // 帽带（中间一道深色，和草帽的竹篾区分开）
  hline(px, 10, 21, 13, C.dark);
  // 帽檐
  rect(px, 8, 15, 23, 15, C.lite);
  rect(px, 8, 16, 23, 16, C.dark);
  outline(px, C.line);
  return px;
}

function vline(px, x, y0, y1, col) { rect(px, x, y0, x, y1, col); }

// 圆/圆环：rOut 外半径，rIn 内半径（传 0 = 实心圆）。
// 半径都按像素加 0.35 容差，否则边缘会出现锯齿小洞。
function disc(px, cx, cy, rOut, rIn, col) {
  for (let y = Math.floor(cy - rOut); y <= Math.ceil(cy + rOut); y++) {
    for (let x = Math.floor(cx - rOut); x <= Math.ceil(cx + rOut); x++) {
      const d = Math.hypot(x - cx, y - cy);
      if (d <= rOut + 0.35 && d >= rIn - 0.35) put(px, x, y, col);
    }
  }
}

// ---------- 下面每个函数 = 一个槽位的品类剪影 ----------
// 统一原则：22px 显示、只有三到四个色阶、形状靠"外轮廓差异"区分，不靠细节。

// 项链：V 形链子 + 中央圆坠。链子走阶梯斜线，2px 粗才不会断成一串点。
function necklace() {
  const px = canvas();
  for (let i = 0; i < 6; i++) {
    rect(px, 9 + i, 7 + i, 10 + i, 8 + i, C.gold);    // 左链
    rect(px, 22 - i, 7 + i, 23 - i, 8 + i, C.gold);   // 右链
  }
  rect(px, 15, 14, 16, 16, C.dark);                   // 吊环
  disc(px, 16, 18, 3.2, 0, C.main);                   // 坠子
  put(px, 15, 17, C.lite); put(px, 16, 16, C.lite);   // 坠子高光
  outline(px, C.line);
  return px;
}

// 内甲：穿在衣服里面的内衬（中衣）—— 肩线 + 短袖根 + 交领 + 窄身。
// 只画"窄身 + 交领"会像一块木牌，必须有肩和袖根，才读得出是衣服；
// 袖根只外扩 2px，和外甲（袖子伸到格子边缘）区分开。
function inner() {
  const px = canvas();
  hline(px, 9, 22, 9, C.lite);         // 肩线
  rect(px, 9, 10, 10, 13, C.main);     // 左袖根
  rect(px, 21, 10, 22, 13, C.main);    // 右袖根
  rect(px, 11, 10, 20, 24, C.main);    // 窄身
  for (let i = 0; i < 4; i++) {        // 交领 V（2px 厚的斜线）
    rect(px, 12 + i, 10 + i, 12 + i, 11 + i, C.dark);
    rect(px, 19 - i, 10 + i, 19 - i, 11 + i, C.dark);
  }
  vline(px, 15, 14, 23, C.dark);       // 领口以下的对襟缝
  vline(px, 16, 14, 23, C.dark);
  hline(px, 11, 20, 24, C.dark);       // 下摆边
  outline(px, C.line);
  return px;
}

// 外甲：穿在外面的褂子 —— 肩线 + 长到格边的两只袖子 + 对襟 + 下摆。
// 粗布上衣和蓑衣都归这里，所以画"有袖的外褂"比"披风"覆盖得更准。
function outer() {
  const px = canvas();
  hline(px, 10, 21, 9, C.lite);        // 领口/肩线
  rect(px, 6, 10, 10, 17, C.main);     // 左袖（垂到袖口）
  rect(px, 21, 10, 25, 17, C.main);    // 右袖
  rect(px, 11, 10, 20, 23, C.main);    // 身
  vline(px, 15, 10, 23, C.lite);       // 对襟：左片压在上面的亮边
  vline(px, 16, 10, 23, C.dark);       // 右片在下面的暗边
  hline(px, 6, 10, 17, C.dark);        // 袖口
  hline(px, 21, 25, 17, C.dark);
  hline(px, 11, 20, 23, C.dark);       // 下摆边
  outline(px, C.line);
  return px;
}

// 腰间配饰：腰带 + 中央带扣 + 带扣下垂的荷包。
// 早先把荷包挂在左端，整格轮廓变成一把"手枪"（横条 + 左下角方块），所以改成居中对称。
function waist() {
  const px = canvas();
  rect(px, 7, 11, 24, 14, C.main);    // 腰带
  hline(px, 7, 24, 11, C.lite);
  hline(px, 7, 24, 14, C.dark);
  rect(px, 13, 10, 18, 15, C.gold);   // 带扣
  rect(px, 14, 11, 17, 14, C.dark);   // 扣心
  rect(px, 14, 16, 17, 16, C.dark);   // 系绳
  rect(px, 12, 17, 19, 22, C.main);   // 荷包
  hline(px, 12, 19, 17, C.dark);      // 袋口束带
  put(px, 16, 20, C.dark);            // 袋面纹
  outline(px, C.line);
  return px;
}

// 裤子：腰头 + 两条裤腿 + 裆部留空。裆部的缺口是识别关键，否则就是一块布。
function pants() {
  const px = canvas();
  rect(px, 9, 7, 22, 10, C.main);     // 腰头
  hline(px, 9, 22, 7, C.lite);
  rect(px, 9, 11, 14, 23, C.main);    // 左腿
  rect(px, 17, 11, 22, 23, C.main);   // 右腿
  rect(px, 15, 11, 16, 15, C.main);   // 裆（只连到一半，下面留空）
  hline(px, 9, 14, 23, C.dark);       // 裤脚
  hline(px, 17, 22, 23, C.dark);
  vline(px, 9, 11, 22, C.lite);       // 左腿外沿亮边
  outline(px, C.line);
  return px;
}

// 鞋子：单只侧视 —— 鞋头在左、鞋帮在右、鞋底一条深色。侧面剪影比一双鞋更好认。
function shoes() {
  const px = canvas();
  rect(px, 6, 17, 10, 19, C.main);    // 鞋头（比鞋身低一档）
  rect(px, 10, 15, 23, 19, C.main);   // 鞋身
  rect(px, 18, 11, 23, 14, C.main);   // 鞋帮
  hline(px, 18, 23, 11, C.dark);      // 鞋口
  hline(px, 12, 17, 16, C.dark);      // 鞋面两道褶
  hline(px, 12, 17, 18, C.dark);
  rect(px, 6, 20, 24, 21, C.dark);    // 鞋底（鞋头略出一点，鞋跟不出头）
  outline(px, C.line);
  return px;
}

// 武器：长剑，剑尖朝上 —— 长刃 + 宽护手 + 短柄 + 圆首。
function weapon() {
  const px = canvas();
  hline(px, 15, 16, 4, C.lite);       // 剑尖
  rect(px, 14, 5, 17, 18, C.main);    // 刃
  vline(px, 15, 5, 18, C.lite);       // 剑脊亮
  vline(px, 17, 5, 18, C.dark);       // 剑脊暗
  rect(px, 10, 19, 21, 20, C.gold);   // 护手
  rect(px, 14, 21, 17, 25, C.dark);   // 柄
  hline(px, 14, 17, 23, C.gold);      // 缠绳
  rect(px, 13, 26, 18, 27, C.gold);   // 首
  outline(px, C.line);
  return px;
}

// 副手：马灯（提灯）—— 提手 + 顶盖 + 灯身里的火苗 + 底座。
// 副手放的是火折子、马灯这类"顺手照路"的东西，不是第二把刀（匕首已归武器）；
// 所以这里不画短刃，改画一盏灯：一眼就是"拿在手上用的杂件"。
function offhand() {
  const px = canvas();
  disc(px, 16, 6, 3.2, 1.6, C.gold);   // 提环（空心小圈，比方形提梁好认）
  rect(px, 12, 9, 19, 10, C.gold);     // 顶盖
  rect(px, 13, 11, 18, 19, C.main);    // 灯身（玻璃罩）
  rect(px, 15, 13, 16, 16, C.lite);    // 火苗
  put(px, 15, 12, C.lite); put(px, 16, 12, C.lite);
  rect(px, 11, 20, 20, 22, C.gold);    // 底座
  outline(px, C.line);
  return px;
}

// 护手：连指护手套 —— 四根手指高低错开、每根之间留 1px 透明缝（不缝就会糊成一整块），
// 左侧一根拇指，底下宽袖口。手套的关键是"分出指头"，不然 22px 下只是个方块。
function gloves() {
  const px = canvas();
  rect(px, 9, 11, 10, 14, C.main);    // 指 1
  rect(px, 12, 9, 13, 14, C.main);    // 指 2（最高）
  rect(px, 15, 10, 16, 14, C.main);   // 指 3
  rect(px, 18, 12, 19, 14, C.main);   // 指 4
  rect(px, 9, 15, 20, 20, C.main);    // 手背
  rect(px, 6, 16, 8, 19, C.main);     // 拇指
  rect(px, 8, 21, 22, 24, C.main);    // 袖口
  hline(px, 8, 22, 21, C.dark);       // 袖口边
  hline(px, 11, 18, 17, C.dark);      // 手背一道褶
  outline(px, C.line);
  return px;
}

// 背包：背篓 —— 桶身 + 提手 + 两道编纹。
function bag() {
  const px = canvas();
  rect(px, 11, 8, 12, 12, C.lite);    // 左提手
  rect(px, 19, 8, 20, 12, C.lite);    // 右提手
  hline(px, 12, 19, 7, C.lite);       // 提手横梁
  rect(px, 8, 12, 23, 13, C.lite);    // 篓口
  rect(px, 7, 14, 24, 17, C.main);
  rect(px, 6, 18, 25, 21, C.main);
  rect(px, 7, 22, 24, 23, C.main);    // 收底
  hline(px, 6, 25, 17, C.dark);       // 编纹
  hline(px, 6, 25, 21, C.dark);
  outline(px, C.line);
  return px;
}

// 秘宝：古铜镜 —— 立起来的圆镜：镜缘 + 镜面反光 + 镜柄 + 底座。
// 早先版本在镜顶加了三道宝光，22px 下糊成一根小天线，整格像灯泡，所以去掉；
// 改成实心镜面 + 空心玉环（配饰）对比：一个有柄有座、一个是空的挂件。
function relic() {
  const px = canvas();
  disc(px, 16, 15, 7.4, 5.6, C.gold); // 镜缘
  disc(px, 16, 15, 5.6, 0, C.main);   // 镜面
  put(px, 13, 12, C.lite); put(px, 14, 11, C.lite); put(px, 12, 13, C.lite);  // 反光
  put(px, 18, 18, C.dark); put(px, 19, 17, C.dark);                            // 暗部
  rect(px, 14, 22, 17, 26, C.dark);   // 镜柄
  rect(px, 11, 27, 20, 28, C.gold);   // 底座
  outline(px, C.line);
  return px;
}

// 配饰：玉佩挂件 —— 系绳 + 金结 + 空心玉环 + 一缕居中短穗。
// 和项链（V 形链 + 实心圆坠）靠"空心环 + 结"区分。穗子只留中间一缕：
// 两条会看成"两条腿"、三条像虫子，整格就变成奇怪的小动物。
function acc() {
  const px = canvas();
  rect(px, 14, 4, 15, 7, C.dark);     // 系绳
  rect(px, 13, 8, 18, 9, C.gold);     // 结
  disc(px, 16, 14, 5, 2.4, C.main);   // 玉环（空心）
  put(px, 13, 12, C.lite);            // 玉环高光
  rect(px, 15, 20, 16, 25, C.dark);   // 穗子
  rect(px, 17, 21, 17, 24, C.dark);   // 穗子散开的一丝
  outline(px, C.line);
  return px;
}

const BUILDERS = {
  head, necklace, inner, outer, waist, pants, shoes,
  weapon, offhand, gloves, bag, relic,
  // 配饰两格共用一个形状（acc1/acc2 都要有文件，_slot_placeholder 按槽位 id 找图）
  acc1: acc, acc2: acc,
};

const want = process.argv.slice(2);
const list = want.length ? want : Object.keys(BUILDERS);
if (!fs.existsSync(OUT)) fs.mkdirSync(OUT, { recursive: true });
for (const name of list) {
  const fn = BUILDERS[name];
  if (!fn) { console.error('未知槽位:', name); process.exit(1); }
  const px = fn();
  // 顺手出一张 8 倍放大预览，方便肉眼验收像素排布
  const Z = 8, TW = S * Z;
  const zoom = Buffer.alloc(TW * TW * 4, 0);
  for (let y = 0; y < TW; y++) for (let x = 0; x < TW; x++) {
    const si = (Math.floor(y / Z) * S + Math.floor(x / Z)) * 4;
    const di = (y * TW + x) * 4;
    zoom[di] = px[si]; zoom[di + 1] = px[si + 1]; zoom[di + 2] = px[si + 2]; zoom[di + 3] = px[si + 3];
  }
  writePNG(path.join(OUT, name + '.png'), S, S, Buffer.from(px));
  writePNG(path.join(__dirname, '..', 'render', '_slot_' + name + '_zoom.png'), TW, TW, zoom);
  console.log('写入', name + '.png');
}

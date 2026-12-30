// 生成 2:1 等距菱形地面瓦片图集（纯 Node，无第三方依赖）
// 用法：node tools/gen_tileset.js [out.png]
// 图集：8 列 × 3 行，每格 64×32（对应游戏 TW=64, TH=32）
//   row0: 草地×6, 石板(旧)×2
//   row1: 土路(旧)×2, 菜畦×2
//   row2: 沙土路×2, 石板路×2   ← 参考豆包 AI 村落图（浅米黄沙路 + 浅灰大石板路）
const fs = require('fs');
const zlib = require('zlib');

const TW = 64, TH = 32, COLS = 8, ROWS = 3;
const W = TW * COLS, H = TH * ROWS;
const buf = Buffer.alloc(W * H * 4, 0);

// ---------- PNG 编码 ----------
const CRC_TABLE = (() => {
  const t = new Int32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    t[n] = c;
  }
  return t;
})();
function crc32(b) {
  let c = -1;
  for (let i = 0; i < b.length; i++) c = CRC_TABLE[(c ^ b[i]) & 0xff] ^ (c >>> 8);
  return (c ^ -1) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const t = Buffer.from(type, 'ascii');
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([t, data])));
  return Buffer.concat([len, t, data, crc]);
}
function encodePNG(w, h, rgba) {
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (w * 4 + 1)] = 0;
    rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

// ---------- 绘制工具 ----------
function px(x, y, r, g, b, a = 255) {
  if (x < 0 || y < 0 || x >= W || y >= H) return;
  const i = (y * W + x) * 4;
  buf[i] = r | 0; buf[i + 1] = g | 0; buf[i + 2] = b | 0; buf[i + 3] = a;
}
function hex(s) {
  return [parseInt(s.slice(0, 2), 16), parseInt(s.slice(2, 4), 16), parseInt(s.slice(4, 6), 16)];
}
function shade(c, k) {
  return [c[0] * (1 + k), c[1] * (1 + k), c[2] * (1 + k)];
}
function rng(seed) {
  let s = seed >>> 0 || 1;
  return () => {
    s ^= s << 13; s >>>= 0;
    s ^= s >> 17;
    s ^= s << 5; s >>>= 0;
    return s / 4294967296;
  };
}

// 稳定哈希到 0~1：用来做"每块瓦片固定多少个圆点"这种需要可复现的决定。
// 不能直接用 rng(seed) 的第一个值——xorshift 在种子很小时前几个输出都接近 0
// （11/22/33 的首值分别是 0.02/0.04/0.06），会让所有变体都判成"不放圆点"。
function hash01(n) {
  n = (n ^ 0x9e3779b9) >>> 0;
  n = Math.imul(n, 0x85ebca6b) >>> 0;
  n = (n ^ (n >>> 13)) >>> 0;
  n = Math.imul(n, 0xc2b2ae35) >>> 0;
  n = (n ^ (n >>> 16)) >>> 0;
  return n / 4294967296;
}

// 两色线性插值（t 会先夹到 0~1）
function mix(a, b, t) {
  const k = Math.max(0, Math.min(1, t));
  return [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k];
}

// 在某个瓦片坐标内判断是否落在 2:1 菱形内
function inDiamond(lx, ly) {
  const dx = lx + 0.5 - TW / 2;
  const dy = ly + 0.5 - TH / 2;
  return Math.abs(dx) / (TW / 2) + Math.abs(dy) / (TH / 2) <= 1.0;
}

// 填充菱形底色
function fillTile(cx, cy, color) {
  const ox = cx * TW, oy = cy * TH;
  for (let y = 0; y < TH; y++)
    for (let x = 0; x < TW; x++)
      if (inDiamond(x, y)) px(ox + x, oy + y, color[0], color[1], color[2], 255);
}

// 菱形内可绘制点
function plotTile(cx, cy, lx, ly, color, a = 255) {
  if (lx < 0 || ly < 0 || lx >= TW || ly >= TH) return;
  if (!inDiamond(lx, ly)) return;
  px(cx * TW + lx, cy * TH + ly, color[0], color[1], color[2], a);
}

// 2×2 噪点块
function blotch(cx, cy, lx, ly, color) {
  for (let dy = 0; dy < 2; dy++)
    for (let dx = 0; dx < 2; dx++)
      plotTile(cx, cy, lx + dx, ly + dy, color);
}

// ---------- 调色板 ----------
// 同一套几何、同一套画法，只换颜色。A = 青石冷调（配工坊灰瓦民居，当前默认）
// base = 旧版亮黄绿（对照/回退），B = 暖夯土（配茅草老屋）
const PALETTES = {
  A: {
    grass: '5e7a4c', grass_l: '6a8455', grass_d: '546e44',
    dot_0: '526b3e', dot_1: '47603a',
    stone: '8a908a', dirt: '7f6d55',
    field: '4e3b2c', leaf: '456b31',
    sand: 'c9b894', sand_dark: 'b2a07e', sand_grass: '6d8a48',
    grout: '5f5c52', cobble: 'a7aaa1', hilite: 'c8cbc2', shade: '7e8179', cobble_grass: '6d8a48',
    tuft_root: '33512a', tuft_mid: '44602f', tuft_light: '5c7f42', tuft_flower: 'b3bd90',
  },
  base: {
    grass: '689050', grass_l: '739a58', grass_d: '5f8547',
    dot_0: '5f8f42', dot_1: '547f39',
    stone: '8b8b82', dirt: '8b714f',
    field: '58412e', leaf: '4e7a33',
    sand: 'd8bf92', sand_dark: 'c2a878', sand_grass: '7c9a4e',
    grout: '6e6353', cobble: 'b3afa2', hilite: 'd6d2c4', shade: '8a857a', cobble_grass: '7c9a4e',
    tuft_root: '3a5f24', tuft_mid: '4d7730', tuft_light: '6a9445', tuft_flower: 'b9c78e',
  },
  B: {
    grass: '6f8a48', grass_l: '7d9a53', grass_d: '637d40',
    dot_0: '67853f', dot_1: '5a763a',
    stone: '8e8a7e', dirt: '8f7550',
    field: '5c4330', leaf: '527f36',
    sand: 'ddc08d', sand_dark: 'c6a877', sand_grass: '84993f',
    grout: '6d604d', cobble: 'b5ada0', hilite: 'd9d0be', shade: '8b8271', cobble_grass: '84993f',
    tuft_root: '3f5e22', tuft_mid: '54762e', tuft_light: '739545', tuft_flower: 'c3c890',
  },
};
const PALETTE_NAME = (() => {
  const a = process.argv.find((v) => v.startsWith('--palette='));
  return a ? a.split('=')[1] : 'A';
})();
const PALETTE = PALETTES[PALETTE_NAME];
if (!PALETTE) { console.error('未知配色:', PALETTE_NAME, '可选', Object.keys(PALETTES).join('/')); process.exit(1); }

// ---------- 各类瓦片 ----------
// 草地配色与画法参考用户给的截图（Mushreb 那套）：亮黄绿**平涂**，
// 不做密集噪点，也不要整块瓦片各自为政的色斑（那会在铺开时露出菱形网格），
// 只靠零星的深绿小草丛制造细节。之前的 16 个 2×2 硬块噪点就是"干巴巴/脏"的来源。
const GRASS = hex(PALETTE.grass);   // 主色（取自参考图 #689050）
const GRASS_L = hex(PALETTE.grass_l);   // 受光（给小草叶尖用）
const GRASS_D = hex(PALETTE.grass_d);   // 背光

// 圆点：比草地主色略深的**圆形**小点（草团背光面/苔点），尺寸 4/5px 两档、极稀疏摆放。
// 为什么是圆点而不是块：在 64×32 的等距格里，方形/条状色块会读成"硬块噪点"（旧版被嫌弃的观感），
// 圆点无论多小都读作"一撮草"，这是最不容易做脏的形状。
// 只留两档颜色（深半度 / 深一度），都要贴近底色，远看只是"地面不是死平的"。
const PALE_DOTS = [hex(PALETTE.dot_0), hex(PALETTE.dot_1)];

// 像素圆掩码。最小只到 4px：3px 无论怎么写都是「＋」字形（放大看是十字，不是圆点）。
// 4px / 5px 两档，4px 占多数——需求是"调小"，所以把原来的 6px 大块去掉了。
const DOT_SHAPES = [
  ['.xx.',
   'xxxx',
   'xxxx',
   '.xx.'],
  ['.xxx.',
   'xxxxx',
   'xxxxx',
   'xxxxx',
   '.xxx.'],
];
function plotDot(cx, cy, ax, ay, shape, c) {
  const w = shape[0].length, h = shape.length;
  const ox = ax - (w >> 1), oy = ay - (h >> 1);
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++)
      if (shape[y][x] === 'x') plotTile(cx, cy, ox + x, oy + y, c);
}

// 稀疏摆点：每格 0~2 个，彼此至少隔 10px，直径 4/5px（4 占多数）
function scatterPale(cx, cy, r, count) {
  const placed = [];
  let guard = 0;
  while (placed.length < count && guard++ < 400) {
    const ax = 6 + Math.floor(r() * (TW - 12));
    const ay = 8 + Math.floor(r() * (TH - 16));
    // 圆心连同外圈（±3px）都要在菱形内，否则铺开后会看到被裁掉的"半截点"
    if (!inDiamond(ax, ay) || !inDiamond(ax - 3, ay) || !inDiamond(ax + 3, ay) ||
        !inDiamond(ax, ay - 3) || !inDiamond(ax, ay + 3)) continue;
    let tooClose = false;
    for (let i = 0; i < placed.length; i++) {
      const dx = ax - placed[i][0], dy = (ay - placed[i][1]) * 2;
      if (dx * dx + dy * dy < 100) { tooClose = true; break; }
    }
    if (tooClose) continue;
    const q = r();
    const shape = DOT_SHAPES[q < 0.72 ? 0 : 1];
    const c = PALE_DOTS[r() < 0.62 ? 0 : 1];
    plotDot(cx, cy, ax, ay, shape, c);
    placed.push([ax, ay]);
  }
}

function grassTile(cx, cy, seed) {
  // 平涂底色：同一张图里 6 个变体的底色完全一致，
  // 所以任意拼接都不会出现色差/菱形边界，这也是参考图"干净"的来源。
  fillTile(cx, cy, GRASS);
  // 极稀疏的深色圆点：0/1/2 个由 seed 哈希决定（6 个变体里 2 个不放、3 个放 1 个、1 个放 2 个），
  // 铺开后就有"有的格子有点、有的完全没有"的自然分布，而不是每格都长一样。
  const q = hash01(seed * 31 + 7);
  const n = q < 0.28 ? 0 : (q < 0.96 ? 1 : 2);
  if (n > 0) scatterPale(cx, cy, rng(seed * 31 + 7), n);
}

const STONE = hex(PALETTE.stone);

function stoneTile(cx, cy, seed) {
  fillTile(cx, cy, STONE);
  const r = rng(seed);
  for (let i = 0; i < 14; i++) {
    const lx = Math.floor(r() * TW), ly = Math.floor(r() * TH);
    blotch(cx, cy, lx, ly, shade(STONE, r() < 0.5 ? 0.07 : -0.07));
  }
  // 石板拼缝：两条 2:1 斜线（与菱形边平行）
  for (let t = 0; t < TW; t += 1) {
    const lx = t, ly = Math.round(TH / 4 + t / 2);
    plotTile(cx, cy, lx, ly, shade(STONE, -0.22));
    const lx2 = t, ly2 = Math.round((TH * 3) / 4 - t / 2);
    plotTile(cx, cy, lx2, ly2, shade(STONE, -0.22));
  }
}

const DIRT = hex(PALETTE.dirt);
function dirtTile(cx, cy, seed) {
  fillTile(cx, cy, DIRT);
  const r = rng(seed);
  // 黄土路面：只有深浅不一的土斑，不放石子
  for (let i = 0; i < 20; i++) {
    const lx = Math.floor(r() * TW), ly = Math.floor(r() * TH);
    blotch(cx, cy, lx, ly, shade(DIRT, r() < 0.5 ? 0.08 : -0.08));
  }
  // 浅浅的车辙/踩踏痕（沿 2:1 方向，颜色只差一档，不形成硬线）
  for (let t = 8; t < 56; t++) {
    const lx = t, ly = Math.round(TH / 2 + (t - 32) / 4);
    plotTile(cx, cy, lx, ly, shade(DIRT, r() < 0.5 ? 0.05 : -0.05));
  }
}

const FIELD = hex(PALETTE.field);
const LEAF = hex(PALETTE.leaf);
function fieldTile(cx, cy, seed) {
  fillTile(cx, cy, FIELD);
  const r = rng(seed);
  for (let i = 0; i < 12; i++) {
    const lx = Math.floor(r() * TW), ly = Math.floor(r() * TH);
    blotch(cx, cy, lx, ly, shade(FIELD, r() < 0.5 ? 0.12 : -0.12));
  }
  // 三行菜苗（水平条带，与旧版程序化绘制一致）
  for (let i = -1; i <= 1; i++) {
    const y0 = 16 + i * 4 - 2;
    for (let lx = 22; lx < 42; lx++)
      for (let dy = 0; dy < 2; dy++)
        plotTile(cx, cy, lx, y0 + dy, shade(LEAF, -r() * 0.25));
  }
}

// ---------- 新瓦片（参考豆包 AI 村落图） ----------
// 沙土路：浅米黄沙土，深浅土斑 + 少量草绿碎点（路边草籽飘落的观感）
const SAND = hex(PALETTE.sand);
const SAND_DARK = hex(PALETTE.sand_dark);
const SAND_GRASS = hex(PALETTE.sand_grass);
function sandTile(cx, cy, seed) {
  fillTile(cx, cy, SAND);
  const r = rng(seed);
  for (let i = 0; i < 18; i++) {
    const lx = Math.floor(r() * TW), ly = Math.floor(r() * TH);
    blotch(cx, cy, lx, ly, shade(SAND, r() < 0.5 ? 0.07 : -0.09));
  }
  // 踩踏出的浅色横带（沿 2:1 方向，很淡）
  for (let t = 6; t < 58; t++) {
    const lx = t, ly = Math.round(TH / 2 + (t - 32) / 5);
    plotTile(cx, cy, lx, ly, shade(SAND, 0.06));
    plotTile(cx, cy, lx, ly + 1, shade(SAND, 0.06));
  }
  // 草绿碎点：靠近菱形上下尖角（= 路两侧的草）更密
  for (let i = 0; i < 10; i++) {
    const lx = 4 + Math.floor(r() * (TW - 8));
    const edge = r() < 0.5 ? 2 + Math.floor(r() * 5) : TH - 7 + Math.floor(r() * 5);
    const ly = Math.min(TH - 2, Math.max(1, edge + Math.floor((r() - 0.5) * 3)));
    plotTile(cx, cy, lx, ly, shade(SAND_GRASS, r() * 0.2 - 0.1));
    if (r() < 0.6) plotTile(cx, cy, lx + 1, ly, shade(SAND_GRASS, r() * 0.2 - 0.1));
  }
  // 深色沙砾
  for (let i = 0; i < 6; i++) {
    const lx = Math.floor(r() * TW), ly = Math.floor(r() * TH);
    plotTile(cx, cy, lx, ly, SAND_DARK);
  }
}

// 碎石板路（参考用户截图）：灰白不规则鹅卵石块嵌在深色泥缝里，
// 石块带顶部高光/底部阴影，缝隙间偶有草绿碎点。相邻瓦片同风格拼成整条路。
const COBBLE_GROUT = hex(PALETTE.grout);   // 石块间泥缝（暖深灰褐）
const COBBLE_STONE = hex(PALETTE.cobble);   // 石块基色（浅暖灰）
const COBBLE_HILITE = hex(PALETTE.hilite);  // 受光顶缘
const COBBLE_SHADE = hex(PALETTE.shade);   // 背光底缘
const COBBLE_GRASS = hex(PALETTE.cobble_grass);
function cobbleTile(cx, cy, seed) {
  // 1) 整格填泥缝底
  fillTile(cx, cy, COBBLE_GROUT);
  const r = rng(seed);
  // 2) 石块：3 列 × 2 行抖动网格 + 中央补 1 块，每块是带极坐标扰动的 2:1 椭圆
  //    （贴合等距透视）。石块允许轻微重叠挤压，缝隙保持在 2~3px，接近参考图密铺感。
  //    极坐标扰动 R(θ)=a·(1+A1·sin(3θ+φ1)+A2·sin(5θ+φ2)) → 不规则鹅卵石轮廓
  const stones = [];
  for (let row = 0; row < 2; row++) {
    for (let col = 0; col < 3; col++) {
      stones.push({
        ox: 11 + col * 21 + (r() - 0.5) * 9,
        oy: 8 + row * 16 + (r() - 0.5) * 7,
        a: 10.5 + r() * 2,
        p1: r() * Math.PI * 2, p2: r() * Math.PI * 2,
        amp1: 0.16 + r() * 0.14, amp2: 0.07 + r() * 0.09,
        tone: (r() - 0.5) * 0.18,
      });
    }
  }
  stones.push({  // 中央补块：填住网格交点的缝
    ox: 32 + (r() - 0.5) * 8, oy: 16 + (r() - 0.5) * 5,
    a: 7 + r() * 1.5,
    p1: r() * Math.PI * 2, p2: r() * Math.PI * 2,
    amp1: 0.16 + r() * 0.14, amp2: 0.07 + r() * 0.09,
    tone: (r() - 0.5) * 0.18,
  });
  // 记录每个像素属于哪块石头（-1 缝/透明，其余为石头下标），供边缘光影判定
  const mask = new Int16Array(TW * TH).fill(-1);
  const inside = (s, x, y) => {
    const dx = x - s.ox, dy = (y - s.oy) * 2;   // 2:1 压扁空间里判圆
    const d = Math.sqrt(dx * dx + dy * dy);
    if (d < 0.01) return true;
    const th = Math.atan2(dy, dx);
    return d <= s.a * (1 + s.amp1 * Math.sin(3 * th + s.p1) + s.amp2 * Math.sin(5 * th + s.p2));
  };
  for (let si = 0; si < stones.length; si++) {
    const s = stones[si];
    const face = shade(COBBLE_STONE, s.tone);
    for (let y = Math.max(0, Math.floor(s.oy - s.a * 0.85)); y <= Math.min(TH - 1, Math.ceil(s.oy + s.a * 0.85)); y++)
      for (let x = Math.max(0, Math.floor(s.ox - s.a * 1.7)); x <= Math.min(TW - 1, Math.ceil(s.ox + s.a * 1.7)); x++)
        if (inDiamond(x, y) && inside(s, x, y)) {
          plotTile(cx, cy, x, y, face);
          mask[y * TW + x] = si;
        }
  }
  // 3) 石块光影：上邻是缝 → 受光提亮；下邻是缝 → 背光压暗（石头厚度感）
  for (let y = 0; y < TH; y++)
    for (let x = 0; x < TW; x++) {
      const m = mask[y * TW + x];
      if (m < 0) continue;
      const face = shade(COBBLE_STONE, stones[m].tone);
      if (y > 0 && mask[(y - 1) * TW + x] !== m)
        plotTile(cx, cy, x, y, shade(face, 0.28));
      else if (y < TH - 1 && mask[(y + 1) * TW + x] !== m)
        plotTile(cx, cy, x, y, shade(face, -0.26));
    }
  // 4) 泥缝里的草绿碎点（路边草籽，参考图缝隙间的绿）
  for (let i = 0; i < 8; i++) {
    const lx = Math.floor(r() * TW), ly = Math.floor(r() * TH);
    if (mask[ly * TW + lx] < 0 && inDiamond(lx, ly))
      plotTile(cx, cy, lx, ly, shade(COBBLE_GRASS, r() * 0.2 - 0.1));
  }
}

// ---------- 带小草的草地（独立瓦片，供画笔选用） ----------
// 底色是纯色平涂（与普通草地完全一致），上面叠**俯视小草丛**：
// 参考图里一丛约 7~11px 宽、3~4px 高，深绿打底、叶尖只亮一档，远看是地表上的一小撮暗斑。
const TUFT_ROOT = hex(PALETTE.tuft_root);   // 簇心（最深）
const TUFT_MID = hex(PALETTE.tuft_mid);   // 叶片主体
const TUFT_LIGHT = hex(PALETTE.tuft_light);   // 少量叶尖
const TUFT_FLOWER = hex(PALETTE.tuft_flower);  // 野花（只给专用瓦片，基础草地不放）
// 用字符模板画小草丛：'.'=空 'd'=簇心 'm'=主体 'l'=叶尖
// 每丛 7~9px 宽、4px 高，底行贴在 (bx, by) 上；随机水平翻转增加变化。
const TUFT_SHAPES = [
  [ // V 形小丛
    '.l...l.',
    '.m.m.m.',
    'm..d..m',
    '..ddd..',
  ],
  [ // 竖丛：中间偏右一片高叶
    '..l....',
    '.lm....',
    '.mdm.mm',
    '..ddd..',
  ],
  [ // 矮撮：贴地一小团
    '.......',
    '...l...',
    '..mdm..',
    '.mdddm.',
  ],
  [ // 横散：被踩过、向两侧摊开
    '.....m.',
    '..l....',
    '.mm..mm',
    'd..d..d',
  ],
];

function drawTuft(cx, cy, bx, by, r) {
  const shape = TUFT_SHAPES[Math.floor(r() * TUFT_SHAPES.length)];
  const flip = r() < 0.5;
  const sw = shape[0].length;
  const sh = shape.length;
  for (let row = 0; row < sh; row++) {
    const line = shape[row];
    for (let col = 0; col < sw; col++) {
      const ch = line[flip ? sw - 1 - col : col];
      if (ch === '.' || ch === undefined) continue;
      const c = ch === 'd' ? TUFT_ROOT : ch === 'l' ? TUFT_LIGHT : TUFT_MID;
      plotTile(cx, cy, bx + col, by - (sh - 1 - row), c);
    }
  }
}

function grassTuftTile(cx, cy, seed, count, flowers = 0) {
  grassTile(cx, cy, seed);   // 底色与普通草地完全一致，拼接无接缝
  const r = rng(seed * 7 + 13);
  let placed = 0, guard = 0;
  while (placed < count && guard++ < 400) {
    const lx = 10 + Math.floor(r() * (TW - 22));
    const ly = 11 + Math.floor(r() * (TH - 20));
    // 整丛的外接框（9px 宽 × 3px 高）都要在菱形内，否则会被瓦片边界削平
    if (!inDiamond(lx, ly) || !inDiamond(lx + 9, ly) ||
        !inDiamond(lx, ly - 3) || !inDiamond(lx + 9, ly - 3)) continue;
    drawTuft(cx, cy, lx, ly, r);
    placed++;
  }
  // 野花只给"专用点缀瓦片"用；基础草地撒白点会像下雪，比原来更脏。
  for (let i = 0; i < flowers; i++) {
    const lx = 14 + Math.floor(r() * (TW - 28));
    const ly = 12 + Math.floor(r() * (TH - 22));
    plotTile(cx, cy, lx, ly, TUFT_FLOWER);
  }
}

// ---------- 排布 ----------
// row0 六个草地变体：0/1/0/1/2/1 簇草，平均每格约 0.8 簇，接近参考图的稀疏度
grassTuftTile(0, 0, 11, 0);
grassTuftTile(1, 0, 22, 1);
grassTuftTile(2, 0, 33, 1);
grassTuftTile(3, 0, 44, 1);
grassTuftTile(4, 0, 55, 2);
grassTuftTile(5, 0, 66, 2);
stoneTile(6, 0, 77);
stoneTile(7, 0, 88);
dirtTile(0, 1, 99);
dirtTile(1, 1, 111);
fieldTile(2, 1, 122);
fieldTile(3, 1, 133);
// row1 空位：带小草的草地 ×2（稀疏 / 茂密，供画笔选用）
grassTuftTile(4, 1, 311, 4, 2);
grassTuftTile(5, 1, 322, 7, 3);
// row2：新增沙土路 ×2、石板路 ×2（参考豆包 AI 村落图）
sandTile(0, 2, 211);
sandTile(1, 2, 222);
cobbleTile(2, 2, 233);
cobbleTile(3, 2, 244);

const out = process.argv[2] || 'assets/tiles_ground.png';

// ---- 附加用户提供的草地瓦片（row3，7 变体）----
// assets/tiles_grass_new.png 存在时，图集扩到 8×4=512×128，把 7 格贴到 row3。
// 这样重跑本生成器不会冲掉导入的瓦片。素材由 tools/_grass_build2.js 从原图生成。
let finalBuf = buf, finalH = H;
const extra = 'assets/tiles_grass_new.png';
if (fs.existsSync(extra)) {
  const { readPNG } = require('./_pnglib.js');
  const g = readPNG(extra); // 448x32 = 7 格
  finalH = TH * 4;
  finalBuf = Buffer.alloc(W * finalH * 4, 0);
  buf.copy(finalBuf, 0, 0, buf.length);
  const n = Math.min(7, Math.floor(g.w / TW));
  for (let c = 0; c < n; c++) {
    for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
      const s = (y * g.w + c * TW + x) * 4;
      const d = ((ROWS * TH + y) * W + c * TW + x) * 4;
      if (s + 3 < g.data.length) {
        finalBuf[d] = g.data[s]; finalBuf[d+1] = g.data[s+1];
        finalBuf[d+2] = g.data[s+2]; finalBuf[d+3] = g.data[s+3];
      }
    }
  }
  console.log('已附加用户草地瓦片 row3 ×', n, '来自', extra);
}

// ---- 附加黄砖路瓦片（row4/5 col0..1，共 4 格）----
// assets/tiles_yellow_4.png 是 128×64 的 2×2 图集，已封缝。
// 主图集扩到 512×256(8×8)；4 格贴到 atlas(i, 4+j)，i,j∈{0,1}。
// 原青灰碎石路 assets/tiles_gravel_16.png 已被替换，重跑不会再贴它。
const yellow = 'assets/tiles_yellow_4.png';
if (fs.existsSync(yellow)) {
  const { readPNG } = require('./_pnglib.js');
  const g = readPNG(yellow); // 128x64 = 2×2 格
  const oldH = finalH;
  finalH = TH * 8;
  const grown = Buffer.alloc(W * finalH * 4, 0);
  finalBuf.copy(grown, 0, 0, finalBuf.length);
  finalBuf = grown;
  let n = 0;
  for (let j = 0; j < 2; j++) {
    for (let i = 0; i < 2; i++) {
      for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
        const s = ((j * TH + y) * g.w + i * TW + x) * 4;
        const d = (((4 + j) * TH + y) * W + i * TW + x) * 4;
        if (s + 3 < g.data.length) {
          finalBuf[d] = g.data[s]; finalBuf[d+1] = g.data[s+1];
          finalBuf[d+2] = g.data[s+2]; finalBuf[d+3] = g.data[s+3];
        }
      }
      n++;
    }
  }
  console.log('已附加黄砖路瓦片 row4/5 col0..1 ×', n, '来自', yellow, `(${oldH}→${finalH})`);
}
// ---- 附加 AI 米黄石砖试验格（row4 col4，1 格，字符 y）----
// assets/raw/tiles_yellow_test.png 是 64×32 的单格米黄砖，贴到 atlas(4,4)。
// 原为手工贴入，生成器本身不产生；重跑会冲掉，导致地图里 y 格变黑。素材从 _bak 备份提取。
const yellowTest = 'assets/raw/tiles_yellow_test.png';
if (fs.existsSync(yellowTest)) {
  const { readPNG } = require('./_pnglib.js');
  const y = readPNG(yellowTest); // 64x32 = 1 格
  const ax = 4, ay = 4;
  for (let yy = 0; yy < TH; yy++) for (let xx = 0; xx < TW; xx++) {
    const s = (yy * y.w + xx) * 4;
    const d = ((ay * TH + yy) * W + ax * TW + xx) * 4;
    if (s + 3 < y.data.length) {
      finalBuf[d] = y.data[s]; finalBuf[d+1] = y.data[s+1];
      finalBuf[d+2] = y.data[s+2]; finalBuf[d+3] = y.data[s+3];
    }
  }
  console.log('已附加米黄试验格 row4 col4 × 1 来自', yellowTest);
}
// ---- 附加用户提供的黄土瓦片（row3 col7，1 格）----
// assets/raw/tiles_huangtu.png 是 64×32 的 1 格土黄菱形，贴到 atlas(7,3)。
// row3 由草地附加段扩到 8 列；col7 空着，正好放黄土。素材由导入脚本从 huangtu1.png 切出。
const huangtu = 'assets/raw/tiles_huangtu.png';
if (fs.existsSync(huangtu)) {
  const { readPNG } = require('./_pnglib.js');
  const h = readPNG(huangtu); // 64x32 = 1 格
  const ax = 7, ay = 3;
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const s = (y * h.w + x) * 4;
    const d = ((ay * TH + y) * W + ax * TW + x) * 4;
    if (s + 3 < h.data.length) {
      finalBuf[d] = h.data[s]; finalBuf[d+1] = h.data[s+1];
      finalBuf[d+2] = h.data[s+2]; finalBuf[d+3] = h.data[s+3];
    }
  }
  console.log('已附加黄土瓦片 row3 col7 × 1 来自', huangtu);
}
// ---- 附加黄土变体 2/3（右上暗纹 + 下方纯色）到空格 (6,1)(7,1)----
// assets/raw/tiles_huangtu_2.png 是 128×32 的 2 格图集，贴到 atlas(6,1)(7,1)。
// 加上 (7,3) 的原图左上块，共 3 个黄土变体，对应 main.gd HUANGTU_TILES。
const huangtu2 = 'assets/raw/tiles_huangtu_2.png';
if (fs.existsSync(huangtu2)) {
  const { readPNG } = require('./_pnglib.js');
  const h2 = readPNG(huangtu2); // 128x32 = 2 格
  const cells = [[6,1],[7,1]];
  for (let i = 0; i < cells.length; i++) {
    const ax = cells[i][0], ay = cells[i][1];
    for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
      const s = (y * h2.w + i * TW + x) * 4;
      const d = ((ay * TH + y) * W + ax * TW + x) * 4;
      if (s + 3 < h2.data.length) {
        finalBuf[d] = h2.data[s]; finalBuf[d+1] = h2.data[s+1];
        finalBuf[d+2] = h2.data[s+2]; finalBuf[d+3] = h2.data[s+3];
      }
    }
  }
  console.log('已附加黄土变体2/3 (6,1)(7,1) × 2 来自', huangtu2);
}
// ---- 附加草土过渡瓦片（row6/7，共 16 格）----
// assets/raw/tiles_transition.png 是 512×64 的 8×2 图集，row6=掩码0-7、row7=掩码8-15，
// 顺序对应 main.gd 的 TRANSITION_CHARS="0123456789ABCDEF"。
// 这些瓦片是以前手工贴进图集的，生成器本身不产生；没有这段时重跑会把它们冲掉，
// 地图里 0-9A-F 过渡格会指向空格 → 渲染成黑块。素材从 _bak_stone_merge 备份提取。
const transition = 'assets/raw/tiles_transition.png';
if (fs.existsSync(transition)) {
  const { readPNG } = require('./_pnglib.js');
  const t = readPNG(transition); // 512x64 = 8×2 格
  // 确保图集至少 8 行高（黄砖段已扩到 8 行；若将来黄砖被移除，这里兜底扩高）
  if (finalH < TH * 8) {
    const grown = Buffer.alloc(W * TH * 8 * 4, 0);
    finalBuf.copy(grown, 0, 0, finalBuf.length);
    finalBuf = grown;
    finalH = TH * 8;
  }
  let n = 0;
  for (let j = 0; j < 2; j++) {
    for (let i = 0; i < 8; i++) {
      for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
        const s = ((j * TH + y) * t.w + i * TW + x) * 4;
        const d = (((6 + j) * TH + y) * W + i * TW + x) * 4;
        if (s + 3 < t.data.length) {
          finalBuf[d] = t.data[s]; finalBuf[d+1] = t.data[s+1];
          finalBuf[d+2] = t.data[s+2]; finalBuf[d+3] = t.data[s+3];
        }
      }
      n++;
    }
  }
  console.log('已附加草土过渡瓦片 row6/7 ×', n, '来自', transition);
}
// ---- 附加手绘石砖瓦片（13 格，固定坐标，字符 a/b/d/e/h/i/j/k/q/r/t/u/x）----
// assets/raw/tiles_brick_13.png 是与主图集同尺寸(512×256)的遮罩图：仅 BRICK_TILES 的 13 格有像素，
// 其余全透明。整图叠加、alpha>0 才覆盖，坐标天然对齐，不会碰到黄砖/米黄/过渡/黄土。
// 这些石砖是 2026-12-12 手工并入主图集的，生成器本身不产生；重跑会冲掉，地图里石砖格变黑。
// 素材从 _bak_stone_merge/tiles_ground_before_replace_updown.png 提取；
// ⚠️ 该快照是「替换上/下内角之前」的版本——2026-12-16 已把遮罩与主图集的 t(7,5)/u(4,2)
// 两格按用户最终改好的源图（assets/raw/tiles_inner_up.png / tiles_inner_down.png，
// 原 shizhuan12/13）重贴，逐像素一致；--tileset-test 会逐像素守住，回退立刻报错。
const brick = 'assets/raw/tiles_brick_13.png';
if (fs.existsSync(brick)) {
  const { readPNG } = require('./_pnglib.js');
  const b = readPNG(brick); // 512x256 遮罩
  let over = 0;
  for (let p = 0; p < W * finalH; p++) {
    const s = p * 4;
    if (s + 3 < b.data.length && b.data[s + 3] > 0) {
      finalBuf[s] = b.data[s]; finalBuf[s+1] = b.data[s+1];
      finalBuf[s+2] = b.data[s+2]; finalBuf[s+3] = b.data[s+3];
      over++;
    }
  }
  console.log('已附加手绘石砖 13 格（覆盖像素', over, '）来自', brick);
}
// ---- 附加室内木地板瓦片（1 格，atlas (6,2)）----
// assets/raw/tiles_muban.png 是 64×32 的单格木板菱形，贴到 atlas(6,2)。
// 素材来自 D:/像素小游戏/DIYsucai/muban2.png（2026-12-25 替换原 muban1.png，128×64 → 64×32）。
// 生成器本身不产生它，靠这段保证重跑不丢；对应 main.gd 地表字符 W / level_editor.gd ATLAS_MUBAN。
const muban = 'assets/raw/tiles_muban.png';
if (fs.existsSync(muban)) {
  const { readPNG } = require('./_pnglib.js');
  const mb = readPNG(muban); // 64x32 = 1 格
  const ax = 6, ay = 2;
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const s = (y * mb.w + x) * 4;
    const d = ((ay * TH + y) * W + ax * TW + x) * 4;
    if (s + 3 < mb.data.length) {
      finalBuf[d] = mb.data[s]; finalBuf[d+1] = mb.data[s+1];
      finalBuf[d+2] = mb.data[s+2]; finalBuf[d+3] = mb.data[s+3];
    }
  }
  console.log('已附加室内木地板 (6,2) × 1 来自', muban);
}
// ---- 附加茅屋石板地板 4 变体（row8 col0..3，字符 S）----
// 素材来自 D:/像素小游戏/DIYsucai/shiban1.png（256×128 → 4 块 128×64 BOX 2× 降采样到 64×32），
// 逐块保存在 assets/raw/tiles_shiban_1..4.png，生成器靠这段保证重跑不丢（与 main.gd SHIBAN_TILES 对应）。
if (finalH < TH * 9) {
  const oldH = finalH;
  const grown = Buffer.alloc(W * TH * 9 * 4, 0);
  finalBuf.copy(grown, 0, 0, W * oldH * 4);
  finalBuf = grown;
  finalH = TH * 9;
  console.log('已扩展图集至 9 行以容纳石板地板');
}
for (let i = 1; i <= 4; i++) {
  const sp = 'assets/raw/tiles_shiban_' + i + '.png';
  if (!fs.existsSync(sp)) continue;
  const { readPNG } = require('./_pnglib.js');
  const sb = readPNG(sp); // 64x32 = 1 格
  const ax = i - 1, ay = 8;
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const s = (y * sb.w + x) * 4;
    const d = ((ay * TH + y) * W + ax * TW + x) * 4;
    if (s + 3 < sb.data.length) {
      finalBuf[d] = sb.data[s]; finalBuf[d+1] = sb.data[s+1];
      finalBuf[d+2] = sb.data[s+2]; finalBuf[d+3] = sb.data[s+3];
    }
  }
}
// ---- 附加草×黄土过渡 16 块（row9/10 col0..7，字符 GHIJKLMNOPQRTUVX）----
// 由 tools/gen_dual_grass_huangtu.js 生成 assets/tiles_dual_grass_huangtu.png（4×4，掩码 m 在 (m%4,m/4)），
// 按与主程序/编辑器相同的映射 (m%8, 9+m/8) 追加；重跑生成器不丢。
if (finalH < TH * 11) {
  const oldH = finalH;
  const grown = Buffer.alloc(W * TH * 11 * 4, 0);
  finalBuf.copy(grown, 0, 0, W * oldH * 4);
  finalBuf = grown;
  finalH = TH * 11;
  console.log('已扩展图集至 11 行以容纳草黄土过渡');
}
const dyAtlas = 'assets/tiles_dual_grass_huangtu.png';
if (fs.existsSync(dyAtlas)) {
  const { readPNG } = require('./_pnglib.js');
  const dy = readPNG(dyAtlas); // 256x128 = 4x4 块 64x32
  for (let m = 0; m < 16; m++) {
    const sx = (m % 4) * TW, sy = Math.floor(m / 4) * TH;
    const ax = m % 8, ay = 9 + Math.floor(m / 8);
    for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
      const s = ((sy + y) * dy.w + sx + x) * 4;
      const d = ((ay * TH + y) * W + ax * TW + x) * 4;
      if (s + 3 < dy.data.length) {
        finalBuf[d] = dy.data[s]; finalBuf[d+1] = dy.data[s+1];
        finalBuf[d+2] = dy.data[s+2]; finalBuf[d+3] = dy.data[s+3];
      }
    }
  }
  console.log('已附加草黄土过渡 16 块 row9/10 col0..7 来自', dyAtlas);
}
// 山贼屋木板 4 变体（muban3.png 768×384，3× 还原 256×128 后四象限 128×64 BOX 2× 降采样，
// 去深灰背景 (28,30,33) 硬 alpha 64×32；重跑生成器不丢，与 main.gd BANDIT_WOOD_TILES 字符 Y 对应）。
if (finalH < TH * 12) {
  const oldH = finalH;
  const grown = Buffer.alloc(W * TH * 12 * 4, 0);
  finalBuf.copy(grown, 0, 0, W * oldH * 4);
  finalBuf = grown;
  finalH = TH * 12;
  console.log('已扩展图集至 12 行以容纳山贼木板 4 变体');
}
for (let i = 0; i < 4; i++) {
  const tp = 'assets/raw/tiles_bandit_wood_' + (i + 1) + '.png';
  if (fs.existsSync(tp)) {
    const t = readPNG(tp);
    for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
      const s = (y * t.w + x) * 4;
      const d = ((11 * TH + y) * W + i * TW + x) * 4;
      if (s + 3 < t.data.length) {
        finalBuf[d] = t.data[s]; finalBuf[d+1] = t.data[s+1];
        finalBuf[d+2] = t.data[s+2]; finalBuf[d+3] = t.data[s+3];
      }
    }
  }
}
console.log('已附加山贼木板 4 块 row11 col0..3');
fs.writeFileSync(out, encodePNG(W, finalH, finalBuf));

// 输出索引表，方便代码里映射
console.log('已生成', out, `${W}x${finalH}`, 'palette=' + PALETTE_NAME);
console.log(JSON.stringify({
  tile_size: [TW, TH], atlas: [COLS, ROWS], palette: PALETTE_NAME,
  tiles: {
    grass: [[0, 0], [1, 0], [2, 0], [3, 0], [4, 0], [5, 0]],
    stone: [[6, 0], [7, 0]],
    dirt: [[0, 1], [1, 1]],
    field: [[2, 1], [3, 1]],
    tuft: [[4, 1], [5, 1]],
    sand: [[0, 2], [1, 2]],
    slab: [[2, 2], [3, 2]],
    gravel: [[0,4],[1,4],[2,4],[3,4],[0,5],[1,5],[2,5],[3,5],
             [0,6],[1,6],[2,6],[3,6],[0,7],[1,7],[2,7],[3,7]],
    huangtu: [[7,3],[6,1],[7,1]],
    muban: [[6,2]],
    shiban: [[0,8],[1,8],[2,8],[3,8]],
    bandit_wood: [[0,11],[1,11],[2,11],[3,11]],
    transition: [[0,6],[1,6],[2,6],[3,6],[4,6],[5,6],[6,6],[7,6],
                 [0,7],[1,7],[2,7],[3,7],[4,7],[5,7],[6,7],[7,7]],
    huangtu_transition: [[0,9],[1,9],[2,9],[3,9],[4,9],[5,9],[6,9],[7,9],
                         [0,10],[1,10],[2,10],[3,10],[4,10],[5,10],[6,10],[7,10]],
    brick: [[4,2],[5,2],[2,4],[3,4],[5,4],[6,4],[7,4],
            [2,5],[3,5],[4,5],[5,5],[6,5],[7,5]],
  },
}));

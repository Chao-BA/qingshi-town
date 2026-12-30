// 生成 3 版「泥土」候选瓦片（64×32 等距菱形）
// 画风对齐现有素材：极简调色板（底 + 3~4 个暗/亮档，总颜色 4~6 种）、
// 无描边、细节稀疏但成簇（与草的「山」字小草丛同尺度）。
// 用法：node tools/gen_dirt_candidates.js
const L = require('./png_lib.js');
const fs = L.fs;

const TW = 64, TH = 32;
const CX = 31.5, CY = 15.5;

function rng(seed) {
  let a = seed >>> 0;
  return function () {
    a += 0x6d2b79f5;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const hash = (x, y, s) => {
  let h = (x * 374761393 + y * 668265263 + s * 1442695041) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
};
const inside = (x, y) => Math.abs(x - CX) / 32 + Math.abs(y - CY) / 16 < 1.0;

function newTile() { return { W: TW, H: TH, p: Buffer.alloc(TW * TH * 4) }; }
function put(img, x, y, c) {
  x = Math.round(x); y = Math.round(y);
  if (x < 0 || y < 0 || x >= img.W || y >= img.H || !inside(x, y)) return;
  const i = (y * img.W + x) * 4;
  img.p[i] = c[0]; img.p[i + 1] = c[1]; img.p[i + 2] = c[2]; img.p[i + 3] = 255;
}

// 小石子：2×2 亮面 + 右下一格暗影（4~5 px 的团，和草丛一个尺度）
function pebble(img, x, y, light, body, shade) {
  put(img, x, y, light);
  put(img, x + 1, y, body);
  put(img, x, y + 1, body);
  put(img, x + 1, y + 1, shade);
}
// 短裂纹/犁沟：沿等距方向 (2,1) 或 (2,-1) 的断续细线
function crack(img, x, y, len, dir, col, seed) {
  const r = rng(seed);
  for (let i = 0; i < len; i++) {
    if (r() > 0.12) put(img, x, y, col);
    x += 1; y += dir;
  }
}

// ---------------------------------------------------------------- A 干砂土
function buildA() {
  const img = newTile();
  const base = [157, 139, 112], light = [176, 161, 134], body = [147, 130, 105], shade = [128, 112, 88], dark = [116, 100, 78];
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) put(img, x, y, base);
  const r = rng(1103);
  for (let k = 0; k < 9; k++) {
    const x = 8 + Math.floor(r() * 46), y = 6 + Math.floor(r() * 19);
    pebble(img, x, y, light, body, shade);
  }
  for (let k = 0; k < 12; k++) {
    const x = 6 + Math.floor(r() * 52), y = 5 + Math.floor(r() * 22);
    if (r() < 0.5) put(img, x, y, dark); else put(img, x, y, shade);
  }
  crack(img, 14, 12, 5, 1, dark, 3);
  crack(img, 40, 18, 4, -1, dark, 4);
  return img;
}

// ---------------------------------------------------------------- B 沃土（深褐）
function buildB() {
  const img = newTile();
  const base = [113, 93, 72], light = [133, 112, 87], body = [104, 85, 66], shade = [92, 74, 57], dark = [82, 66, 50];
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) put(img, x, y, base);
  const r = rng(2207);
  for (let k = 0; k < 8; k++) {
    const x = 8 + Math.floor(r() * 46), y = 6 + Math.floor(r() * 19);
    // 土块：3×2 稍亮，右下一格暗
    put(img, x, y, light);
    put(img, x + 1, y, light);
    put(img, x, y + 1, body);
    put(img, x + 1, y + 1, shade);
  }
  for (let k = 0; k < 10; k++) {
    const x = 6 + Math.floor(r() * 52), y = 5 + Math.floor(r() * 22);
    put(img, x, y, dark);
  }
  // 草茬/枯须：2~3px 竖短线（亮一档）
  for (let k = 0; k < 6; k++) {
    const x = 10 + Math.floor(r() * 44), y = 8 + Math.floor(r() * 16);
    put(img, x, y, light);
    put(img, x + (r() < 0.5 ? 0 : 1), y + 1, body);
  }
  return img;
}

// ---------------------------------------------------------------- C 碎石土
function buildC() {
  const img = newTile();
  const base = [136, 118, 94], light = [156, 142, 118], stone = [152, 148, 138], stoneShade = [110, 105, 96], dark = [114, 97, 76];
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) put(img, x, y, base);
  const r = rng(3313);
  // 小石块（偏冷灰，和暖土色区分）+ 土里嵌的暗块
  for (let k = 0; k < 7; k++) {
    const x = 8 + Math.floor(r() * 46), y = 6 + Math.floor(r() * 19);
    put(img, x, y, stone);
    put(img, x + 1, y, stone);
    put(img, x, y + 1, stoneShade);
    put(img, x + 1, y + 1, stoneShade);
  }
  for (let k = 0; k < 5; k++) {
    const x = 9 + Math.floor(r() * 44), y = 7 + Math.floor(r() * 18);
    put(img, x, y, dark);
    put(img, x + 1, y, dark);
  }
  for (let k = 0; k < 8; k++) {
    const x = 6 + Math.floor(r() * 52), y = 5 + Math.floor(r() * 22);
    put(img, x, y, light);
  }
  crack(img, 20, 10, 4, 1, dark, 5);
  return img;
}

// ---------------------------------------------------------------- 输出
const atlas = L.decodePNG('assets/tiles_ground.png');
function cutAtlas(cx, cy) {
  const o = newTile();
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const si = ((cy * TH + y) * atlas.W + (cx * TW + x)) * 4, di = (y * TW + x) * 4;
    for (let k = 0; k < 4; k++) o.p[di + k] = atlas.p[si + k];
  }
  return o;
}
const grass = cutAtlas(0, 3);
const oldDirt = cutAtlas(0, 1);
const A = buildA(), B = buildB(), C = buildC();

function colors(img) {
  const m = new Map();
  for (let i = 0; i < img.W * img.H; i++) {
    if (!img.p[i * 4 + 3]) continue;
    const k = img.p[i * 4] + ',' + img.p[i * 4 + 1] + ',' + img.p[i * 4 + 2];
    m.set(k, (m.get(k) || 0) + 1);
  }
  return m;
}
for (const [n, img] of [['A', A], ['B', B], ['C', C]]) {
  fs.writeFileSync(`assets/dirt_cand_${n.toLowerCase()}.png`, L.encodePNG(TW, TH, img.p));
  const m = colors(img);
  console.log(`候选 ${n}: 颜色数=${m.size}  ` + [...m.entries()].sort((a, b) => b[1] - a[1]).map(e => e[0] + '×' + e[1]).join('  '));
}

// 对照图：上排 6× 放大；下排 1× 实际大小
const K = 6, GAP = 12, PAD = 12;
const order = [['草', grass], ['旧土', oldDirt], ['A', A], ['B', B], ['C', C]];
const colW = TW * K;
const W = PAD * 2 + order.length * (colW + GAP) - GAP;
const H = PAD * 3 + TH * K + TH;
const sheet = L.canvas(W, H, [16, 18, 16]);
order.forEach((it, i) => {
  const x = PAD + i * (colW + GAP);
  L.blit(sheet, L.scale(it[1], K), x, PAD);
  L.blit(sheet, it[1], x + Math.floor((colW - TW) / 2), PAD + TH * K + PAD);
});
fs.writeFileSync('render/dirt_candidates.png', L.encodePNG(W, H, sheet.p));
console.log(`wrote render/dirt_candidates.png (${W}×${H})  上排 6× / 下排 1×；顺序：草 | 旧土 | A | B | C`);

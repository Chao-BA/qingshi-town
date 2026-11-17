// 在墙体坐标系中逐列检查：屋檐下缘与墙顶的覆盖关系（复现预制体摆放）
// 屋顶贴图在墙空间中的偏移 = (roofPos-wallPos)/scale = (-62.70, -159.05)
// 用法: node tools/eave_gap.js
const fs = require('fs');
const zlib = require('zlib');

function readPNG(p) {
  const b = fs.readFileSync(p); let o = 8, W = 0, H = 0, ct = 0; const idat = [];
  while (o < b.length) {
    const len = b.readUInt32BE(o); const t = b.toString('ascii', o + 4, o + 8); const d = b.slice(o + 8, o + 8 + len);
    if (t === 'IHDR') { W = d.readUInt32BE(0); H = d.readUInt32BE(4); ct = d[9]; }
    if (t === 'IDAT') idat.push(d); o += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat)); const ch = ct === 6 ? 4 : 3; const st = W * ch;
  const out = Buffer.alloc(W * H * ch); let pos = 0;
  for (let y = 0; y < H; y++) {
    const f = raw[pos++]; const line = raw.slice(pos, pos + st); pos += st;
    for (let x = 0; x < st; x++) {
      const a = x >= ch ? out[y * W * ch + x - ch] : 0; const bb = y > 0 ? out[(y - 1) * W * ch + x] : 0;
      const c = (x >= ch && y > 0) ? out[(y - 1) * W * ch + x - ch] : 0; let v = line[x];
      if (f === 1) v += a; else if (f === 2) v += bb; else if (f === 3) v += (a + bb) >> 1;
      else if (f === 4) { const pp = a + bb - c, pa = Math.abs(pp - a), pb = Math.abs(pp - bb), pc = Math.abs(pp - c); v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? bb : c); }
      out[y * W * ch + x] = v & 255;
    }
  }
  return { w: W, h: H, ch, data: out };
}

const wall = readPNG('assets/house6_base.png');
const roof = readPNG('assets/house6_roof.png');
const OFFX = -62.70, OFFY = -159.05;   // 屋顶贴图原点在墙空间的位置

const wallTop = [], wallBot = [];
for (let X = 0; X < wall.w; X++) {
  let ty = -1, by = -1;
  for (let y = 0; y < wall.h; y++) if (wall.data[(y * wall.w + X) * wall.ch + 3] > 10) { ty = y; break; }
  for (let y = wall.h - 1; y >= 0; y--) if (wall.data[(y * wall.w + X) * wall.ch + 3] > 10) { by = y; break; }
  wallTop.push(ty); wallBot.push(by);
}
// 屋顶在墙空间每列的最低不透明像素
const roofBotWall = [];
for (let X = 0; X < wall.w; X++) {
  const rx = Math.round(X - OFFX);
  let by = -1;
  if (rx >= 0 && rx < roof.w) {
    for (let y = roof.h - 1; y >= 0; y--) if (roof.data[(y * roof.w + rx) * roof.ch + 3] > 10) { by = y + OFFY; break; }
  }
  roofBotWall.push(by);
}

console.log('X | wallTop | roofBot(墙空间) | gap=roofBot-wallTop  (负数=檐口未盖到墙顶, 露缝)');
console.log('--- 墙前立面长边 x=30..490 每 30px 采样 ---');
for (let X = 30; X <= 490; X += 30) {
  const g = (roofBotWall[X] >= 0 && wallTop[X] >= 0) ? (roofBotWall[X] - wallTop[X]) : NaN;
  console.log(X, wallTop[X], roofBotWall[X].toFixed(1), g.toFixed(1));
}
// 统计露缝列
let bare = 0, minG = 1e9, maxG = -1e9, first = -1, last = -1;
for (let X = 10; X <= 500; X++) {
  const g = roofBotWall[X] - wallTop[X];
  if (wallTop[X] < 0 || roofBotWall[X] < 0) continue;
  if (g < minG) minG = g; if (g > maxG) maxG = g;
  if (g < 0) { bare++; if (first < 0) first = X; last = X; }
}
console.log(`\nx=10..500: gap min ${minG.toFixed(1)} max ${maxG.toFixed(1)} | 露缝列 ${bare} 个 (x ${first}..${last})`);
// 右端短边 x=500..657
console.log('\n--- 右端短边 x=500..655 每 20px ---');
for (let X = 500; X <= 655; X += 20) {
  const g = (roofBotWall[X] >= 0 && wallTop[X] >= 0) ? (roofBotWall[X] - wallTop[X]) : NaN;
  console.log(X, wallTop[X], roofBotWall[X].toFixed(1), g.toFixed(1));
}

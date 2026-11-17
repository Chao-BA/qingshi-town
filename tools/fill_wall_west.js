// 补墙体西端缺失的左上三角：x=0~15 墙面整块缺失（墙角柱从 x=16 开始、石基尖端在 x=0），
// 屋檐下缘与石基尖端之间露出 6x110 游戏像素草窗。
// 用相邻墙角柱区域（x+18）做水平连续的供体，从 fillTop（屋檐下缘-5）填充到已有内容顶部。
// 用法: node tools/fill_wall_west.js  （必须先跑 fix_roof_west.js）
const fs = require('fs');
const zlib = require('zlib');

function readPNG(p) {
  const b = fs.readFileSync(p);
  let o = 8, W = 0, H = 0, ct = 0;
  const idat = [];
  while (o < b.length) {
    const len = b.readUInt32BE(o);
    const t = b.toString('ascii', o + 4, o + 8);
    const d = b.slice(o + 8, o + 8 + len);
    if (t === 'IHDR') { W = d.readUInt32BE(0); H = d.readUInt32BE(4); ct = d[9]; }
    if (t === 'IDAT') idat.push(d);
    o += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const ch = ct === 6 ? 4 : 3;
  const st = W * ch;
  const out = Buffer.alloc(W * H * ch);
  let pos = 0;
  for (let y = 0; y < H; y++) {
    const f = raw[pos++];
    const line = raw.slice(pos, pos + st); pos += st;
    for (let x = 0; x < st; x++) {
      const a = x >= ch ? out[y * W * ch + x - ch] : 0;
      const bb = y > 0 ? out[(y - 1) * W * ch + x] : 0;
      const c = x >= ch && y > 0 ? out[(y - 1) * W * ch + x - ch] : 0;
      let v = line[x];
      if (f === 1) v += a; else if (f === 2) v += bb; else if (f === 3) v += (a + bb) >> 1;
      else if (f === 4) { const pp = a + bb - c, pa = Math.abs(pp - a), pb = Math.abs(pp - bb), pc = Math.abs(pp - c); v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? bb : c); }
      out[y * W * ch + x] = v & 255;
    }
  }
  return { w: W, h: H, ch, data: out };
}
const CRC_TABLE = (() => {
  const t = new Int32Array(256);
  for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c; }
  return t;
})();
function crc32(b) { let c = -1; for (let i = 0; i < b.length; i++) c = CRC_TABLE[(c ^ b[i]) & 0xff] ^ (c >>> 8); return (c ^ -1) >>> 0; }
function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const t = Buffer.from(type, 'ascii');
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(Buffer.concat([t, data])));
  return Buffer.concat([len, t, data, crc]);
}
function encodePNG(w, h, rgba) {
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) { raw[y * (w * 4 + 1)] = 0; rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4); }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  return Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

const WALL = 'assets/house6_base.png', ROOF = 'assets/house6_roof.png';
const OFFX = -62.70, OFFY = -159.05;
const wall = readPNG(WALL), roof = readPNG(ROOF);
const PAD = 24;
const A = (img, x, y) => (y * img.w + x) * img.ch;
const al = (img, x, y) => (x >= 0 && x < img.w && y >= 0 && y < img.h) ? img.data[A(img, x, y) + 3] : 0;

// 屋顶下缘（墙体原始坐标）
const roofBot = [];
for (let X = 0; X < wall.w; X++) {
  const rx = Math.round(X - OFFX);
  let by = NaN;
  if (rx >= 0 && rx < roof.w) for (let y = roof.h - 1; y >= 0; y--) if (al(roof, rx, y) > 10) { by = y + OFFY; break; }
  roofBot.push(by);
}
// 墙体现有内容顶部（原始坐标）
const wallTop = [];
for (let X = 0; X < wall.w; X++) {
  let t = -1;
  for (let y = 0; y < wall.h; y++) if (al(wall, X, y) > 10) { t = y - PAD; break; }
  wallTop.push(t);
}

const X0 = 0, X1 = 17, OVERLAP = 5, DONOR_DX = 18, DONOR_REF_TOP = 17;
const out = Buffer.from(wall.data);
let filled = 0;
for (let X = X0; X <= X1; X++) {
  if (isNaN(roofBot[X]) || wallTop[X] < 0) continue;
  const fillTop = Math.max(0, Math.round(roofBot[X] - OVERLAP) + PAD);   // 画布坐标
  const fillBot = Math.round(roofBot[X] - OVERLAP) + PAD;                 // 同上（起行）
  const existTop = wallTop[X] + PAD;                                      // 画布坐标
  if (existTop - 1 <= fillTop) continue;
  const off = fillTop - DONOR_REF_TOP;
  for (let y = fillTop; y < existTop; y++) {
    const dy = Math.round(y - off);
    if (dy < 0 || dy >= wall.h) continue;
    const sx = X + DONOR_DX;
    if (al(wall, sx, dy) <= 10) continue;
    for (let c = 0; c < wall.ch; c++) out[A(wall, X, y) + c] = wall.data[A(wall, sx, dy) + c];
    filled++;
  }
}
fs.writeFileSync(WALL, encodePNG(wall.w, wall.h, out));
console.log('填充像素数 =', filled);

// ---------- 验证 ----------
const wall2 = readPNG(WALL);
const al2 = (x, y) => al(wall2, x, y);
console.log('\nX | wallTop(新,原始坐标) | roofBot | gap');
let worst = 1e9, worstX = -1;
for (let X = X0; X <= 50; X++) {
  let t = -1;
  for (let y = 0; y < wall2.h; y++) if (al2(X, y) > 10) { t = y - PAD; break; }
  const g = roofBot[X] - t;
  if (X <= 17) console.log(X, t, roofBot[X].toFixed(1), isNaN(g) ? '--' : g.toFixed(1));
  if (X <= 17 && !isNaN(g) && g < worst) { worst = g; worstX = X; }
}
console.log('西端 x0..17 最差 gap =', worst.toFixed(1), '@X=', worstX, '(应 >= 3，屋檐压住墙顶)');
// 回归：石基底边零位移
let baseShift = 0;
for (let X = X0; X <= X1; X++) {
  let b0 = -1, b1 = -1;
  for (let y = wall.h - 1; y >= 0; y--) if (al(wall, X, y) > 10) { b0 = y; break; }
  for (let y = wall2.h - 1; y >= 0; y--) if (al2(X, y) > 10) { b1 = y; break; }
  if (b0 !== b1) baseShift = Math.max(baseShift, Math.abs(b0 - b1));
}
console.log('石基底边最大位移 =', baseShift, '(必须为 0)');

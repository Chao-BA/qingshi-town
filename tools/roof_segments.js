// 分段测量屋顶轮廓：屋脊斜率、长檐斜率、右端短檐斜率
// 用法: node tools/roof_segments.js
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

const roof = readPNG('assets/house6_roof.png');
const { w, h, ch, data } = roof;
const A = (x, y) => data[(y * w + x) * ch + 3];
const top = [], bot = [];
for (let x = 0; x < w; x++) {
  let ty = -1, by = -1;
  for (let y = 0; y < h; y++) if (A(x, y) > 10) { ty = y; break; }
  for (let y = h - 1; y >= 0; y--) if (A(x, y) > 10) { by = y; break; }
  top.push(ty); bot.push(by);
}
// 输出每 20px 的轮廓采样
console.log('x | top | bot');
for (let x = 0; x < w; x += 20) console.log(x, top[x], bot[x]);
console.log('last col', w - 1, top[w - 1], bot[w - 1]);
function fit(xs, ys) {
  const n = xs.length;
  const s1 = xs.reduce((a, b) => a + b, 0), s2 = ys.reduce((a, b) => a + b, 0);
  const s3 = xs.reduce((a, b) => a + b * b, 0), s4 = xs.reduce((a, b, i) => a + b * ys[i], 0);
  return (n * s4 - s1 * s2) / (n * s3 - s1 * s1);
}
// 分段拟合 bot（每 100px 一段）
console.log('\n--- bot 分段斜率 ---');
for (let x0 = 0; x0 + 100 <= w; x0 += 100) {
  const xs = [], ys = [];
  for (let x = x0; x < x0 + 100; x++) if (bot[x] >= 0) { xs.push(x); ys.push(bot[x]); }
  if (xs.length > 30) console.log(`bot ${x0}-${x0 + 100}:`, fit(xs, ys).toFixed(3));
}
console.log('\n--- top 分段斜率 ---');
for (let x0 = 0; x0 + 100 <= w; x0 += 100) {
  const xs = [], ys = [];
  for (let x = x0; x < x0 + 100; x++) if (top[x] >= 0) { xs.push(x); ys.push(top[x]); }
  if (xs.length > 30) console.log(`top ${x0}-${x0 + 100}:`, fit(xs, ys).toFixed(3));
}

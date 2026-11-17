// 仿照右端封檐板修复屋顶左端：
// 左端短坡檐口下缘中段下垂 40~55px（rx24~60 下缘 203~223，应在 193-0.5*rx 的直线上）。
// 逐列垂直压缩（顶部锚定）把下缘拉回直线，转角处 rx64~76 平滑过渡。
// 用法: node tools/fix_roof_west.js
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

const SRC = 'assets/house6_roof.png';
const roof = readPNG(SRC);
const A = (x, y) => (y * roof.w + x) * roof.ch;
const alpha = (x, y) => (x >= 0 && x < roof.w && y >= 0 && y < roof.h) ? roof.data[A(x, y) + 3] : 0;

// 每列 top / bot
const top = [], bot = [];
for (let x = 0; x < roof.w; x++) {
  let t = -1, b = -1;
  for (let y = 0; y < roof.h; y++) if (alpha(x, y) > 10) { if (t < 0) t = y; b = y; }
  top.push(t); bot.push(b);
}

// 目标下缘：短坡檐口直线（过 fork 尖底 rx0,y193，斜率 0.5），rx<=63 全量修正；rx64~76 平滑过渡
const LINE0 = 193, KSLOPE = 0.5, X_END = 63, X_FADE = 76;
const botNew = [];
for (let x = 0; x < roof.w; x++) {
  const line = LINE0 - KSLOPE * x;
  if (x <= X_END) botNew.push(Math.min(bot[x], line));
  else if (x <= X_FADE) {
    const w = 1 - (x - X_END) / (X_FADE - X_END);
    const sag = Math.max(0, bot[x] - line);
    botNew.push(bot[x] - sag * w);
  } else botNew.push(bot[x]);
}
// 平滑 botNew（±2 盒滤波，仅 0..X_FADE 区间）
const botSm = botNew.slice();
for (let x = 0; x <= X_FADE; x++) {
  let s = 0, n = 0;
  for (let d = -2; d <= 2; d++) { const xx = x + d; if (xx >= 0 && xx < roof.w) { s += botNew[xx]; n++; } }
  botSm[x] = s / n;
}

// 逐列压缩（顶部锚定）：out(y) = src(top + (y-top)/k)
const out = Buffer.from(roof.data);
for (let x = 0; x <= X_FADE; x++) {
  const t = top[x], b0 = bot[x], b1 = Math.round(botSm[x]);
  if (t < 0 || b1 >= b0) continue;
  const k = (b1 - t) / (b0 - t);
  const col = [];
  for (let y = t; y <= b0; y++) for (let c = 0; c < roof.ch; c++) col.push(roof.data[A(x, y) + c]);
  // 清空整列
  for (let y = 0; y < roof.h; y++) for (let c = 0; c < roof.ch; c++) out[A(x, y) + c] = 0;
  for (let y = t; y <= b1; y++) {
    const sy = Math.min(b0, Math.round(t + (y - t) / k));
    for (let c = 0; c < roof.ch; c++) out[A(x, y) + c] = col[(sy - t) * roof.ch + c];
  }
}

fs.writeFileSync(SRC, encodePNG(roof.w, roof.h, out));

// ---------- 验证 ----------
const roof2 = readPNG(SRC);
const alpha2 = (x, y) => (x >= 0 && x < roof2.w && y >= 0 && y < roof2.h) ? roof2.data[(y * roof2.w + x) * roof2.ch + 3] : 0;
console.log('rx | 旧bot | 新bot | 目标线 | 新top | 新厚度');
for (let x = 0; x <= 84; x += 6) {
  let t = -1, b = -1;
  for (let y = 0; y < roof2.h; y++) if (alpha2(x, y) > 10) { if (t < 0) t = y; b = y; }
  const line = (LINE0 - KSLOPE * x).toFixed(0);
  console.log(x, bot[x], b, line, t, t >= 0 ? b - t : '--');
}
// 转角衔接：rx77~112 下缘（前檐西端）不应被抬高
let minB = 1e9;
for (let x = 80; x <= 112; x++) { let b = -1; for (let y = roof2.h - 1; y >= 0; y--) if (alpha2(x, y) > 10) { b = y; break; } if (b >= 0 && b < minB) minB = b; }
console.log('前檐西端 rx80..112 最低下缘 =', minB, '(修复前 ~158，不应明显抬高)');

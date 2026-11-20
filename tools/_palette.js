// 统计参考图的主色（5bit 量化），用于对齐水/岸/草配色
// 用法: node tools/_palette.js <in.png> [x y w h]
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

const [, , file, rx, ry, rw, rh] = process.argv;
const img = readPNG(file);
const x0 = rx ? +rx : 0, y0 = ry ? +ry : 0;
const w = rw ? +rw : img.w, h = rh ? +rh : img.h;
const hist = new Map();
for (let y = y0; y < Math.min(y0 + h, img.h); y++) {
  for (let x = x0; x < Math.min(x0 + w, img.w); x++) {
    const i = (y * img.w + x) * img.ch;
    const r = img.data[i], g = img.data[i + 1], b = img.data[i + 2];
    const k = ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3);
    hist.set(k, (hist.get(k) || 0) + 1);
  }
}
const top = [...hist.entries()].sort((a, b) => b[1] - a[1]).slice(0, 18);
for (const [k, n] of top) {
  const r = ((k >> 10) & 31) << 3, g = ((k >> 5) & 31) << 3, b = (k & 31) << 3;
  const hx = [r, g, b].map(v => v.toString(16).padStart(2, '0')).join('');
  console.log(`#${hx}  ${String(n).padStart(7)}  rgb(${r},${g},${b})`);
}

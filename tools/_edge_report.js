// 报告 PNG 底部若干行的不透明/亮色统计: node tools/_edge_report.js <png> [rows=12]
const fs = require('fs');
const zlib = require('zlib');
function readPNG(p) {
  const b = fs.readFileSync(p);
  let o = 8, W = 0, H = 0, ct = 0;
  const idat = [];
  while (o < b.length) {
    const len = b.readUInt32BE(o);
    const type = b.toString('ascii', o + 4, o + 8);
    const d = b.slice(o + 8, o + 8 + len);
    if (type === 'IHDR') { W = d.readUInt32BE(0); H = d.readUInt32BE(4); ct = d[9]; }
    if (type === 'IDAT') idat.push(d);
    o += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const ch = ct === 6 ? 4 : 3;
  const stride = W * ch;
  const out = Buffer.alloc(W * H * ch);
  let pos = 0;
  for (let y = 0; y < H; y++) {
    const f = raw[pos++];
    const line = raw.slice(pos, pos + stride); pos += stride;
    for (let x = 0; x < stride; x++) {
      const a = x >= ch ? out[y * W * ch + x - ch] : 0;
      const bb = y > 0 ? out[(y - 1) * W * ch + x] : 0;
      const c = x >= ch && y > 0 ? out[(y - 1) * W * ch + x - ch] : 0;
      let v = line[x];
      if (f === 1) v += a; else if (f === 2) v += bb; else if (f === 3) v += (a + bb) >> 1;
      else if (f === 4) { const pp = a + bb - c; const pa = Math.abs(pp - a), pb = Math.abs(pp - bb), pc = Math.abs(pp - c); v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? bb : c); }
      out[y * W * ch + x] = v & 255;
    }
  }
  return { w: W, h: H, ch, data: out };
}
const img = readPNG(process.argv[2] || 'assets/hall_roof2.png');
const N = parseInt(process.argv[3] || '12');
console.log('size', img.w, img.h, 'ch', img.ch);
for (let y = Math.max(0, img.h - N); y < img.h; y++) {
  let cnt = 0, bright = 0, first = -1, last = -1;
  for (let x = 0; x < img.w; x++) {
    const i = (y * img.w + x) * img.ch;
    if (img.ch === 4 && img.data[i + 3] < 10) continue;
    cnt++; if (first < 0) first = x; last = x;
    const r = img.data[i], g = img.data[i + 1], bl = img.data[i + 2];
    if (r > 200 && g > 200 && bl > 190) bright++;
  }
  console.log('y', y, 'opaque', cnt, 'bright', bright, 'x', first, '..', last);
}

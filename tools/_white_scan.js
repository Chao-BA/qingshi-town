// 扫描贴图中的近白像素并按行分组报告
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
for (const path of ['assets/hall_base2.png', 'assets/hall_roof2.png']) {
  const img = readPNG(path);
  console.log('===', path, img.w, 'x', img.h, '===');
  const rows = {};
  for (let y = 0; y < img.h; y++)
    for (let x = 0; x < img.w; x++) {
      const i = (y * img.w + x) * img.ch;
      if (img.ch === 4 && img.data[i + 3] < 10) continue;
      const r = img.data[i], g = img.data[i + 1], bl = img.data[i + 2];
      if (r > 228 && g > 225 && bl > 215) {
        rows[y] = rows[y] || [];
        rows[y].push(x);
      }
    }
  const ys = Object.keys(rows).map(Number).sort((a, b) => a - b);
  let total = 0;
  for (const y of ys) total += rows[y].length;
  console.log('near-white total', total);
  if (ys.length) {
    console.log('row range', ys[0], '..', ys[ys.length - 1]);
    // 每 20 行采样
    for (let y = ys[0]; y <= ys[ys.length - 1]; y += 20)
      if (rows[y]) console.log('y', y, 'count', rows[y].length, 'x', rows[y][0], '..', rows[y][rows[y].length - 1]);
  }
}

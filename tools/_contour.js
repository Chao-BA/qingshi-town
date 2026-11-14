// 精确轮廓诊断：输出顶/底轮廓关键点与斜率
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
const img = readPNG(process.argv[2]);
const { w, h, ch, data } = img;
const top = [], bottom = [];
for (let x = 0; x < w; x++) {
  top[x] = -1; bottom[x] = -1;
  for (let y = 0; y < h; y++) if (data[(y * w + x) * ch + 3] > 0) { top[x] = y; break; }
  for (let y = h - 1; y >= 0; y--) if (data[(y * w + x) * ch + 3] > 0) { bottom[x] = y; break; }
}
console.log('file', process.argv[2], w, 'x', h);
console.log('x:    top  bottom  (每64列采样)');
for (let x = 0; x < w; x += 64)
  console.log(String(x).padStart(4), String(top[x]).padStart(5), String(bottom[x]).padStart(6));
console.log('最后列', w - 1, top[w - 1], bottom[w - 1]);
// 斜率估计：分段线性拟合（左半 / 右半）
function slope(arr, x0, x1) {
  const valid = [];
  for (let x = x0; x <= x1; x++) if (arr[x] >= 0) valid.push([x, arr[x]]);
  if (valid.length < 2) return NaN;
  const n = valid.length;
  let sx = 0, sy = 0, sxy = 0, sxx = 0;
  for (const [x, y] of valid) { sx += x; sy += y; sxy += x * y; sxx += x * x; }
  return (n * sxy - sx * sy) / (n * sxx - sx * sx);
}
console.log('bottom 斜率 全程', slope(bottom, 0, w - 1).toFixed(3),
  '左半', slope(bottom, 0, (w / 2) | 0).toFixed(3), '右半', slope(bottom, (w / 2) | 0, w - 1).toFixed(3));
console.log('top    斜率 全程', slope(top, 0, w - 1).toFixed(3),
  '左半', slope(top, 0, (w / 2) | 0).toFixed(3), '右半', slope(top, (w / 2) | 0, w - 1).toFixed(3));

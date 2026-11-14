// 全景截图测量：茅草屋顶 bbox vs 墙体 bbox（屏幕像素）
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
const img = readPNG('render/_h6_render.png');
const { w, h, ch, data } = img;
let thatch = { minX: 1e9, minY: 1e9, maxX: -1, maxY: -1, n: 0 };
let wall = { minX: 1e9, minY: 1e9, maxX: -1, maxY: -1, n: 0 };
for (let y = 0; y < h; y++)
  for (let x = 0; x < w; x++) {
    const i = (y * w + x) * ch;
    const r = data[i], g = data[i + 1], b = data[i + 2];
    // 茅草：饱和黄橙
    if (r > 150 && (r - g) > 25 && (g - b) > 45 && b < 140) {
      thatch.n++;
      if (x < thatch.minX) thatch.minX = x; if (x > thatch.maxX) thatch.maxX = x;
      if (y < thatch.minY) thatch.minY = y; if (y > thatch.maxY) thatch.maxY = y;
    }
    // 夯土墙：低饱和土黄（排除草地绿、路面棕）
    if (r > 165 && r < 225 && g > 145 && g < 195 && b > 115 && b < 165 && (r - g) > 8 && (r - g) < 30 && (g - b) > 25 && (g - b) < 55) {
      wall.n++;
      if (x < wall.minX) wall.minX = x; if (x > wall.maxX) wall.maxX = x;
      if (y < wall.minY) wall.minY = y; if (y > wall.maxY) wall.maxY = y;
    }
  }
console.log('thatch bbox x', thatch.minX, '..', thatch.maxX, '(', thatch.maxX - thatch.minX, ') y', thatch.minY, '..', thatch.maxY, 'n', thatch.n);
console.log('wall   bbox x', wall.minX, '..', wall.maxX, '(', wall.maxX - wall.minX, ') y', wall.minY, '..', wall.maxY, 'n', wall.n);
console.log('期望：roof宽/wall宽 = 1.08；roof西端应比wall西端小约4px(zoom0.42)');

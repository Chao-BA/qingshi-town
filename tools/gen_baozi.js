// 包子素材处理: assets/raw/baozi_ref.png → assets/baozi.png
// 步骤: 泛洪抠白底(边界种子) → 最大连通域(去豆包水印) → 边界清晕 → 裁剪 → 实测锚点
// 用法: node tools/gen_baozi.js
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
  const rgba = Buffer.alloc(W * H * 4);
  for (let i = 0; i < W * H; i++) {
    rgba[i * 4] = out[i * ch]; rgba[i * 4 + 1] = out[i * ch + 1];
    rgba[i * 4 + 2] = out[i * ch + 2]; rgba[i * 4 + 3] = ch === 4 ? out[i * ch + 3] : 255;
  }
  return { w: W, h: H, data: rgba };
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

const img = readPNG('assets/raw/baozi_ref.png');
const { w, h } = img;
let d = img.data;
const A = (x, y) => d[(y * w + x) * 4 + 3];
const mn3 = (x, y) => { const i = (y * w + x) * 4; return Math.min(d[i], d[i + 1], d[i + 2]); };

// 1) 边界泛洪抠白底: 包子本体有深色描边，泛洪从边缘进不来；阈值放宽到 235 抠掉浅色纹理底
const bg = new Uint8Array(w * h);
const stack = [];
for (let x = 0; x < w; x++) { stack.push([x, 0], [x, h - 1]); }
for (let y = 0; y < h; y++) { stack.push([0, y], [w - 1, y]); }
const isBgColor = (x, y) => mn3(x, y) > 235;
while (stack.length) {
  const [x, y] = stack.pop();
  if (x < 0 || y < 0 || x >= w || y >= h) continue;
  const k = y * w + x;
  if (bg[k]) continue;
  if (!isBgColor(x, y)) continue;
  bg[k] = 1;
  stack.push([x + 1, y], [x - 1, y], [x, y + 1], [x, y - 1]);
}
let bgN = 0; for (let k = 0; k < w * h; k++) if (bg[k]) bgN++;
console.log('flood bg px:', bgN);

// 2) 最大连通域: 包子+阴影一体；"豆包AI生成"水印字是独立小块 → 去掉
const comp = new Uint8Array(w * h);
let best = [], bestN = 0;
const seen = new Uint8Array(w * h);
for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
  const k = y * w + x;
  if (bg[k] || seen[k]) continue;
  const q = [[x, y]]; seen[k] = 1; const cells = [];
  while (q.length) {
    const [cx, cy] = q.pop(); cells.push([cx, cy]);
    for (const [nx, ny] of [[cx + 1, cy], [cx - 1, cy], [cx, cy + 1], [cx, cy - 1]]) {
      if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
      const nk = ny * w + nx;
      if (bg[nk] || seen[nk]) continue;
      seen[nk] = 1; q.push([nx, ny]);
    }
  }
  if (cells.length > bestN) { bestN = cells.length; best = cells; }
}
console.log('largest component:', bestN, 'px');
for (const [cx, cy] of best) comp[cy * w + cx] = 1;
for (let k = 0; k < w * h; k++) if (!comp[k]) d[k * 4 + 3] = 0;

// 3) 边界清晕: 从透明边界向内剥除亮色低饱和 AA 像素 (4 轮)
for (let round = 0; round < 4; round++) {
  const kill = [];
  for (let y = 1; y < h - 1; y++) for (let x = 1; x < w - 1; x++) {
    if (A(x, y) === 0) continue;
    const nb = [A(x - 1, y), A(x + 1, y), A(x, y - 1), A(x, y + 1)];
    if (!nb.some(a => a === 0)) continue;
    const i = (y * w + x) * 4;
    const mn = Math.min(d[i], d[i + 1], d[i + 2]), mx = Math.max(d[i], d[i + 1], d[i + 2]);
    if (mn > 165 && mx - mn < 60) kill.push([x, y]);
  }
  for (const [x, y] of kill) d[(y * w + x) * 4 + 3] = 0;
  console.log('halo round', round, 'killed', kill.length);
}

// 4) 包围盒
let minx = w, maxx = 0, miny = h, maxy = 0;
for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (A(x, y) > 10) {
  if (x < minx) minx = x; if (x > maxx) maxx = x;
  if (y < miny) miny = y; if (y > maxy) maxy = y;
}
const Wd = maxx - minx + 1, Hd = maxy - miny + 1;
console.log('bbox', minx, maxx, miny, maxy, 'W', Wd, 'H', Hd);

// 5) 落地锚点: 底部 6 行的中心 x（阴影底尖）、底边 y
const rowXs = [];
for (let y = Math.max(miny, maxy - 5); y <= maxy; y++) for (let x = minx; x <= maxx; x++) if (A(x, y) > 10) rowXs.push(x);
const mox = (rowXs[0] + rowXs[rowXs.length - 1]) / 2;
const moy = maxy;

// 6) 裁剪(留 2px) + 目标显示宽 36 逻辑px → msx
const MX = 2;
const x0 = Math.max(0, minx - MX), y0 = Math.max(0, miny - MX);
const x1 = Math.min(w - 1, maxx + MX), y1 = Math.min(h - 1, maxy + MX);
const ow = x1 - x0 + 1, oh = y1 - y0 + 1;
const TARGET_W = 36.0;
const msx = TARGET_W / Wd;
const out = Buffer.alloc(ow * oh * 4);
for (let y = 0; y < oh; y++) for (let x = 0; x < ow; x++) {
  const si = ((y0 + y) * w + (x0 + x)) * 4, di = (y * ow + x) * 4;
  out[di] = d[si]; out[di + 1] = d[si + 1]; out[di + 2] = d[si + 2]; out[di + 3] = d[si + 3];
}
fs.writeFileSync('assets/baozi.png', encodePNG(ow, oh, out));
fs.writeFileSync('assets/baozi_measure.json', JSON.stringify({
  src: 'assets/raw/baozi_ref.png', out: 'assets/baozi.png', outSize: [ow, oh],
  bbox: [minx, miny, maxx, maxy],
  msx, msy: msx,
  mox: mox - x0, moy: moy - y0,
  targetW: TARGET_W
}, null, 2));
console.log('ok assets/baozi.png', ow, 'x', oh, 'msx=', msx.toFixed(5), 'anchor=', (mox - x0).toFixed(1), (moy - y0));

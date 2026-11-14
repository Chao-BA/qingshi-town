// 池塘素材处理: assets/raw/pond_ref.png → assets/pond3.png
// 步骤: 泛洪抠白底(边界种子) → 最大连通域(去豆包水印) → 边界清晕 → 实测菱形角点 → 裁剪
// 用法: node tools/gen_pond3.js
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
  // 统一输出 RGBA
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

const img = readPNG('assets/raw/pond_ref.png');
const { w, h } = img;
let d = img.data;
const A = (x, y) => d[(y * w + x) * 4 + 3];
const mn3 = (x, y) => { const i = (y * w + x) * 4; return Math.min(d[i], d[i + 1], d[i + 2]); };

// 1) 边界泛洪抠白底: 从四边种子扩散到所有"近白"像素
const bg = new Uint8Array(w * h);
const stack = [];
for (let x = 0; x < w; x++) { stack.push([x, 0], [x, h - 1]); }
for (let y = 0; y < h; y++) { stack.push([0, y], [w - 1, y]); }
const isBgColor = (x, y) => mn3(x, y) > 228;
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

// 2) 最大连通域(前景中最大的), 其余置透明 → 去掉"豆包AI生成"水印
const comp = new Uint8Array(w * h);
let best = [], bestN = 0;
const seen = new Uint8Array(w * h);
for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
  const k = y * w + x;
  if (bg[k] || seen[k]) continue;
  // BFS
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

// 3) 边界清晕: 从透明边界 BFS 向内剥除亮色低饱和 AA 像素 (4 轮)
for (let round = 0; round < 4; round++) {
  const kill = [];
  for (let y = 1; y < h - 1; y++) for (let x = 1; x < w - 1; x++) {
    if (A(x, y) === 0) continue;
    const nb = [A(x - 1, y), A(x + 1, y), A(x, y - 1), A(x, y + 1)];
    if (!nb.some(a => a === 0)) continue;
    const i = (y * w + x) * 4;
    const r = d[i], g = d[i + 1], b2 = d[i + 2];
    const mn = Math.min(r, g, b2), mx = Math.max(r, g, b2);
    if (mn > 160 && mx - mn < 60) kill.push([x, y]);
  }
  if (!kill.length) break;
  for (const [kx, ky] of kill) d[(ky * w + kx) * 4 + 3] = 0;
  console.log('halo round', round, 'killed', kill.length);
}

// 4) 实测菱形角点(基于不透明像素)
let minx = w, maxx = 0, miny = h, maxy = 0;
for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (A(x, y) > 10) {
  if (x < minx) minx = x; if (x > maxx) maxx = x;
  if (y < miny) miny = y; if (y > maxy) maxy = y;
}
const Wd = maxx - minx + 1, Hd = maxy - miny + 1;
console.log('bbox', minx, maxx, miny, maxy, 'W', Wd, 'H', Hd, 'ratio', (Hd / Wd).toFixed(4));

// 4b) AI 画的是陡菱形(斜率≈0.74, 非标准 2:1) → 整图纵向压缩到 2:1
//     premultiplied 双线性重采样, 避免透明像素混入产生白边
const targetH = Math.round(Wd / 2);
const ky = targetH / Hd;
console.log('squash y x', ky.toFixed(4), '→ H', targetH);
{
  const nh = targetH;
  const out2 = Buffer.alloc(w * nh * 4);
  for (let y2 = 0; y2 < nh; y2++) {
    const sy = miny + (y2 + 0.5) / ky - 0.5;   // 源采样行(浮点)
    const y0f = Math.floor(sy), t = sy - y0f;
    for (let x = 0; x < w; x++) {
      const i0 = Math.max(miny - 2, Math.min(maxy + 2, y0f)) * w * 4 + x * 4;
      const i1 = Math.max(miny - 2, Math.min(maxy + 2, y0f + 1)) * w * 4 + x * 4;
      const di = (y2 * w + x) * 4;
      for (let c = 0; c < 4; c++) {
        // premultiply rgb by alpha
        const a0 = d[i0 + 3], a1 = d[i1 + 3];
        const v0 = c < 3 ? d[i0 + c] * a0 : a0;
        const v1 = c < 3 ? d[i1 + c] * a1 : a1;
        let v = v0 * (1 - t) + v1 * t;
        if (c < 3) v = a0 * (1 - t) + a1 * t > 0.5 ? v / (a0 * (1 - t) + a1 * t) : 0;
        out2[di + c] = Math.max(0, Math.min(255, Math.round(v)));
      }
    }
  }
  d = out2;
  // 重测
  minx = w; maxx = 0; miny = nh; maxy = 0;
  for (let y = 0; y < nh; y++) for (let x = 0; x < w; x++) if (d[(y * w + x) * 4 + 3] > 10) {
    if (x < minx) minx = x; if (x > maxx) maxx = x;
    if (y < miny) miny = y; if (y > maxy) maxy = y;
  }
  const Wd2 = maxx - minx + 1, Hd2 = maxy - miny + 1;
  console.log('after squash bbox', minx, maxx, miny, maxy, 'W', Wd2, 'H', Hd2, 'ratio', (Hd2 / Wd2).toFixed(4));
}

// 5) 裁剪(留 2px 余量)
const MX = 2;
const x0 = Math.max(0, minx - MX), y0 = Math.max(0, miny - MX);
const x1 = Math.min(w - 1, maxx + MX), y1 = Math.min(h - 1, maxy + MX);
const ow = x1 - x0 + 1, oh = y1 - y0 + 1;
const out = Buffer.alloc(ow * oh * 4);
for (let y = 0; y < oh; y++) for (let x = 0; x < ow; x++) {
  const si = ((y0 + y) * w + (x0 + x)) * 4, di = (y * ow + x) * 4;
  out[di] = d[si]; out[di + 1] = d[si + 1]; out[di + 2] = d[si + 2]; out[di + 3] = d[si + 3];
}
fs.writeFileSync('assets/pond3.png', encodePNG(ow, oh, out));
// 锚点: 剪影南顶点(压缩后整个剪影=标准2:1菱形=地面占格), S 角行的不透明 x 中点
const botXs = [];
for (let x = 0; x < w; x++) if (d[(maxy * w + x) * 4 + 3] > 10) botXs.push(x);
const Sx = Math.round((botXs[0] + botXs[botXs.length - 1]) / 2);
const Wd2 = maxx - minx + 1;
fs.writeFileSync('assets/pond3_measure.json', JSON.stringify({
  src: 'assets/raw/pond_ref.png', out: 'assets/pond3.png', outSize: [ow, oh],
  canvas: [x0, y0, x1, y1],
  S_vertex: [Sx - x0, maxy - y0],
  diamondW: Wd2, diamondH: maxy - miny + 1,
  msx_for_3x3: 192.0 / Wd2
}, null, 2));
console.log('ok assets/pond3.png', ow, 'x', oh, 'S_vertex(canvas)', Sx - x0, maxy - y0, 'msx(3x3)=', (192 / Wd2).toFixed(5));

// 桌子素材处理: assets/raw/<ai_table>.png → assets/table.png
// 步骤: 泛洪抠白底(边界种子) → 最大连通域去噪 → 边界清晕 → 裁剪 → 盒式降采样到显示分辨率
//   + 自动测量桌面菱形中心(逐行不透明宽度最大带) → 给桌上包子的 yOff 建议
// 用法: node tools/gen_table.js [rawPath]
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

const RAWS = fs.readdirSync('assets/raw').filter(f => /^A_single_Chinese_antique_woode.*\.png$/.test(f)).sort();
const rawPath = process.argv[2] || ('assets/raw/' + RAWS[RAWS.length - 1]);
const img = readPNG(rawPath);
const { w, h } = img;
let d = img.data;
const A = (x, y) => d[(y * w + x) * 4 + 3];
const mn3 = (x, y) => { const i = (y * w + x) * 4; return Math.min(d[i], d[i + 1], d[i + 2]); };

// 1) 边界泛洪抠白底（桌子深色描边，泛洪从边缘进不来）
const bg = new Uint8Array(w * h);
const stack = [];
for (let x = 0; x < w; x++) { stack.push([x, 0], [x, h - 1]); }
for (let y = 0; y < h; y++) { stack.push([0, y], [w - 1, y]); }
const isBg = (x, y) => mn3(x, y) > 235;
while (stack.length) {
  const [x, y] = stack.pop();
  if (x < 0 || y < 0 || x >= w || y >= h) continue;
  const k = y * w + x;
  if (bg[k] || !isBg(x, y)) continue;
  bg[k] = 1;
  stack.push([x + 1, y], [x - 1, y], [x, y + 1], [x, y - 1]);
}

// 2) 最大连通域去噪
const comp = new Uint8Array(w * h);
const seen = new Uint8Array(w * h);
let best = [], bestN = 0;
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
for (const [cx, cy] of best) comp[cy * w + cx] = 1;
for (let k = 0; k < w * h; k++) if (!comp[k]) d[k * 4 + 3] = 0;
console.log('largest component:', bestN, 'px');

// 3) 边界清晕（4 轮，去浅色低饱和 AA 边）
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
}

// 4) 包围盒
let minx = w, maxx = 0, miny = h, maxy = 0;
for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (A(x, y) > 10) {
  if (x < minx) minx = x; if (x > maxx) maxx = x;
  if (y < miny) miny = y; if (y > maxy) maxy = y;
}
const Wd = maxx - minx + 1, Hd = maxy - miny + 1;
console.log('bbox', minx, maxx, miny, maxy, 'W', Wd, 'H', Hd);

// 5) 落地锚点: 水平中心 + 底边（桌腿最低点）
const mox = (minx + maxx) / 2;
const moy = maxy;

// 5b) 桌面中心: 逐行不透明宽度最大的"满宽带"中点，作为顶面中心近似。
//   注意：这张桌子有厚度，桌沿/侧面的宽度≈顶面最宽处，会把满宽带向下拉长，
//   所以这个近似会偏低（实测真实顶面中心在本值与 band 上沿之间，约偏高 2px）。
//   摆件的精确高度请以游戏截图量的顶面菱形中心为准，本值只作粗参考（见 PROJECT_STATE.md）。
const rowW = new Int32Array(h);
for (let y = miny; y <= maxy; y++) {
  let c = 0; for (let x = minx; x <= maxx; x++) if (A(x, y) > 10) c++;
  rowW[y] = c;
}
let maxRowW = 0; for (let y = miny; y <= maxy; y++) maxRowW = Math.max(maxRowW, rowW[y]);
let bandSum = 0, bandN = 0;
for (let y = miny; y <= maxy; y++) if (rowW[y] >= 0.90 * maxRowW) { bandSum += y; bandN++; }
const tableTopY = bandN ? bandSum / bandN : (miny + maxy) / 2;
console.log('tabletop center y (source px) =', tableTopY.toFixed(1), ' maxRowW=', maxRowW, ' bandRows=', bandN);

// 6) 裁剪(留 2px) + 盒式降采样
const MX = 2;
const x0 = Math.max(0, minx - MX), y0 = Math.max(0, miny - MX);
const x1 = Math.min(w - 1, maxx + MX), y1 = Math.min(h - 1, maxy + MX);
const ow = x1 - x0 + 1, oh = y1 - y0 + 1;
const TARGET_W = 52.0;                 // 显示宽（略小于一格 64px）
const AD = Math.max(1, Math.round(ow * TARGET_W / Wd));
const AH = Math.max(1, Math.round(AD * Hd / Wd));
const small = Buffer.alloc(AD * AH * 4);
for (let y = 0; y < AH; y++) for (let x = 0; x < AD; x++) {
  const xs0 = Math.floor(x * ow / AD), xs1 = Math.max(xs0 + 1, Math.floor((x + 1) * ow / AD));
  const ys0 = Math.floor(y * oh / AH), ys1 = Math.max(ys0 + 1, Math.floor((y + 1) * oh / AH));
  let r = 0, g = 0, b = 0, a = 0, n = 0;
  for (let yy = ys0; yy < ys1 && yy < oh; yy++) for (let xx = xs0; xx < xs1 && xx < ow; xx++) {
    const si = ((y0 + yy) * w + (x0 + xx)) * 4; const al = d[si + 3] / 255;
    r += d[si] * al; g += d[si + 1] * al; b += d[si + 2] * al; a += al; n++;
  }
  const di = (y * AD + x) * 4;
  if (a > 0.001) { small[di] = Math.round(r / a); small[di + 1] = Math.round(g / a); small[di + 2] = Math.round(b / a); }
  small[di + 3] = Math.round(255 * a / n);
}
const msx = TARGET_W / AD;
const moxSmall = (mox - x0) * AD / ow;
const moySmall = (moy - y0) * AH / oh;
// 桌腿底(moy)对准格心，桌面中心在格心上方 (moy - tableTopY) 源px；
// 乘"源图→逻辑像素"比例(TARGET_W/Wd)换成逻辑px → 包子 yOff 取负。
// 注：这是"桌面中心相对格心"的原始高度；若桌子本身另有 yOff(如落地 +16)，
// 摆件的实际 yOff 还要再减去桌子的 yOff，见 PROJECT_STATE.md。
const srcToLogic = TARGET_W / Wd;
const yOffBaozi = -((moy - tableTopY) * srcToLogic);

fs.writeFileSync('assets/table.png', encodePNG(AD, AH, small));
fs.writeFileSync('assets/table_measure.json', JSON.stringify({
  src: rawPath.replace(/\\/g, '/'), out: 'assets/table.png', outSize: [AD, AH],
  bbox: [minx, miny, maxx, maxy], msx: msx, msy: msx,
  mox: moxSmall, moy: moySmall, targetW: TARGET_W,
  tabletopCenterSrcY: tableTopY, yOffForTopItem: yOffBaozi
}, null, 2));
console.log('ok assets/table.png', AD, 'x', AH, 'msx=', msx.toFixed(5),
  'anchor=', moxSmall.toFixed(1), moySmall.toFixed(1), 'yOffForTopItem=', yOffBaozi.toFixed(1));

// 修复 house6 东南底边透视偏差：
//   AI 生成的石基东南边斜率 ≈ -0.42（标准等距应为 -0.5），西南边 ≈ 0.493 基本正确。
//   做法：以墙体素材的南角（S 尖端）为不动点，对合成图坐标 > S.x 的列做逐列垂直上移
//   f = (x_composite - S.x) * k，k = 0.5 - |SE 斜率|，把东南底边精确校正到 -0.5。
//   墙体与屋顶用同一张合成图的同一 f（屋顶 trim 偏移换算回合成图坐标），
//   同一列位移相同 → 墙顶与檐口的相对关系完全不变。
//   用双线性采样避免整数列移产生的阶梯缝。
// 用法: node tools/fix_house6_skew.js
const fs = require('fs');
const zlib = require('zlib');

// ---------- PNG 编解码（与 gen_pond3.js 相同实现，CRC 已修正） ----------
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
const CRC_TABLE = (() => { const t = new Int32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c; } return t; })();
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

// ---------- 测量墙体底边 ----------
const wall = readPNG('assets/house6_base.png');
const meas = JSON.parse(fs.readFileSync('assets/house6_measure.json', 'utf8'));
const { w, h, ch, data } = wall;
const A = (x, y) => data[(y * w + x) * ch + 3];
const bot = [];
for (let x = 0; x < w; x++) { let by = -1; for (let y = h - 1; y >= 0; y--) { if (A(x, y) > 10) { by = y; break; } } bot.push(by); }
let sx = -1, sy = -1;
for (let x = 0; x < w; x++) if (bot[x] > sy) { sy = bot[x]; sx = x; }
// SE 边最小二乘拟合（跳过尖端附近 8px 的圆角）
let n = 0, sx1 = 0, sy1 = 0, sx2 = 0, sxy = 0;
for (let x = sx + 8; x < w; x++) if (bot[x] >= 0) { n++; sx1 += x; sy1 += bot[x]; sx2 += x * x; sxy += x * bot[x]; }
const seSlope = (n * sxy - sx1 * sy1) / (n * sx2 - sx1 * sx1);
const k = 0.5 + seSlope;   // 校正量：新斜率 = seSlope - k = -0.5
console.log('S tip', sx, sy, '| SE slope', seSlope.toFixed(4), '| k =', k.toFixed(4));
if (k <= 0.02 || k > 0.2) { console.error('校正量异常，中止'); process.exit(1); }

// 合成图坐标的 S 尖端 x（墙体 trim 偏移 off[0]）
const CS = sx + meas.base.off[0];
console.log('composite S x =', CS, ' max shift =', ((w - 1 + meas.base.off[0] - CS) * k).toFixed(1), 'asset px (wall)');

// ---------- 逐列垂直校正（双线性） ----------
function warp(img, offX) {
  const { w, h, ch, data } = img;
  const out = Buffer.alloc(w * h * ch);
  let maxF = 0;
  for (let x = 0; x < w; x++) {
    const f = Math.max(0, (x + offX - CS)) * k;
    if (f > maxF) maxF = f;
    for (let y = 0; y < h; y++) {
      if (f === 0) {
        for (let c = 0; c < ch; c++) out[(y * w + x) * ch + c] = data[(y * w + x) * ch + c];
      } else {
        const syf = y + f, y0 = Math.floor(syf), y1 = Math.min(h - 1, y0 + 1), t = syf - y0;
        for (let c = 0; c < ch; c++) {
          out[(y * w + x) * ch + c] = Math.round(data[(y0 * w + x) * ch + c] * (1 - t) + data[(y1 * w + x) * ch + c] * t);
        }
      }
    }
  }
  // 顶部裁剪检查：上移后内容是否被顶边截掉
  let clipped = 0;
  for (let x = 0; x < w; x++) {
    const f = Math.max(0, (x + offX - CS)) * k;
    if (f <= 0) continue;
    for (let y = 0; y < f; y++) if (data[(y * w + x) * ch + 3] > 10) clipped++;
  }
  return { out, maxF, clipped };
}

const roof = readPNG('assets/house6_roof.png');
const rw = warp(wall, meas.base.off[0]);
const rf = warp(roof, meas.roof.off[0]);
console.log('wall warp maxF', rw.maxF.toFixed(1), 'clipped px', rw.clipped);
console.log('roof warp maxF', rf.maxF.toFixed(1), 'clipped px', rf.clipped);
if (rw.clipped > 0 || rf.clipped > 0) { console.error('顶部内容会被裁剪，中止（需加画布 padding）'); process.exit(1); }

fs.writeFileSync('assets/house6_base.png', encodePNG(w, h, rw.out));
fs.writeFileSync('assets/house6_roof.png', encodePNG(roof.w, roof.h, rf.out));

// ---------- 校验：重测墙体底边斜率 ----------
const wall2 = readPNG('assets/house6_base.png');
const { w: w2, ch: ch2, data: d2 } = wall2;
const A2 = (x, y) => d2[(y * w2 + x) * ch2 + 3];
const bot2 = [];
for (let x = 0; x < w2; x++) { let by = -1; for (let y = h - 1; y >= 0; y--) { if (A2(x, y) > 10) { by = y; break; } } bot2.push(by); }
let n2 = 0, a1 = 0, b1 = 0, a2 = 0, ab = 0;
for (let x = sx + 8; x < w2; x++) if (bot2[x] >= 0) { n2++; a1 += x; b1 += bot2[x]; a2 += x * x; ab += x * bot2[x]; }
const se2 = (n2 * ab - a1 * b1) / (n2 * a2 - a1 * a1);
let n3 = 0, c1 = 0, d1 = 0, c2 = 0, cd = 0;
for (let x = 40; x < sx - 40; x++) if (bot2[x] >= 0) { n3++; c1 += x; d1 += bot2[x]; c2 += x * x; cd += x * bot2[x]; }
const sw2 = (n3 * cd - c1 * d1) / (n3 * c2 - c1 * c1);
console.log('after warp: SE slope', se2.toFixed(4), '(target -0.5) | SW slope', sw2.toFixed(4), '(target +0.5)');

// 更新 measure json
meas.fixed = { seSlopeBefore: seSlope, k, compositeSx: CS, note: '东南底边已校正到 -0.5；锚点应为 S 尖端' };
fs.writeFileSync('assets/house6_measure.json', JSON.stringify(meas, null, 2));
console.log('ok');

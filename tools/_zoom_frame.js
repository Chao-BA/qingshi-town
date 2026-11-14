// 放大原始图集的某个单元格供人工检查
// 用法: node tools/_zoom_frame.js <col> <row> <zoom>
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

const SRC = 'assets/raw/等轴2_1菱形透视的像素角色精灵图集_16个姿势排成整齐的4_2026-11-14T09-18-20.png';
const img = readPNG(SRC);
const col = parseInt(process.argv[2] || '3');
const row = parseInt(process.argv[3] || '0');
const Z = parseInt(process.argv[4] || '5');
const OUT = process.argv[5] || 'render/_frame_zoom.png';

// 检测带
function isBgVal(r, g, b) { return r > 205 && g > 205 && b > 205 && (Math.max(r, g, b) - Math.min(r, g, b)) < 30; }
const colProj = new Array(img.w).fill(0), rowProj = new Array(img.h).fill(0);
for (let y = 0; y < img.h; y++)
  for (let x = 0; x < img.w; x++) {
    const i = (y * img.w + x) * img.ch;
    if (!isBgVal(img.data[i], img.data[i + 1], img.data[i + 2])) { colProj[x]++; rowProj[y]++; }
  }
function findBands(total, proj, minGap, minSize) {
  const bands = []; let s = -1;
  for (let i = 0; i < total; i++) {
    const on = proj[i] > 2;
    if (on && s < 0) s = i;
    if ((!on || i === total - 1) && s >= 0) {
      const e = on ? i : i - 1;
      if (e - s + 1 >= minSize) bands.push([s, e]);
      s = -1;
    }
  }
  const merged = [];
  for (const b of bands) {
    if (merged.length && b[0] - merged[merged.length - 1][1] < minGap) merged[merged.length - 1][1] = b[1];
    else merged.push([...b]);
  }
  return merged;
}
const colBands = findBands(img.w, colProj, 12, 30);
const rowBands = findBands(img.h, rowProj, 12, 30);
const [x0, x1] = colBands[col];
const [y0, y1] = rowBands[row];
console.log('cell', x0, '~', x1, ',', y0, '~', y1);

const cw = (x1 - x0 + 1) * Z, chh = (y1 - y0 + 1) * Z;
const buf = Buffer.alloc(cw * chh * 4);
for (let y = y0; y <= y1; y++)
  for (let x = x0; x <= x1; x++) {
    const i = (y * img.w + x) * img.ch;
    const r = img.data[i], g = img.data[i + 1], b = img.data[i + 2];
    const bg = isBgVal(r, g, b);
    for (let dy = 0; dy < Z; dy++)
      for (let dx = 0; dx < Z; dx++) {
        const o = ((y - y0) * Z + dy) * cw + (x - x0) * Z + dx;
        const oi = o * 4;
        if (bg) { buf[oi] = 100; buf[oi + 1] = 100; buf[oi + 2] = 100; buf[oi + 3] = 255; }
        else { buf[oi] = r; buf[oi + 1] = g; buf[oi + 2] = b; buf[oi + 3] = 255; }
      }
  }
fs.writeFileSync(OUT, encodePNG(cw, chh, buf));
console.log('ok ->', OUT, cw, chh);

// 在屋顶 PNG 上叠加 50px 网格与刻度，便于人工核对轮廓；同时输出墙体顶边轮廓
// 用法: node tools/roof_grid.js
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

// 灰色网格：每 100px 主线 + 每 50px 细线
function overlay(img, path) {
  const { w, h, ch, data } = img;
  const out = Buffer.from(data);
  const put = (x, y, r, g, b) => {
    if (x < 0 || y < 0 || x >= w || y >= h) return;
    const i = (y * w + x) * ch;
    out[i] = r; out[i + 1] = g; out[i + 2] = b; out[i + 3] = 255;
  };
  for (let x = 0; x < w; x += 50) for (let y = 0; y < h; y++) put(x, y, 255, 0, 255);
  for (let y = 0; y < h; y += 50) for (let x = 0; x < w; x++) put(x, y, 255, 0, 255);
  fs.writeFileSync(path, encodePNG(w, h, out));
  console.log('wrote', path, w + 'x' + h);
}

const roof = readPNG('assets/house6_roof.png');
overlay(roof, 'render/roof_grid.png');
const wall = readPNG('assets/house6_base.png');
overlay(wall, 'render/wall_grid.png');

// 墙体顶边轮廓（每 20px 采样）
const { w, h, ch, data } = wall;
const A = (x, y) => data[(y * w + x) * ch + 3];
const top = [];
for (let x = 0; x < w; x++) { let ty = -1; for (let y = 0; y < h; y++) { if (A(x, y) > 10) { ty = y; break; } } top.push(ty); }
console.log('wall top profile (x, y):');
const row = [];
for (let x = 0; x < w; x += 20) row.push(`${x}:${top[x]}`);
console.log(row.join(' '));

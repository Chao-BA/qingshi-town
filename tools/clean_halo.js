// 清理贴图边缘的白色光晕残留：从透明边界向内剥除亮色低饱和像素
// 用法: node tools/clean_halo.js <png> [mn阈值=160] [spread阈值=60] [剥除轮数=4]
const fs = require('fs'), zlib = require('zlib');

function readPNG(p) {
  const b = fs.readFileSync(p); let o = 8, W = 0, H = 0, ct = 0; const idat = [];
  while (o < b.length) { const len = b.readUInt32BE(o); const type = b.toString('ascii', o + 4, o + 8); const d = b.slice(o + 8, o + 8 + len);
    if (type === 'IHDR') { W = d.readUInt32BE(0); H = d.readUInt32BE(4); ct = d[9]; }
    if (type === 'IDAT') idat.push(d); o += 12 + len; }
  const raw = zlib.inflateSync(Buffer.concat(idat)); const ch = ct === 6 ? 4 : 3; const stride = W * ch; const out = Buffer.alloc(W * H * ch); let pos = 0;
  for (let y = 0; y < H; y++) { const f = raw[pos++]; const line = raw.slice(pos, pos + stride); pos += stride;
    for (let x = 0; x < stride; x++) { const a = x >= ch ? out[y * W * ch + x - ch] : 0; const bb = y > 0 ? out[(y - 1) * W * ch + x] : 0; const c = x >= ch && y > 0 ? out[(y - 1) * W * ch + x - ch] : 0;
      let v = line[x]; if (f === 1) v += a; else if (f === 2) v += bb; else if (f === 3) v += (a + bb) >> 1; else if (f === 4) { const pp = a + bb - c; const pa = Math.abs(pp - a), pb = Math.abs(pp - bb), pc = Math.abs(pp - c); v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? bb : c); }
      out[y * W * ch + x] = v & 255; } }
  return { w: W, h: H, ch, data: out };
}

const CRC_TABLE = (() => { const t = new Int32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c; } return t; })();
function crc32(b) { let c = -1; for (let i = 0; i < b.length; i++) c = CRC_TABLE[(c ^ b[i]) & 0xff] ^ (c >>> 8); return (c ^ -1) >>> 0; }
function chunk(type, data) { const len = Buffer.alloc(4); len.writeUInt32BE(data.length); const t = Buffer.from(type, 'ascii'); const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(Buffer.concat([t, data]))); return Buffer.concat([len, t, data, crc]); }
function encodePNG(w, h, rgba) {
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) { raw[y * (w * 4 + 1)] = 0; rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4); }
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  return Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

const [, , path, mnArg, spreadArg, iterArg] = process.argv;
const MN = parseInt(mnArg || '160'), SPREAD = parseInt(spreadArg || '60'), ITERS = parseInt(iterArg || '4');
const img = readPNG(path);
const { w: W, h: H, ch, data } = img;
if (ch === 3) { console.error('no alpha channel'); process.exit(1); }

const isBright = (i) => {
  const r = data[i], g = data[i + 1], b = data[i + 2];
  const mn = Math.min(r, g, b), mx = Math.max(r, g, b);
  return mn > MN && (mx - mn) < SPREAD;
};

let total = 0;
for (let it = 0; it < ITERS; it++) {
  const toDel = [];
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const k = (y * W + x) * ch;
    if (data[k + 3] < 10 || !isBright(k)) continue;
    // 任一邻居（8向）透明/半透明则待删
    let edge = false;
    for (let dy = -1; dy <= 1 && !edge; dy++) for (let dx = -1; dx <= 1; dx++) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || ny < 0 || nx >= W || ny >= H) { edge = true; break; }
      if (data[(ny * W + nx) * ch + 3] < 250) { edge = true; break; }
    }
    if (edge) toDel.push(k);
  }
  if (!toDel.length) break;
  for (const k of toDel) data[k + 3] = 0;
  total += toDel.length;
  console.log('iter', it + 1, 'removed', toDel.length);
}
console.log('total removed', total);

// 顺便把剩余的半透明像素（0<a<250）归一为全透明或全不透明，避免渲染出淡边
let semi = 0;
for (let i = 0; i < W * H; i++) { const a = data[i * 4 + 3]; if (a > 0 && a < 250) { data[i * 4 + 3] = 0; semi++; } }
if (semi) console.log('semi-alpha cleared', semi);

fs.writeFileSync(path, encodePNG(W, H, Buffer.from(data.buffer, data.byteOffset, W * H * 4)));
console.log('saved', path);

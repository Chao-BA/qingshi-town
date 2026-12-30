// PNG 读写小库（带 filter 解码，支持 8bit RGB/RGBA/灰度；编码 RGBA8）
const fs = require('fs');
const zlib = require('zlib');

function decodePNG(path) {
  const s = fs.readFileSync(path);
  let o = 8, w = 0, h = 0, bd = 0, ct = 0;
  const idat = [];
  while (o < s.length) {
    const len = s.readUInt32BE(o);
    const type = s.toString('ascii', o + 4, o + 8);
    const data = s.subarray(o + 8, o + 8 + len);
    if (type === 'IHDR') { w = data.readUInt32BE(0); h = data.readUInt32BE(4); bd = data[8]; ct = data[9]; }
    else if (type === 'IDAT') idat.push(data);
    else if (type === 'IEND') break;
    o += 12 + len;
  }
  if (bd !== 8) throw new Error('only 8bit png supported, got ' + bd);
  const bpp = ct === 6 ? 4 : ct === 2 ? 3 : ct === 4 ? 2 : 1;
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const stride = w * bpp;
  const out = Buffer.alloc(w * h * 4);
  let prev = Buffer.alloc(stride);
  for (let y = 0; y < h; y++) {
    const ft = raw[y * (stride + 1)];
    const cur = Buffer.from(raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1)));
    for (let i = 0; i < stride; i++) {
      const a = i >= bpp ? cur[i - bpp] : 0;
      const b = prev[i];
      const c = i >= bpp ? prev[i - bpp] : 0;
      if (ft === 1) cur[i] = (cur[i] + a) & 255;
      else if (ft === 2) cur[i] = (cur[i] + b) & 255;
      else if (ft === 3) cur[i] = (cur[i] + ((a + b) >> 1)) & 255;
      else if (ft === 4) {
        const p = a + b - c, pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
        cur[i] = (cur[i] + (pa <= pb && pa <= pc ? a : pb <= pc ? b : c)) & 255;
      }
    }
    for (let x = 0; x < w; x++) {
      const i = (y * w + x) * 4, j = x * bpp;
      if (ct === 6) { out[i] = cur[j]; out[i + 1] = cur[j + 1]; out[i + 2] = cur[j + 2]; out[i + 3] = cur[j + 3]; }
      else if (ct === 2) { out[i] = cur[j]; out[i + 1] = cur[j + 1]; out[i + 2] = cur[j + 2]; out[i + 3] = 255; }
      else if (ct === 4) { out[i] = out[i + 1] = out[i + 2] = cur[j]; out[i + 3] = cur[j + 1]; }
      else { out[i] = out[i + 1] = out[i + 2] = cur[j]; out[i + 3] = 255; }
    }
    prev = cur;
  }
  return { W: w, H: h, p: out, ct };
}

const CRC = (() => {
  const t = new Int32Array(256);
  for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c; }
  return t;
})();
function crc32(b) { let c = -1; for (let i = 0; i < b.length; i++) c = CRC[(c ^ b[i]) & 0xff] ^ (c >>> 8); return (c ^ -1) >>> 0; }
function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const t = Buffer.from(type, 'ascii');
  const c = Buffer.alloc(4); c.writeUInt32BE(crc32(Buffer.concat([t, data])));
  return Buffer.concat([len, t, data, c]);
}
function encodePNG(w, h, rgba) {
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) { raw[y * (w * 4 + 1)] = 0; rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4); }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0)),
  ]);
}

// 放大（最近邻）
function scale(img, k) {
  const W = img.W * k, H = img.H * k;
  const p = Buffer.alloc(W * H * 4);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const si = (Math.floor(y / k) * img.W + Math.floor(x / k)) * 4, di = (y * W + x) * 4;
    p[di] = img.p[si]; p[di + 1] = img.p[si + 1]; p[di + 2] = img.p[si + 2]; p[di + 3] = img.p[si + 3];
  }
  return { W, H, p };
}

// 拼一张画布
function canvas(W, H, bg) {
  const p = Buffer.alloc(W * H * 4);
  for (let i = 0; i < W * H; i++) {
    p[i * 4] = bg[0]; p[i * 4 + 1] = bg[1]; p[i * 4 + 2] = bg[2]; p[i * 4 + 3] = 255;
  }
  return { W, H, p };
}
function blit(dst, src, ox, oy) {
  for (let y = 0; y < src.H; y++) for (let x = 0; x < src.W; x++) {
    const si = (y * src.W + x) * 4, a = src.p[si + 3];
    if (!a) continue;
    const dx = ox + x, dy = oy + y;
    if (dx < 0 || dy < 0 || dx >= dst.W || dy >= dst.H) continue;
    const di = (dy * dst.W + dx) * 4;
    if (a === 255) { dst.p[di] = src.p[si]; dst.p[di + 1] = src.p[si + 1]; dst.p[di + 2] = src.p[si + 2]; dst.p[di + 3] = 255; }
    else {
      const t = a / 255;
      dst.p[di] = Math.round(src.p[si] * t + dst.p[di] * (1 - t));
      dst.p[di + 1] = Math.round(src.p[si + 1] * t + dst.p[di + 1] * (1 - t));
      dst.p[di + 2] = Math.round(src.p[si + 2] * t + dst.p[di + 2] * (1 - t));
    }
  }
}

module.exports = { decodePNG, encodePNG, scale, canvas, blit, fs, zlib };

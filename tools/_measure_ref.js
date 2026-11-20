// 量化参考图的部件比例：头发 / 皮肤 / 蓝裙 / 白布 / 鞋
const fs = require('fs'), zlib = require('zlib');
function readPNG(p) {
  const b = fs.readFileSync(p); let o = 8, W = 0, H = 0, ct = 0; const idat = [];
  while (o < b.length) {
    const len = b.readUInt32BE(o), t = b.toString('ascii', o + 4, o + 8), d = b.slice(o + 8, o + 8 + len);
    if (t === 'IHDR') { W = d.readUInt32BE(0); H = d.readUInt32BE(4); ct = d[9]; }
    if (t === 'IDAT') idat.push(d); o += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat)); const ch = ct === 6 ? 4 : 3; const st = W * ch;
  const out = Buffer.alloc(W * H * ch); let pos = 0;
  for (let y = 0; y < H; y++) {
    const f = raw[pos++]; const line = raw.slice(pos, pos + st); pos += st;
    for (let x = 0; x < st; x++) {
      const a = x >= ch ? out[y * W * ch + x - ch] : 0, bb = y > 0 ? out[(y - 1) * W * ch + x] : 0;
      const c = (x >= ch && y > 0) ? out[(y - 1) * W * ch + x - ch] : 0; let v = line[x];
      if (f === 1) v += a; else if (f === 2) v += bb; else if (f === 3) v += (a + bb) >> 1;
      else if (f === 4) { const pp = a + bb - c, pa = Math.abs(pp - a), pb = Math.abs(pp - bb), pc = Math.abs(pp - c); v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? bb : c); }
      out[y * W * ch + x] = v & 255;
    }
  }
  return { w: W, h: H, ch, data: out };
}
const img = readPNG(process.argv[2]);
const { w, h, ch, data } = img;
const cls = [];
const cnt = {};
const bbox = {};
function upd(k, x, y) {
  if (!bbox[k]) bbox[k] = [x, y, x, y];
  const b = bbox[k];
  b[0] = Math.min(b[0], x); b[1] = Math.min(b[1], y); b[2] = Math.max(b[2], x); b[3] = Math.max(b[3], y);
}
for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
  const i = (y * w + x) * ch;
  const r = data[i], g = data[i + 1], b = data[i + 2];
  // 背景草绿：g 明显最大
  let k = 'bg';
  const mx = Math.max(r, g, b), mn = Math.min(r, g, b);
  const sat = mx === 0 ? 0 : (mx - mn) / mx;
  if (g > r + 18 && g > b + 18) k = 'bg';
  else if (mx < 90) k = 'dark';
  else if (sat < 0.10 && mx > 200) k = 'hair';            // 银白
  else if (r > 200 && g > 150 && b > 130 && r - b > 25) k = 'skin';
  else if (b > r + 12 && b > 110 && b < 235) k = 'dress';
  else if (sat < 0.14 && mx > 190) k = 'white';
  else k = 'other';
  cnt[k] = (cnt[k] || 0) + 1;
  upd(k, x, y);
  if (k !== 'bg' && k !== 'other') upd('all', x, y);
}
const bw = (b) => b ? (b[2] - b[0] + 1) : 0;
const bh = (b) => b ? (b[3] - b[1] + 1) : 0;
console.log('image', w, h);
for (const k of Object.keys(bbox)) {
  const b = bbox[k];
  console.log(k.padEnd(7), 'px', String(cnt[k] || 0).padStart(6),
    'bbox', b.join(','), ' w', bw(b), 'h', bh(b));
}
const all = bbox.all;
console.log('\n-- ratios (relative to character) --');
for (const k of ['hair', 'skin', 'dress', 'white', 'dark']) {
  const b = bbox[k]; if (!b) continue;
  console.log(k.padEnd(6),
    'w/char', (bw(b) / bw(all)).toFixed(2),
    'h/char', (bh(b) / bh(all)).toFixed(2),
    'top', ((b[1] - all[1]) / bh(all)).toFixed(2),
    'bottom', ((b[3] - all[1]) / bh(all)).toFixed(2));
}

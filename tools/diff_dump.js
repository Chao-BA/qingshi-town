// 打印两张 PNG 前 N 个差异像素的坐标与颜色
// 用法：node tools/diff_dump.js a.png b.png [N]
const fs = require('fs');
const zlib = require('zlib');

function readPNG(p) {
  const b = fs.readFileSync(p);
  let o = 8, W = 0, H = 0, ct = 0;
  const idat = [];
  while (o < b.length) {
    const len = b.readUInt32BE(o);
    const t = b.toString('ascii', o + 4, o + 8);
    const d = b.slice(o + 8, o + 8 + len);
    if (t === 'IHDR') { W = d.readUInt32BE(0); H = d.readUInt32BE(4); ct = d[9]; }
    if (t === 'IDAT') idat.push(d);
    o += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const ch = ct === 6 ? 4 : 3;
  const st = W * ch;
  const out = Buffer.alloc(W * H * ch);
  let pos = 0;
  for (let y = 0; y < H; y++) {
    const f = raw[pos++];
    const line = raw.slice(pos, pos + st);
    pos += st;
    for (let x = 0; x < st; x++) {
      const a = x >= ch ? out[y * W * ch + x - ch] : 0;
      const bb = y > 0 ? out[(y - 1) * W * ch + x] : 0;
      const c = (x >= ch && y > 0) ? out[(y - 1) * W * ch + x - ch] : 0;
      let v = line[x];
      if (f === 1) v += a;
      else if (f === 2) v += bb;
      else if (f === 3) v += (a + bb) >> 1;
      else if (f === 4) {
        const pp = a + bb - c;
        const pa = Math.abs(pp - a), pb = Math.abs(pp - bb), pc = Math.abs(pp - c);
        v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? bb : c);
      }
      out[y * W * ch + x] = v & 255;
    }
  }
  return { w: W, h: H, ch, data: out };
}

const A = readPNG(process.argv[2]);
const B = readPNG(process.argv[3]);
const N = Number(process.argv[4] || 12);
let n = 0;
const rows = [];
for (let y = 0; y < A.h && n < N; y++) {
  for (let x = 0; x < A.w && n < N; x++) {
    const i = (y * A.w + x) * A.ch, j = (y * B.w + x) * B.ch;
    let d = 0;
    for (let k = 0; k < 3; k++) d = Math.max(d, Math.abs(A.data[i + k] - B.data[j + k]));
    if (d > 0) {
      rows.push(`${x},${y}  a=${A.data[i]},${A.data[i + 1]},${A.data[i + 2]}  b=${B.data[j]},${B.data[j + 1]},${B.data[j + 2]}  d=${d}`);
      n++;
    }
  }
}
console.log(rows.join('\n'));

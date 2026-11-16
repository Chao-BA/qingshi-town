// 逐像素比对两张 PNG：报告尺寸、差异像素数、最大通道差与差异包围盒
// 用法：node tools/diff_png.js a.png b.png [--tol=0]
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
    const line = raw.slice(pos, pos + stride);
    pos += stride;
    for (let x = 0; x < stride; x++) {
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
const tol = Number((process.argv.find(a => a.startsWith('--tol=')) || '--tol=0').split('=')[1]);

if (A.w !== B.w || A.h !== B.h) {
  console.log(`SIZE MISMATCH ${A.w}x${A.h} vs ${B.w}x${B.h}`);
  process.exit(1);
}

let diff = 0, maxd = 0;
let minx = A.w, maxx = -1, miny = A.h, maxy = -1;
for (let y = 0; y < A.h; y++) {
  for (let x = 0; x < A.w; x++) {
    const ia = (y * A.w + x) * A.ch, ib = (y * B.w + x) * B.ch;
    let d = 0;
    for (let k = 0; k < Math.min(A.ch, B.ch); k++) d = Math.max(d, Math.abs(A.data[ia + k] - B.data[ib + k]));
    if (d > tol) {
      diff++;
      if (d > maxd) maxd = d;
      if (x < minx) minx = x; if (x > maxx) maxx = x;
      if (y < miny) miny = y; if (y > maxy) maxy = y;
    }
  }
}

const total = A.w * A.h;
console.log(`size ${A.w}x${A.h}  diff=${diff}/${total} (${(diff / total * 100).toFixed(3)}%)  maxdelta=${maxd}`);
if (diff > 0) console.log(`bbox x ${minx}..${maxx}  y ${miny}..${maxy}`);
console.log(diff === 0 ? 'IDENTICAL' : 'DIFFERENT');

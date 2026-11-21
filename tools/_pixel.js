// 取若干像素颜色，便于比对"同一位置在两张图里到底是什么颜色"
// 用法: node tools/_pixel.js in.png x,y [x,y ...]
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
  const ch = ct === 6 ? 4 : 3, st = W * ch;
  const out = Buffer.alloc(W * H * ch);
  let pos = 0;
  for (let y = 0; y < H; y++) {
    const f = raw[pos++];
    const line = raw.slice(pos, pos + st); pos += st;
    for (let x = 0; x < st; x++) {
      const a = x >= ch ? out[y * W * ch + x - ch] : 0;
      const bb = y > 0 ? out[(y - 1) * W * ch + x] : 0;
      const c = (x >= ch && y > 0) ? out[(y - 1) * W * ch + x - ch] : 0;
      let v = line[x];
      if (f === 1) v += a; else if (f === 2) v += bb; else if (f === 3) v += (a + bb) >> 1;
      else if (f === 4) {
        const pp = a + bb - c, pa = Math.abs(pp - a), pb = Math.abs(pp - bb), pc = Math.abs(pp - c);
        v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? bb : c);
      }
      out[y * W * ch + x] = v & 0xff;
    }
  }
  return { W, H, ch, out };
}

const [file, ...pts] = process.argv.slice(2);
const img = readPNG(file);
console.log(`${file}  ${img.W}x${img.H}`);
for (const pt of pts) {
  const [x, y] = pt.split(',').map(Number);
  const i = (y * img.W + x) * img.ch;
  console.log(`  (${x},${y}) = rgb(${img.out[i]},${img.out[i + 1]},${img.out[i + 2]})${img.ch === 4 ? ' a=' + img.out[i + 3] : ''}`);
}

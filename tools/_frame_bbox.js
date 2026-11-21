// 统计动作表某一帧的非透明像素包围盒（判断角色真实身高/宽度）
// 用法: node tools/_frame_bbox.js assets/player_wuxia05.png [frame=0] [fw=64] [fh=64]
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

const [file, frameArg, fwArg, fhArg] = process.argv.slice(2);
const img = readPNG(file);
const fw = Number(fwArg || 64), fh = Number(fhArg || 64);
const cols = Math.floor(img.W / fw);
const fr = Number(frameArg || 0);
const fx = (fr % cols) * fw, fy = Math.floor(fr / cols) * fh;
let x0 = 1e9, y0 = 1e9, x1 = -1, y1 = -1, n = 0;
for (let y = 0; y < fh; y++) {
  for (let x = 0; x < fw; x++) {
    const i = ((fy + y) * img.W + fx + x) * img.ch;
    if (img.ch === 4 && img.out[i + 3] > 40) {
      n++;
      if (x < x0) x0 = x; if (x > x1) x1 = x;
      if (y < y0) y0 = y; if (y > y1) y1 = y;
    }
  }
}
console.log(`${file} ${img.W}x${img.H} cols=${cols} frame=${fr}`);
console.log(`  不透明像素 ${n}  bbox x ${x0}..${x1} y ${y0}..${y1}  宽 ${x1 - x0 + 1} 高 ${y1 - y0 + 1}`);

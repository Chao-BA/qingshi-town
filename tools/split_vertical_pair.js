// 竖排两件图标切图：找上下两段各自的 bbox → 最近邻缩到 ≤30px → 居中写进 32×32。
// 用于用户手抠的"粗布上衣 + 粗布裤子"这种上下排列图（alpha 纯 0/255，无需抠白）。
// 用法: node tools/split_vertical_pair.js <src.png> <outDir> <idTop,idBottom>
const fs = require('fs');
const { readPNG, writePNG } = require('./_pnglib');

const src = process.argv[2];
const outDir = process.argv[3];
const ids = process.argv[4].split(',');
if (!src || !outDir || ids.length !== 2) {
  console.error('usage: node split_vertical_pair.js <src.png> <outDir> <idTop,idBottom>');
  process.exit(1);
}
fs.mkdirSync(outDir, { recursive: true });
const im = readPNG(src);
const W = im.w, H = im.h;

function nonEmpty(y) {
  for (let x = 0; x < W; x++) if (im.data[(y * W + x) * 4 + 3] > 0) return true;
  return false;
}
// 找所有"有内容"的连续段
const segs = [];
let start = null;
for (let y = 0; y < H; y++) {
  if (nonEmpty(y)) { if (start === null) start = y; }
  else if (start !== null) { segs.push([start, y - 1]); start = null; }
}
if (start !== null) segs.push([start, H - 1]);
if (segs.length !== 2) {
  console.error('期望上下 2 段内容，实际 ' + segs.length + ' 段: ' + JSON.stringify(segs));
  process.exit(1);
}

const CANVAS = 32, TARGET = 30, PAD = 1;
segs.forEach((seg, k) => {
  const [y0, y1] = seg;
  let minx = 1e9, miny = 1e9, maxx = -1, maxy = -1;
  for (let y = y0; y <= y1; y++) for (let x = 0; x < W; x++) {
    if (im.data[(y * W + x) * 4 + 3] > 0) {
      minx = Math.min(minx, x); maxx = Math.max(maxx, x);
      miny = Math.min(miny, y); maxy = Math.max(maxy, y);
    }
  }
  const bw = maxx - minx + 1, bh = maxy - miny + 1;
  // 最近邻缩到 TARGET 内（不插值、不产生抗锯齿灰边）
  const scale = Math.min(TARGET / bw, TARGET / bh);
  const dw = Math.max(1, Math.floor(bw * scale)), dh = Math.max(1, Math.floor(bh * scale));
  const ox = PAD + Math.floor((TARGET - dw) / 2), oy = PAD + Math.floor((TARGET - dh) / 2);
  const out = Buffer.alloc(CANVAS * CANVAS * 4, 0);
  for (let y = 0; y < dh; y++) for (let x = 0; x < dw; x++) {
    const sx = minx + Math.floor((x + 0.5) * bw / dw);
    const sy = miny + Math.floor((y + 0.5) * bh / dh);
    const si = (sy * W + sx) * 4;
    if (im.data[si + 3] === 0) continue;
    const di = ((oy + y) * CANVAS + (ox + x)) * 4;
    out[di] = im.data[si]; out[di + 1] = im.data[si + 1];
    out[di + 2] = im.data[si + 2]; out[di + 3] = im.data[si + 3];
  }
  const path = outDir.replace(/\/$/, '') + '/' + ids[k] + '.png';
  writePNG(path, CANVAS, CANVAS, out);
  console.log(ids[k], 'seg', JSON.stringify(seg), 'bbox', bw + 'x' + bh, '->', dw + 'x' + dh, '=>', path);
});

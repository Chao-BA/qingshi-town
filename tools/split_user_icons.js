// 切用户手工像素化+抠图的 4x4 图集（已带 alpha 透明，无需再抠白边）。
// 用法: node tools/split_user_icons.js <sheet.png> <out_dir> <id0,...,id15>
// 每格找非透明 bbox -> 按像素块整数倍居中放大/缩到 30px -> 写入 32x32 画布。
const { readPNG, writePNG } = require('./_pnglib');
const fs = require('fs');
const path = require('path');

const [src, outDir, idList] = process.argv.slice(2);
if (!src || !outDir || !idList) {
  console.log('usage: node tools/split_user_icons.js <sheet.png> <out_dir> <id0,...,id15>');
  process.exit(1);
}
const ids = idList.split(',');
if (ids.length !== 16) { console.log('need 16 ids'); process.exit(1); }

const im = readPNG(src);
const W = im.w, H = im.h, N = 4;
const cw = W / N, ch = H / N;
const TARGET = 30, CANVAS = 32, PAD = 1;

fs.mkdirSync(outDir, { recursive: true });

for (let row = 0; row < N; row++) {
  for (let col = 0; col < N; col++) {
    const id = ids[row * N + col];
    const x0 = Math.floor(col * cw), x1 = Math.floor((col + 1) * cw);
    const y0 = Math.floor(row * ch), y1 = Math.floor((row + 1) * ch);
    // 非透明 bbox
    let minx = 1e9, maxx = -1, miny = 1e9, maxy = -1;
    for (let y = y0; y < y1; y++) for (let x = x0; x < x1; x++) {
      if (im.data[((y * W + x) * 4) + 3] === 0) continue;
      if (x < minx) minx = x; if (x > maxx) maxx = x;
      if (y < miny) miny = y; if (y > maxy) maxy = y;
    }
    if (maxx < 0) { console.log(id, 'EMPTY CELL'); continue; }
    const bw = maxx - minx + 1, bh = maxy - miny + 1;
    // 目标最长边 TARGET。原图已是像素画，能整数放大就整数放大（保像素块均匀）；
    // bbox 本来就超过 TARGET 时只能缩小，用最近邻取源像素（不插值，不产生灰边）。
    const fit = Math.min(TARGET / bw, TARGET / bh);
    const scale = fit >= 1 ? Math.max(1, Math.floor(fit)) : fit;
    const dw = Math.max(1, Math.round(bw * scale)), dh = Math.max(1, Math.round(bh * scale));
    const ox = PAD + Math.floor((TARGET - dw) / 2), oy = PAD + Math.floor((TARGET - dh) / 2);
    const out = Buffer.alloc(CANVAS * CANVAS * 4, 0);
    for (let y = 0; y < dh; y++) for (let x = 0; x < dw; x++) {
      const sx = minx + Math.min(bw - 1, Math.floor((x + 0.5) * bw / dw));
      const sy = miny + Math.min(bh - 1, Math.floor((y + 0.5) * bh / dh));
      const si = (sy * W + sx) * 4;
      const a = im.data[si + 3];
      if (a === 0) continue;
      const di = ((oy + y) * CANVAS + (ox + x)) * 4;
      out[di] = im.data[si]; out[di + 1] = im.data[si + 1]; out[di + 2] = im.data[si + 2]; out[di + 3] = a;
    }
    const dest = path.join(outDir, id + '.png');
    writePNG(dest, CANVAS, CANVAS, out);
    console.log(id.padEnd(16), 'bbox', `${bw}x${bh}`.padEnd(8), `x${scale}`.padEnd(4), '->', `${dw}x${dh}`);
  }
}

// 把 AI 生成的 4x4 道具图集切成独立 32x32 透明 PNG。
// 用法: node tools/split_icons.js <sheet.png> <out_dir> <id0,id1,...,id15>
//
// 抠图原理（实测标定，见 tools/sample_pixels.js）：
//   AI 白底 JPG 的残留白边是"中性浅灰"（spread=max-min ≤ 18，且亮度 ≥ 190）；
//   物体本身的米白/暖白 spread 都在 20 以上（包子 25-45、碗 20-35、花蕊 25-55）。
//   所以按 spread ≤ 18 一律删白边，既能清掉孤立噪点，又保住物体暖白，不依赖连通性。
const { readPNG, writePNG } = require('./_pnglib');
const fs = require('fs');
const path = require('path');

const [src, outDir, idList] = process.argv.slice(2);
if (!src || !outDir || !idList) {
  console.log('usage: node tools/split_icons.js <sheet.png> <out_dir> <id0,...,id15>');
  process.exit(1);
}
const ids = idList.split(',');
if (ids.length !== 16) { console.log('need 16 ids'); process.exit(1); }

const im = readPNG(src);
const W = im.w, H = im.h, N = 4;
const cw = W / N, ch = H / N;

// 白边判定：亮 + 接近中性。spread 阈值 18 是实测分界（噪点 ≤15，物体 ≥20）。
function isWhiteFringe(r, g, b) {
  const mx = Math.max(r, g, b), mn = Math.min(r, g, b);
  return mn >= 188 && (mx - mn) <= 18;
}

const SIZE = 30, PAD = 1, CANVAS = 32;
fs.mkdirSync(outDir, { recursive: true });

for (let row = 0; row < N; row++) {
  for (let col = 0; col < N; col++) {
    const idx = row * N + col;
    const id = ids[idx];
    const x0 = Math.floor(col * cw), x1 = Math.floor((col + 1) * cw);
    const y0 = Math.floor(row * ch), y1 = Math.floor((row + 1) * ch);
    const gw = x1 - x0, gh = y1 - y0;

    // 每像素是否保留（非白边）
    const keep = new Uint8Array(gw * gh);
    for (let gy = 0; gy < gh; gy++) for (let gx = 0; gx < gw; gx++) {
      const si = ((y0 + gy) * W + x0 + gx) * 4;
      keep[gy * gw + gx] = isWhiteFringe(im.data[si], im.data[si + 1], im.data[si + 2]) ? 0 : 1;
    }

    let minx = 1e9, maxx = -1, miny = 1e9, maxy = -1;
    for (let gy = 0; gy < gh; gy++) for (let gx = 0; gx < gw; gx++) {
      if (!keep[gy * gw + gx]) continue;
      if (gx < minx) minx = gx; if (gx > maxx) maxx = gx;
      if (gy < miny) miny = gy; if (gy > maxy) maxy = gy;
    }
    if (maxx < 0) { console.log(id, 'EMPTY CELL'); continue; }
    const bw = maxx - minx + 1, bh = maxy - miny + 1;
    const scale = Math.min(SIZE / bw, SIZE / bh);
    const dw = Math.max(1, Math.round(bw * scale)), dh = Math.max(1, Math.round(bh * scale));
    const ox = PAD + Math.floor((SIZE - dw) / 2), oy = PAD + Math.floor((SIZE - dh) / 2);
    const out = Buffer.alloc(CANVAS * CANVAS * 4, 0);
    let dropped = 0, painted = 0;
    // 最近邻采样：源块中心；若该点被判为白边则跳过（透明）
    for (let y = 0; y < dh; y++) for (let x = 0; x < dw; x++) {
      const gx = minx + Math.min(bw - 1, Math.floor((x + 0.5) * bw / dw));
      const gy = miny + Math.min(bh - 1, Math.floor((y + 0.5) * bh / dh));
      if (!keep[gy * gw + gx]) { dropped++; continue; }
      const si = ((y0 + gy) * W + x0 + gx) * 4;
      const di = ((oy + y) * CANVAS + (ox + x)) * 4;
      out[di] = im.data[si]; out[di + 1] = im.data[si + 1]; out[di + 2] = im.data[si + 2]; out[di + 3] = 255;
      painted++;
    }
    const dest = path.join(outDir, id + '.png');
    writePNG(dest, CANVAS, CANVAS, out);
    console.log(id.padEnd(16), 'bbox', `${bw}x${bh}`.padEnd(9), '->', `${dw}x${dh}`.padEnd(7), 'paint', String(painted).padEnd(4), 'drop', dropped);
  }
}

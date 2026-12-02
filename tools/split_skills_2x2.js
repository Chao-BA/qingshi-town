// 切 2x2 武学技能图标图集（已带 alpha）-> 32x32 图标。
// 用法: node tools/split_skills_2x2.js <sheet.png> <out_dir> <id0,id1,id2,id3> [maxFit]
// 与 split_user_icons.js 的区别：
//   · 2x2 而不是 4x4；
//   · 源图是 1px 细节（不是 2px 像素块），缩小走「box 面积平均 -> 按本色板最近色量化 -> alpha 二值」，
//     而不是最近邻（最近邻会把 1px 线条切碎、左右不对称）。
//   · 输出尺寸按 maxFit（默认 28）等比缩，留出圆形槽的安全边（圆半径 15）。
const { readPNG, writePNG } = require('./_pnglib');
const fs = require('fs');
const path = require('path');

const [src, outDir, idList, maxFitArg] = process.argv.slice(2);
if (!src || !outDir || !idList) {
  console.log('usage: node tools/split_skills_2x2.js <sheet.png> <out_dir> <id0,id1,id2,id3> [maxFit]');
  process.exit(1);
}
const ids = idList.split(',');
if (ids.length !== 4) { console.log('need 4 ids (row-major)'); process.exit(1); }
const MAXFIT = parseInt(maxFitArg || '28', 10);
const CANVAS = 32;

const im = readPNG(src);
const W = im.w, H = im.h, N = 2;
const cw = W / N, ch = H / N;
const at = (x, y) => {
  const i = (y * W + x) * 4;
  return [im.data[i], im.data[i + 1], im.data[i + 2], im.data[i + 3]];
};

fs.mkdirSync(outDir, { recursive: true });

for (let row = 0; row < N; row++) {
  for (let col = 0; col < N; col++) {
    const id = ids[row * N + col];
    const x0 = Math.floor(col * cw), x1 = Math.floor((col + 1) * cw);
    const y0 = Math.floor(row * ch), y1 = Math.floor((row + 1) * ch);

    // 1) 非透明 bbox
    let minx = 1e9, maxx = -1, miny = 1e9, maxy = -1;
    for (let y = y0; y < y1; y++) for (let x = x0; x < x1; x++) {
      if (at(x, y)[3] === 0) continue;
      if (x < minx) minx = x; if (x > maxx) maxx = x;
      if (y < miny) miny = y; if (y > maxy) maxy = y;
    }
    if (maxx < 0) { console.log(id, 'EMPTY CELL'); continue; }
    const bw = maxx - minx + 1, bh = maxy - miny + 1;

    // 2) 目标尺寸（等比，最长边 = MAXFIT）
    const s = Math.min(MAXFIT / bw, MAXFIT / bh);
    const tw = Math.max(1, Math.round(bw * s)), th = Math.max(1, Math.round(bh * s));

    // 3) box 面积平均（源像素按覆盖比例加权）
    const buf = new Float64Array(tw * th * 4);
    for (let ty = 0; ty < th; ty++) {
      const sy0 = miny + (ty * bh) / th, sy1 = miny + ((ty + 1) * bh) / th;
      for (let tx = 0; tx < tw; tx++) {
        const sx0 = minx + (tx * bw) / tw, sx1 = minx + ((tx + 1) * bw) / tw;
        let r = 0, g = 0, b = 0, a = 0, wsum = 0;
        for (let y = Math.floor(sy0); y < Math.ceil(sy1); y++) {
          const wy = Math.min(y + 1, sy1) - Math.max(y, sy0);
          if (wy <= 0) continue;
          for (let x = Math.floor(sx0); x < Math.ceil(sx1); x++) {
            const wx = Math.min(x + 1, sx1) - Math.max(x, sx0);
            if (wx <= 0) continue;
            const w = wx * wy;
            const p = at(x, y);
            r += p[0] * w; g += p[1] * w; b += p[2] * w; a += p[3] * w; wsum += w;
          }
        }
        const o = (ty * tw + tx) * 4;
        buf[o] = r / wsum; buf[o + 1] = g / wsum; buf[o + 2] = b / wsum; buf[o + 3] = a / wsum;
      }
    }

    // 4) 收集本源色彩板（不透明像素），用于量化
    const pal = [];
    for (let y = miny; y <= maxy; y++) for (let x = minx; x <= maxx; x++) {
      const p = at(x, y);
      if (p[3] !== 255) continue;
      pal.push(p);
    }

    // 5) 量化到最近的本源色 + alpha 二值（>=140 保留）
    const data = Buffer.alloc(CANVAS * CANVAS * 4, 0);
    const ox = Math.floor((CANVAS - tw) / 2), oy = Math.floor((CANVAS - th) / 2);
    for (let ty = 0; ty < th; ty++) for (let tx = 0; tx < tw; tx++) {
      const o = (ty * tw + tx) * 4;
      if (buf[o + 3] < 140) continue;
      let best = null, bd = 1e18;
      for (const p of pal) {
        const d = (p[0] - buf[o]) ** 2 + (p[1] - buf[o + 1]) ** 2 + (p[2] - buf[o + 2]) ** 2;
        if (d < bd) { bd = d; best = p; }
      }
      const di = ((oy + ty) * CANVAS + (ox + tx)) * 4;
      data[di] = best[0]; data[di + 1] = best[1]; data[di + 2] = best[2]; data[di + 3] = 255;
    }

    writePNG(path.join(outDir, id + '.png'), CANVAS, CANVAS, data);
    console.log(id, `src ${bw}x${bh} -> ${tw}x${th}, canvas ${CANVAS}, at (${ox},${oy})`);
  }
}

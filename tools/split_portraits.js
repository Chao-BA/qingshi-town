// 把横排 N 等分的透明人物图切成独立头像，最近邻缩到对话框尺寸。
// 用法: node tools/split_portraits.js <src.png> <outdir> <id1,id2,id3> [targetH]
const fs = require('fs');
const { readPNG, writePNG } = require('./_pnglib');

const src = process.argv[2];
const outDir = process.argv[3];
const ids = process.argv[4].split(',');
const TARGET_H = parseInt(process.argv[5] || '88', 10);   // 对话框头像高度
const CANVAS_W = 72, CANVAS_H = TARGET_H;                  // 输出画布

const im = readPNG(src);
const N = ids.length;
const seg = Math.floor(im.w / N);

// ★ 清白边：抠图工具（如光影魔术手）会在描边外侧留一圈"白色但不透明"的像素。
// alpha 是干净的 0/255，所以看 alpha 没用；要按颜色找：接近纯白(mn>210,spread<30)
// 且与背景连通的像素 = 残留白边，抹成透明。被主体描边围住的浅色（衣领/白发）不连通，保留。
function cleanWhiteFringe(x0, x1) {
  const W = im.w, H = im.h, w = x1 - x0;
  const isLight = gi => {
    if (im.data[gi * 4 + 3] !== 255) return false;
    const r = im.data[gi * 4], g = im.data[gi * 4 + 1], b = im.data[gi * 4 + 2];
    const mn = Math.min(r, g, b), mx = Math.max(r, g, b);
    return mn > 210 && (mx - mn) < 30;
  };
  const seen = new Uint8Array(w * H), queue = [];
  for (let y = 0; y < H; y++) for (const xx of [0, w - 1]) {
    const gi = y * W + x0 + xx, li = y * w + xx;
    if (im.data[gi * 4 + 3] === 0 && !seen[li]) { seen[li] = 1; queue.push([xx, y]); }
  }
  for (let x = 0; x < w; x++) for (const yy of [0, H - 1]) {
    const gi = yy * W + x0 + x, li = yy * w + x;
    if (im.data[gi * 4 + 3] === 0 && !seen[li]) { seen[li] = 1; queue.push([x, yy]); }
  }
  let removed = 0;
  while (queue.length) {
    const [x, y] = queue.pop();
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || nx >= w || ny < 0 || ny >= H) continue;
      const li = ny * w + nx;
      if (seen[li]) continue;
      const gi = ny * W + x0 + nx;
      if (im.data[gi * 4 + 3] === 0) { seen[li] = 1; queue.push([nx, ny]); }
      else if (isLight(gi)) {
        seen[li] = 1; queue.push([nx, ny]);
        im.data[gi * 4 + 3] = 0; removed++;   // 抹掉白边
      }
    }
  }
  return removed;
}

for (let k = 0; k < N; k++) cleanWhiteFringe(k * seg, (k + 1) * seg);

function bbox(x0, x1) {
  let a = 1e9, b = 1e9, c = -1, d = -1;
  for (let y = 0; y < im.h; y++) for (let x = x0; x < x1; x++) {
    if (im.data[(y * im.w + x) * 4 + 3] > 8) {
      a = Math.min(a, x); b = Math.min(b, y); c = Math.max(c, x); d = Math.max(d, y);
    }
  }
  return [a, b, c, d, c - a + 1, d - b + 1];
}

fs.mkdirSync(outDir, { recursive: true });
for (let k = 0; k < N; k++) {
  const [bx, by, , , bw, bh] = bbox(k * seg, (k + 1) * seg);
  if (bw <= 0 || bh <= 0) { console.log('SKIP', ids[k], 'empty'); continue; }
  const scale = Math.min((CANVAS_W - 4) / bw, (CANVAS_H - 4) / bh);
  const dw = Math.max(1, Math.round(bw * scale));
  const dh = Math.max(1, Math.round(bh * scale));
  const ox = Math.floor((CANVAS_W - dw) / 2);
  const oy = Math.floor((CANVAS_H - dh) / 2);
  const out = Buffer.alloc(CANVAS_W * CANVAS_H * 4, 0);
  for (let y = 0; y < dh; y++) for (let x = 0; x < dw; x++) {
    const sx = bx + Math.floor(x * bw / dw);
    const sy = by + Math.floor(y * bh / dh);
    const si = (sy * im.w + sx) * 4;
    const a = im.data[si + 3];
    if (a === 0) continue;
    const di = ((oy + y) * CANVAS_W + (ox + x)) * 4;
    out[di] = im.data[si]; out[di + 1] = im.data[si + 1];
    out[di + 2] = im.data[si + 2]; out[di + 3] = a;
  }
  const path = outDir + '/' + ids[k] + '.png';
  writePNG(path, CANVAS_W, CANVAS_H, out);
  console.log('OK', ids[k], bw + 'x' + bh, '->', dw + 'x' + dh, 'in', CANVAS_W + 'x' + CANVAS_H, '->', path);
}

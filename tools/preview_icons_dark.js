// 深色背景预览（模拟游戏里深格子），白边会一目了然。
const { readPNG, writePNG } = require('./_pnglib');
const B = 'C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const list = process.argv[2].split(',');
const DIR = process.argv[3] || 'assets/icons/';   // 可选：备用图标传 assets/icons_spare/
const TAG = process.argv[4] || 'icons_preview_dark';
const Z = 4, ICON = 32, CELL = ICON * Z, N = 4;
const W = N * CELL, H = Math.ceil(list.length / N) * CELL;
const out = Buffer.alloc(W * H * 4, 0);
// 深灰蓝底 #2a2f38，模拟行囊格子
for (let i = 0; i < W * H; i++) { out[i*4]=42; out[i*4+1]=47; out[i*4+2]=56; out[i*4+3]=255; }
list.forEach((id, k) => {
  const im = readPNG(B + DIR + id + '.png');
  const cx = (k % N) * CELL, cy = Math.floor(k / N) * CELL;
  for (let y = 0; y < ICON; y++) for (let x = 0; x < ICON; x++) {
    const si = (y * ICON + x) * 4;
    if (im.data[si + 3] === 0) continue;
    for (let sy = 0; sy < Z; sy++) for (let sx = 0; sx < Z; sx++) {
      const di = ((cy + y * Z + sy) * W + cx + x * Z + sx) * 4;
      out[di] = im.data[si]; out[di + 1] = im.data[si + 1]; out[di + 2] = im.data[si + 2]; out[di + 3] = 255;
    }
  }
});
writePNG(B + 'render/' + TAG + '.png', W, H, out);
console.log('wrote render/' + TAG + '.png', W + 'x' + H);

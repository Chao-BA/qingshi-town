// 把 16 个 32x32 图标拼成 4x4 放大预览（每图标 4 倍 -> 512x512）
const { readPNG, writePNG } = require('./_pnglib');
const B = 'C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const ids = process.argv.slice(2);
if (!ids.length) { console.log('usage: node tools/preview_icons.js id1,id2,...'); process.exit(1); }
const list = ids[0].split(',');
const Z = 4, ICON = 32, CELL = ICON * Z, N = 4;
const W = N * CELL, H = Math.ceil(list.length / N) * CELL;
const out = Buffer.alloc(W * H * 4, 0);
list.forEach((id, k) => {
  const im = readPNG(B + 'assets/icons/' + id + '.png');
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
writePNG(B + 'render/icons_preview.png', W, H, out);
console.log('wrote render/icons_preview.png', W + 'x' + H);

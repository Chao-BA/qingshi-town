// 槽位占位图总览：把 assets/icons_slots 里的图按固定顺序排成 5 列网格、放大 8 倍，
// 一张图看完所有槽位标识，方便一次性验收形状是否互相撞脸。
// 用法：node tools/_slot_sheet.js [order...]   默认按 SLOT_IDS 顺序。
const path = require('path');
const fs = require('fs');
const { readPNG, writePNG } = require('./_pnglib');

const ORDER = [
  'head', 'necklace', 'inner', 'outer', 'waist',
  'pants', 'shoes', 'weapon', 'offhand', 'gloves',
  'bag', 'relic', 'acc1', 'acc2',
];
const names = process.argv.slice(2).length ? process.argv.slice(2) : ORDER;

const Z = 8, CELL = 32 * Z, GAP = 6, COLS = 5;
const rows = Math.ceil(names.length / COLS);
const W = COLS * CELL + (COLS + 1) * GAP;
const H = rows * CELL + (rows + 1) * GAP;
const out = Buffer.alloc(W * H * 4, 0);
// 深色底，方便看半透明像素图的边缘
for (let i = 0; i < W * H; i++) {
  out[i * 4] = 26; out[i * 4 + 1] = 22; out[i * 4 + 2] = 17; out[i * 4 + 3] = 255;
}

names.forEach((name, idx) => {
  const p = path.join(__dirname, '..', 'assets', 'icons_slots', name + '.png');
  if (!fs.existsSync(p)) { console.error('缺图:', name); return; }
  const im = readPNG(p);
  const cx = GAP + (idx % COLS) * (CELL + GAP);
  const cy = GAP + Math.floor(idx / COLS) * (CELL + GAP);
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
    const sx = Math.floor(x / Z), sy = Math.floor(y / Z);
    const si = (sy * im.w + sx) * 4;
    const a = im.data[si + 3] / 255;
    if (a === 0) continue;
    const di = ((cy + y) * W + cx + x) * 4;
    out[di] = Math.round(im.data[si] * a + out[di] * (1 - a));
    out[di + 1] = Math.round(im.data[si + 1] * a + out[di + 1] * (1 - a));
    out[di + 2] = Math.round(im.data[si + 2] * a + out[di + 2] * (1 - a));
    out[di + 3] = 255;
  }
});

writePNG(path.join(__dirname, '..', 'render', '_slot_sheet.png'), W, H, out);
console.log('写入 render/_slot_sheet.png', W + 'x' + H, names.join(' / '));

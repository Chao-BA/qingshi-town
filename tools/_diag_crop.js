// 裁切放大：看台基与格子线的细节
const { readPNG, writePNG } = require('./_pnglib.js');
const src = process.argv[2], out = process.argv[3];
const x0 = +process.argv[4], y0 = +process.argv[5], w = +process.argv[6], h = +process.argv[7], SC = +(process.argv[8] || 4);
const markers = JSON.parse(process.argv[9] || '[]'); // [x,y,r,g,b]
const s = readPNG(src);
const W = w * SC, H = h * SC;
const buf = Buffer.alloc(W * H * 4, 0);
function set(x, y, r, g, b, a) {
  const X = Math.round(x), Y = Math.round(y);
  if (X < 0 || Y < 0 || X >= W || Y >= H) return;
  const j = (Y * W + X) * 4, al = (a === undefined ? 255 : a) / 255;
  buf[j] = Math.round(r * al + buf[j] * (1 - al));
  buf[j + 1] = Math.round(g * al + buf[j + 1] * (1 - al));
  buf[j + 2] = Math.round(b * al + buf[j + 2] * (1 - al));
  buf[j + 3] = 255;
}
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
  const c = ((x >> 4) + (y >> 4)) % 2 ? 56 : 72;
  set(x, y, c, c, c + 6);
}
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
  const sx = Math.floor(x / SC) + x0, sy = Math.floor(y / SC) + y0;
  if (sx < 0 || sy < 0 || sx >= s.w || sy >= s.h) continue;
  const i = (sy * s.w + sx) * 4, a = s.data[i + 3];
  if (a < 8) continue;
  const al = a / 255, j = (y * W + x) * 4;
  buf[j] = Math.round(s.data[i] * al + buf[j] * (1 - al));
  buf[j + 1] = Math.round(s.data[i + 1] * al + buf[j + 1] * (1 - al));
  buf[j + 2] = Math.round(s.data[i + 2] * al + buf[j + 2] * (1 - al));
  buf[j + 3] = 255;
}
for (const m of markers) {
  const [mx, my, r, g, b] = m;
  for (let k = -3; k <= 3; k++) { set((mx - x0) * SC + k, (my - y0) * SC, r, g, b); set((mx - x0) * SC, (my - y0) * SC + k, r, g, b); }
}
writePNG(out, W, H, buf);
console.log('wrote', out, W + 'x' + H);

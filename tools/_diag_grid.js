// 诊断：把 6×3 的菱形占格画到房屋贴图上，看台基与格子的相对偏差
const { readPNG, writePNG } = require('./_pnglib.js');
const path = require('path');

const src = process.argv[2] || 'assets/tb_house_6x3.png';
const out = process.argv[3] || 'render/diag_grid.png';
const SX = parseFloat(process.argv[4] || '277.99'); // 南顶点 x
const SY = parseFloat(process.argv[5] || '371.83'); // 南顶点 y
const FW = parseInt(process.argv[6] || '6', 10);
const FH = parseInt(process.argv[7] || '3', 10);
const HW = 32, HH = 16;

const s = readPNG(src);
const SC = 2;
const W = s.w * SC, H = s.h * SC;
const buf = Buffer.alloc(W * H * 4, 0);

// 棋盘格背景（灰白），便于看清透明区
for (let y = 0; y < H; y++) {
  for (let x = 0; x < W; x++) {
    const c = ((x >> 4) + (y >> 4)) % 2 ? 58 : 74;
    const i = (y * W + x) * 4;
    buf[i] = c; buf[i + 1] = c; buf[i + 2] = c + 4; buf[i + 3] = 255;
  }
}
// 放大贴图
for (let y = 0; y < s.h; y++) {
  for (let x = 0; x < s.w; x++) {
    const i = (y * s.w + x) * 4;
    const a = s.data[i + 3];
    if (a < 8) continue;
    for (let dy = 0; dy < SC; dy++) {
      for (let dx = 0; dx < SC; dx++) {
        const j = ((y * SC + dy) * W + (x * SC + dx)) * 4;
        const al = a / 255;
        buf[j] = Math.round(s.data[i] * al + buf[j] * (1 - al));
        buf[j + 1] = Math.round(s.data[i + 1] * al + buf[j + 1] * (1 - al));
        buf[j + 2] = Math.round(s.data[i + 2] * al + buf[j + 2] * (1 - al));
        buf[j + 3] = 255;
      }
    }
  }
}

function px(x, y, r, g, b, a) {
  const X = Math.round(x * SC), Y = Math.round(y * SC);
  if (X < 0 || Y < 0 || X >= W || Y >= H) return;
  const j = (Y * W + X) * 4;
  const al = (a === undefined ? 255 : a) / 255;
  buf[j] = Math.round(r * al + buf[j] * (1 - al));
  buf[j + 1] = Math.round(g * al + buf[j + 1] * (1 - al));
  buf[j + 2] = Math.round(b * al + buf[j + 2] * (1 - al));
  buf[j + 3] = 255;
}
function line(x0, y0, x1, y1, col, a) {
  const n = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0)) * SC;
  for (let k = 0; k <= n; k++) {
    const t = k / n;
    px(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, col[0], col[1], col[2], a * 255);
  }
}

// 菱形四顶点
const S = [SX, SY];
const E = [SX + FH * HW, SY - FH * HH];
const Wv = [SX - FW * HW, SY - FW * HH];
const N = [SX + (FH - FW) * HW, SY - (FW + FH) * HH];
console.log('diamond N', N, 'E', E, 'S', S, 'W', Wv);

const YEL = [255, 220, 0];
line(N[0], N[1], E[0], E[1], YEL, 1);
line(E[0], E[1], S[0], S[1], YEL, 1);
line(S[0], S[1], Wv[0], Wv[1], YEL, 1);
line(Wv[0], Wv[1], N[0], N[1], YEL, 1);

// 内部格线（青）
const CY = [0, 255, 255];
for (let i = 1; i < FW; i++) {
  // 沿 -y 方向（西面走 +x）的线
  const ax = S[0] - i * HW, ay = S[1] - i * HH;
  const bx = N[0] + i * HW, by = N[1] + i * HH;
  line(ax, ay, bx, by, CY, 0.55);
}
for (let j = 1; j < FH; j++) {
  const ax = S[0] - j * HW + 0, ay = S[1] - j * HH;
  const bx = E[0] + j * HW, by = E[1] + j * HH;
  line(S[0] + j * HW, S[1] - j * HH, N[0] - j * HW, N[1] + j * HH, CY, 0.55);
}

writePNG(out, W, H, buf);
console.log('wrote', out, W + 'x' + H, 'scale', SC);

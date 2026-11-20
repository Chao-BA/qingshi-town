// 极简地面合成（全内联，不用函数封装）：tiles.png [+ house.png] -> out.png
const { readPNG, writePNG } = require('./_pnglib.js');

const TW = 64, TH = 32, N = 14;
const tilesPath = process.argv[2];
const outPath = process.argv[3];
const housePath = process.argv[4] || null;

const atlas = readPNG(tilesPath);
const house = housePath ? readPNG(housePath) : null;

const TOP = 620;                       // 地面顶部留白，给房子
const W = TW * N;
const H = TH * N + TOP;
const buf = Buffer.alloc(W * H * 4, 0);

// --- 地表 ---
for (let gy = 0; gy < N; gy++) {
  for (let gx = 0; gx < N; gx++) {
    let col, row;
    const road1 = (gy >= 7 && gy <= 8 && gx >= 3 && gx <= 12);
    const road2 = (gx >= 9 && gx <= 10 && gy >= 2 && gy <= 11);
    const slab = (gx >= 11 && gx <= 12 && gy >= 6 && gy <= 9);
    const hsh = ((gx * 73856093) ^ (gy * 19349663)) >>> 0;
    if (slab) { col = 2 + ((gx * 2 + gy) % 2); row = 2; }
    else if (road1 || road2) { col = (gx + gy) % 2; row = 1; }
    else if (hsh % 5 === 0) { col = 4 + ((gx + gy) % 2); row = 1; }
    else { col = (gx * 3 + gy * 5) % 6; row = 0; }

    const dx = (gx - gy) * 32 + 32 * (N - 1);
    const dy = (gx + gy) * 16 + TOP;
    for (let y = 0; y < TH; y++) {
      for (let x = 0; x < TW; x++) {
        const si = ((row * TH + y) * atlas.w + col * TW + x) * 4;
        if (atlas.data[si + 3] < 8) continue;
        const tx = dx + x, ty = dy + y;
        if (tx < 0 || ty < 0 || tx >= W || ty >= H) continue;
        const di = (ty * W + tx) * 4;
        buf[di] = atlas.data[si];
        buf[di + 1] = atlas.data[si + 1];
        buf[di + 2] = atlas.data[si + 2];
        buf[di + 3] = 255;
      }
    }
  }
}

// --- 房子 ---
if (house) {
  let bottom = -1;
  for (let y = house.h - 1; y >= 0 && bottom < 0; y--)
    for (let x = 0; x < house.w; x++)
      if (house.data[(y * house.w + x) * 4 + 3] > 8) { bottom = y; break; }
  let xL = 1e9, xR = -1;
  for (let x = 0; x < house.w; x++)
    if (house.data[(bottom * house.w + x) * 4 + 3] > 8) { xL = Math.min(xL, x); xR = Math.max(xR, x); }
  const tipX = Math.round((xL + xR) / 2);

  const agx = 10, agy = 8;
  const anchorX = (agx - agy) * 32 + 32 * (N - 1);
  const anchorY = (agx + agy) * 16 + 16 + TOP;
  const ox = anchorX - tipX;
  const oy = anchorY - bottom;
  console.log('[house]', { bottom, tipX, ox, oy, W, H });

  let n = 0;
  for (let y = 0; y < house.h; y++) {
    for (let x = 0; x < house.w; x++) {
      const si = (y * house.w + x) * 4;
      if (house.data[si + 3] < 8) continue;
      const tx = ox + x, ty = oy + y;
      if (tx < 0 || ty < 0 || tx >= W || ty >= H) continue;
      const di = (ty * W + tx) * 4;
      buf[di] = house.data[si];
      buf[di + 1] = house.data[si + 1];
      buf[di + 2] = house.data[si + 2];
      buf[di + 3] = 255;
      n++;
    }
  }
  console.log('[house] pixels', n);
}

// --- 裁剪 ---
let minX = W, minY = H, maxX = -1, maxY = -1;
for (let y = 0; y < H; y++)
  for (let x = 0; x < W; x++)
    if (buf[(y * W + x) * 4 + 3] > 0) {
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
    }
const CW = maxX - minX + 1, CH = maxY - minY + 1;
const out = Buffer.alloc(CW * CH * 4, 0);
for (let y = 0; y < CH; y++)
  buf.copy(out, y * CW * 4, ((y + minY) * W + minX) * 4, ((y + minY) * W + minX + CW) * 4);

writePNG(outPath, CW, CH, out);
console.log('wrote', outPath, CW + 'x' + CH, 'bbox', minX, minY, maxX, maxY);

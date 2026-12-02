// 第二轮：保边平滑 + 减色，解决"硬映射产生脏斑"的问题
const { readPNG, writePNG } = require('./_pnglib');

const SRC = 'assets/tb_house_6x4.png';
const PAL_SRC = 'assets/house_candidate_game.png';

function readPalette(file) {
  const im = readPNG(file);
  const set = new Map();
  for (let i = 0; i < im.w * im.h; i++) {
    if (im.data[i * 4 + 3] < 128) continue;
    const k = `${im.data[i * 4]},${im.data[i * 4 + 1]},${im.data[i * 4 + 2]}`;
    set.set(k, (set.get(k) || 0) + 1);
  }
  return [...set.keys()].map(s => s.split(',').map(Number));
}
const PALETTE = readPalette(PAL_SRC);

function dist2(a, b) {
  const dr = a[0] - b[0], dg = a[1] - b[1], db = a[2] - b[2];
  return 2 * dr * dr + 4 * dg * dg + 3 * db * db;
}
function nearest(c) {
  let best = 0, bd = Infinity;
  for (let i = 0; i < PALETTE.length; i++) {
    const d = dist2(c, PALETTE[i]);
    if (d < bd) { bd = d; best = i; }
  }
  return PALETTE[best];
}

// 双边滤波：空间半径 r，颜色相似阈值 sigmaR
function bilateral(im, r, sigmaR) {
  const W = im.w, H = im.h;
  const out = Buffer.from(im.data);
  const s2 = 2 * (r / 1.5) * (r / 1.5);
  const c2 = 2 * sigmaR * sigmaR;
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      const i = (y * W + x) * 4;
      if (im.data[i + 3] < 128) continue;
      let sr = 0, sg = 0, sb = 0, sw = 0;
      for (let dy = -r; dy <= r; dy++) {
        for (let dx = -r; dx <= r; dx++) {
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
          const j = (ny * W + nx) * 4;
          if (im.data[j + 3] < 128) continue;
          const dr = im.data[j] - im.data[i], dg = im.data[j + 1] - im.data[i + 1], db = im.data[j + 2] - im.data[i + 2];
          const cdist = dr * dr + dg * dg + db * db;
          const w = Math.exp(-(dx * dx + dy * dy) / s2) * Math.exp(-cdist / c2);
          sr += im.data[j] * w; sg += im.data[j + 1] * w; sb += im.data[j + 2] * w; sw += w;
        }
      }
      if (sw > 0) { out[i] = Math.round(sr / sw); out[i + 1] = Math.round(sg / sw); out[i + 2] = Math.round(sb / sw); }
    }
  }
  return { w: W, h: H, data: out };
}

function downsample(im, scale) {
  const W = Math.round(im.w * scale), H = Math.round(im.h * scale);
  const out = Buffer.alloc(W * H * 4);
  for (let y = 0; y < H; y++) {
    const sy0 = y / scale, sy1 = (y + 1) / scale;
    for (let x = 0; x < W; x++) {
      const sx0 = x / scale, sx1 = (x + 1) / scale;
      let r = 0, g = 0, b = 0, wsum = 0, asum = 0, cnt = 0;
      for (let sy = Math.floor(sy0); sy < Math.ceil(sy1); sy++) {
        for (let sx = Math.floor(sx0); sx < Math.ceil(sx1); sx++) {
          if (sx < 0 || sy < 0 || sx >= im.w || sy >= im.h) continue;
          const wy = Math.min(sy + 1, sy1) - Math.max(sy, sy0);
          const wx = Math.min(sx + 1, sx1) - Math.max(sx, sx0);
          const w = Math.max(0, wx) * Math.max(0, wy);
          const i = (sy * im.w + sx) * 4;
          const a = im.data[i + 3] / 255;
          asum += a * w; cnt += w;
          if (a > 0) { r += im.data[i] * w * a; g += im.data[i + 1] * w * a; b += im.data[i + 2] * w * a; wsum += w * a; }
        }
      }
      const d = (y * W + x) * 4;
      if (wsum > 0 && asum / Math.max(cnt, 1e-9) > 0.45) {
        out[d] = Math.round(r / wsum); out[d + 1] = Math.round(g / wsum); out[d + 2] = Math.round(b / wsum); out[d + 3] = 255;
      } else out[d + 3] = 0;
    }
  }
  return { w: W, h: H, data: out };
}

function quantize(im) {
  const out = Buffer.alloc(im.w * im.h * 4);
  for (let i = 0; i < im.w * im.h; i++) {
    if (im.data[i * 4 + 3] < 128) continue;
    const c = nearest([im.data[i * 4], im.data[i * 4 + 1], im.data[i * 4 + 2]]);
    out[i * 4] = c[0]; out[i * 4 + 1] = c[1]; out[i * 4 + 2] = c[2]; out[i * 4 + 3] = 255;
  }
  return { w: im.w, h: im.h, data: out };
}

// 索引空间中值滤波：去掉孤立的色块小岛，让色块连成片
function indexDespeckle(im, rounds, minKeep) {
  let cur = im;
  for (let r = 0; r < rounds; r++) {
    const out = Buffer.from(cur.data);
    for (let y = 1; y < cur.h - 1; y++) {
      for (let x = 1; x < cur.w - 1; x++) {
        const i = (y * cur.w + x) * 4;
        if (cur.data[i + 3] < 128) continue;
        const me = `${cur.data[i]},${cur.data[i + 1]},${cur.data[i + 2]}`;
        const freq = new Map();
        let cnt = 0;
        for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
          if (!dx && !dy) continue;
          const j = ((y + dy) * cur.w + (x + dx)) * 4;
          if (cur.data[j + 3] < 128) continue;
          const k = `${cur.data[j]},${cur.data[j + 1]},${cur.data[j + 2]}`;
          freq.set(k, (freq.get(k) || 0) + 1);
          cnt++;
        }
        const mine = freq.get(me) || 0;
        let bk = null, bn = 0;
        for (const [k, n] of freq) if (n > bn) { bn = n; bk = k; }
        if (bk && bk !== me && mine < minKeep && bn >= 4) {
          const [rr, gg, bb] = bk.split(',').map(Number);
          out[i] = rr; out[i + 1] = gg; out[i + 2] = bb;
        }
      }
    }
    cur = { w: cur.w, h: cur.h, data: out };
  }
  return cur;
}

function colorCount(im) {
  const s = new Set();
  for (let i = 0; i < im.w * im.h; i++) {
    if (im.data[i * 4 + 3] < 128) continue;
    s.add(`${im.data[i * 4]},${im.data[i * 4 + 1]},${im.data[i * 4 + 2]}`);
  }
  return s.size;
}

const src = readPNG(SRC);

// V4: 双边滤波(强) → 减色 → 索引去杂点（全尺寸，保留1:1）
let a = bilateral(src, 3, 16);
let v4 = indexDespeckle(quantize(a), 2, 2);

// V5: 双边滤波(中) → 降采样0.72 → 减色 → 索引去杂点
let b = bilateral(src, 3, 12);
let v5 = indexDespeckle(quantize(downsample(b, 0.72)), 1, 2);

// V6: 双边滤波(强) → 降采样0.6 → 减色 → 索引去杂点
let c = bilateral(src, 4, 20);
let v6 = indexDespeckle(quantize(downsample(c, 0.6)), 1, 3);

writePNG('render/house_style_v4.png', v4.w, v4.h, v4.data);
writePNG('render/house_style_v5.png', v5.w, v5.h, v5.data);
writePNG('render/house_style_v6.png', v6.w, v6.h, v6.data);

console.log('V4 双边强+全尺寸 ', v4.w + 'x' + v4.h, '色数', colorCount(v4));
console.log('V5 双边中+0.72   ', v5.w + 'x' + v5.h, '色数', colorCount(v5));
console.log('V6 双边强+0.60   ', v6.w + 'x' + v6.h, '色数', colorCount(v6));

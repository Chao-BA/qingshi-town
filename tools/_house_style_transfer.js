// 房屋风格转换样品：把 tb_house_6x4.png 的"高色数 AI 图"压成"手绘 20 色像素风"
// 不覆盖任何游戏文件，只输出到 render/
const { readPNG, writePNG } = require('./_pnglib');
const path = require('path');

const SRC = 'assets/tb_house_6x4.png';
const PAL_SRC = 'assets/house_candidate_game.png';

// 26 色参考图（新民居）的色板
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

// 感知加权距离（近似：绿通道权重高）
function dist(a, b) {
  const dr = a[0] - b[0], dg = a[1] - b[1], db = a[2] - b[2];
  return 2 * dr * dr + 4 * dg * dg + 3 * db * db;
}

function nearest(c) {
  let best = 0, bd = Infinity;
  for (let i = 0; i < PALETTE.length; i++) {
    const d = dist(c, PALETTE[i]);
    if (d < bd) { bd = d; best = i; }
  }
  return PALETTE[best];
}

// alpha 加权 box 降采样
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
          // 覆盖率权重
          const wy = Math.min(sy + 1, sy1) - Math.max(sy, sy0);
          const wx = Math.min(sx + 1, sx1) - Math.max(sx, sx0);
          const w = Math.max(0, wx) * Math.max(0, wy);
          const i = (sy * im.w + sx) * 4;
          const a = im.data[i + 3] / 255;
          asum += a * w; cnt += w;
          if (a > 0) {
            r += im.data[i] * w * a; g += im.data[i + 1] * w * a; b += im.data[i + 2] * w * a;
            wsum += w * a;
          }
        }
      }
      const d = (y * W + x) * 4;
      if (wsum > 0 && asum / Math.max(cnt, 1e-9) > 0.45) {
        out[d] = Math.round(r / wsum); out[d + 1] = Math.round(g / wsum); out[d + 2] = Math.round(b / wsum); out[d + 3] = 255;
      } else { out[d + 3] = 0; }
    }
  }
  return { w: W, h: H, data: out };
}

// 量化到调色板
function quantize(im) {
  const out = Buffer.alloc(im.w * im.h * 4);
  for (let i = 0; i < im.w * im.h; i++) {
    if (im.data[i * 4 + 3] < 128) continue;
    const c = nearest([im.data[i * 4], im.data[i * 4 + 1], im.data[i * 4 + 2]]);
    out[i * 4] = c[0]; out[i * 4 + 1] = c[1]; out[i * 4 + 2] = c[2]; out[i * 4 + 3] = 255;
  }
  return { w: im.w, h: im.h, data: out };
}

// 去杂点：一个像素若与 8 邻域里 >=6 个像素都不同，则改为出现最多的邻域色
function despeckle(im, rounds = 1) {
  let cur = im;
  for (let r = 0; r < rounds; r++) {
    const out = Buffer.from(cur.data);
    for (let y = 1; y < im.h - 1; y++) {
      for (let x = 1; x < im.w - 1; x++) {
        const i = (y * im.w + x) * 4;
        if (cur.data[i + 3] < 128) continue;
        const me = `${cur.data[i]},${cur.data[i + 1]},${cur.data[i + 2]}`;
        const freq = new Map();
        let diff = 0, cnt = 0;
        for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
          if (!dx && !dy) continue;
          const j = ((y + dy) * im.w + (x + dx)) * 4;
          if (cur.data[j + 3] < 128) continue;
          cnt++;
          const k = `${cur.data[j]},${cur.data[j + 1]},${cur.data[j + 2]}`;
          freq.set(k, (freq.get(k) || 0) + 1);
          if (k !== me) diff++;
        }
        if (cnt >= 5 && diff >= cnt - 1) {
          let bk = null, bn = 0;
          for (const [k, n] of freq) if (n > bn) { bn = n; bk = k; }
          const [rr, gg, bb] = bk.split(',').map(Number);
          out[i] = rr; out[i + 1] = gg; out[i + 2] = bb;
        }
      }
    }
    cur = { w: im.w, h: im.h, data: out };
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

// V1: 原尺寸，只减色（保留像素密度 1:1）
const v1 = quantize(src);
// V2: 降到 0.72 像素密度 + 减色 + 去杂点
const v2 = despeckle(quantize(downsample(src, 0.72)), 1);
// V3: 降到 0.55（像素块接近新民居显示尺寸）+ 减色 + 去杂点
const v3 = despeckle(quantize(downsample(src, 0.55)), 1);

writePNG('render/house_style_v1.png', v1.w, v1.h, v1.data);
writePNG('render/house_style_v2.png', v2.w, v2.h, v2.data);
writePNG('render/house_style_v3.png', v3.w, v3.h, v3.data);

console.log('原图       ', src.w + 'x' + src.h, '色数', colorCount(src));
console.log('V1 减色    ', v1.w + 'x' + v1.h, '色数', colorCount(v1));
console.log('V2 减色0.72', v2.w + 'x' + v2.h, '色数', colorCount(v2));
console.log('V3 减色0.55', v3.w + 'x' + v3.h, '色数', colorCount(v3));
const ref = readPNG(PAL_SRC);
console.log('参考新民居 ', ref.w + 'x' + ref.h, '色数', colorCount(ref));

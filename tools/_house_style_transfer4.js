// 第四轮：直方图匹配（把明度分布对齐到新民居）→ 减色 → 提亮描边
// 思路：先让"明度分布"和参考图一致，再用参考图的 20 色板量化，才不会被压暗
const { readPNG, writePNG } = require('./_pnglib');

const SRC = 'assets/tb_house_6x4.png';
const REF = 'assets/house_candidate_game.png';

const refIm = readPNG(REF);
const srcIm = readPNG(SRC);

// 参考图 20 色板 + 明度分布
function paletteOf(im) {
  const set = new Map();
  for (let i = 0; i < im.w * im.h; i++) {
    if (im.data[i * 4 + 3] < 128) continue;
    const k = `${im.data[i * 4]},${im.data[i * 4 + 1]},${im.data[i * 4 + 2]}`;
    set.set(k, (set.get(k) || 0) + 1);
  }
  return [...set.keys()].map(s => s.split(',').map(Number));
}
const PALETTE = paletteOf(refIm);

const luma = (r, g, b) => 0.299 * r + 0.587 * g + 0.114 * b;

// 参考明度 CDF
function lumaCDF(im, bbox) {
  const [x0, y0, x1, y1] = bbox || [0, 0, im.w - 1, im.h - 1];
  const hist = new Float64Array(256);
  let n = 0;
  for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) {
    const i = (y * im.w + x) * 4;
    if (im.data[i + 3] < 128) continue;
    hist[Math.min(255, Math.round(luma(im.data[i], im.data[i + 1], im.data[i + 2])))]++;
    n++;
  }
  const cdf = new Float64Array(256);
  let acc = 0;
  for (let v = 0; v < 256; v++) { acc += hist[v]; cdf[v] = acc / n; }
  return cdf;
}

const refCDF = lumaCDF(refIm);
const srcCDF = lumaCDF(srcIm, [38, 61, 421, 365]);

// 反查：给定累积概率 u，找参考图对应的亮度
function refInv(u) {
  for (let v = 0; v < 256; v++) if (refCDF[v] >= u) return v;
  return 255;
}

// 对源图做明度匹配（保持色相/饱和度，只改明度）
function matchLuma(im) {
  const out = Buffer.from(im.data);
  for (let i = 0; i < im.w * im.h; i++) {
    if (im.data[i * 4 + 3] < 128) continue;
    const r = im.data[i * 4], g = im.data[i * 4 + 1], b = im.data[i * 4 + 2];
    const L = luma(r, g, b);
    const u = srcCDF[Math.min(255, Math.round(L))];
    const target = refInv(u);
    if (L < 1) { out[i * 4] = target; out[i * 4 + 1] = target; out[i * 4 + 2] = target; continue; }
    const k = target / L;
    out[i * 4] = Math.min(255, Math.round(r * k));
    out[i * 4 + 1] = Math.min(255, Math.round(g * k));
    out[i * 4 + 2] = Math.min(255, Math.round(b * k));
  }
  return { w: im.w, h: im.h, data: out };
}

function dist2(a, b) { const dr = a[0] - b[0], dg = a[1] - b[1], db = a[2] - b[2]; return 2 * dr * dr + 4 * dg * dg + 3 * db * db; }
function nearest(c) { let best = 0, bd = Infinity; for (let i = 0; i < PALETTE.length; i++) { const d = dist2(c, PALETTE[i]); if (d < bd) { bd = d; best = i; } } return PALETTE[best]; }
function quantize(im) {
  const out = Buffer.alloc(im.w * im.h * 4);
  for (let i = 0; i < im.w * im.h; i++) {
    if (im.data[i * 4 + 3] < 128) continue;
    const c = nearest([im.data[i * 4], im.data[i * 4 + 1], im.data[i * 4 + 2]]);
    out[i * 4] = c[0]; out[i * 4 + 1] = c[1]; out[i * 4 + 2] = c[2]; out[i * 4 + 3] = 255;
  }
  return { w: im.w, h: im.h, data: out };
}
function downsample(im, scale) {
  const W = Math.round(im.w * scale), H = Math.round(im.h * scale), out = Buffer.alloc(W * H * 4);
  for (let y = 0; y < H; y++) { const sy0 = y / scale, sy1 = (y + 1) / scale;
    for (let x = 0; x < W; x++) { const sx0 = x / scale, sx1 = (x + 1) / scale;
      let r = 0, g = 0, b = 0, wsum = 0, asum = 0, cnt = 0;
      for (let sy = Math.floor(sy0); sy < Math.ceil(sy1); sy++) for (let sx = Math.floor(sx0); sx < Math.ceil(sx1); sx++) {
        if (sx < 0 || sy < 0 || sx >= im.w || sy >= im.h) continue;
        const wy = Math.min(sy + 1, sy1) - Math.max(sy, sy0), wx = Math.min(sx + 1, sx1) - Math.max(sx, sx0);
        const w = Math.max(0, wx) * Math.max(0, wy), i = (sy * im.w + sx) * 4, a = im.data[i + 3] / 255;
        asum += a * w; cnt += w;
        if (a > 0) { r += im.data[i] * w * a; g += im.data[i + 1] * w * a; b += im.data[i + 2] * w * a; wsum += w * a; }
      }
      const d = (y * W + x) * 4;
      if (wsum > 0 && asum / Math.max(cnt, 1e-9) > 0.45) { out[d] = Math.round(r / wsum); out[d + 1] = Math.round(g / wsum); out[d + 2] = Math.round(b / wsum); out[d + 3] = 255; } else out[d + 3] = 0;
    } }
  return { w: W, h: H, data: out };
}
function bilateral(im, r, sigmaR) {
  const W = im.w, H = im.h, out = Buffer.from(im.data);
  const s2 = 2 * (r / 1.5) * (r / 1.5), c2 = 2 * sigmaR * sigmaR;
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const i = (y * W + x) * 4;
    if (im.data[i + 3] < 128) continue;
    let sr = 0, sg = 0, sb = 0, sw = 0;
    for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
      const j = (ny * W + nx) * 4;
      if (im.data[j + 3] < 128) continue;
      const dr = im.data[j] - im.data[i], dg = im.data[j + 1] - im.data[i + 1], db = im.data[j + 2] - im.data[i + 2];
      const w = Math.exp(-(dx * dx + dy * dy) / s2) * Math.exp(-(dr * dr + dg * dg + db * db) / c2);
      sr += im.data[j] * w; sg += im.data[j + 1] * w; sb += im.data[j + 2] * w; sw += w;
    }
    if (sw > 0) { out[i] = Math.round(sr / sw); out[i + 1] = Math.round(sg / sw); out[i + 2] = Math.round(sb / sw); }
  }
  return { w: W, h: H, data: out };
}
function colorCount(im) { const s = new Set(); for (let i = 0; i < im.w * im.h; i++) { if (im.data[i * 4 + 3] < 128) continue; s.add(`${im.data[i * 4]},${im.data[i * 4 + 1]},${im.data[i * 4 + 2]}`); } return s.size; }
function meanLum(im) {
  let n = 0, s = 0;
  for (let i = 0; i < im.w * im.h; i++) { if (im.data[i * 4 + 3] < 128) continue; s += luma(im.data[i * 4], im.data[i * 4 + 1], im.data[i * 4 + 2]); n++; }
  return s / n;
}

const matched = matchLuma(srcIm);

// V9: 明度匹配 → 减色（全尺寸）
const v9 = quantize(matched);
// V10: 明度匹配 → 轻平滑 → 降采样0.72 → 减色
const v10 = quantize(downsample(bilateral(matched, 2, 14), 0.72));
// V11: 明度匹配 → 强平滑 → 降采样0.6 → 减色（最"手绘"）
const v11 = quantize(downsample(bilateral(matched, 3, 20), 0.6));

writePNG('render/house_style_v9.png', v9.w, v9.h, v9.data);
writePNG('render/house_style_v10.png', v10.w, v10.h, v10.data);
writePNG('render/house_style_v11.png', v11.w, v11.h, v11.data);

console.log('参考新民居: 色数', colorCount(refIm), '平均亮度', meanLum(refIm).toFixed(0));
console.log('原工坊民居: 色数', colorCount(srcIm), '平均亮度', meanLum(srcIm).toFixed(0));
console.log('V9  匹配+减色全尺寸', v9.w + 'x' + v9.h, '色数', colorCount(v9), '亮度', meanLum(v9).toFixed(0));
console.log('V10 匹配+0.72      ', v10.w + 'x' + v10.h, '色数', colorCount(v10), '亮度', meanLum(v10).toFixed(0));
console.log('V11 匹配+强平+0.6  ', v11.w + 'x' + v11.h, '色数', colorCount(v11), '亮度', meanLum(v11).toFixed(0));

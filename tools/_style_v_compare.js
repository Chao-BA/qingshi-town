// 把三个风格候选（V9b 原始尺寸 / V10 0.72 密度 / V11 0.6 密度）
// 统一放大到"游戏内同等大小"并排，另附屋顶 2× 特写，用来比较颗粒度。
const { readPNG, writePNG } = require('./_pnglib.js');

const BG = [108, 149, 85]; // 草地底色，模拟游戏内环境

function upNearest(img, w, h) {
  const out = { w, h, data: new Uint8Array(w * h * 4) };
  for (let y = 0; y < h; y++) {
    const sy = Math.min(img.h - 1, Math.floor(y * img.h / h));
    for (let x = 0; x < w; x++) {
      const sx = Math.min(img.w - 1, Math.floor(x * img.w / w));
      const s = (sy * img.w + sx) * 4, d = (y * w + x) * 4;
      out.data[d] = img.data[s]; out.data[d + 1] = img.data[s + 1];
      out.data[d + 2] = img.data[s + 2]; out.data[d + 3] = img.data[s + 3];
    }
  }
  return out;
}

const files = ['house_style_v9b.png', 'house_style_v10.png', 'house_style_v11.png'];
const imgs = files.map(f => readPNG('render/' + f));
const H = 561;                                  // 统一显示高度
const panels = imgs.map(im => upNearest(im, Math.round(im.w * H / im.h), H));
const PW = Math.max(...panels.map(p => p.w));

// 屋顶特写窗口（在统一高度后的坐标系里取，三格完全同位置）
const ZX = 110, ZY = 78, ZW = 250, ZH = 150, ZS = 2;

const gap = 18, pad = 20;
const ZPW = ZW * ZS, ZPH = ZH * ZS;
const W = pad * 2 + PW * 3 + gap * 2;
const HT = pad * 2 + H + gap + ZPH;

const out = { w: W, h: HT, data: new Uint8Array(W * HT * 4) };
for (let i = 0; i < W * HT; i++) {
  out.data[i * 4] = BG[0]; out.data[i * 4 + 1] = BG[1];
  out.data[i * 4 + 2] = BG[2]; out.data[i * 4 + 3] = 255;
}
function blit(img, dx, dy, zoom = 1) {
  for (let y = 0; y < img.h * zoom; y++) for (let x = 0; x < img.w * zoom; x++) {
    const s = (Math.floor(y / zoom) * img.w + Math.floor(x / zoom)) * 4;
    const a = img.data[s + 3] / 255;
    if (a <= 0) continue;
    const X = dx + x, Y = dy + y;
    if (X < 0 || Y < 0 || X >= W || Y >= HT) continue;
    const d = (Y * W + X) * 4;
    out.data[d] = Math.round(img.data[s] * a + out.data[d] * (1 - a));
    out.data[d + 1] = Math.round(img.data[s + 1] * a + out.data[d + 1] * (1 - a));
    out.data[d + 2] = Math.round(img.data[s + 2] * a + out.data[d + 2] * (1 - a));
    out.data[d + 3] = 255;
  }
}
panels.forEach((p, i) => {
  const x0 = pad + i * (PW + gap);
  blit(p, x0 + Math.round((PW - p.w) / 2), pad);
  // 屋顶特写：从统一高度图里切窗，再 2× 放大
  const crop = { w: ZW, h: ZH, data: new Uint8Array(ZW * ZH * 4) };
  for (let y = 0; y < ZH; y++) for (let x = 0; x < ZW; x++) {
    const s = ((ZY + y) * p.w + (ZX + x)) * 4, d = (y * ZW + x) * 4;
    crop.data[d] = p.data[s]; crop.data[d + 1] = p.data[s + 1];
    crop.data[d + 2] = p.data[s + 2]; crop.data[d + 3] = p.data[s + 3];
  }
  blit(crop, x0 + Math.round((PW - ZPW) / 2), pad + H + gap, ZS);
  // 分隔线
  for (let y = 0; y < HT; y++) {
    for (let k = 0; k < 2; k++) {
      const X = x0 + PW + Math.round(gap / 2) - 1 + k;
      if (X >= 0 && X < W) { const d = (y * W + X) * 4; out.data[d] = 84; out.data[d + 1] = 118; out.data[d + 2] = 66; }
    }
  }
});
writePNG('render/house_style_v9b_v10_v11.png', W, HT, Buffer.from(out.data));
console.log('wrote render/house_style_v9b_v10_v11.png', W + 'x' + HT, 'panels=' + panels.map(p => p.w + 'x' + p.h).join(' | '));

// ---- 统计：色数 / 亮度 / 色块颗粒度（平均竖连续段长度，越大越"粗"）----
function stat(f) {
  const p = readPNG('render/' + f);
  const set = new Set(); let n = 0, lum = 0, runs = 0, prev;
  for (let x = 0; x < p.w; x++) {
    prev = null;
    for (let y = 0; y < p.h; y++) {
      const i = (y * p.w + x) * 4;
      if (p.data[i + 3] === 0) { prev = null; continue; }
      n++; lum += p.data[i] * 0.299 + p.data[i + 1] * 0.587 + p.data[i + 2] * 0.114;
      set.add(p.data[i] + ',' + p.data[i + 1] + ',' + p.data[i + 2]);
      const key = p.data[i] + ',' + p.data[i + 1] + ',' + p.data[i + 2];
      if (key !== prev) { runs++; prev = key; }
    }
  }
  return { f, size: p.w + 'x' + p.h, colors: set.size, bright: +(lum / n).toFixed(1), runAvg: +(n / runs).toFixed(2) };
}
for (const f of files) console.log(stat(f));

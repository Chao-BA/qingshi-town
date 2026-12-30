// 羽化立绘（模块底图已换成用户提供的石纹图，见 tools/prep_char_bg.gd）
//
// 2026-12-08 用户：「这不是我要的背景效果，用这个」——底图不再从立绘派生，
// 所以这个脚本只干一件事：把 hero_bust.png 四边羽化 + 边缘压暗，
// 让去框后的人物渐隐进石纹底图，不留矩形硬边、也不留一圈灰白雾。
//
// 边缘为什么要压暗：羽化只降 alpha 时，立绘自带的暖色背景会以半透明形式浮在底图上方，
// 和石纹的暗部对不上，看上去像"贴了一张带雾的照片"。让淡出区的 RGB 同时向底图暗部
// （EDGE_TINT）插值，边缘就是暗着没的，不抢底图。
const L = require('./png_lib.js');

const SRC = 'assets/portraits/hero_bust.png';
const OUT_SOFT = 'assets/portraits/hero_bust_soft.png';

function px(a, x, y) {
  const i = (y * a.W + x) * 4;
  return [a.p[i], a.p[i + 1], a.p[i + 2], a.p[i + 3]];
}

// 稳定的伪随机（不引 Math.random，重跑结果一致）
function hash(x, y, s = 0) {
  let h = x * 374761393 + y * 668265263 + s * 1442695041;
  h = (h ^ (h >>> 13)) * 1274126177;
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}

const src = L.decodePNG(SRC);
console.log('src', SRC, src.W + '×' + src.H, 'ct=' + src.ct);

// ---- 2) 羽化立绘 ----
// 四边各 FEATHER px 从 0 渐变到 1（smoothstep），中间完全保留。
// 羽化只动 alpha，不动 RGB —— 否则半透明边缘会混进黑边。
const FEATHER = Math.round(Math.min(src.W, src.H) * 0.13);   // ≈141px
// 底图的暗部色（石纹图压暗后大约 42,31,25）—— 羽化边缘往这个色靠，才不会浮一圈灰雾。
const EDGE_TINT = [42, 31, 25];
const EDGE_TINT_K = 0.62;      // 完全透明处向暗色靠到这个比例为止
const soft = { W: src.W, H: src.H, p: Buffer.from(src.p) };
for (let y = 0; y < src.H; y++) for (let x = 0; x < src.W; x++) {
  const d = Math.min(x, y, src.W - 1 - x, src.H - 1 - y);
  let t = d / FEATHER;
  if (t > 1) t = 1;
  t = t * t * (3 - 2 * t);                    // smoothstep
  const i = (y * src.W + x) * 4;
  soft.p[i + 3] = Math.round(src.p[i + 3] * t);
  // RGB 同步向底图暗部插值：越靠边越暗，叠上去看不出"照片边界"
  const m = (1 - t) * EDGE_TINT_K;
  for (let c = 0; c < 3; c++) soft.p[i + c] = Math.round(src.p[i + c] * (1 - m) + EDGE_TINT[c] * m);
}
L.fs.writeFileSync(OUT_SOFT, L.encodePNG(soft.W, soft.H, soft.p));
console.log('wrote', OUT_SOFT, soft.W + '×' + soft.H, 'feather=' + FEATHER);

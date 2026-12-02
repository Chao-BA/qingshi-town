// 草地噪波色块效果预览（不改游戏文件，只在一张截图上模拟）
// 思路：世界坐标低频 value noise -> 阈值化成几个绿色色阶 -> Bayer dither 让边界颗粒状淡出
// 只在当前草地主色像素上叠加，避开路/房子/树/装饰草
const { readPNG, writePNG } = require('./_pnglib');
const B = 'C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im = readPNG(B + 'render/house_matte_fixed.png');
const W = im.w, H = im.h;

// ---- value noise ----
function hash(x, y) {
  let h = x * 374761393 + y * 668265263;
  h = (h ^ (h >> 13)) * 1274126177;
  return ((h ^ (h >> 16)) >>> 0) / 4294967295;
}
function smooth(t) { return t * t * (3 - 2 * t); }
function valueNoise(x, y) {
  const xi = Math.floor(x), yi = Math.floor(y);
  const xf = x - xi, yf = y - yi;
  const a = hash(xi, yi), b = hash(xi + 1, yi), c = hash(xi, yi + 1), d = hash(xi + 1, yi + 1);
  const u = smooth(xf), v = smooth(yf);
  return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v;
}
function fbm(x, y, oct = 4) {
  let s = 0, amp = 0.5, f = 1, norm = 0;
  for (let i = 0; i < oct; i++) { s += valueNoise(x * f, y * f) * amp; norm += amp; amp *= 0.5; f *= 2; }
  return s / norm;
}
// Bayer 4x4 抖动矩阵
const bayer = [0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5];

// 草地主色与色阶（同色系，亮度分层）
const BASE = [108,149,85];
const PALETTE = [
  [78, 112, 52],   // 深斑
  [93, 130, 66],   // 中深
  [108, 149, 85],  // 主色
  [122, 162, 96],  // 中浅
];
function isGrass(r, g, b) {
  // 主色附近（容纳量化微差），排除装饰草(79,147,46 / 106,164,79)与浅花
  return Math.abs(r - 108) <= 6 && Math.abs(g - 149) <= 6 && Math.abs(b - 85) <= 6;
}

const out = Buffer.from(im.data);
const SCALE = 0.012; // 噪声频率：波长~83px世界 -> 跨2-3格；调大=色斑更碎
let painted = 0;
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
  const i = (y * W + x) * 4;
  if (!isGrass(im.data[i], im.data[i+1], im.data[i+2])) continue;
  // 噪声场：两个偏移叠加，避免规则感
  let n = fbm(x * SCALE, y * SCALE, 4);
  n += 0.12 * (fbm(x * SCALE * 0.5 + 30, y * SCALE * 0.5 - 20, 2) - 0.5);
  // bayer抖动阈值：把连续n量化到4个色阶，边界呈颗粒
  const d = (bayer[(y & 3) * 4 + (x & 3)] / 16 - 0.5) * 0.10;
  const t = n + d;
  let idx;
  if (t < 0.40) idx = 0;
  else if (t < 0.47) idx = 1;
  else if (t < 0.60) idx = 2;
  else idx = 3;
  // 深/浅斑不要覆盖太满：给主色更高权重
  const c = PALETTE[idx];
  out[i] = c[0]; out[i+1] = c[1]; out[i+2] = c[2];
  painted++;
}
writePNG(B + 'render/grass_noise_preview.png', W, H, out);
console.log('wrote grass_noise_preview.png, 重着色像素', painted, '色阶', PALETTE.map(c=>c.join(',')).join(' | '));

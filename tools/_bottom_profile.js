// 扫描贴图底部轮廓：每列最底部不透明像素的 y，用来反推「墙脚/地基」在贴图里的位置，
// 判断 mox/moy 标定的占地南顶点和实际可见墙脚差多少。
// 用法：node tools/_bottom_profile.js assets/tb_house_6x4.png [x0 x1] [step]
const { readPNG } = require('./_pnglib.js');

const file = process.argv[2] || 'assets/tb_house_6x4.png';
const x0 = parseInt(process.argv[3] || '0', 10);
const x1 = parseInt(process.argv[4] || '0', 10) || 1e9;
const step = parseInt(process.argv[5] || '8', 10);
const img = readPNG(file);
const W = img.w, H = img.h, data = img.data;
const A = 16; // rgba
function alphaAt(x, y) { return data[(y * W + x) * 4 + 3]; }

const prof = new Int32Array(W).fill(-1);
for (let x = 0; x < W; x++) {
  for (let y = H - 1; y >= 0; y--) {
    if (alphaAt(x, y) > 8) { prof[x] = y; break; }
  }
}
let lo = null, hi = null, minY = -1;
for (let x = 0; x < W; x++) {
  if (prof[x] < 0) continue;
  if (lo === null) lo = x;
  hi = x;
  if (prof[x] > minY) minY = prof[x];
}
console.log(`file=${file} size=${W}x${H} opaque x=[${lo},${hi}] bottomY=${minY}`);
const xs = [];
for (let x = Math.max(lo, x0); x <= Math.min(hi, x1); x += step) xs.push(x);
console.log('x -> bottomY (dx from bottom point)');
for (const x of xs) {
  if (prof[x] < 0) continue;
  console.log(String(x).padStart(4), String(prof[x]).padStart(4), 'dy=' + (prof[x] - minY));
}
// 找所有等于最低点的 x（底部平台/尖角）
const atMin = [];
for (let x = 0; x < W; x++) if (prof[x] === minY) atMin.push(x);
if (atMin.length) {
  console.log(`bottom-most px x from ${atMin[0]} to ${atMin[atMin.length - 1]} (n=${atMin.length})`);
}

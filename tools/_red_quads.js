// 从游戏截图里提取红色占格框，输出每个框的四角（屏幕坐标）。
// 用法：node tools/_red_quads.js render/_v1_shot.png
const { readPNG } = require('./_pnglib.js');
const p = process.argv[2] || 'render/_v1_shot.png';
const img = readPNG(p);
const W = img.w, H = img.h, d = img.data;
const isRed = (x, y) => {
  const i = (y * W + x) * 4;
  const r = d[i], g = d[i + 1], b = d[i + 2];
  return r > 170 && g < 120 && b < 110 && r - g > 90 && r - b > 100;
};
// 连通域（4邻域）标记
const seen = new Uint8Array(W * H);
const comps = [];
for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
  const k = y * W + x;
  if (seen[k] || !isRed(x, y)) continue;
  const stack = [[x, y]]; seen[k] = 1; let n = 0;
  let minX = x, maxX = x, minY = y, maxY = y, sx = 0, sy = 0;
  const pts = [];
  while (stack.length) {
    const [cx, cy] = stack.pop(); n++; sx += cx; sy += cy;
    if (cx < minX) minX = cx; if (cx > maxX) maxX = cx;
    if (cy < minY) minY = cy; if (cy > maxY) maxY = cy;
    pts.push([cx, cy]);
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]]) {
      const nx = cx + dx, ny = cy + dy;
      if (nx < 0 || ny < 0 || nx >= W || ny >= H) continue;
      const kk = ny * W + nx;
      if (!seen[kk] && isRed(nx, ny)) { seen[kk] = 1; stack.push([nx, ny]); }
    }
  }
  if (n < 40) continue;
  // 极值点即菱形四角
  let nC = pts[0], sC = pts[0], eC = pts[0], wC = pts[0];
  for (const q of pts) {
    if (q[1] < nC[1] || (q[1] === nC[1] && q[0] < nC[0])) nC = q;
    if (q[1] > sC[1] || (q[1] === sC[1] && q[0] > sC[0])) sC = q;
    if (q[0] > eC[0]) eC = q;
    if (q[0] < wC[0]) wC = q;
  }
  comps.push({ n, bbox: [minX, minY, maxX, maxY], N: nC, E: eC, S: sC, W: wC });
}
comps.sort((a, b) => b.n - a.n);
console.log(`file=${p} quads=${comps.length}`);
for (const c of comps) {
  const wpx = c.bbox[2] - c.bbox[0], hpx = c.bbox[3] - c.bbox[1];
  console.log(`px=${c.n} bbox=${c.bbox} ${wpx}x${hpx}  N=${c.N} E=${c.E} S=${c.S} W=${c.W}  cellsW=${(wpx / 32).toFixed(2)}`);
}

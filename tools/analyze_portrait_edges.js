// 分析头像白边：找出"alpha=255 但接近白色"的像素，并判断它们是否与背景连通。
// 与背景连通的 = 抠图工具留下的白边（应删）；被主体描边围住的 = 人物自身的白/浅色部分（应留）。
const { readPNG, writePNG } = require('./_pnglib');

const src = process.argv[2] || 'assets/raw/portraits_alpha.png';
const im = readPNG(src);
const W = im.w, H = im.h, D = im.data;
const N = 3, seg = Math.floor(W / N);

function isLight(gi) {
  if (D[gi * 4 + 3] !== 255) return false;
  const r = D[gi * 4], g = D[gi * 4 + 1], b = D[gi * 4 + 2];
  const mn = Math.min(r, g, b), mx = Math.max(r, g, b);
  return mn > 210 && (mx - mn) < 30;   // 纯白/浅灰，不含米白(衣领)和灰白(头发)
}

for (let k = 0; k < N; k++) {
  const x0 = k * seg, x1 = (k + 1) * seg, w = x1 - x0;
  const visited = new Uint8Array(w * H);
  const queue = [];
  // 从分段四边的透明像素出发做 BFS
  for (let y = 0; y < H; y++) for (const xx of [0, w - 1]) {
    const gi = y * W + x0 + xx, li = y * w + xx;
    if (D[gi * 4 + 3] === 0 && !visited[li]) { visited[li] = 1; queue.push([xx, y]); }
  }
  for (let x = 0; x < w; x++) for (const yy of [0, H - 1]) {
    const gi = yy * W + x0 + x, li = yy * w + x;
    if (D[gi * 4 + 3] === 0 && !visited[li]) { visited[li] = 1; queue.push([x, yy]); }
  }
  let edgeWhite = 0;
  while (queue.length) {
    const [x, y] = queue.pop();
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || nx >= w || ny < 0 || ny >= H) continue;
      const li = ny * w + nx;
      if (visited[li]) continue;
      const gi = ny * W + x0 + nx, a = D[gi * 4 + 3];
      if (a === 0) { visited[li] = 1; queue.push([nx, ny]); }
      else if (isLight(gi)) { visited[li] = 1; queue.push([nx, ny]); edgeWhite++; }
    }
  }
  let totalLight = 0, innerLight = 0;
  for (let y = 0; y < H; y++) for (let x = 0; x < w; x++) {
    const gi = y * W + x0 + x;
    if (isLight(gi)) { totalLight++; if (!visited[y * w + x]) innerLight++; }
  }
  console.log('seg' + k, '浅色不透明=' + totalLight, '与背景连通(白边)=' + edgeWhite,
    '主体内部(应保留)=' + innerLight);
}

// 可视化：白边标红、主体内浅色标蓝，放深灰底上放大 2 倍
const Z = 2, CW = W * Z, CH = H * Z;
const out = Buffer.alloc(CW * CH * 4);
for (let i = 0; i < CW * CH; i++) {
  out[i * 4] = 35; out[i * 4 + 1] = 38; out[i * 4 + 2] = 44; out[i * 4 + 3] = 255;
}
for (let k = 0; k < N; k++) {
  const x0 = k * seg, x1 = (k + 1) * seg, w = x1 - x0;
  const visited = new Uint8Array(w * H);
  const queue = [];
  for (let y = 0; y < H; y++) for (const xx of [0, w - 1]) {
    const gi = y * W + x0 + xx, li = y * w + xx;
    if (D[gi * 4 + 3] === 0 && !visited[li]) { visited[li] = 1; queue.push([xx, y]); }
  }
  for (let x = 0; x < w; x++) for (const yy of [0, H - 1]) {
    const gi = yy * W + x0 + x, li = yy * w + x;
    if (D[gi * 4 + 3] === 0 && !visited[li]) { visited[li] = 1; queue.push([x, yy]); }
  }
  while (queue.length) {
    const [x, y] = queue.pop();
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || nx >= w || ny < 0 || ny >= H) continue;
      const li = ny * w + nx;
      if (visited[li]) continue;
      const gi = ny * W + x0 + nx, a = D[gi * 4 + 3];
      if (a === 0) { visited[li] = 1; queue.push([nx, ny]); }
      else if (isLight(gi)) { visited[li] = 1; queue.push([nx, ny]); }
    }
  }
  for (let y = 0; y < H; y++) for (let x = 0; x < w; x++) {
    const gi = y * W + x0 + x;
    if (D[gi * 4 + 3] === 0) continue;
    let r = D[gi * 4], g = D[gi * 4 + 1], b = D[gi * 4 + 2];
    if (isLight(gi)) {
      if (visited[y * w + x]) { r = 255; g = 0; b = 0; }      // 红=白边，要删
      else { r = 0; g = 80; b = 255; }                         // 蓝=主体浅色，保留
    }
    for (let sy = 0; sy < Z; sy++) for (let sx = 0; sx < Z; sx++) {
      const di = ((y * Z + sy) * CW + x * Z + sx) * 4;
      out[di] = r; out[di + 1] = g; out[di + 2] = b; out[di + 3] = 255;
    }
  }
}
writePNG('render/portrait_edges_debug.png', CW, CH, out);
console.log('wrote render/portrait_edges_debug.png');

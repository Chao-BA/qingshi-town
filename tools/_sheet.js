// 把 384x832 的 6x13 角色表放大 + 画格线，并统计每格内容
const fs = require("fs");
const { readPNG, writePNG } = require("./_pnglib.js");

const src = process.argv[2];
const out = process.argv[3];
const S = Number(process.argv[4] || 2);
const img = readPNG(src);
const W = img.w, H = img.h, d = img.data;
const COLS = 6, ROWS = Math.round(H / 64);

// 统计每格
const stat = [];
for (let r = 0; r < ROWS; r++) {
  const line = [];
  for (let c = 0; c < COLS; c++) {
    let n = 0, x0 = 1e9, y0 = 1e9, x1 = -1, y1 = -1;
    for (let y = 0; y < 64; y++) for (let x = 0; x < 64; x++) {
      const i = (((r * 64 + y) * W) + (c * 64 + x)) * 4;
      if (d[i + 3] > 0) {
        n++;
        const px = c * 64 + x, py = r * 64 + y;
        if (px < x0) x0 = px; if (px > x1) x1 = px;
        if (py < y0) y0 = py; if (py > y1) y1 = py;
      }
    }
    line.push({ n, x0, y0, x1, y1 });
  }
  stat.push(line);
}
stat.forEach((line, r) => {
  console.log("row " + String(r).padStart(2) + "  " + line.map((s, c) =>
    `f${c}:${String(s.n).padStart(4)}px ${s.n ? `y[${s.y0 - r * 64}..${s.y1 - r * 64}]` : "空"}`).join("  "));
});

// 放大并画格线
const OW = W * S, OH = H * S;
const o = Buffer.alloc(OW * OH * 4);
for (let y = 0; y < OH; y++) for (let x = 0; x < OW; x++) {
  const si = ((Math.floor(y / S) * W) + Math.floor(x / S)) * 4;
  const di = (y * OW + x) * 4;
  const a = d[si + 3] / 255;
  // 棋盘底色便于看透明区
  const bg = ((Math.floor(x / (8 * S)) + Math.floor(y / (8 * S))) % 2) ? 40 : 26;
  o[di] = Math.round(d[si] * a + bg * (1 - a));
  o[di + 1] = Math.round(d[si + 1] * a + (bg + 4) * (1 - a));
  o[di + 2] = Math.round(d[si + 2] * a + (bg + 10) * (1 - a));
  o[di + 3] = 255;
  const lx = x % (64 * S), ly = y % (64 * S);
  if (lx === 0 || ly === 0) { o[di] = 90; o[di + 1] = 60; o[di + 2] = 50; }
}
writePNG(out, OW, OH, o);
console.log("wrote", out, OW + "x" + OH);

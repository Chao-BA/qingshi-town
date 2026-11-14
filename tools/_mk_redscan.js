// 扫描生图中的红色像素分布（定位杂散红点）
const fs = require('fs');
const src = fs.readFileSync('tools/gen_rock2.js', 'utf8');
const m = src.match(/function readPNG[\s\S]*?\n}\n/);
const md = src.match(/function measureDiamond[\s\S]*?\n}\n/);
const script = 'const fs = require("fs"); const zlib = require("zlib");\n' + m[0] + md[0] + `
const img = readPNG(process.argv[2]);
const { w, h, rgba } = img;
const pts = [];
for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
  const o = (y * w + x) * 4;
  const r = rgba[o], g = rgba[o + 1], b = rgba[o + 2];
  if (r > 150 && r - g > 50 && r - b > 50) pts.push([x, y]);
}
console.log('red px total', pts.length);
const grid = {};
for (const [x, y] of pts) { const k = Math.floor(x / 64) + ',' + Math.floor(y / 64); grid[k] = (grid[k] || 0) + 1; }
const keys = Object.keys(grid).sort((a, b) => grid[b] - grid[a]);
for (const k of keys.slice(0, 20)) console.log('cell', k, grid[k]);
const dia = measureDiamond(img);
console.log('dia', JSON.stringify(dia));
`;
fs.writeFileSync('tools/_redscan.js', script);
console.log('written');

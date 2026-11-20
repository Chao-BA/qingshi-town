// 离线合成：把房屋按「锚点格南顶点 = mox/moy」贴到真实地表瓦片上，并画占用格轮廓。
// 这是判断「精灵落点 / 占格 / 地表格」三者是否对齐的独立手段，不依赖编辑器场景状态。
// 用法：node tools/_compose_house.js <house.png> <out.png> <mox> <moy> <fw> <fh> [ax] [ay]
const { readPNG, writePNG } = require('./_pnglib.js');

const HOUSE = process.argv[2] || 'assets/tb_house_6x4.png';
const OUT = process.argv[3] || 'render/compose_house.png';
const MOX = parseFloat(process.argv[4] || '246');
const MOY = parseFloat(process.argv[5] || '368.49');
const FW = parseInt(process.argv[6] || '6', 10);
const FH = parseInt(process.argv[7] || '4', 10);
const AX = parseInt(process.argv[8] || '8', 10); // 锚点格（最南格）
const AY = parseInt(process.argv[9] || '6', 10);
const HW = 32, HH = 16;

const tiles = readPNG('assets/tiles_ground.png');
const house = readPNG(HOUSE);

// 画布：覆盖 0..16 格
const N = 16;
const W = (N * 2) * HW + 40, H = (N * 2) * HH + 300;
const buf = Buffer.alloc(W * H * 4, 0);
const ox = W * 0.5, oy = 150;  // 给房屋顶部留高度
function put(x, y, r, g, b, a) {
  if (x < 0 || y < 0 || x >= W || y >= H || a < 8) return;
  const j = (y * W + x) * 4, al = a / 255;
  buf[j] = Math.round(r * al + buf[j] * (1 - al));
  buf[j + 1] = Math.round(g * al + buf[j + 1] * (1 - al));
  buf[j + 2] = Math.round(b * al + buf[j + 2] * (1 - al));
  buf[j + 3] = 255;
}

// 地表：草地（row0 col0..2 轮换），(ax,ay) 附近铺碎石板 row2 col2/3 做院子
const cellCenter = (gx, gy) => [(gx - gy) * HW + ox, (gx + gy) * HH + oy];
for (let gy = 0; gy < N; gy++) {
  for (let gx = 0; gx < N; gx++) {
    const inYard = gx >= AX - FW - 1 && gx <= AX + 1 && gy >= AY - FH - 1 && gy <= AY + 2;
    const col = inYard ? 2 + ((gx + gy) % 2) : (gx * 3 + gy * 5) % 3;
    const row = inYard ? 2 : 0;
    const [cx, cy] = cellCenter(gx, gy);
    const sx = col * 64, sy = row * 32;
    for (let y = 0; y < 32; y++) {
      for (let x = 0; x < 64; x++) {
        const i = ((sy + y) * tiles.w + (sx + x)) * 4;
        put(cx - 32 + x, cy - 16 + y, tiles.data[i], tiles.data[i + 1], tiles.data[i + 2], tiles.data[i + 3]);
      }
    }
  }
}

// 房屋：精灵左上角 = 锚点格南顶点 - (mox, moy)
const [acx, acy] = cellCenter(AX, AY);
const southY = acy + HH;
const hx = Math.round(acx - MOX), hy = Math.round(southY - MOY);
for (let y = 0; y < house.h; y++) {
  for (let x = 0; x < house.w; x++) {
    const i = (y * house.w + x) * 4;
    put(hx + x, hy + y, house.data[i], house.data[i + 1], house.data[i + 2], house.data[i + 3]);
  }
}

// 占用格轮廓：锚点格为最南格，向北/西扩展 fw×fh
const S = [acx, southY];
const E = [(AX - (AY - FH + 1)) * HW + HW + ox, (AX + (AY - FH + 1)) * HH + oy];
const Nc = [((AX - FW + 1) - (AY - FH + 1)) * HW + ox, ((AX - FW + 1) + (AY - FH + 1)) * HH + oy];
const Wc = [((AX - FW + 1) - AY) * HW - HW + ox, ((AX - FW + 1) + AY) * HH + oy];
function line(x0, y0, x1, y1, r, g, b) {
  const n = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0)) * 2;
  for (let k = 0; k <= n; k++) {
    const t = k / n;
    const x = Math.round(x0 + (x1 - x0) * t), y = Math.round(y0 + (y1 - y0) * t);
    for (let d = 0; d < 2; d++) put(x + d, y, r, g, b, 255);
  }
}
line(Nc[0], Nc[1], E[0], E[1], 255, 214, 0);
line(E[0], E[1], S[0], S[1], 255, 214, 0);
line(S[0], S[1], Wc[0], Wc[1], 255, 214, 0);
line(Wc[0], Wc[1], Nc[0], Nc[1], 255, 214, 0);

writePNG(OUT, W, H, buf);
console.log('wrote', OUT, W + 'x' + H, 'anchor', AX + ',' + AY, 'house tl', hx, hy);
console.log('diamond N/E/S/W', Nc, E, S, Wc);

// 生成「双网格 16 块」图集：草 + 土，带手绘过渡边（草压土 + 土边阴影 + 毛边）
//
// 几何（等距专用）：一块 64×32 菱形 = 4 块 32×16 半菱形（上/右/下/左），
//   分别属于共用该顶点的 4 个逻辑格；位=1 取草，位=0 取土。
//   掩码 m 放图集 (m%4, m/4)，与 GDScript 侧一致。
//
// 用法：node tools/gen_dual_hand.js [dirt.png] [out.png] [--flat]
//   默认 dirt = assets/dirt_cand_b.png，out = assets/tiles_dual_hand.png
//   --flat 只做硬切（对照用），不加毛边/阴影
const L = require('./png_lib.js');
const fs = L.fs;

const TW = 64, TH = 32;
let dirtPath = 'assets/dirt_cand_b.png';
let outPath = 'assets/tiles_dual_hand.png';
const args = process.argv.slice(2).filter(a => !a.startsWith('--'));
if (args[0]) dirtPath = args[0];
if (args[1]) outPath = args[1];
const FLAT = process.argv.includes('--flat');

const hash = (x, y, s) => {
  let h = (x * 374761393 + y * 668265263 + s * 1442695041) | 0;
  h = Math.imul(h ^ (h >>> 13), 1274126177);
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
};

// 4 块半菱形中心（局部像素坐标）
const SUBS = [[32, 8], [48, 16], [32, 24], [16, 16]];
function subOf(x, y) {
  let best = 0, bv = 1e9;
  for (let k = 0; k < 4; k++) {
    const v = Math.abs(x + 0.5 - SUBS[k][0]) / 16 + Math.abs(y + 0.5 - SUBS[k][1]) / 8;
    if (v < bv) { bv = v; best = k; }
  }
  return best;
}

// ---------------------------------------------------------------- 读素材
const atlas = L.decodePNG('assets/tiles_ground.png');
function cutAtlas(cx, cy) {
  const o = { W: TW, H: TH, p: Buffer.alloc(TW * TH * 4) };
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const si = ((cy * TH + y) * atlas.W + (cx * TW + x)) * 4, di = (y * TW + x) * 4;
    for (let k = 0; k < 4; k++) o.p[di + k] = atlas.p[si + k];
  }
  return o;
}
const grass = cutAtlas(0, 3);
const dirt = L.decodePNG(dirtPath);
if (dirt.W !== TW || dirt.H !== TH) throw new Error('dirt tile must be ' + TW + '×' + TH);

// 草的两个强调色（取自素材：深草 43,80,33 / 中草 39,101,33）
const GRASS_EDGE = [43, 80, 33];
const GRASS_FRINGE = [39, 101, 33];

// 土的主色 → 推出阴影色
function dominant(img) {
  const m = new Map();
  for (let i = 0; i < img.W * img.H; i++) {
    if (!img.p[i * 4 + 3]) continue;
    const k = img.p[i * 4] + ',' + img.p[i * 4 + 1] + ',' + img.p[i * 4 + 2];
    m.set(k, (m.get(k) || 0) + 1);
  }
  return [...m.entries()].sort((a, b) => b[1] - a[1])[0][0].split(',').map(Number);
}
const dBase = dominant(dirt);
const DIRT_SHADOW = dBase.map(v => Math.max(0, Math.round(v * 0.86)));
const DIRT_SPEC = dBase.map(v => Math.min(255, Math.round(v * 1.10)));

function px(img, x, y) {
  const i = (y * img.W + x) * 4;
  return [img.p[i], img.p[i + 1], img.p[i + 2], img.p[i + 3]];
}
function setpx(img, x, y, c) {
  if (x < 0 || y < 0 || x >= img.W || y >= img.H) return;
  const i = (y * img.W + x) * 4;
  if (!img.p[i + 3]) return;                        // 菱形外不画
  img.p[i] = c[0]; img.p[i + 1] = c[1]; img.p[i + 2] = c[2];
}

// ---------------------------------------------------------------- 拼一块
function buildTile(m) {
  const out = { W: TW, H: TH, p: Buffer.alloc(TW * TH * 4) };
  // 1) 按掩码取材质
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const b = subOf(x, y);
    const src = ((m >> b) & 1) ? grass : dirt;
    const si = (y * TW + x) * 4, di = (y * TW + x) * 4;
    for (let k = 0; k < 4; k++) out.p[di + k] = src.p[si + k];
  }
  if (FLAT) return out;

  // 2) 手绘过渡：算「离边界几层」，草侧压深 + 草叶外溢，土侧做两级阴影
  const mat = new Int8Array(TW * TH);     // 1=草 0=土 -1=空
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const i = (y * TW + x) * 4;
    if (!out.p[i + 3]) { mat[y * TW + x] = -1; continue; }
    mat[y * TW + x] = (m >> subOf(x, y)) & 1;
  }
  const N8 = [[-1,-1],[0,-1],[1,-1],[-1,0],[1,0],[-1,1],[0,1],[1,1]];
  const N4 = [[0,-1],[1,0],[0,1],[-1,0]];
  // depth: 1 = 紧贴异材质, 2 = 再往里一圈
  const depth = new Int8Array(TW * TH);
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const v = mat[y * TW + x];
    if (v < 0) continue;
    let d = 0;
    for (const [dx, dy] of N4) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || ny < 0 || nx >= TW || ny >= TH) continue;
      if (mat[ny * TW + nx] === (1 - v)) { d = 1; break; }
    }
    depth[y * TW + x] = d;
  }
  const depth2 = depth.slice();
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    if (depth[y * TW + x] !== 0) continue;
    for (const [dx, dy] of N4) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || ny < 0 || nx >= TW || ny >= TH) continue;
      if (depth[ny * TW + nx] === 1) { depth2[y * TW + x] = 2; break; }
    }
  }
  const spill = [];
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const v = mat[y * TW + x];
    if (v < 0) continue;
    const d = depth2[y * TW + x];
    if (!d) continue;
    const r = hash(x, y, 41);
    if (v === 1) {
      if (d === 1) {
        // 按 3×2 区块取噪声 → 成片压深/成片外溢，边线才会有粗有细
        const cl = hash(Math.floor(x / 3), Math.floor(y / 2), 71);
        if (cl < 0.70) setpx(out, x, y, GRASS_EDGE);
        if (cl > 0.72) {
          for (const [dx, dy] of N4) {
            const nx = x + dx, ny = y + dy;
            if (nx < 0 || ny < 0 || nx >= TW || ny >= TH) continue;
            if (mat[ny * TW + nx] === 0) spill.push([nx, ny, hash(nx, ny, 61)]);
          }
        }
      } else if (d === 2 && r < 0.10) {
        setpx(out, x, y, GRASS_FRINGE);       // 往里一圈零星的深草点
      }
    } else {
      // 土侧：贴边做深浅过渡（渐变保留），但用 3×2 区块噪声打散，
      // 不再整圈刷成一条笔直暗带——边缘和草侧一样有粗有细。
      const cl = hash(Math.floor(x / 3), Math.floor(y / 2), 97);
      if (d === 1) {
        if (cl < 0.72) setpx(out, x, y, DIRT_SHADOW);        // 大部分贴边压暗
        else if (r < 0.30) setpx(out, x, y, DIRT_SPEC);      // 少量亮斑打碎直边
      } else if (d === 2) {
        if (r < 0.55) setpx(out, x, y, dBase.map(v2 => Math.round(v2 * 0.94)));
        else if (cl > 0.88) setpx(out, x, y, DIRT_SPEC);
      }
    }
  }
  // 外溢的草叶：多半画成草色，少数点成土里的亮斑，避免排成一排
  for (const [x, y, q] of spill) {
    if (q < 0.62) setpx(out, x, y, GRASS_FRINGE);
    else if (q < 0.80) setpx(out, x, y, GRASS_EDGE);
  }
  return out;
}

// ---------------------------------------------------------------- 输出 4×4 图集
const atlasOut = { W: TW * 4, H: TH * 4, p: Buffer.alloc(TW * 4 * TH * 4 * 4) };
for (let m = 0; m < 16; m++) {
  const t = buildTile(m);
  const ox = (m % 4) * TW, oy = Math.floor(m / 4) * TH;
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const si = (y * TW + x) * 4, di = ((oy + y) * atlasOut.W + (ox + x)) * 4;
    for (let k = 0; k < 4; k++) atlasOut.p[di + k] = t.p[si + k];
  }
}
fs.writeFileSync(outPath, L.encodePNG(atlasOut.W, atlasOut.H, atlasOut.p));

// 放大对照表（4×），按掩码顺序
const K = 4;
const sheet = L.canvas(atlasOut.W * K, atlasOut.H * K, [16, 18, 16]);
L.blit(sheet, L.scale(atlasOut, K), 0, 0);
fs.writeFileSync('render/dual_atlas_' + (FLAT ? 'flat' : 'hand') + '.png', L.encodePNG(sheet.W, sheet.H, sheet.p));
console.log(`wrote ${outPath} (${atlasOut.W}×${atlasOut.H})  ${FLAT ? '[硬切]' : '[手绘过渡]'}  土=${dirtPath}`);
console.log('wrote render/dual_atlas_' + (FLAT ? 'flat' : 'hand') + '.png (' + sheet.W + '×' + sheet.H + ')  4× 放大');

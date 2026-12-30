// 生成「双网格 16 块」图集：草地 + 黄土地（草压土 + 细颗粒深黄土过渡）
//
// 与 tools/gen_dual_hand.js（草+暗泥土）同一套几何与掩码：
//   一块 64×32 菱形拆成 4 块 32×16 半菱形（上/右/下/左），
//   分别属于共用该顶点的 4 个逻辑格；位=1 取草，位=0 取黄土。
//   掩码 m 放图集 (m%4, m/4)，与 GDScript 试验田 scripts/dual_grid_test.gd 一致。
//
// 2026-12-26 用户口径：
//   黄土地主体取 assets/raw/huangtu1.png 的 64×32 菱形（变体 0 左上，即项目黄土1）；
//   草地与黄土地连接处，黄土侧用「深色的黄土地」做过渡，不再沿用暗泥土的灰棕阴影。
//   12-26 修订：草地底仍用 tiles_ground.png (0,3)，错位混搭 tiles_grass_new / user_grass_64_v2
//   的小草簇打散重复感；黄土地改用纯主色（不加斑点），草地交界处的深黄土过渡带加多、保持细颗粒。
//
// 用法：node tools/gen_dual_grass_huangtu.js [--variant=0|1|2] [--flat] [--out=assets/xxx.png]
const L = require('./png_lib.js');
const fs = L.fs;

const TW = 64, TH = 32;
const argv = process.argv.slice(2);
const opt = (key, def) => {
  const p = argv.find(a => a.startsWith('--' + key + '='));
  return p ? p.slice(key.length + 3) : def;
};
const VARIANT = parseInt(opt('variant', '0'), 10);   // huangtu1.png 内三个交错菱形
const FLAT = argv.includes('--flat');
const outPath = opt('out', 'assets/tiles_dual_grass_huangtu.png');
const previewPath = opt('preview', 'render/dual_grass_huangtu_4x.png');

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
function cutStrip(img, col) {
  const o = { W: TW, H: TH, p: Buffer.alloc(TW * TH * 4) };
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const si = (y * img.W + col * TW + x) * 4, di = (y * TW + x) * 4;
    for (let k = 0; k < 4; k++) o.p[di + k] = img.p[si + k];
  }
  return o;
}
function px(img, x, y) {
  const i = (y * TW + x) * 4;
  return [img.p[i], img.p[i + 1], img.p[i + 2], img.p[i + 3]];
}
function setRaw(img, x, y, c) {
  if (x < 0 || y < 0 || x >= TW || y >= TH) return;
  const i = (y * TW + x) * 4;
  img.p[i] = c[0]; img.p[i + 1] = c[1]; img.p[i + 2] = c[2]; img.p[i + 3] = c[3];
}

// 草地底色（tiles_ground / tiles_grass_new 均为此色）
const GRASS_BASE = [108, 149, 85];
const isGrassBase = c => c[3] && Math.abs(c[0] - 108) < 3 && Math.abs(c[1] - 149) < 3 && Math.abs(c[2] - 85) < 3;
// user_grass_64_v2 底色不同，单独判定
const isUserGrassBase = c => c[3] && Math.abs(c[0] - 86) < 3 && Math.abs(c[1] - 142) < 3 && Math.abs(c[2] - 61) < 3;

// 提取一块草地瓦片里的小草簇（8 连通的非底色像素块）
function tuftClusters(img, isBase) {
  const mark = new Uint8Array(TW * TH);
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const c = px(img, x, y);
    if (c[3] && !isBase(c)) mark[y * TW + x] = 1;
  }
  const seen = new Uint8Array(TW * TH), out = [];
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const idx = y * TW + x;
    if (!mark[idx] || seen[idx]) continue;
    const q = [[x, y]], cells = [];
    seen[idx] = 1;
    while (q.length) {
      const [cx, cy] = q.pop();
      cells.push([cx, cy, px(img, cx, cy)]);
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
        if (!dx && !dy) continue;
        const nx = cx + dx, ny = cy + dy;
        if (nx < 0 || ny < 0 || nx >= TW || ny >= TH) continue;
        const ni = ny * TW + nx;
        if (mark[ni] && !seen[ni]) { seen[ni] = 1; q.push([nx, ny]); }
      }
    }
    if (cells.length <= 14) out.push(cells);
  }
  return out;
}

// 草地成品：以 tiles_ground(0,3) 的底色为底，混搭原草与其他草地的小草簇
// 2~3 处小密区聚簇 + 大片留白 + 零星几簇 → 整体减量且有疏有密
function buildGrass() {
  const src = cutAtlas(0, 3);
  const grassNew = L.decodePNG('assets/tiles_grass_new.png');
  const userGrass = L.decodePNG('assets/raw/user_grass_64_v2.png');
  const donors = [
    ...tuftClusters(src, isGrassBase),
    ...tuftClusters(cutStrip(grassNew, 1), isGrassBase),
    ...tuftClusters(cutStrip(grassNew, 2), isGrassBase),
    ...tuftClusters(cutStrip(grassNew, 4), isGrassBase),
    ...tuftClusters(cutStrip(grassNew, 6), isGrassBase),
    ...tuftClusters(userGrass, isUserGrassBase),
  ];
  // 稳定打乱供体顺序，让各来源的小草交错出现
  donors.sort((a, b) => hash(a[0][0], a[0][1], 13) - hash(b[0][0], b[0][1], 13));

  // 菱形内的小密区（椭圆），其余大片保持空草
  const PATCHES = [
    { x: 19, y: 13, rx: 10, ry: 5 },
    { x: 45, y: 18, rx: 9, ry: 5 },
    { x: 32, y: 24, rx: 5, ry: 3 },
  ];
  const inPatch = (x, y, p) => ((x - p.x) / p.rx) ** 2 + ((y - p.y) / p.ry) ** 2 <= 1.0;

  // 纯底色菱形 + 占用图（菱形外沿 1px 内不放小草，避免贴边被裁）
  const base = { W: TW, H: TH, p: Buffer.alloc(TW * TH * 4) };
  const occ = new Uint8Array(TW * TH);
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const c = px(src, x, y);
    if (!c[3]) { occ[y * TW + x] = 2; continue; }
    setRaw(base, x, y, [GRASS_BASE[0], GRASS_BASE[1], GRASS_BASE[2], 255]);
    let edge = false;
    for (let dy = -1; dy <= 1 && !edge; dy++) for (let dx = -1; dx <= 1; dx++) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || ny < 0 || nx >= TW || ny >= TH || !px(src, nx, ny)[3]) { edge = true; break; }
    }
    if (edge) occ[y * TW + x] = 2;
  }
  const free = (x, y, dense) => {
    if (x < 0 || y < 0 || x >= TW || y >= TH || occ[y * TW + x]) return false;
    if (dense) return true;      // 密区内允许簇挨簇，形成成片密草
    for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) { // 疏区 3×3 留白
      const nx = x + dx, ny = y + dy;
      if (nx >= 0 && ny >= 0 && nx < TW && ny < TH && occ[ny * TW + nx] === 1) return false;
    }
    return true;
  };

  let placed = 0, tuftPx = 0, lone = 0;
  const BUDGET = 56, LONE_MAX = 3;
  for (let d = 0; d < donors.length && tuftPx < BUDGET; d++) {
    const cells = donors[d];
    if (tuftPx + cells.length > BUDGET + 4) continue;
    const isLone = lone < LONE_MAX && hash(d, 0, 809) < 0.22;
    const p = PATCHES[Math.floor(hash(d, 1, 701) * PATCHES.length)];
    let ok = false;
    for (let attempt = 0; attempt < 40 && !ok; attempt++) {
      let dx, dy;
      if (isLone) {
        dx = Math.floor(hash(d, attempt, 201) * 55) - 27;
        dy = Math.floor(hash(d, attempt, 307) * 25) - 12;
        if (PATCHES.some(q => inPatch(32 + dx, 16 + dy, q))) continue;
      } else {
        dx = Math.floor(hash(d, attempt, 201) * (p.rx * 2 + 1)) - p.rx;
        dy = Math.floor(hash(d, attempt, 307) * (p.ry * 2 + 1)) - p.ry;
      }
      let valid = true;
      for (const [x, y] of cells) {
        const nx = x + dx, ny = y + dy;
        if (!isLone && !inPatch(nx, ny, p)) { valid = false; break; }
        if (!free(nx, ny, !isLone)) { valid = false; break; }
      }
      if (!valid) continue;
      for (const [x, y, c] of cells) {
        setRaw(base, x + dx, y + dy, c);
        occ[(y + dy) * TW + (x + dx)] = 1;
      }
      ok = true; placed++; tuftPx += cells.length;
      if (isLone) lone++;
    }
  }
  return { img: base, added: placed, tuftPx, lone };
}

// 主体黄土地：纯主色菱形（不加任何斑点），保留 huangtu1.png 的菱形轮廓/alpha
function buildHuangtu() {
  const src = L.decodePNG('assets/raw/huangtu1.png');
  const ORIGINS = [[0, 0], [64, 0], [32, 32]];
  const [ox, oy] = ORIGINS[VARIANT] || ORIGINS[0];
  const img = { W: TW, H: TH, p: Buffer.alloc(TW * TH * 4) };
  const base = [183, 151, 104];
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const si = ((oy + y) * src.W + (ox + x)) * 4;
    if (src.p[si + 3]) setRaw(img, x, y, [base[0], base[1], base[2], 255]);
  }
  return img;
}

const grassResult = buildGrass();
const grass = grassResult.img;
const huangtu = buildHuangtu();

// 草的两个强调色（取自素材：深草 43,80,33 / 中草 39,101,33）
const GRASS_EDGE = [43, 80, 33];
const GRASS_FRINGE = [39, 101, 33];
// 黄土主色 (183,151,104)；过渡用「深色的黄土地」两级色，保持暖黄土色相而非灰棕泥土
const HUANGTU_EDGE = [132, 102, 64];    // 贴边深黄土
const HUANGTU_MID = [158, 128, 86];     // 往外一圈中深黄土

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
    const src = ((m >> b) & 1) ? grass : huangtu;
    const si = (y * TW + x) * 4, di = (y * TW + x) * 4;
    for (let k = 0; k < 4; k++) out.p[di + k] = src.p[si + k];
  }
  if (FLAT) return out;

  // 2) 手绘过渡：草侧压深 + 细草叶外溢；黄土侧细颗粒深黄土过渡
  const mat = new Int8Array(TW * TH);     // 1=草 0=黄土 -1=空
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const i = (y * TW + x) * 4;
    if (!out.p[i + 3]) { mat[y * TW + x] = -1; continue; }
    mat[y * TW + x] = (m >> subOf(x, y)) & 1;
  }
  const N4 = [[0, -1], [1, 0], [0, 1], [-1, 0]];
  // depth: 1 = 紧贴异材质, 2/3 = 往外逐圈扩散（黄土侧加深过渡带用）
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
  let prev = depth;
  for (let ring = 2; ring <= 3; ring++) {
    const next = prev.slice();
    for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
      if (prev[y * TW + x] !== 0) continue;
      for (const [dx, dy] of N4) {
        const nx = x + dx, ny = y + dy;
        if (nx < 0 || ny < 0 || nx >= TW || ny >= TH) continue;
        if (prev[ny * TW + nx] === ring - 1) { next[y * TW + x] = ring; break; }
      }
    }
    prev = next;
  }
  const depthN = prev;
  const spill = [];
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const v = mat[y * TW + x];
    if (v < 0) continue;
    const d = depthN[y * TW + x];
    if (!d) continue;
    const r = hash(x, y, 41);
    // 2×1 细颗粒噪声，过渡带加多但不出现大块斑点
    const cl = hash(Math.floor(x / 2), y, 71 + v * 26);
    if (v === 1) {
      if (d === 1) {
        if (cl < 0.72) setpx(out, x, y, GRASS_EDGE);
        if (r > 0.74) {
          for (const [dx, dy] of N4) {
            const nx = x + dx, ny = y + dy;
            if (nx < 0 || ny < 0 || nx >= TW || ny >= TH) continue;
            if (mat[ny * TW + nx] === 0) spill.push([nx, ny, hash(nx, ny, 61)]);
          }
        }
      } else if (d === 2 && r < 0.10) {
        setpx(out, x, y, GRASS_FRINGE);
      }
    } else {
      // 黄土侧：三圈细颗粒深黄土过渡，贴边密、向外渐淡
      if (d === 1) {
        setpx(out, x, y, cl < 0.94 ? HUANGTU_EDGE : HUANGTU_MID);
      } else if (d === 2) {
        setpx(out, x, y, cl < 0.68 ? HUANGTU_EDGE : HUANGTU_MID);
      } else if (d === 3 && r < 0.42) {
        setpx(out, x, y, HUANGTU_MID);
      }
    }
  }
  // 外溢的草叶落在黄土上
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
  const ox2 = (m % 4) * TW, oy2 = Math.floor(m / 4) * TH;
  for (let y = 0; y < TH; y++) for (let x = 0; x < TW; x++) {
    const si = (y * TW + x) * 4, di = ((oy2 + y) * atlasOut.W + (ox2 + x)) * 4;
    for (let k = 0; k < 4; k++) atlasOut.p[di + k] = t.p[si + k];
  }
}
fs.writeFileSync(outPath, L.encodePNG(atlasOut.W, atlasOut.H, atlasOut.p));

// 4× 放大对照图
const K = 4;
const sheet = L.canvas(atlasOut.W * K, atlasOut.H * K, [16, 18, 16]);
L.blit(sheet, L.scale(atlasOut, K), 0, 0);
fs.writeFileSync(previewPath, L.encodePNG(sheet.W, sheet.H, sheet.p));
console.log(`wrote ${outPath} (${atlasOut.W}×${atlasOut.H})  ${FLAT ? '[硬切]' : '[细颗粒深黄土过渡]'}  huangtu1 variant=${VARIANT}  混搭小草簇=${grassResult.added}  小草像素=${grassResult.tuftPx}`);
console.log(`wrote ${previewPath} (${sheet.W}×${sheet.H})  4× 放大`);

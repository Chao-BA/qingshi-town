// 主角精灵图集后处理：
// 1. 读取 AI 生成的 5列×4行 白底图集
// 2. 按投影自动切分行列带，取每行前 4 帧（丢弃第 5 列与右下角水印）
// 3. 边缘泛洪抠白底（内部封闭白色保留）→ 硬 alpha
// 4. 盒式采样整体缩小到目标高度 → 调色板量化（硬像素、去抗锯齿）
// 5. 逐帧裁边、脚底对齐同一基线、水平居中 → 合成 4朝向×4帧 图集
// 输出 assets/hero_sheet.png（1x）+ render/hero_preview.png（4x 预览）+ assets/hero_sheet.json
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const SRC = process.argv[2] || 'assets/raw/等轴2_1菱形透视的像素角色精灵图集_16个姿势排成整齐的4_2026-11-14T09-18-20.png';
const OUT_SHEET = 'assets/hero_sheet.png';
const OUT_META = 'assets/hero_sheet.json';
const OUT_PREVIEW = 'render/hero_preview.png';
const TARGET_H = 26;          // 目标角色最高帧高度（基础像素）
const PALETTE_SIZE = 48;      // 调色板颜色数（硬像素）

// ---------- PNG 解码 ----------
function readPNG(p) {
  const b = fs.readFileSync(p);
  let o = 8, w = 0, h = 0, ct = 0;
  const idat = [];
  while (o < b.length) {
    const len = b.readUInt32BE(o);
    const type = b.toString('ascii', o + 4, o + 8);
    const data = b.slice(o + 8, o + 8 + len);
    if (type === 'IHDR') { w = data.readUInt32BE(0); h = data.readUInt32BE(4); ct = data[9]; }
    if (type === 'IDAT') idat.push(data);
    o += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const ch = ct === 6 ? 4 : 3;
  const stride = w * ch;
  const out = Buffer.alloc(w * h * ch);
  let pos = 0;
  for (let y = 0; y < h; y++) {
    const f = raw[pos++];
    const line = raw.slice(pos, pos + stride); pos += stride;
    for (let x = 0; x < stride; x++) {
      const a = x >= ch ? out[y * w * ch + x - ch] : 0;
      const bb = y > 0 ? out[(y - 1) * w * ch + x] : 0;
      const c = x >= ch && y > 0 ? out[(y - 1) * w * ch + x - ch] : 0;
      let v = line[x];
      if (f === 1) v += a;
      else if (f === 2) v += bb;
      else if (f === 3) v += (a + bb) >> 1;
      else if (f === 4) {
        const pp = a + bb - c;
        const pa = Math.abs(pp - a), pb = Math.abs(pp - bb), pc = Math.abs(pp - c);
        v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? bb : c);
      }
      out[y * w * ch + x] = v & 255;
    }
  }
  return { w, h, ch, data: out };
}

// ---------- PNG 编码 ----------
const CRC_TABLE = (() => {
  const t = new Int32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    t[n] = c;
  }
  return t;
})();
function crc32(b) {
  let c = -1;
  for (let i = 0; i < b.length; i++) c = CRC_TABLE[(c ^ b[i]) & 0xff] ^ (c >>> 8);
  return (c ^ -1) >>> 0;
}
function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const t = Buffer.from(type, 'ascii');
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([t, data])));
  return Buffer.concat([len, t, data, crc]);
}
function encodePNG(w, h, rgba) {
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (w * 4 + 1)] = 0;
    rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; ihdr[9] = 6;
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

// ---------- 主流程 ----------
const img = readPNG(SRC);
const { w: W, h: H, ch, data } = img;
const A = (x, y) => (y * W + x) * ch;

function isBg(x, y) {
  const i = A(x, y);
  const r = data[i], g = data[i + 1], b = data[i + 2];
  const mx = Math.max(r, g, b), mn = Math.min(r, g, b);
  // 泛洪用宽松阈值：吃掉角色边缘与白底混合的抗锯齿像素
  return r > 205 && g > 205 && b > 205 && (mx - mn) < 30;
}

// 行/列带检测（投影）
function findBands(total, proj, minGap, minSize) {
  const bands = [];
  let s = -1;
  for (let i = 0; i < total; i++) {
    const on = proj[i] > 2;
    if (on && s < 0) s = i;
    if ((!on || i === total - 1) && s >= 0) {
      const e = on ? i : i - 1;
      if (e - s + 1 >= minSize) bands.push([s, e]);
      s = -1;
    }
  }
  // 合并间距小于 minGap 的相邻带
  const merged = [];
  for (const b of bands) {
    if (merged.length && b[0] - merged[merged.length - 1][1] < minGap)
      merged[merged.length - 1][1] = b[1];
    else merged.push([...b]);
  }
  return merged;
}

const colProj = new Array(W).fill(0);
const rowProj = new Array(H).fill(0);
for (let y = 0; y < H; y++)
  for (let x = 0; x < W; x++)
    if (isBg(x, y) === false) { colProj[x]++; rowProj[y]++; }

const colBands = findBands(W, colProj, 12, 30);
const rowBands = findBands(H, rowProj, 12, 30);
console.log('列带:', colBands.map(b => b.join('~')).join(' '));
console.log('行带:', rowBands.map(b => b.join('~')).join(' '));
if (colBands.length < 4 || rowBands.length < 4) {
  console.error('带检测不足 4，退出'); process.exit(1);
}

// 每个单元：边缘泛洪抠底 → 硬 alpha
function cutoutCell(x0, x1, y0, y1) {
  const cw = x1 - x0 + 1, chh = y1 - y0 + 1;
  const alpha = new Uint8Array(cw * chh); // 1 = 保留
  const q = [];
  for (let x = 0; x < cw; x++) {
    for (const y of [0, chh - 1]) {
      const gx = x0 + x, gy = y0 + y;
      if (isBg(gx, gy) && !alpha[y * cw + x]) { alpha[y * cw + x] = 2; q.push([x, y]); }
    }
  }
  for (let y = 0; y < chh; y++) {
    for (const x of [0, cw - 1]) {
      const gx = x0 + x, gy = y0 + y;
      if (isBg(gx, gy) && !alpha[y * cw + x]) { alpha[y * cw + x] = 2; q.push([x, y]); }
    }
  }
  while (q.length) {
    const [x, y] = q.pop();
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || ny < 0 || nx >= cw || ny >= chh) continue;
      const k = ny * cw + nx;
      if (alpha[k]) continue;
      if (isBg(x0 + nx, y0 + ny)) { alpha[k] = 2; q.push([nx, ny]); }
    }
  }
  let cnt = 0;
  for (let i = 0; i < alpha.length; i++) {
    if (alpha[i] === 2) alpha[i] = 0;
    else { alpha[i] = 1; cnt++; }
  }
  // 去孤立噪点：不透明且四邻全透明 → 删除
  for (let y = 0; y < chh; y++)
    for (let x = 0; x < cw; x++) {
      const k = y * cw + x;
      if (!alpha[k]) continue;
      const nb = [[1,0],[-1,0],[0,1],[0,-1]].every(([dx,dy]) => {
        const nx = x+dx, ny = y+dy;
        return nx<0||ny<0||nx>=cw||ny>=chh||!alpha[ny*cw+nx];
      });
      if (nb) { alpha[k] = 0; cnt--; }
    }
  // 只保留最大连通域（清除残留白色噪点块）
  const seen = new Uint8Array(cw * chh);
  let bestId = -1, bestSize = 0, compId = 0;
  const compSize = [];
  for (let y = 0; y < chh; y++)
    for (let x = 0; x < cw; x++) {
      const k = y * cw + x;
      if (!alpha[k] || seen[k]) continue;
      compId++;
      let size = 0;
      const q = [k];
      seen[k] = 1;
      while (q.length) {
        const cur = q.pop();
        size++;
        const cx = cur % cw, cy = (cur / cw) | 0;
        for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1],[1,1],[-1,1],[1,-1],[-1,-1]]) {
          const nx = cx + dx, ny = cy + dy;
          if (nx < 0 || ny < 0 || nx >= cw || ny >= chh) continue;
          const nk = ny * cw + nx;
          if (alpha[nk] && !seen[nk]) { seen[nk] = 1; q.push(nk); }
        }
      }
      compSize[compId] = size;
      if (size > bestSize) { bestSize = size; bestId = compId; }
    }
  // 第二遍：重新标记，只留最大域
  const seen2 = new Uint8Array(cw * chh);
  let id2 = 0;
  for (let y = 0; y < chh; y++)
    for (let x = 0; x < cw; x++) {
      const k = y * cw + x;
      if (!alpha[k] || seen2[k]) continue;
      id2++;
      const keep = id2 === bestId;
      const q = [k];
      seen2[k] = 1;
      while (q.length) {
        const cur = q.pop();
        if (!keep) alpha[cur] = 0;
        const cx = cur % cw, cy = (cur / cw) | 0;
        for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1],[1,1],[-1,1],[1,-1],[-1,-1]]) {
          const nx = cx + dx, ny = cy + dy;
          if (nx < 0 || ny < 0 || nx >= cw || ny >= chh) continue;
          const nk = ny * cw + nx;
          if (alpha[nk] && !seen2[nk]) { seen2[nk] = 1; q.push(nk); }
        }
      }
    }
  cnt = 0;
  for (let i = 0; i < alpha.length; i++) if (alpha[i]) cnt++;
  // 边界剥除：反复删除贴着透明区的亮色低饱和像素（清除奶白色抗锯齿光晕）
  for (let iter = 0; iter < 8; iter++) {
    const toKill = [];
    for (let y = 0; y < chh; y++)
      for (let x = 0; x < cw; x++) {
        const k = y * cw + x;
        if (!alpha[k]) continue;
        // 是否贴边
        let boundary = false;
        for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1],[1,1],[-1,1],[1,-1],[-1,-1]]) {
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= cw || ny >= chh || !alpha[ny * cw + nx]) { boundary = true; break; }
        }
        if (!boundary) continue;
        const i = A(x0 + x, y0 + y);
        const r = data[i], g = data[i + 1], b = data[i + 2];
        const mn = Math.min(r, g, b), mx = Math.max(r, g, b);
        if (mn > 140 && (mx - mn) < 80) toKill.push(k);
      }
    if (!toKill.length) break;
    for (const k of toKill) alpha[k] = 0;
  }
  cnt = 0;
  for (let i = 0; i < alpha.length; i++) if (alpha[i]) cnt++;
  // bbox（全局坐标，供 shrink 直接使用）
  let minX = 1e9, minY = 1e9, maxX = -1, maxY = -1;
  for (let y = 0; y < chh; y++)
    for (let x = 0; x < cw; x++)
      if (alpha[y * cw + x]) {
        const gx = x0 + x, gy = y0 + y;
        if (gx < minX) minX = gx; if (gx > maxX) maxX = gx;
        if (gy < minY) minY = gy; if (gy > maxY) maxY = gy;
      }
  return { x0, y0, x1, y1, alpha, cw, chh, bbox: { minX, minY, maxX, maxY }, px: cnt };
}

// 收集 4 行 × 前 4 列
const COLS = 4;
const frames = [];
for (let r = 0; r < 4; r++) {
  const [ry0, ry1] = rowBands[r];
  for (let c = 0; c < COLS; c++) {
    const [cx0, cx1] = colBands[c];
    frames.push(cutoutCell(cx0, cx1, ry0, ry1));
  }
}
console.log('切割完成，各帧不透明像素:', frames.map(f => f.px).join(','));

// 全局缩放：以最高帧为基准
const refH = Math.max(...frames.map(f => f.bbox.maxY - f.bbox.minY + 1));
const scale = TARGET_H / refH;
console.log('参考高度', refH, '缩放', scale.toFixed(4));

// 盒式采样缩小（含 alpha），返回 {w,h,rgba}
function shrink(f) {
  const { minX, minY, maxX, maxY } = f.bbox;
  const sw = maxX - minX + 1, sh = maxY - minY + 1;
  const dw = Math.max(1, Math.round(sw * scale));
  const dh = Math.max(1, Math.round(sh * scale));
  const out = Buffer.alloc(dw * dh * 4);
  for (let dy = 0; dy < dh; dy++) {
    const sy0 = minY + Math.floor(dy * sh / dh), sy1 = minY + Math.ceil((dy + 1) * sh / dh);
    for (let dx = 0; dx < dw; dx++) {
      const sx0 = minX + Math.floor(dx * sw / dw), sx1 = minX + Math.ceil((dx + 1) * sw / dw);
      let r = 0, g = 0, b = 0, n = 0;
      for (let sy = sy0; sy < sy1; sy++)
        for (let sx = sx0; sx < sx1; sx++) {
          const lx = sx - f.x0, ly = sy - f.y0;
          if (lx < 0 || ly < 0 || lx >= f.cw || ly >= f.chh) continue;
          if (!f.alpha[ly * f.cw + lx]) continue;
          const i = A(sx, sy);
          r += data[i]; g += data[i + 1]; b += data[i + 2]; n++;
        }
      const o = (dy * dw + dx) * 4;
      if (n >= 1) {
        out[o] = Math.round(r / n); out[o + 1] = Math.round(g / n);
        out[o + 2] = Math.round(b / n); out[o + 3] = 255;
      }
    }
  }
  return { w: dw, h: dh, rgba: out };
}

const small = frames.map(shrink);
frames.forEach((f, i) => {
  let c = 0;
  for (let k = 0; k < small[i].w * small[i].h; k++) if (small[i].rgba[k * 4 + 3]) c++;
  console.log('frame', i, 'shrink', small[i].w + 'x' + small[i].h, 'opaque', c);
});

// 中位切分调色板
function medianCut(pixels, k) {
  if (pixels.length <= k) return pixels.slice();
  let boxes = [pixels];
  while (boxes.length < k) {
    let bi = -1, brange = -1, bch = 0;
    boxes.forEach((bx, i) => {
      if (bx.length < 2) return;
      for (let c = 0; c < 3; c++) {
        let mn = 255, mx = 0;
        for (const p of bx) { mn = Math.min(mn, p[c]); mx = Math.max(mx, p[c]); }
        if (mx - mn > brange) { brange = mx - mn; bi = i; bch = c; }
      }
    });
    if (bi < 0 || brange <= 0) break;
    const bx = boxes[bi].slice().sort((p, q) => p[bch] - q[bch]);
    const mid = bx.length >> 1;
    boxes.splice(bi, 1, bx.slice(0, mid), bx.slice(mid));
  }
  return boxes.map(bx => {
    let r = 0, g = 0, b = 0;
    for (const p of bx) { r += p[0]; g += p[1]; b += p[2]; }
    const n = bx.length;
    return [Math.round(r / n), Math.round(g / n), Math.round(b / n)];
  });
}

const allCols = [];
for (const f of small)
  for (let i = 0; i < f.w * f.h; i++)
    if (f.rgba[i * 4 + 3]) allCols.push([f.rgba[i * 4], f.rgba[i * 4 + 1], f.rgba[i * 4 + 2]]);
const palette = medianCut(allCols, PALETTE_SIZE);
console.log('调色板色数:', palette.length);

function snap(f) {
  const out = Buffer.alloc(f.w * f.h * 4);
  for (let i = 0; i < f.w * f.h; i++) {
    const o = i * 4;
    if (!f.rgba[o + 3]) continue;
    let best = 0, bd = 1e9;
    for (let pi = 0; pi < palette.length; pi++) {
      const p = palette[pi];
      const dr = f.rgba[o] - p[0], dg = f.rgba[o + 1] - p[1], db = f.rgba[o + 2] - p[2];
      const d = dr * dr * 2 + dg * dg * 3 + db * db;
      if (d < bd) { bd = d; best = pi; }
    }
    out[o] = palette[best][0]; out[o + 1] = palette[best][1];
    out[o + 2] = palette[best][2]; out[o + 3] = 255;
  }
  return { w: f.w, h: f.h, rgba: out };
}

const hard = small.map(snap);

// 合成：脚底对齐基线、水平居中
const cellW = Math.max(...hard.map(f => f.w)) + 2;
const cellH = Math.max(...hard.map(f => f.h)) + 2;
console.log('单元尺寸', cellW, 'x', cellH, '→ 图集', cellW * 4, 'x', cellH * 4);

const sheetW = cellW * COLS, sheetH = cellH * 4;
const sheet = Buffer.alloc(sheetW * sheetH * 4);
const meta = { cellW, cellH, rows: ['down_left', 'down_right', 'up_left', 'up_right'], cols: 4 };
hard.forEach((f, idx) => {
  const row = Math.floor(idx / COLS), col = idx % COLS;
  const ox = col * cellW + Math.floor((cellW - f.w) / 2);
  const oy = (row + 1) * cellH - f.h; // 脚底贴基线（单元底边内缩1px）
  for (let y = 0; y < f.h; y++)
    for (let x = 0; x < f.w; x++) {
      const si = ((oy + y) * sheetW + ox + x) * 4;
      const fi = (y * f.w + x) * 4;
      sheet[si] = f.rgba[fi]; sheet[si + 1] = f.rgba[fi + 1];
      sheet[si + 2] = f.rgba[fi + 2]; sheet[si + 3] = f.rgba[fi + 3];
    }
});
for (let r = 0; r < 4; r++) {
  let c = 0;
  for (let y = r * cellH; y < (r + 1) * cellH; y++)
    for (let x = 0; x < sheetW; x++) {
      const i = (y * sheetW + x) * 4;
      if (sheet[i + 3]) c++;
    }
  console.log('sheet row', r, 'opaque', c);
}
fs.writeFileSync(OUT_SHEET, encodePNG(sheetW, sheetH, sheet));
fs.writeFileSync(OUT_META, JSON.stringify(meta, null, 2));

// 4x 最近邻预览（灰底）
const Z = 4;
const pw = sheetW * Z, ph = sheetH * Z;
const prev = Buffer.alloc(pw * ph * 4);
for (let y = 0; y < ph; y++)
  for (let x = 0; x < pw; x++) {
    const i = (y * pw + x) * 4;
    const checker = ((x >> 3) + (y >> 3)) & 1;
    prev[i] = checker ? 96 : 80; prev[i + 1] = checker ? 96 : 80; prev[i + 2] = checker ? 96 : 80; prev[i + 3] = 255;
  }
for (let y = 0; y < sheetH; y++)
  for (let x = 0; x < sheetW; x++) {
    const si = (y * sheetW + x) * 4;
    if (!sheet[si + 3]) continue;
    for (let dy = 0; dy < Z; dy++)
      for (let dx = 0; dx < Z; dx++) {
        const pi = ((y * Z + dy) * pw + x * Z + dx) * 4;
        prev[pi] = sheet[si]; prev[pi + 1] = sheet[si + 1]; prev[pi + 2] = sheet[si + 2]; prev[pi + 3] = 255;
      }
  }
fs.writeFileSync(OUT_PREVIEW, encodePNG(pw, ph, prev));
console.log('完成 →', OUT_SHEET, OUT_META, OUT_PREVIEW);

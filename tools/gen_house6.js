// 2×6 民居贴图后处理：
// 1. 去红模板线（基座图）——阈值+膨胀
// 2. 去蓝屋檐参考线（两张图）——垂直就近补色（防墙面破洞）
// 3. 边缘泛洪抠白底 → 硬 alpha
// 4. 裁边 + 测量：基座菱形 W/S/E 角、墙顶前角；屋顶檐口 W/S/E 角
// 输出 assets/house6_base.png / assets/house6_roof.png + 测量 JSON
const fs = require('fs');
const zlib = require('zlib');

function readPNG(p) {
  const b = fs.readFileSync(p);
  let o = 8, W = 0, H = 0, ct = 0;
  const idat = [];
  while (o < b.length) {
    const len = b.readUInt32BE(o);
    const type = b.toString('ascii', o + 4, o + 8);
    const d = b.slice(o + 8, o + 8 + len);
    if (type === 'IHDR') { W = d.readUInt32BE(0); H = d.readUInt32BE(4); ct = d[9]; }
    if (type === 'IDAT') idat.push(d);
    o += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const ch = ct === 6 ? 4 : 3;
  const stride = W * ch;
  const out = Buffer.alloc(W * H * ch);
  let pos = 0;
  for (let y = 0; y < H; y++) {
    const f = raw[pos++];
    const line = raw.slice(pos, pos + stride); pos += stride;
    for (let x = 0; x < stride; x++) {
      const a = x >= ch ? out[y * W * ch + x - ch] : 0;
      const bb = y > 0 ? out[(y - 1) * W * ch + x] : 0;
      const c = x >= ch && y > 0 ? out[(y - 1) * W * ch + x - ch] : 0;
      let v = line[x];
      if (f === 1) v += a; else if (f === 2) v += bb; else if (f === 3) v += (a + bb) >> 1;
      else if (f === 4) { const pp = a + bb - c; const pa = Math.abs(pp - a), pb = Math.abs(pp - bb), pc = Math.abs(pp - c); v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? bb : c); }
      out[y * W * ch + x] = v & 255;
    }
  }
  let rgba;
  if (ch === 4) rgba = out;
  else {
    rgba = Buffer.alloc(W * H * 4);
    for (let i = 0; i < W * H; i++) {
      rgba[i * 4] = out[i * 3]; rgba[i * 4 + 1] = out[i * 3 + 1]; rgba[i * 4 + 2] = out[i * 3 + 2]; rgba[i * 4 + 3] = 255;
    }
  }
  return { w: W, h: H, rgba };
}

const CRC_TABLE = (() => {
  const t = new Int32Array(256);
  for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c; }
  return t;
})();
function crc32(b) { let c = -1; for (let i = 0; i < b.length; i++) c = CRC_TABLE[(c ^ b[i]) & 0xff] ^ (c >>> 8); return (c ^ -1) >>> 0; }
function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const t = Buffer.from(type, 'ascii');
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(Buffer.concat([t, data])));
  return Buffer.concat([len, t, data, crc]);
}
function encodePNG(w, h, rgba) {
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) { raw[y * (w * 4 + 1)] = 0; rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4); }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  return Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

// ---------- 处理函数 ----------
function dered(img) {
  const { w, h, rgba } = img;
  const mask = new Uint8Array(w * h);
  for (let i = 0; i < w * h; i++) {
    const o = i * 4;
    const r = rgba[o], g = rgba[o + 1], b = rgba[o + 2];
    if (r > 150 && r - g > 55 && r - b > 55) mask[i] = 1;
  }
  // 膨胀 2 轮（只吃亮色邻居，避免啃深色木料）
  for (let it = 0; it < 2; it++) {
    const add = [];
    for (let y = 0; y < h; y++)
      for (let x = 0; x < w; x++) {
        const k = y * w + x;
        if (mask[k]) continue;
        const o = k * 4;
        if (rgba[o + 3] === 0) continue;
        const r = rgba[o], g = rgba[o + 1], b = rgba[o + 2];
        const bright = r > 140 && g > 100;
        let near = false;
        for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1],[1,1],[-1,1],[1,-1],[-1,-1]]) {
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          if (mask[ny * w + nx]) { near = true; break; }
        }
        if (near && bright) add.push(k);
      }
    for (const k of add) mask[k] = 1;
  }
  let n = 0;
  for (let i = 0; i < w * h; i++) if (mask[i]) { rgba[i * 4 + 3] = 0; n++; }
  return n;
}

function isBlue(r, g, b) { return b > 135 && b - r > 30 && b - g > 20; }

function deblue(img) {
  const { w, h, rgba } = img;
  const mask = new Uint8Array(w * h);
  for (let i = 0; i < w * h; i++) {
    const o = i * 4;
    if (rgba[o + 3] === 0) continue;
    if (isBlue(rgba[o], rgba[o + 1], rgba[o + 2])) mask[i] = 1;
  }
  // 膨胀 1 轮吃 AA 边
  const add = [];
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      const k = y * w + x;
      if (mask[k]) continue;
      const o = k * 4;
      if (rgba[o + 3] === 0) continue;
      let near = false;
      for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1]]) {
        const nx = x + dx, ny = y + dy;
        if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
        if (mask[ny * w + nx]) { near = true; break; }
      }
      if (near) add.push(k);
    }
  for (const k of add) mask[k] = 1;
  // 垂直就近补色（先上后下）
  let n = 0;
  for (let x = 0; x < w; x++) {
    for (let y = 0; y < h; y++) {
      const k = y * w + x;
      if (!mask[k]) continue;
      let src = -1;
      for (let d = 1; d < 40; d++) {
        if (y - d >= 0 && !mask[(y - d) * w + x] && rgba[((y - d) * w + x) * 4 + 3] > 0) { src = (y - d) * w + x; break; }
        if (y + d < h && !mask[(y + d) * w + x] && rgba[((y + d) * w + x) * 4 + 3] > 0) { src = (y + d) * w + x; break; }
      }
      const o = k * 4;
      if (src >= 0) {
        rgba[o] = rgba[src * 4]; rgba[o + 1] = rgba[src * 4 + 1]; rgba[o + 2] = rgba[src * 4 + 2];
      } else rgba[o + 3] = 0;
      n++;
    }
  }
  return n;
}

function floodCutout(img) {
  const { w, h, rgba } = img;
  const bg = new Uint8Array(w * h);
  const isBg = (x, y) => {
    const o = (y * w + x) * 4;
    const r = rgba[o], g = rgba[o + 1], b = rgba[o + 2];
    const mx = Math.max(r, g, b), mn = Math.min(r, g, b);
    return r > 215 && g > 215 && b > 215 && (mx - mn) < 22;
  };
  const q = [];
  for (let x = 0; x < w; x++) for (const y of [0, h - 1]) if (isBg(x, y) && !bg[y * w + x]) { bg[y * w + x] = 1; q.push([x, y]); }
  for (let y = 0; y < h; y++) for (const x of [0, w - 1]) if (isBg(x, y) && !bg[y * w + x]) { bg[y * w + x] = 1; q.push([x, y]); }
  while (q.length) {
    const [x, y] = q.pop();
    for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1]]) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
      const k = ny * w + nx;
      if (bg[k]) continue;
      if (isBg(nx, ny)) { bg[k] = 1; q.push([nx, ny]); }
    }
  }
  for (let i = 0; i < w * h; i++) if (bg[i]) rgba[i * 4 + 3] = 0;
  // 硬 alpha
  for (let i = 0; i < w * h; i++) if (rgba[i * 4 + 3] > 0) rgba[i * 4 + 3] = 255;
  // 最大连通域
  const seen = new Uint8Array(w * h);
  let best = -1, bestSize = 0;
  const ids = new Int32Array(w * h);
  let idc = 0;
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      const k = y * w + x;
      if (!rgba[k * 4 + 3] || seen[k]) continue;
      idc++;
      let size = 0;
      const q2 = [k]; seen[k] = 1;
      while (q2.length) {
        const cur = q2.pop();
        size++;
        const cx = cur % w, cy = (cur / w) | 0;
        for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1],[1,1],[-1,1],[1,-1],[-1,-1]]) {
          const nx = cx + dx, ny = cy + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          const nk = ny * w + nx;
          if (rgba[nk * 4 + 3] && !seen[nk]) { seen[nk] = 1; q2.push(nk); }
        }
      }
      ids[k] = idc;
      if (size > bestSize) { bestSize = size; best = idc; }
    }
  for (let i = 0; i < w * h; i++)
    if (rgba[i * 4 + 3] && ids[i] !== 0 && ids[i] !== best) rgba[i * 4 + 3] = 0;
}

function trim(img) {
  const { w, h, rgba } = img;
  let minX = w, minY = h, maxX = -1, maxY = -1;
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++)
      if (rgba[(y * w + x) * 4 + 3]) {
        if (x < minX) minX = x; if (x > maxX) maxX = x;
        if (y < minY) minY = y; if (y > maxY) maxY = y;
      }
  const nw = maxX - minX + 1, nh = maxY - minY + 1;
  const out = Buffer.alloc(nw * nh * 4);
  for (let y = 0; y < nh; y++)
    for (let x = 0; x < nw; x++) {
      const si = ((y + minY) * w + x + minX) * 4;
      const di = (y * nw + x) * 4;
      out[di] = rgba[si]; out[di + 1] = rgba[si + 1]; out[di + 2] = rgba[si + 2]; out[di + 3] = rgba[si + 3];
    }
  return { w: nw, h: nh, rgba: out, offX: minX, offY: minY };
}

// 底部轮廓测量：每列最低不透明 y；找 S(最低点)、W(最左)、E(最右)
function measureBottom(img) {
  const { w, h, rgba } = img;
  const bottom = new Array(w).fill(-1);
  for (let x = 0; x < w; x++)
    for (let y = h - 1; y >= 0; y--)
      if (rgba[(y * w + x) * 4 + 3]) { bottom[x] = y; break; }
  let sx = -1, syMax = -1, wx = -1, ex = -1;
  for (let x = 0; x < w; x++) {
    if (bottom[x] < 0) continue;
    if (bottom[x] > syMax) { syMax = bottom[x]; sx = x; }
    if (wx < 0) wx = x;
    ex = x;
  }
  // 顶部轮廓（每列最高不透明 y）→ 前角 = 顶轮廓最低点
  const top = new Array(w).fill(-1);
  for (let x = 0; x < w; x++)
    for (let y = 0; y < h; y++)
      if (rgba[(y * w + x) * 4 + 3]) { top[x] = y; break; }
  let ftx = -1, ftyMax = -1;
  for (let x = 0; x < w; x++) {
    if (top[x] < 0) continue;
    if (top[x] > ftyMax) { ftyMax = top[x]; ftx = x; }
  }
  return { S: [sx, syMax], W: [wx, bottom[wx]], E: [ex, bottom[ex]], topFront: [ftx, ftyMax] };
}

// ---------- 主流程 ----------
const files = {
  base: 'assets/raw/以参考图的红色菱形为房屋地基的精确几何基准_在菱形上画一栋等_2026-11-14T09-55-27.png',
  roof: 'assets/raw/以参考图的红色菱形为几何基准_只画一栋等距2_1像素风国风民_2026-11-14T09-55-44.png',
};
const result = {};
for (const [key, path] of Object.entries(files)) {
  const img = readPNG(path);
  const nRed = dered(img);
  const nBlue = deblue(img);
  floodCutout(img);
  const t = trim(img);
  const m = measureBottom(t);
  result[key] = { size: [t.w, t.h], off: [t.offX, t.offY], ...m, dered: nRed, deblue: nBlue };
  const out = key === 'base' ? 'assets/house6_base.png' : 'assets/house6_roof.png';
  fs.writeFileSync(out, encodePNG(t.w, t.h, t.rgba));
  console.log(key, '->', out, t.w + 'x' + t.h, 'dered', nRed, 'deblue', nBlue);
  console.log('  S', m.S, 'W', m.W, 'E', m.E, 'topFront', m.topFront);
}
fs.writeFileSync('assets/house6_measure.json', JSON.stringify(result, null, 2));

// 派生计算
const b = result.base, r = result.roof;
const bw = b.E[0] - b.W[0];
const LOGICAL_W = 256; // (6+2)*32
const msx = LOGICAL_W / bw;
const wallH_img = b.S[1] - b.topFront[1];
const wallH_logical = wallH_img * msx;
console.log('---');
console.log('base diamond width', bw, '-> msx', msx.toFixed(5));
console.log('wall height img', wallH_img, '-> logical', wallH_logical.toFixed(1));
console.log('roof eave width', r.E[0] - r.W[0], '(base', bw, ', 比值', ((r.E[0] - r.W[0]) / bw).toFixed(3) + ')');
console.log('roof S', r.S, 'roof topFront', r.topFront);

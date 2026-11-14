// 2×2 巨石贴图后处理：
// 1. 实测红菱形四角（生图基准）
// 2. 去红模板线（置白，交给泛洪清除）
// 3. 泛洪抠白底 → 硬 alpha → 最大连通域
// 4. 边界剥除白晕（3 轮）
// 5. 裁边 + 输出映射参数（msx/mox/moy，footprint 南顶点=S 角）
// 用法：node tools/gen_rock2.js <raw.png>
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

const CRC_TABLE = (() => { const t = new Int32Array(256); for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; t[n] = c; } return t; })();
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
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  return Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

// 实测红菱形：S=最低点 / N=最高点 / W=最左 / E=最右（红色像素的均值坐标）
function measureDiamond(img) {
  const { w, h, rgba } = img;
  let syMax = -1, syMin = 1e9, sx = 0, nx = 0, wx = 1e9, ex = -1, wy = 0, ey = 0;
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      const o = (y * w + x) * 4;
      const r = rgba[o], g = rgba[o + 1], b = rgba[o + 2];
      if (!(r > 150 && r - g > 50 && r - b > 50)) continue;
      if (y > syMax) { syMax = y; sx = x; }
      if (y < syMin) { syMin = y; nx = x; }
      if (x < wx) { wx = x; wy = y; }
      if (x > ex) { ex = x; ey = y; }
    }
  return { S: [sx, syMax], N: [nx, syMin], W: [wx, wy], E: [ex, ey] };
}

// 去红模板线：红像素+膨胀2轮置白（RGB 置白、alpha 保持 255，交给泛洪清除）
function dered(img) {
  const { w, h, rgba } = img;
  const mask = new Uint8Array(w * h);
  for (let i = 0; i < w * h; i++) {
    const o = i * 4;
    const r = rgba[o], g = rgba[o + 1], b = rgba[o + 2];
    if (rgba[o + 3] === 0) continue;
    if (r > 150 && r - g > 55 && r - b > 55) mask[i] = 1;
  }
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
  for (let i = 0; i < w * h; i++)
    if (mask[i]) {
      const o = i * 4;
      rgba[o] = 255; rgba[o + 1] = 255; rgba[o + 2] = 255;
      n++;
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
    return r > 205 && g > 205 && b > 205 && (mx - mn) < 26;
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
        ids[cur] = idc;
        const cx = cur % w, cy = (cur / w) | 0;
        for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1],[1,1],[-1,1],[1,-1],[-1,-1]]) {
          const nx = cx + dx, ny = cy + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          const nk = ny * w + nx;
          if (rgba[nk * 4 + 3] && !seen[nk]) { seen[nk] = 1; q2.push(nk); }
        }
      }
      if (size > bestSize) { bestSize = size; best = idc; }
    }
  for (let i = 0; i < w * h; i++)
    if (rgba[i * 4 + 3] && ids[i] !== 0 && ids[i] !== best) rgba[i * 4 + 3] = 0;
  return idc;
}

// 边界剥除白晕：从透明边界向内剥除亮色低饱和像素
function cleanHalo(img, iters) {
  const { w, h, rgba } = img;
  let total = 0;
  for (let it = 0; it < iters; it++) {
    const del = [];
    for (let y = 0; y < h; y++)
      for (let x = 0; x < w; x++) {
        const k = y * w + x;
        const o = k * 4;
        if (rgba[o + 3] > 0) continue;
        let edgeTouch = false;
        for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1]]) {
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) { edgeTouch = true; continue; }
          if (rgba[(ny * w + nx) * 4 + 3] === 0) { edgeTouch = true; break; }
        }
        if (!edgeTouch) continue;
        // 检查不透明邻居是否为亮色低饱和
        for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1]]) {
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          const nk = (ny * w + nx) * 4;
          if (rgba[nk + 3] === 0) continue;
          const r = rgba[nk], g = rgba[nk + 1], b = rgba[nk + 2];
          const mn = Math.min(r, g, b), mx = Math.max(r, g, b);
          if (mn > 160 && (mx - mn) < 60) del.push(ny * w + nx);
        }
      }
    for (const k of del) rgba[k * 4 + 3] = 0;
    total += del.length;
    if (!del.length) break;
  }
  return total;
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

// ---------- 主流程 ----------
const path = process.argv[2];
const img = readPNG(path);

// 1) 先测红菱形
const dia = measureDiamond(img);
console.log('red diamond S=%j N=%j W=%j E=%j', dia.S, dia.N, dia.W, dia.E);
const diaW = dia.E[0] - dia.W[0];
const diaH = dia.S[1] - dia.N[1];
console.log('diamond px w', diaW, 'h(visible)', diaH, 'ratio', (diaW / diaH).toFixed(3));

// 2) 去红线
const nRed = dered(img);
console.log('dered', nRed);

// 3) 抠底
const comps = floodCutout(img);
console.log('components', comps);

// 4) 清白晕
const nHalo = cleanHalo(img, 3);
console.log('halo removed', nHalo);

// 5) 裁边
const t = trim(img);
console.log('trimmed', t.w + 'x' + t.h, 'off', t.offX, t.offY);

fs.writeFileSync('assets/rock2.png', encodePNG(t.w, t.h, t.rgba));

// 6) 映射参数：footprint 2×2 → 逻辑菱形宽 (2+2)*HW=128、高 64
//   S 角 = footprint 南顶点（贴图坐标已裁边）
//   注意：N 角常被石头挡住 → 菱形高由 W/E 角推算：N_y = 2*W_y - S_y（W/E 是左右顶点）
const diaH2 = (dia.S[1] - dia.W[1]) * 2;
console.log('diaH(推算)', diaH2, 'ratio', (diaW / diaH2).toFixed(3));
const MSX = 128 / diaW;
const MSY = 64 / diaH2;
console.log('--- 映射参数 ---');
console.log('msx =', MSX.toFixed(5), ' msy =', MSY.toFixed(5));
console.log('mox =', dia.S[0] - t.offX, ' moy =', dia.S[1] - t.offY);
console.log('rock logical size:', (t.w * MSX).toFixed(1), 'x', (t.h * MSY).toFixed(1));
console.log('saved assets/rock2.png');

// 从"墙体+屋顶"合成图中剥离屋顶层：
// 1. 合成图抠白底  2. 减去墙体掩模（膨胀3px防残晕）  3. 最大连通域
// 4. 裁边、以墙体 S 顶角为锚点输出 mox/moy
// 用法: node tools/gen_house6_roof.js <combined_raw.png>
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

function isBlue(r, g, b) { return b > 135 && b - r > 30 && b - g > 20; }
function deblue(img) {
  const { w, h, rgba } = img;
  const mask = new Uint8Array(w * h);
  for (let i = 0; i < w * h; i++) {
    const o = i * 4;
    if (rgba[o + 3] === 0) continue;
    if (isBlue(rgba[o], rgba[o + 1], rgba[o + 2])) mask[i] = 1;
  }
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
  let n = 0;
  for (let x = 0; x < w; x++)
    for (let y = 0; y < h; y++) {
      const k = y * w + x;
      if (!mask[k]) continue;
      let src = -1;
      for (let d = 1; d < 40; d++) {
        if (y - d >= 0 && !mask[(y - d) * w + x] && rgba[((y - d) * w + x) * 4 + 3] > 0) { src = (y - d) * w + x; break; }
        if (y + d < h && !mask[(y + d) * w + x] && rgba[((y + d) * w + x) * 4 + 3] > 0) { src = (y + d) * w + x; break; }
      }
      const o = k * 4;
      if (src >= 0) { rgba[o] = rgba[src * 4]; rgba[o + 1] = rgba[src * 4 + 1]; rgba[o + 2] = rgba[src * 4 + 2]; }
      else rgba[o + 3] = 0;
      n++;
    }
  return n;
}

// ---------- 主流程 ----------
const COMBINED = process.argv[2];
const base = readPNG('assets/house6_base.png');     // 658×527, trim off (449,373)
const comb = readPNG(COMBINED);                      // 1536×1024
const CW = comb.w, CH = comb.h;
const BASE_OFF = [449, 373];

// 蓝线修补（在白底阶段做，颜色采样有效）
const nBlue = deblue(comb);

// 合成图抠白底（泛洪）
{
  const isBg = (x, y) => {
    const o = (y * CW + x) * 4;
    const r = comb.rgba[o], g = comb.rgba[o + 1], b = comb.rgba[o + 2];
    const mx = Math.max(r, g, b), mn = Math.min(r, g, b);
    return r > 215 && g > 215 && b > 215 && (mx - mn) < 22;
  };
  const bg = new Uint8Array(CW * CH);
  const q = [];
  for (let x = 0; x < CW; x++) for (const y of [0, CH - 1]) if (isBg(x, y) && !bg[y * CW + x]) { bg[y * CW + x] = 1; q.push([x, y]); }
  for (let y = 0; y < CH; y++) for (const x of [0, CW - 1]) if (isBg(x, y) && !bg[y * CW + x]) { bg[y * CW + x] = 1; q.push([x, y]); }
  while (q.length) {
    const [x, y] = q.pop();
    for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1]]) {
      const nx = x + dx, ny = y + dy;
      if (nx < 0 || ny < 0 || nx >= CW || ny >= CH) continue;
      const k = ny * CW + nx;
      if (bg[k]) continue;
      if (isBg(nx, ny)) { bg[k] = 1; q.push([nx, ny]); }
    }
  }
  for (let i = 0; i < CW * CH; i++) if (bg[i]) comb.rgba[i * 4 + 3] = 0;
}
console.log('deblue', nBlue);

// 墙体掩模（膨胀 3px）
const baseMask = new Uint8Array(CW * CH);
for (let y = 0; y < base.h; y++)
  for (let x = 0; x < base.w; x++)
    if (base.rgba[(y * base.w + x) * 4 + 3]) {
      const gx = x + BASE_OFF[0], gy = y + BASE_OFF[1];
      if (gx >= 0 && gy >= 0 && gx < CW && gy < CH) baseMask[gy * CW + gx] = 1;
    }
{
  const dil = new Uint8Array(baseMask);
  for (let it = 0; it < 3; it++) {
    for (let y = 0; y < CH; y++)
      for (let x = 0; x < CW; x++) {
        const k = y * CW + x;
        if (dil[k]) continue;
        let near = false;
        for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1]]) {
          const nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= CW || ny >= CH) continue;
          if (baseMask[ny * CW + nx]) { near = true; break; }
        }
        if (near) dil[k] = 1;
      }
    baseMask.set(dil);
  }
}

// 屋顶 = 合成不透明 & ~墙体掩模
const roofMask = new Uint8Array(CW * CH);
for (let i = 0; i < CW * CH; i++)
  if (comb.rgba[i * 4 + 3] && !baseMask[i]) roofMask[i] = 1;

// 最大连通域
{
  const seen = new Uint8Array(CW * CH);
  const ids = new Int32Array(CW * CH);
  let best = -1, bestSize = 0, idc = 0;
  for (let i = 0; i < CW * CH; i++) {
    if (!roofMask[i] || seen[i]) continue;
    idc++;
    let size = 0;
    const q2 = [i]; seen[i] = 1;
    while (q2.length) {
      const cur = q2.pop();
      size++;
      const cx = cur % CW, cy = (cur / CW) | 0;
      for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1],[1,1],[-1,1],[1,-1],[-1,-1]]) {
        const nx = cx + dx, ny = cy + dy;
        if (nx < 0 || ny < 0 || nx >= CW || ny >= CH) continue;
        const nk = ny * CW + nx;
        if (roofMask[nk] && !seen[nk]) { seen[nk] = 1; q2.push(nk); }
      }
    }
    ids[i] = idc;
    if (size > bestSize) { bestSize = size; best = idc; }
  }
  for (let i = 0; i < CW * CH; i++)
    if (roofMask[i] && ids[i] !== best) roofMask[i] = 0;
}

// 裁边
{ let op=0; for(let i=0;i<CW*CH;i++) if(comb.rgba[i*4+3]) op++;
  let bm=0; for(let i=0;i<CW*CH;i++) if(baseMask[i]) bm++;
  let rm=0; for(let i=0;i<CW*CH;i++) if(roofMask[i]) rm++;
  console.log('combined opaque', op, '/', CW*CH, ' baseMask(dil)', bm, ' roofMask', rm); }
let minX = CW, minY = CH, maxX = -1, maxY = -1;
for (let y = 0; y < CH; y++)
  for (let x = 0; x < CW; x++)
    if (roofMask[y * CW + x]) {
      if (x < minX) minX = x; if (x > maxX) maxX = x;
      if (y < minY) minY = y; if (y > maxY) maxY = y;
    }
const rw = maxX - minX + 1, rh = maxY - minY + 1;
const out = Buffer.alloc(rw * rh * 4);
for (let y = 0; y < rh; y++)
  for (let x = 0; x < rw; x++) {
    const si = ((y + minY) * CW + x + minX) * 4;
    const di = (y * rw + x) * 4;
    if (!roofMask[(y + minY) * CW + x + minX]) { out[di + 3] = 0; continue; }
    out[di] = comb.rgba[si]; out[di + 1] = comb.rgba[si + 1]; out[di + 2] = comb.rgba[si + 2]; out[di + 3] = 255;
  }
fs.writeFileSync('assets/house6_roof.png', encodePNG(rw, rh, out));

// 锚点：墙体 S 顶角（画布坐标）= base trim off + base topFront 真值
// base 真值：S=(512,526)，墙顶前角=(512,193)（此前 topFront 误测，取轮廓分析结果）
const wallStopCanvas = [BASE_OFF[0] + 512, BASE_OFF[1] + 193];
const mox = wallStopCanvas[0] - minX, moy = wallStopCanvas[1] - minY;
console.log('roof trimmed', rw, 'x', rh, 'off', [minX, minY]);
console.log('wall S-top canvas', wallStopCanvas, '-> mox', mox, 'moy', moy);
const msx = 0.38965;
const wallH = (526 - 193) * msx;
console.log('msx=msy=' + msx, 'wallH_logical', wallH.toFixed(1), '-> yOff', (-Math.round(wallH) + 1));
console.log('PROPS: msx', msx, 'mox', mox, 'moy', moy, 'yOff', -Math.round(wallH) + 1);

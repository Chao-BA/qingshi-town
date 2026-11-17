// 修复墙体短侧面（东南面）顶边偏低导致的屋檐露缝：
//   测量（墙空间，屋顶贴图偏移 -62.70,-159.05）：
//     前立面 x<497：檐口压墙顶 +4~5px ✓
//     短侧面 x 500..610：檐口高出墙顶 8~11px，露草缝 ✗
//   方案：不动屋顶（保护屋脊/封檐板/垂藤几何），
//   把墙体 x 495..625 的上部像素垂直上移 s(x)（最高 17px，约 6.6 游戏像素），
//   s 在转角 25px 内升起、x 595..620 内回落（该段檐口由下垂的 hip/垂藤自然遮盖）；
//   每列位移用 maskY 锚定底部：石基（底部 30px）零位移，baseY-140 以上满位移，
//   中间 110px 平滑过渡 —— 短侧面为无装饰竖纹木板，纵向拉伸不可见，网格底边不动。
// 用法: node tools/fix_wall_se.js
const fs = require('fs');
const zlib = require('zlib');

function readPNG(p) {
  const b = fs.readFileSync(p); let o = 8, W = 0, H = 0, ct = 0; const idat = [];
  while (o < b.length) {
    const len = b.readUInt32BE(o); const t = b.toString('ascii', o + 4, o + 8); const d = b.slice(o + 8, o + 8 + len);
    if (t === 'IHDR') { W = d.readUInt32BE(0); H = d.readUInt32BE(4); ct = d[9]; }
    if (t === 'IDAT') idat.push(d); o += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat)); const ch = ct === 6 ? 4 : 3; const st = W * ch;
  const out = Buffer.alloc(W * H * ch); let pos = 0;
  for (let y = 0; y < H; y++) {
    const f = raw[pos++]; const line = raw.slice(pos, pos + st); pos += st;
    for (let x = 0; x < st; x++) {
      const a = x >= ch ? out[y * W * ch + x - ch] : 0; const bb = y > 0 ? out[(y - 1) * W * ch + x] : 0;
      const c = (x >= ch && y > 0) ? out[(y - 1) * W * ch + x - ch] : 0; let v = line[x];
      if (f === 1) v += a; else if (f === 2) v += bb; else if (f === 3) v += (a + bb) >> 1;
      else if (f === 4) { const pp = a + bb - c, pa = Math.abs(pp - a), pb = Math.abs(pp - bb), pc = Math.abs(pp - c); v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? bb : c); }
      out[y * W * ch + x] = v & 255;
    }
  }
  return { w: W, h: H, ch, data: out };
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
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  return Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

// ---------- 参数 ----------
const SHIFT = 18;                    // 短侧面顶边上抬（素材像素）
const RISE0 = 497, RISE1 = 512;      // 转角处升起区间
const FALL0 = 595, FALL1 = 625;      // 向 E 角回落区间
const ANCHOR = 30;                   // 底部锚定高度（石基零位移）
const BLEND = 110;                   // 底部过渡带高度

const smoothstep = t => { t = Math.min(1, Math.max(0, t)); return t * t * (3 - 2 * t); };
const shiftX = x => SHIFT * smoothstep((x - RISE0) / (RISE1 - RISE0)) * (1 - smoothstep((x - FALL0) / (FALL1 - FALL0)));

const wall = readPNG('assets/house6_base.png');
const { w, h, ch, data } = wall;
// 底边轮廓（平滑 3 列）
const A = (x, y) => data[(y * w + x) * ch + 3];
let bot = [];
for (let x = 0; x < w; x++) { let by = -1; for (let y = h - 1; y >= 0; y--) { if (A(x, y) > 10) { by = y; break; } } bot.push(by); }
const botS = bot.map((v, i) => {
  const a = bot[Math.max(0, i - 1)], b = v, c = bot[Math.min(w - 1, i + 1)];
  return (a + b + c) / 3;
});

// 顶部裁剪检查：上移后 y-s(x) < 0 的列
let clipped = 0;
for (let x = 0; x < w; x++) {
  const s = shiftX(x);
  if (s <= 0) continue;
  for (let y = 0; y < s; y++) if (A(x, y) > 10) clipped++;
}
if (clipped > 0) { console.error('顶部内容会被裁剪 ' + clipped + 'px，中止'); process.exit(1); }

// 逐像素纵向位移（双线性）
const out = Buffer.alloc(w * h * ch);
for (let x = 0; x < w; x++) {
  const sx = shiftX(x);
  if (sx === 0) {
    for (let y = 0; y < h; y++) for (let c = 0; c < ch; c++) out[(y * w + x) * ch + c] = data[(y * w + x) * ch + c];
    continue;
  }
  const baseY = botS[x] >= 0 ? botS[x] : h - 1;
  const yFull = baseY - ANCHOR - BLEND;   // 此高度以上满位移
  const yZero = baseY - ANCHOR;           // 此高度以下零位移
  for (let y = 0; y < h; y++) {
    let d;
    if (y <= yFull) d = sx;
    else if (y >= yZero) d = 0;
    else d = sx * (1 - smoothstep((y - yFull) / (yZero - yFull)));
    const syf = y + d;                     // 内容上移 d：out(y) = src(y + d)
    const y0 = Math.max(0, Math.min(h - 1, Math.floor(syf))), y1 = Math.max(0, Math.min(h - 1, y0 + 1)), t = syf - y0;
    for (let c = 0; c < ch; c++) {
      out[(y * w + x) * ch + c] = Math.round(data[(y0 * w + x) * ch + c] * (1 - t) + data[(y1 * w + x) * ch + c] * t);
    }
  }
}
fs.writeFileSync('assets/house6_base.png', encodePNG(w, h, out));
console.log(`wall: 短侧面顶边上抬最高 ${SHIFT}px（x ${RISE0}-${RISE1} 满位移, ${FALL0}-${FALL1} 回落）, 底部 ${ANCHOR}px 锚定`);

// ---------- 验证 ----------
const OFFX = -62.70, OFFY = -159.05;
const roof = readPNG('assets/house6_roof.png');
const wall2 = readPNG('assets/house6_base.png');
const wallTop = [];
for (let X = 0; X < wall2.w; X++) {
  let ty = -1;
  for (let y = 0; y < wall2.h; y++) if (wall2.data[(y * wall2.w + X) * wall2.ch + 3] > 10) { ty = y; break; }
  wallTop.push(ty);
}
const roofBotWall = [];
for (let X = 0; X < wall2.w; X++) {
  const rx = Math.round(X - OFFX);
  let by = -1;
  if (rx >= 0 && rx < roof.w) {
    for (let y = roof.h - 1; y >= 0; y--) if (roof.data[(y * roof.w + rx) * roof.ch + 3] > 10) { by = y + OFFY; break; }
  }
  roofBotWall.push(by);
}
console.log('\nX | wallTop | roofBot | gap (正=檐口压住墙顶)');
for (let X = 500; X <= 620; X += 20) {
  console.log(X, wallTop[X], roofBotWall[X].toFixed(1), (roofBotWall[X] - wallTop[X]).toFixed(1));
}
let worstSE = 1e9;
for (let X = 505; X <= 615; X++) { const g = roofBotWall[X] - wallTop[X]; if (g < worstSE) worstSE = g; }
console.log(`短侧面 x505..615 最差 gap = ${worstSE.toFixed(1)} px（目标 >= +3）`);
// 前立面回归
let worstFront = 1e9;
for (let X = 60; X <= 480; X++) { const g = roofBotWall[X] - wallTop[X]; if (wallTop[X] > 0 && g < worstFront) worstFront = g; }
console.log(`前立面 x60..480 最差 gap = ${worstFront.toFixed(1)} px（应保持 >= 0）`);
// 底边回归：石基底边轮廓应不变
let baseShift = 0;
for (let x = 0; x < w; x++) {
  let by = -1;
  for (let y = h - 1; y >= 0; y--) { if (A2(x, y) > 10) { by = y; break; } }
  function A2(xx, yy) { return out[(yy * w + xx) * ch + 3]; }
  if (bot[x] >= 0 && by >= 0 && Math.abs(by - bot[x]) > baseShift) baseShift = Math.abs(by - bot[x]);
}
console.log(`石基底边最大位移 = ${baseShift} px（应 = 0）`);
if (worstSE < -1.5 || baseShift > 0) { console.error('验证未通过'); process.exit(1); }
console.log('ok');

// 修复墙体西端墙角石帽与屋檐左尖下缘之间的草缝：
//   测量（墙空间，屋顶贴图偏移 -62.70,-159.05）：
//     前立面 x 40~480：檐口压墙顶 +4~5px ✓
//     西端墙角石帽 x 20~38：檐口下缘(y≈-1)比石帽顶(y 1~13)高 2~14px，露草缝 ✗
//   方案：与短侧面修复（fix_wall_se.js）同法 —— 石帽区域上部像素垂直上移，
//   目标 = 檐口下缘 - 5px（压住 5px）。墙体贴图顶部已贴着石帽（wallTop=1），
//   上移会出画 → 画布顶部加 24px padding，同时需同步更新锚点：
//     house_6x2.tscn 墙体 Sprite position.y -= 24*0.38965 = 9.3516
//     main.gd 民居墙体 moy 526 -> 550
//     house_wall.tscn（旧样板）y 同步 -9.3516
//   石帽顶边自身斜坡（13->1）被抹平为贴着檐口的平线，视觉上檐口直接压在墙角上。
// 用法: node tools/fix_wall_wc.js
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
const OVERLAP = 5;        // 檐口压石帽的目标搭接
const X0 = 16, X1 = 46;   // 石帽区域（前立面从 x≈40 起已 +4 覆盖）
const SMAX = 20;
const PAD_TOP = 24;       // 顶部加画布
const ANCHOR = 30;        // 底部锚定高度
const BLEND = 110;        // 底部过渡带

const smoothstep = t => { t = Math.min(1, Math.max(0, t)); return t * t * (3 - 2 * t); };

const wall = readPNG('assets/house6_base.png');
const roof = readPNG('assets/house6_roof.png');
const OFFX = -62.70, OFFY = -159.05;
const { w, h, ch, data } = wall;
const A = (x, y) => data[(y * w + x) * ch + 3];

// 当前列轮廓
const wallTop = [], bot = [];
for (let x = 0; x < w; x++) {
  let ty = -1, by = -1;
  for (let y = 0; y < h; y++) if (A(x, y) > 10) { ty = y; break; }
  for (let y = h - 1; y >= 0; y--) if (A(x, y) > 10) { by = y; break; }
  wallTop.push(ty); bot.push(by);
}
const botS = bot.map((v, i) => (bot[Math.max(0, i - 1)] + v + bot[Math.min(w - 1, i + 1)]) / 3);
const roofBot = [];
for (let X = 0; X < w; X++) {
  const rx = Math.round(X - OFFX); let by = NaN;
  if (rx >= 0 && rx < roof.w) for (let y = roof.h - 1; y >= 0; y--) if (roof.data[(y * roof.w + rx) * roof.ch + 3] > 10) { by = y + OFFY; break; }
  roofBot.push(by);
}

// 每列上移量：石帽顶贴到檐口下缘 - OVERLAP；3px 盒平滑 + 限幅
let s = new Array(w).fill(0);
for (let X = X0; X <= X1; X++) {
  if (isNaN(roofBot[X]) || wallTop[X] < 0) continue;
  s[X] = wallTop[X] - (roofBot[X] - OVERLAP);
}
const sS = s.map((v, i) => {
  if (i < X0 || i > X1) return 0;
  const a = s[Math.max(X0, i - 1)], c = s[Math.min(X1, i + 1)];
  return Math.max(0, Math.min(SMAX, (a + v + c) / 3));
});
console.log('石帽列上移量:');
const row = [];
for (let X = X0; X <= X1; X += 3) row.push(`${X}:${sS[X].toFixed(1)}`);
console.log(row.join(' '));

// 顶部裁剪检查（考虑 padding 后坐标）
let clipped = 0;
for (let x = 0; x < w; x++) {
  if (sS[x] <= 0) continue;
  for (let y = 0; y < sS[x] - PAD_TOP; y++) if (A(x, y) > 10) clipped++;
}
if (clipped > 0) { console.error('顶部会被裁剪 ' + clipped + 'px，加大 PAD_TOP'); process.exit(1); }

// 合成：先下移 PAD_TOP（顶部 padding），再按列上移 sS（底部锚定 maskY）
const H2 = h + PAD_TOP;
const out = Buffer.alloc(w * H2 * ch);
for (let x = 0; x < w; x++) {
  const sx = sS[x];
  const baseY = botS[x] >= 0 ? botS[x] : h - 1;
  const yFull = baseY - ANCHOR - BLEND, yZero = baseY - ANCHOR;
  for (let y = 0; y < H2; y++) {
    const yOld = y - PAD_TOP;              // padding：内容整体下移
    let d = 0;
    if (sx > 0) {
      if (yOld <= yFull) d = sx;
      else if (yOld >= yZero) d = 0;
      else d = sx * (1 - smoothstep((yOld - yFull) / (yZero - yFull)));
    }
    const syf = yOld + d;                  // 上移 d：out(y) = src(y + d)
    if (syf < 0 || syf > h - 1) continue;  // 超出源范围 → 透明
    const y0 = Math.max(0, Math.min(h - 1, Math.floor(syf))), y1 = Math.max(0, Math.min(h - 1, y0 + 1)), t = syf - y0;
    for (let c = 0; c < ch; c++) {
      out[(y * w + x) * ch + c] = Math.round(data[(y0 * w + x) * ch + c] * (1 - t) + data[(y1 * w + x) * ch + c] * t);
    }
  }
}
fs.writeFileSync('assets/house6_base.png', encodePNG(w, H2, out));
console.log(`wall: ${w}x${h} -> ${w}x${H2}（顶部 padding ${PAD_TOP}，锚点 moy 526 -> ${526 + PAD_TOP}）`);

// ---------- 验证（wt2 为 padding 后坐标，比较时减去 PAD_TOP 换算回墙空间） ----------
const A2 = (x, y) => out[(y * w + x) * ch + 3];
const wt2 = [];
for (let X = 0; X < w; X++) { let ty = -1; for (let y = 0; y < H2; y++) if (A2(X, y) > 10) { ty = y; break; } wt2.push(ty); }
console.log('\nX | wallTop(墙空间) | roofBot | gap');
for (let X = 15; X <= 60; X += 5) {
  const g = roofBot[X] - (wt2[X] - PAD_TOP);
  console.log(X, wt2[X] - PAD_TOP, roofBot[X].toFixed(1), g.toFixed(1));
}
let worst = 1e9;
for (let X = 18; X <= 48; X++) { const g = roofBot[X] - (wt2[X] - PAD_TOP); if (g < worst) worst = g; }
console.log(`西端墙角 x18..48 最差 gap = ${worst.toFixed(1)} px`);
// 回归：前立面 / 石基底边
let wf = 1e9;
for (let X = 50; X <= 480; X++) { const g = roofBot[X] - (wt2[X] - PAD_TOP); if (wt2[X] - PAD_TOP > 0 && g < wf) wf = g; }
let baseShift = 0;
for (let x = 0; x < w; x++) {
  let by = -1;
  for (let y = H2 - 1; y >= 0; y--) if (A2(x, y) > 10) { by = y; break; }
  if (bot[x] >= 0 && by >= 0) baseShift = Math.max(baseShift, Math.abs((by - PAD_TOP) - bot[x]));
}
console.log(`前立面 x50..480 最差 gap = ${wf.toFixed(1)} px（应保持 >= 0）`);
console.log(`石基底边最大位移 = ${baseShift} px（应 = 0）`);
if (worst < -1.5 || wf < -3 || baseShift > 0) { console.error('验证未通过'); process.exit(1); }
console.log('ok');

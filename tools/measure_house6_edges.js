// 测量 house6 墙体与屋顶的关键边斜率，诊断屋檐与墙体的错位
// 用法: node tools/measure_house6_edges.js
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

function fit(xs, ys) {
  const n = xs.length;
  const sx1 = xs.reduce((a, b) => a + b, 0), sy1 = ys.reduce((a, b) => a + b, 0);
  const sx2 = xs.reduce((a, b) => a + b * b, 0), sxy = xs.reduce((a, b, i) => a + b * ys[i], 0);
  return (n * sxy - sx1 * sy1) / (n * sx2 - sx1 * sx1);
}

// 底边: 每列最下方不透明像素
function bottomEdge(img) {
  const { w, h, ch, data } = img;
  const A = (x, y) => data[(y * w + x) * ch + 3];
  const bot = [];
  for (let x = 0; x < w; x++) { let by = -1; for (let y = h - 1; y >= 0; y--) { if (A(x, y) > 10) { by = y; break; } } bot.push(by); }
  return bot;
}
// 顶边: 每列最上方不透明像素
function topEdge(img) {
  const { w, h, ch, data } = img;
  const A = (x, y) => data[(y * w + x) * ch + 3];
  const top = [];
  for (let x = 0; x < w; x++) { let ty = -1; for (let y = 0; y < h; y++) { if (A(x, y) > 10) { ty = y; break; } } top.push(ty); }
  return top;
}

function report(name, img) {
  const bot = bottomEdge(img);
  const top = topEdge(img);
  let sx = -1, sy = -1;
  for (let x = 0; x < img.w; x++) if (bot[x] > sy) { sy = bot[x]; sx = x; }
  console.log(`\n=== ${name}  ${img.w}x${img.h} ===`);
  console.log('S tip:', sx, sy);
  // SE 底边 (S 尖端右侧, 跳过 8px 圆角)
  const xs = [], ys = [];
  for (let x = sx + 8; x < img.w; x++) if (bot[x] >= 0) { xs.push(x); ys.push(bot[x]); }
  if (xs.length > 10) console.log('bottom SE slope:', fit(xs, ys).toFixed(4), `(${xs.length} cols, x ${xs[0]}..${xs[xs.length-1]})`);
  // SW 底边
  const xs2 = [], ys2 = [];
  for (let x = 40; x < sx - 40; x++) if (bot[x] >= 0) { xs2.push(x); ys2.push(bot[x]); }
  if (xs2.length > 10) console.log('bottom SW slope:', fit(xs2, ys2).toFixed(4), `(${xs2.length} cols)`);
  // 顶边整体（脊线附近可能有烟囱等，分段看）
  for (const [x0, x1, tag] of [[0, Math.floor(sx / 2), 'top left-half'], [Math.floor(sx / 2), img.w - 1, 'top right-half']]) {
    const txs = [], tys = [];
    for (let x = x0; x <= x1; x++) if (top[x] >= 0) { txs.push(x); tys.push(top[x]); }
    if (txs.length > 10) console.log(`${tag} slope:`, fit(txs, tys).toFixed(4));
  }
  return { sx, sy, bot, top };
}

const wall = readPNG('assets/house6_base.png');
const roof = readPNG('assets/house6_roof.png');
const wInfo = report('wall house6_base.png', wall);
const rInfo = report('roof house6_roof.png', roof);

// 预制体中的实际摆放（换算到同一坐标系）
const S = 0.38965;
const wallPos = [-193.3874, -188.9559], roofPos = [-217.8135, -250.9361];
const wallS = [wallPos[0] + wInfo.sx * S, wallPos[1] + wInfo.sy * S];
const roofS = [roofPos[0] + rInfo.sx * S, roofPos[1] + rInfo.sy * S];
console.log('\n=== 场景内 S 尖端（游戏像素） ===');
console.log('wall S :', wallS.map(v => v.toFixed(2)).join(', '));
console.log('roof S :', roofS.map(v => v.toFixed(2)).join(', '));
console.log('delta  :', (roofS[0] - wallS[0]).toFixed(2), (roofS[1] - wallS[1]).toFixed(2));

// 生成主角像素小人 v5（24×30，4 帧）
// 目标：等距 3/4 视角 —— 银白长发斜刘海的 chibi，蓝裙白领，极短腿，围巾在右后肩
// 结构（自上而下）：发冠 → 斜刘海+额头 → 眼睛 → 嘴 → 下巴 → 脖子 → 白领 → 裙
// 用法：node tools/gen_player.js [out.png] [zoom]
const fs = require('fs');
const zlib = require('zlib');

const W = 24, H = 30;

const P = {
  'o': [45, 40, 52],
  'H': [251, 249, 243],
  'h': [232, 227, 216],
  'g': [197, 189, 175],
  'G': [160, 151, 138],
  's': [252, 226, 213],
  'd': [236, 191, 176],
  'k': [242, 172, 160],
  'e': [56, 44, 56],
  'w': [255, 255, 255],
  'm': [199, 124, 118],
  'r': [142, 168, 205],
  'R': [104, 128, 166],
  'l': [184, 204, 229],
  'c': [247, 247, 250],
  'C': [212, 216, 224],
  't': [245, 237, 227],
  'T': [215, 201, 188],
  'q': [80, 70, 90],
  'Q': [110, 97, 122],
  'f': [235, 243, 250],
  'F': [189, 210, 229],
};

// ---------- PNG ----------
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
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const t = Buffer.from(type, 'ascii');
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(Buffer.concat([t, data])));
  return Buffer.concat([len, t, data, crc]);
}
function encodePNG(w, h, rgba) {
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) {
    raw[y * (w * 4 + 1)] = 0;
    rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; ihdr[9] = 6;
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

// ---------- 画布 ----------
const newGrid = () => Array.from({ length: H }, () => Array(W).fill('.'));
const inb = (x, y) => x >= 0 && x < W && y >= 0 && y < H;
const set = (g, x, y, c) => { if (inb(x, y)) g[y | 0][x | 0] = c; };
const at = (g, x, y) => inb(x, y) ? g[y | 0][x | 0] : '.';
function hline(g, x0, x1, y, c) {
  for (let x = Math.min(x0, x1); x <= Math.max(x0, x1); x++) set(g, x, y, c);
}
const row = (g, y, segs) => { for (const [a, b, ch] of segs) hline(g, a, b, y, ch); };
function outline(g) {
  const out = g.map(r => r.slice());
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    if (g[y][x] !== '.') continue;
    if (at(g, x - 1, y) !== '.' || at(g, x + 1, y) !== '.' ||
        at(g, x, y - 1) !== '.' || at(g, x, y + 1) !== '.') out[y][x] = 'o';
  }
  return out;
}

// ---------- 骨架（3/4 视角：身体略偏右，脸略偏左）----------
// 发团外轮廓
const HEAD = {
  1: [8, 15],
  2: [6, 17],
  3: [5, 18],
  4: [4, 20],
  5: [3, 21],
  6: [3, 21],
  7: [3, 21],
  8: [3, 21],
  9: [3, 21],
  10: [3, 21],
  11: [3, 21],
  12: [3, 21],
  13: [4, 21],
  14: [4, 21],
  15: [4, 20],
  16: [5, 20],
};
// 脸：x6..17（12 宽），下巴在 y16
const FACE = {
  10: [7, 16],
  11: [6, 17],
  12: [6, 17],
  13: [6, 17],
  14: [6, 17],
  15: [7, 16],
  16: [8, 15],
};

function drawFrame(opts) {
  const g = newGrid();
  const b = opts.bob || 0;
  const leg = opts.leg || 0;
  const sway = opts.sway || 0;
  const dy = (y) => y + b;

  // ===== 1. 围巾（最底层，右后肩向右下甩）=====
  const tail = sway > 0
    ? [[17, 19, 17], [18, 20, 18], [19, 21, 19], [20, 22, 20], [21, 23, 21], [22, 23, 22]]
    : [[17, 19, 17], [18, 20, 18], [19, 21, 19], [20, 22, 20], [21, 23, 21]];
  for (const [a, c, y] of tail) hline(g, a, c, dy(y), 'F');
  for (const [a, c, y] of tail) set(g, a, dy(y), 'f');
  hline(g, 19, 22, dy(18), 'f');

  // ===== 2. 后层头发 =====
  for (const y in HEAD) hline(g, HEAD[y][0], HEAD[y][1], dy(+y), 'h');
  // 两肩垂发
  const locks = { 17: [[5, 7], [19, 21]], 18: [[5, 7], [19, 21]], 19: [[6, 7], [19, 20]], 20: [[6, 7], [20, 20]] };
  for (const y in locks) for (const [a, c] of locks[y]) hline(g, a, c, dy(+y), 'h');
  // 右侧体积（光从左上 → 右侧压暗 2~3px）
  for (let y = 3; y <= 16; y++) {
    const r = HEAD[y][1];
    set(g, r, dy(y), 'G');
    set(g, r - 1, dy(y), 'g');
    if (y >= 8) set(g, r - 2, dy(y), 'g');
  }
  // 左侧轮廓 1px 暗，收住外缘
  for (let y = 6; y <= 15; y++) set(g, HEAD[y][0], dy(y), 'g');
  // 头顶高光：贴着轮廓的斜带
  const HL = { 1: [9, 10], 2: [7, 9], 3: [5, 7], 4: [4, 6], 5: [3, 5], 6: [3, 4] };
  for (const y in HL) for (let x = HL[y][0]; x <= HL[y][1]; x++)
    if (at(g, x, dy(+y)) === 'h') set(g, x, dy(+y), 'H');
  // 发梢内侧最深
  for (const y in locks) for (const [a, c] of locks[y]) set(g, c, dy(+y), 'G');
  set(g, 7, dy(20), 'G'); set(g, 20, dy(20), 'G');

  // ===== 3. 腿 + 鞋 =====
  const LEGS = [
    { l: [9, 10], r: [14, 15], lo: 0, ro: 0, ls: [8, 11], rs: [13, 16] },
    { l: [9, 10], r: [14, 15], lo: 1, ro: -1, ls: [8, 12], rs: [13, 16] },
    { l: [9, 10], r: [13, 14], lo: -1, ro: 1, ls: [8, 11], rs: [12, 16] },
  ][leg];
  for (let i = 0; i < 2; i++) {
    hline(g, LEGS.l[0], LEGS.l[1], dy(26 + i + LEGS.lo), 't');
    hline(g, LEGS.r[0], LEGS.r[1], dy(26 + i + LEGS.ro), 'T');
    set(g, LEGS.l[1], dy(26 + i + LEGS.lo), 'T');
  }
  hline(g, LEGS.ls[0], LEGS.ls[1], dy(28 + LEGS.lo), 'Q');
  hline(g, LEGS.ls[0], LEGS.ls[1], dy(29 + LEGS.lo), 'q');
  hline(g, LEGS.rs[0], LEGS.rs[1], dy(28 + LEGS.ro), 'Q');
  hline(g, LEGS.rs[0], LEGS.rs[1], dy(29 + LEGS.ro), 'q');
  set(g, LEGS.ls[1], dy(29 + LEGS.lo), 'o');
  set(g, LEGS.rs[1], dy(29 + LEGS.ro), 'o');

  // ===== 4. 裙子 =====
  // 上身 y18..y22（肩 10 宽：x8..17）
  for (let y = 18; y <= 22; y++) hline(g, 8, 17, dy(y), 'r');
  for (let y = 18; y <= 22; y++) { set(g, 8, dy(y), 'l'); set(g, 9, dy(y), 'l'); }
  for (let y = 19; y <= 22; y++) { set(g, 17, dy(y), 'R'); set(g, 16, dy(y), 'R'); }
  // 白色水手领：只占胸口中段，左右留蓝肩
  hline(g, 10, 15, dy(18), 'c');
  hline(g, 10, 15, dy(19), 'c');
  set(g, 9, dy(18), 'C'); set(g, 16, dy(18), 'C');
  set(g, 10, dy(20), 'C'); set(g, 15, dy(20), 'C');
  // 领结/领口深色小 V
  set(g, 12, dy(20), 'R'); set(g, 13, dy(20), 'R');
  // 裙摆 y23..y25
  row(g, dy(23), [[7, 18, 'r']]);
  row(g, dy(24), [[6, 19, 'r']]);
  row(g, dy(25), [[6, 19, 'R']]);
  set(g, 7, dy(23), 'l'); set(g, 6, dy(24), 'l'); set(g, 6, dy(25), 'l');
  for (let y = 23; y <= 25; y++) { set(g, 11, dy(y), 'R'); set(g, 15, dy(y), 'R'); }
  set(g, 11, dy(23), 'r'); set(g, 15, dy(23), 'r');

  // ===== 5. 手臂（左前 2px / 右后 1~2px）=====
  if (opts.arm === 1) {
    hline(g, 7, 8, dy(19), 'c');
    hline(g, 7, 8, dy(20), 's'); hline(g, 7, 8, dy(21), 's'); hline(g, 7, 8, dy(22), 's');
    set(g, 7, dy(23), 's'); set(g, 8, dy(23), 'd');
    hline(g, 18, 19, dy(18), 'C');
    hline(g, 18, 19, dy(19), 'd'); hline(g, 18, 19, dy(20), 'd');
  } else {
    hline(g, 7, 8, dy(18), 'c');
    for (let y = 19; y <= 22; y++) hline(g, 7, 8, dy(y), 's');
    set(g, 8, dy(21), 'd'); set(g, 8, dy(22), 'd');
    set(g, 7, dy(23), 's');
    hline(g, 18, 19, dy(18), 'C');
    for (let y = 19; y <= 21; y++) hline(g, 18, 19, dy(y), 'd');
  }

  // ===== 6. 脸 + 脖子 =====
  for (const y in FACE) hline(g, FACE[y][0], FACE[y][1], dy(+y), 's');
  // 右脸缘、下巴投影
  for (let y = 11; y <= 15; y++) set(g, 17, dy(y), 'd');
  for (let x = 9; x <= 14; x++) set(g, x, dy(16), 'd');
  set(g, 8, dy(16), 'd'); set(g, 15, dy(16), 'd');
  // 脖子（1 行，压暗）
  hline(g, 10, 14, dy(17), 'd');

  // ===== 7. 刘海：从左上向右斜扫，露额头 =====
  // y7 整片，y8/y9 依次右收，形成一条斜边
  hline(g, 3, 21, dy(7), 'h');
  hline(g, 3, 17, dy(8), 'h');
  hline(g, 3, 12, dy(9), 'h');
  // 斜边下缘的暗影（跟着斜边走，别横贯）
  hline(g, 13, 17, dy(8), 'g');
  hline(g, 9, 12, dy(9), 'g');
  set(g, 3, dy(9), 'g');
  // 右侧一缕垂到颧骨
  hline(g, 18, 21, dy(8), 'h'); hline(g, 18, 21, dy(9), 'h');
  hline(g, 18, 21, dy(10), 'h'); hline(g, 19, 21, dy(11), 'h');
  set(g, 18, dy(10), 'g'); set(g, 18, dy(11), 'g');
  // 刘海受光
  hline(g, 4, 12, dy(7), 'H');
  hline(g, 3, 5, dy(6), 'H');
  set(g, 6, dy(8), 'H'); set(g, 7, dy(8), 'H');
  // 左侧垂发内缘
  for (let y = 9; y <= 16; y++) set(g, 5, dy(y), 'g');

  // ===== 8. 五官 =====
  // 左眼 3×3（外眼角上挑 1px）
  hline(g, 7, 9, dy(12), 'e');
  hline(g, 7, 9, dy(13), 'e');
  hline(g, 7, 8, dy(14), 'e');
  set(g, 7, dy(12), 'w');
  // 右眼 3×3
  hline(g, 14, 16, dy(12), 'e');
  hline(g, 14, 16, dy(13), 'e');
  hline(g, 15, 16, dy(14), 'e');
  set(g, 14, dy(12), 'w');
  // 腮红
  set(g, 6, dy(15), 'k'); set(g, 17, dy(15), 'k');
  // 嘴
  set(g, 11, dy(16), 'm'); set(g, 12, dy(16), 'm');

  return outline(g);
}

const frames = [
  drawFrame({ leg: 0, arm: 0, bob: 0, sway: 1 }),
  drawFrame({ leg: 0, arm: 0, bob: 1, sway: 0 }),
  drawFrame({ leg: 1, arm: 1, bob: 0, sway: 1 }),
  drawFrame({ leg: 2, arm: 1, bob: 0, sway: -1 }),
];

// ---------- 预览 ----------
const zoom = parseInt(process.argv[3] || '12', 10) || 12;
const BG = process.env.BG || 'checker';
const PAD = 4;
const sheetW = W * frames.length + PAD * (frames.length + 1);
const sheetH = H + PAD * 2;
const sheet = Buffer.alloc(sheetW * sheetH * 4, 0);
function put(buf, bw, x, y, rgba) {
  const i = (y * bw + x) * 4;
  buf[i] = rgba[0]; buf[i + 1] = rgba[1]; buf[i + 2] = rgba[2]; buf[i + 3] = 255;
}
for (let y = 0; y < sheetH; y++) for (let x = 0; x < sheetW; x++) {
  if (BG === 'grass') put(sheet, sheetW, x, y, [104, 144, 80]);
  else {
    const dark = ((x >> 3) + (y >> 3)) % 2 === 0;
    put(sheet, sheetW, x, y, dark ? [70, 78, 74] : [86, 95, 90]);
  }
}
frames.forEach((f, fi) => {
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const ch = f[y][x];
    if (ch === '.') continue;
    put(sheet, sheetW, PAD + fi * (W + PAD) + x, PAD + y, P[ch]);
  }
});
const out = process.argv[2] || 'render/player_chibi_preview.png';
function upscale(buf, w, h, z) {
  const dw = w * z, dh = h * z;
  const dst = Buffer.alloc(dw * dh * 4);
  for (let y = 0; y < dh; y++) for (let x = 0; x < dw; x++) {
    const si = ((y / z | 0) * w + (x / z | 0)) * 4, di = (y * dw + x) * 4;
    dst[di] = buf[si]; dst[di + 1] = buf[si + 1]; dst[di + 2] = buf[si + 2]; dst[di + 3] = buf[si + 3];
  }
  return { dst, dw, dh };
}
const big = upscale(sheet, sheetW, sheetH, zoom);
fs.writeFileSync(out, encodePNG(big.dw, big.dh, big.dst));

frames.forEach((f, i) => {
  console.log(`const FRAME_${'ABCD'[i]} := [`);
  f.forEach(r => console.log(`\t"${r.join('')}",`));
  console.log(']');
});
console.log('wrote', out, big.dw + 'x' + big.dh);

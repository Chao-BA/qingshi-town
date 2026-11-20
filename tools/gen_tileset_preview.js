// 生成瓦片效果预览图（纯 Node，无第三方依赖）
// 用法：node tools/gen_tileset_preview.js [atlas.png] [out.png]
// 布局：上半 = 8×6 等距铺地，中央一片用「带小草的草地」瓦片，四周普通草；
//       下半 = 两个单格 5 倍放大对照（左：普通草，右：带小草草地·茂密）。
const fs = require('fs');
const zlib = require('zlib');

const atlasPath = process.argv[2] || 'assets/tiles_ground.png';
const outPath = process.argv[3] || 'render/tileset_tuft_preview.png';
const TW = 64, TH = 32, SCALE = 5;
const OW = 700, OH = 480;
const BG = [0x2e, 0x3a, 0x2b];

// ---------- PNG 解码（本项目生成的 PNG 逐行 filter=0） ----------
function decodePNG(path) {
  const s = fs.readFileSync(path);
  const chunks = [];
  let off = 8;
  while (off < s.length) {
    const len = s.readUInt32BE(off);
    const type = s.toString('ascii', off + 4, off + 8);
    if (type === 'IDAT') chunks.push(s.subarray(off + 8, off + 8 + len));
    off += 12 + len;
  }
  const W = s.readUInt32BE(16), H = s.readUInt32BE(20);
  const raw = zlib.inflateSync(Buffer.concat(chunks));
  const stride = W * 4 + 1;
  const p = Buffer.alloc(W * H * 4);
  for (let y = 0; y < H; y++) raw.copy(p, y * W * 4, y * stride + 1, (y + 1) * stride);
  return { W, H, p };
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
    chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

// ---------- 画布 ----------
const A = decodePNG(atlasPath);
const C = Buffer.alloc(OW * OH * 4);
for (let i = 0; i < OW * OH; i++) {
  C[i * 4] = BG[0]; C[i * 4 + 1] = BG[1]; C[i * 4 + 2] = BG[2]; C[i * 4 + 3] = 255;
}
function put(x, y, r, g, b) {
  if (x < 0 || y < 0 || x >= OW || y >= OH) return;
  const i = (y * OW + x) * 4;
  C[i] = r; C[i + 1] = g; C[i + 2] = b; C[i + 3] = 255;
}

// 把一个瓦片以 scale 倍贴到画布 (ox, oy) 左上角
function drawTile(ax, ay, ox, oy, scale) {
  for (let ly = 0; ly < TH; ly++) {
    for (let lx = 0; lx < TW; lx++) {
      const si = ((ay * TH + ly) * A.W + ax * TW + lx) * 4;
      if (A.p[si + 3] === 0) continue;
      for (let dy = 0; dy < scale; dy++)
        for (let dx = 0; dx < scale; dx++)
          put(ox + lx * scale + dx, oy + ly * scale + dy,
            A.p[si], A.p[si + 1], A.p[si + 2]);
    }
  }
}

// 上半：8×6 等距铺地，中央 3×3 区域用带小草的草地
// 按 x+y 从北到南绘制，保证等距遮挡顺序
for (let s = 0; s <= 12; s++) {
  for (let y = 0; y < 6; y++) {
    const x = s - y;
    if (x < 0 || x > 7) continue;
    const cx = 350 + (x - y) * 32;
    const cy = 30 + (x + y) * 16;
    const tuft = (x >= 3 && x <= 5 && y >= 2 && y <= 4);
    const ax = tuft ? 4 + (x + y) % 2 : (x + y) % 6;
    const ay = tuft ? 1 : 0;
    drawTile(ax, ay, cx - 32, cy - 16, 1);
  }
}

// 下半：单格 5 倍放大对照
// 左：普通草 (0,0)；右：带小草草地·茂密 (5,1)
function frame(x, y, w, h, color) {
  for (let i = 0; i < w; i++) { put(x + i, y, ...color); put(x + i, y + h - 1, ...color); }
  for (let j = 0; j < h; j++) { put(x, y + j, ...color); put(x + w - 1, y + j, ...color); }
}
const FRAME = [0x6f, 0x8a, 0x55];
const bigW = TW * SCALE, bigH = TH * SCALE;
drawTile(0, 0, 30, 300, SCALE);
frame(30, 300, bigW, bigH, FRAME);
drawTile(5, 1, 370, 300, SCALE);
frame(370, 300, bigW, bigH, FRAME);

fs.writeFileSync(outPath, encodePNG(OW, OH, C));
console.log('已生成', outPath, `${OW}x${OH}`);

// 生成 2×8 footprint 的等距菱形模板（生图几何约束用）
// 用法：node tools/gen_template.js [out.png]
// 画布 1536×1024；红色菱形 = 8×2 占格的接地轮廓（总宽:总高 = 2:1，长边:短边跨度 = 4:1）
const fs = require('fs');
const zlib = require('zlib');

const W = 1536, H = 1024;
const buf = Buffer.alloc(W * H * 4, 255); // 白底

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

function set(x, y, r, g, b) {
  if (x < 0 || y < 0 || x >= W || y >= H) return;
  const i = (y * W + x) * 4;
  buf[i] = r; buf[i + 1] = g; buf[i + 2] = b;
}

// 8×2 footprint 菱形（比例 4:1 的两邻边跨度，总宽:总高=2:1）
const N = [528, 500], E = [1168, 820], S = [1008, 900], Wc = [368, 580];

// 淡红填充
for (let y = 0; y < H; y++) {
  for (let x = 0; x < W; x++) {
    // 菱形内部判定：|x-cx|/a + |y-cy|/b <= 1（旋转菱形用射线法简化：逐边同侧判定）
    const inside =
      (x - N[0]) * (E[1] - N[1]) - (y - N[1]) * (E[0] - N[0]) >= 0 &&
      (x - E[0]) * (S[1] - E[1]) - (y - E[1]) * (S[0] - E[0]) >= 0 &&
      (x - S[0]) * (Wc[1] - S[1]) - (y - S[1]) * (Wc[0] - S[0]) >= 0 &&
      (x - Wc[0]) * (N[1] - Wc[1]) - (y - Wc[1]) * (N[0] - Wc[0]) >= 0;
    if (inside) set(x, y, 255, 232, 232);
  }
}

// 红色描边（4px，沿四条边以 0.5 步长走）
function edge(a, b) {
  const dx = b[0] - a[0], dy = b[1] - a[1];
  const len = Math.max(Math.abs(dx), Math.abs(dy));
  for (let t = 0; t <= len; t += 0.5) {
    const x = Math.round(a[0] + dx * t / len);
    const y = Math.round(a[1] + dy * t / len);
    for (let oy = 0; oy < 4; oy++) for (let ox = 0; ox < 4; ox++) set(x + ox, y + oy, 220, 30, 30);
  }
}
edge(N, E); edge(E, S); edge(S, Wc); edge(Wc, N);

fs.writeFileSync(process.argv[2] || 'assets/raw/template_2x8.png', encodePNG(W, H, buf));
console.log('saved', process.argv[2] || 'assets/raw/template_2x8.png');
console.log('diamond N=%j E=%j S=%j W=%j', N, E, S, Wc);

// 风格样片：按参考图配色，画一条 2:1 等距的弯曲小河（目标效果图，不是最终瓦片）
// 用法: node tools/gen_water_probe.js
// 输出: render/water_probe.png (1x，512x272)
const fs = require('fs');
const zlib = require('zlib');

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
  ihdr[8] = 8; ihdr[9] = 6; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

// ---------- 画布 ----------
const HW = 32, HH = 16;
const GW = 8, GH = 7;                 // 逻辑格数
const OX = GH * HW + 16, OY = 16;
const CW = (GW + GH) * HW + 32;       // 512
const CH = (GW + GH) * HH + 32;       // 272
const buf = Buffer.alloc(CW * CH * 4, 0);

function px(x, y, c, a = 255) {
  if (x < 0 || y < 0 || x >= CW || y >= CH) return;
  const i = (y * CW + x) * 4;
  buf[i] = Math.max(0, Math.min(255, c[0])) | 0;
  buf[i + 1] = Math.max(0, Math.min(255, c[1])) | 0;
  buf[i + 2] = Math.max(0, Math.min(255, c[2])) | 0;
  buf[i + 3] = a;
}
const hex = s => [parseInt(s.slice(0, 2), 16), parseInt(s.slice(2, 4), 16), parseInt(s.slice(4, 6), 16)];
const mix = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
const scale = (c, k) => [c[0] * (1 + k), c[1] * (1 + k), c[2] * (1 + k)];

// ---------- 参考图取色 ----------
const GRASS = hex('609848');
const GRASS_L = hex('70a850');
const GRASS_D = hex('4e8440');
const TUFT = hex('3e6b30');
const FLOWER = hex('e8e8d8');
const BANK_TOP = hex('a09068');
const BANK_TOP_L = hex('c2ae82');
const BANK_SIDE = hex('504830');
const OUTLINE = hex('2c2418');
const WATER = hex('788880');
const WATER_D = hex('6a7a74');
const PEBBLE = hex('a2ada5');
const PEBBLE_D = hex('4d5c55');
const FOAM = hex('e8e8e8');

// ---------- 噪声 ----------
function hash2(x, y) {
  let h = x * 374761393 + y * 668265263;
  h = (h ^ (h >>> 13)) * 1274126177;
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}
function vnoise(x, y) {
  const ix = Math.floor(x), iy = Math.floor(y);
  const fx = x - ix, fy = y - iy;
  const sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy);
  const a = hash2(ix, iy), b = hash2(ix + 1, iy), c = hash2(ix, iy + 1), d = hash2(ix + 1, iy + 1);
  return (a + (b - a) * sx) + ((c + (d - c) * sx) - (a + (b - a) * sx)) * sy;
}

// ---------- 河道中心线（屏幕坐标，手调成 S 形） ----------
const RAW = [[76, 148], [150, 128], [236, 168], [318, 152], [398, 118], [450, 104]];
function catmull(p0, p1, p2, p3, t) {
  const t2 = t * t, t3 = t2 * t;
  return [
    0.5 * ((2 * p1[0]) + (-p0[0] + p2[0]) * t + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2 + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3),
    0.5 * ((2 * p1[1]) + (-p0[1] + p2[1]) * t + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2 + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3),
  ];
}
const PATH = [];
for (let i = 0; i < RAW.length - 1; i++) {
  const p0 = RAW[Math.max(0, i - 1)], p1 = RAW[i], p2 = RAW[i + 1], p3 = RAW[Math.min(RAW.length - 1, i + 2)];
  const steps = 24;
  for (let s = 0; s < steps; s++) PATH.push(catmull(p0, p1, p2, p3, s / steps));
}
PATH.push(RAW[RAW.length - 1]);

function distToPath(x, y) {
  let best = 1e9;
  for (let i = 0; i < PATH.length - 1; i++) {
    const a = PATH[i], b = PATH[i + 1];
    const vx = b[0] - a[0], vy = b[1] - a[1];
    const wx = x - a[0], wy = y - a[1];
    const len2 = vx * vx + vy * vy || 1;
    let t = (wx * vx + wy * vy) / len2;
    t = t < 0 ? 0 : t > 1 ? 1 : t;
    const dx = wx - vx * t, dy = wy - vy * t;
    const d = Math.sqrt(dx * dx + dy * dy);
    if (d < best) best = d;
  }
  return best;
}

// ---------- 尺寸参数（屏幕像素） ----------
const HALF = 26;      // 河道半宽
const RIM = 7;        // 河岸顶面宽度
const WALL = 5;       // 河岸立面高度
const FOAM_W = 2;

// ---------- 逐像素着色 ----------
for (let y = 0; y < CH; y++) {
  for (let x = 0; x < CW; x++) {
    // 是否在地图菱形内
    const sx = x - OX, sy = y - OY;
    const gx = (sx / HW + sy / HH) / 2;
    const gy = (sy / HH - sx / HW) / 2;
    if (gx < 0 || gy < 0 || gx > GW || gy > GH) continue;

    const d0 = distToPath(x, y);
    // 低频扰动：让岸线不平行，像自然冲刷出来的
    const d = d0 + (vnoise(x * 0.045, y * 0.07) - 0.5) * 5.0;

    if (d > HALF + RIM) {
      // ---- 草地：底子平滑，靠成簇的深色斑点和小草簇做质感 ----
      let c = mix(GRASS, GRASS_L, vnoise(x * 0.11, y * 0.11) * 0.55);
      const h = hash2(Math.floor(x / 2), Math.floor(y / 2));
      if (h > 0.935) c = mix(c, GRASS_D, 0.45);
      if (h > 0.975) c = mix(c, TUFT, 0.9);
      // 小草簇：3px 竖排
      if (hash2(Math.floor(x / 5) + 131, Math.floor(y / 5) + 47) > 0.955) {
        const ty = y % 5;
        if (ty < 3) c = mix(c, TUFT, 0.8);
      }
      if (hash2(Math.floor(x / 3) + 977, Math.floor(y / 3) + 311) > 0.9975) c = FLOWER;
      // 与河岸交界的暗线
      if (d < HALF + RIM + 1.2) c = mix(c, OUTLINE, 0.5);
      px(x, y, c);
      continue;
    }

    if (d > HALF) {
      // ---- 河岸顶面：外沿亮、靠水压暗，两侧都压一道深线 ----
      let c = mix(BANK_TOP, BANK_TOP_L, vnoise(x * 0.33, y * 0.33) * 0.5);
      c = mix(c, BANK_SIDE, Math.max(0, (HALF + 3 - d) / 4) * 0.9);
      if (d > HALF + RIM - 2.2) c = mix(c, BANK_TOP_L, 0.7);
      if (d > HALF + RIM - 1.0) c = mix(c, OUTLINE, 0.75);
      px(x, y, c);
      continue;
    }

    if (d > HALF - WALL) {
      // ---- 河岸立面（沉在水侧，假装是悬着的岸壁） ----
      let c = mix(BANK_SIDE, OUTLINE, 0.18);
      if (d > HALF - 1.2) c = mix(c, OUTLINE, 0.55);
      px(x, y, c);
      continue;
    }

    // ---- 水面 ----
    let c = mix(WATER_D, WATER, 0.5 + vnoise(x * 0.035, y * 0.035) * 0.5);
    // 顺流的细亮纹
    const flow = vnoise(x * 0.02, y * 0.16);
    if (flow > 0.72 && hash2(Math.floor(x / 3), Math.floor(y / 2) + 51) > 0.55) c = mix(c, WATER_D, 0.35);
    // 岸壁投影 + 河心略深，做出水道纵深感
    const edge = HALF - WALL;
    c = mix(c, WATER_D, Math.max(0, 1 - d / edge) * 0.35);
    if (d < edge + 10) c = mix(c, WATER_D, (1 - (d - edge) / 10) * 0.6);
    // 水底卵石（屏幕空间成圆形，大小/深浅都有变化，河心更稀）
    const pc = 12;
    const cx = Math.floor(x / pc), cy = Math.floor(y / pc);
    const ox = (cx + 0.2 + hash2(cx, cy) * 0.6) * pc;
    const oy = (cy + 0.2 + hash2(cx + 41, cy + 17) * 0.6) * pc;
    const rr = 1.8 + hash2(cx + 7, cy + 3) * 2.4;
    const pd = Math.hypot(x - ox, y - oy);
    const skip = d < edge * 0.45 && hash2(cx + 19, cy + 5) < 0.35;
    if (pd < rr && !skip) {
      const tone = hash2(cx + 3, cy + 9);
      let stone = tone > 0.62 ? PEBBLE : tone > 0.3 ? mix(PEBBLE, WATER, 0.3) : mix(PEBBLE, PEBBLE_D, 0.3);
      const lit = (x - ox) * 0.4 + (y - oy) * 0.9;
      c = mix(stone, WATER, Math.max(0, pd / rr - 0.5) * 0.55);
      if (lit > rr * 0.35) c = mix(c, PEBBLE_D, 0.5);
    } else if (pd < rr + 1) {
      c = mix(c, PEBBLE_D, 0.25);
    }
    // 岸边泡沫
    if (d > edge - FOAM_W && d <= edge) {
      const dash = hash2(Math.floor(x / 2), Math.floor(y / 2) + 77);
      if (dash > 0.22) c = mix(FOAM, c, dash > 0.6 ? 0.25 : 0.7);
    }
    px(x, y, c);
  }
}

fs.mkdirSync('render', { recursive: true });
fs.writeFileSync('render/water_probe.png', encodePNG(CW, CH, buf));
console.log(`wrote render/water_probe.png ${CW}x${CH}`);

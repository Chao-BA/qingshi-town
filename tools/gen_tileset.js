// 生成 2:1 等距菱形地面瓦片图集（纯 Node，无第三方依赖）
// 用法：node tools/gen_tileset.js [out.png]
// 图集：8 列 × 2 行，每格 64×32（对应游戏 TW=64, TH=32）
//   row0: 草地×6, 石板×2
//   row1: 土路×2, 菜畦×2
const fs = require('fs');
const zlib = require('zlib');

const TW = 64, TH = 32, COLS = 8, ROWS = 2;
const W = TW * COLS, H = TH * ROWS;
const buf = Buffer.alloc(W * H * 4, 0);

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

// ---------- 绘制工具 ----------
function px(x, y, r, g, b, a = 255) {
  if (x < 0 || y < 0 || x >= W || y >= H) return;
  const i = (y * W + x) * 4;
  buf[i] = r | 0; buf[i + 1] = g | 0; buf[i + 2] = b | 0; buf[i + 3] = a;
}
function hex(s) {
  return [parseInt(s.slice(0, 2), 16), parseInt(s.slice(2, 4), 16), parseInt(s.slice(4, 6), 16)];
}
function shade(c, k) {
  return [c[0] * (1 + k), c[1] * (1 + k), c[2] * (1 + k)];
}
function rng(seed) {
  let s = seed >>> 0 || 1;
  return () => {
    s ^= s << 13; s >>>= 0;
    s ^= s >> 17;
    s ^= s << 5; s >>>= 0;
    return s / 4294967296;
  };
}

// 在某个瓦片坐标内判断是否落在 2:1 菱形内
function inDiamond(lx, ly) {
  const dx = lx + 0.5 - TW / 2;
  const dy = ly + 0.5 - TH / 2;
  return Math.abs(dx) / (TW / 2) + Math.abs(dy) / (TH / 2) <= 1.0;
}

// 填充菱形底色
function fillTile(cx, cy, color) {
  const ox = cx * TW, oy = cy * TH;
  for (let y = 0; y < TH; y++)
    for (let x = 0; x < TW; x++)
      if (inDiamond(x, y)) px(ox + x, oy + y, color[0], color[1], color[2], 255);
}

// 菱形内可绘制点
function plotTile(cx, cy, lx, ly, color, a = 255) {
  if (lx < 0 || ly < 0 || lx >= TW || ly >= TH) return;
  if (!inDiamond(lx, ly)) return;
  px(cx * TW + lx, cy * TH + ly, color[0], color[1], color[2], a);
}

// 2×2 噪点块
function blotch(cx, cy, lx, ly, color) {
  for (let dy = 0; dy < 2; dy++)
    for (let dx = 0; dx < 2; dx++)
      plotTile(cx, cy, lx + dx, ly + dy, color);
}

// ---------- 各类瓦片 ----------
const GRASS = hex('5b7d46');
const GRASS_TUFT = hex('4a6b36');

function grassTile(cx, cy, seed, withTufts) {
  fillTile(cx, cy, GRASS);
  const r = rng(seed);
  for (let i = 0; i < 16; i++) {
    const lx = Math.floor(r() * TW), ly = Math.floor(r() * TH);
    const k = r() < 0.5 ? 0.10 : -0.10;
    blotch(cx, cy, lx, ly, shade(GRASS, k));
  }
  if (withTufts) {
    for (let i = 0; i < 3; i++) {
      const lx = 12 + Math.floor(r() * 40), ly = 8 + Math.floor(r() * 16);
      plotTile(cx, cy, lx, ly, GRASS_TUFT);
      plotTile(cx, cy, lx, ly + 1, GRASS_TUFT);
      plotTile(cx, cy, lx + 1, ly + 1, GRASS_TUFT);
    }
  }
}

const STONE = hex('8b8b82');
function stoneTile(cx, cy, seed) {
  fillTile(cx, cy, STONE);
  const r = rng(seed);
  for (let i = 0; i < 14; i++) {
    const lx = Math.floor(r() * TW), ly = Math.floor(r() * TH);
    blotch(cx, cy, lx, ly, shade(STONE, r() < 0.5 ? 0.07 : -0.07));
  }
  // 石板拼缝：两条 2:1 斜线（与菱形边平行）
  for (let t = 0; t < TW; t += 1) {
    const lx = t, ly = Math.round(TH / 4 + t / 2);
    plotTile(cx, cy, lx, ly, shade(STONE, -0.22));
    const lx2 = t, ly2 = Math.round((TH * 3) / 4 - t / 2);
    plotTile(cx, cy, lx2, ly2, shade(STONE, -0.22));
  }
}

const DIRT = hex('8b714f');
function dirtTile(cx, cy, seed) {
  fillTile(cx, cy, DIRT);
  const r = rng(seed);
  // 黄土路面：只有深浅不一的土斑，不放石子
  for (let i = 0; i < 20; i++) {
    const lx = Math.floor(r() * TW), ly = Math.floor(r() * TH);
    blotch(cx, cy, lx, ly, shade(DIRT, r() < 0.5 ? 0.08 : -0.08));
  }
  // 浅浅的车辙/踩踏痕（沿 2:1 方向，颜色只差一档，不形成硬线）
  for (let t = 8; t < 56; t++) {
    const lx = t, ly = Math.round(TH / 2 + (t - 32) / 4);
    plotTile(cx, cy, lx, ly, shade(DIRT, r() < 0.5 ? 0.05 : -0.05));
  }
}

const FIELD = hex('58412e');
const LEAF = hex('4e7a33');
function fieldTile(cx, cy, seed) {
  fillTile(cx, cy, FIELD);
  const r = rng(seed);
  for (let i = 0; i < 12; i++) {
    const lx = Math.floor(r() * TW), ly = Math.floor(r() * TH);
    blotch(cx, cy, lx, ly, shade(FIELD, r() < 0.5 ? 0.12 : -0.12));
  }
  // 三行菜苗（水平条带，与旧版程序化绘制一致）
  for (let i = -1; i <= 1; i++) {
    const y0 = 16 + i * 4 - 2;
    for (let lx = 22; lx < 42; lx++)
      for (let dy = 0; dy < 2; dy++)
        plotTile(cx, cy, lx, y0 + dy, shade(LEAF, -r() * 0.25));
  }
}

// ---------- 排布 ----------
grassTile(0, 0, 11, false);
grassTile(1, 0, 22, true);
grassTile(2, 0, 33, false);
grassTile(3, 0, 44, true);
grassTile(4, 0, 55, false);
grassTile(5, 0, 66, true);
stoneTile(6, 0, 77);
stoneTile(7, 0, 88);
dirtTile(0, 1, 99);
dirtTile(1, 1, 111);
fieldTile(2, 1, 122);
fieldTile(3, 1, 133);

const out = process.argv[2] || 'assets/tiles_ground.png';
fs.writeFileSync(out, encodePNG(W, H, buf));

// 输出索引表，方便代码里映射
console.log('已生成', out, `${W}x${H}`);
console.log(JSON.stringify({
  tile_size: [TW, TH], atlas: [COLS, ROWS],
  tiles: {
    grass: [[0, 0], [1, 0], [2, 0], [3, 0], [4, 0], [5, 0]],
    stone: [[6, 0], [7, 0]],
    dirt: [[0, 1], [1, 1]],
    field: [[2, 1], [3, 1]],
  },
}));

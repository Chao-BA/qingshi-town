// 地表瓦片配色变体生成器：不改 gen_tileset.js 本体，只替换调色板常量后重跑。
// 用法：node tools/_tileset_variant.js A|B|C out.png
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const SRC = path.join(__dirname, 'gen_tileset.js');
const src = fs.readFileSync(SRC, 'utf8');

// 现状（对照）
const BASE = {
  GRASS: '689050', GRASS_L: '739a58', GRASS_D: '5f8547',
  PALE_DOT_0: '5f8f42', PALE_DOT_1: '547f39',
  STONE: '8b8b82', DIRT: '8b714f',
  FIELD: '58412e', LEAF: '4e7a33',
  SAND: 'd8bf92', SAND_DARK: 'c2a878', SAND_GRASS: '7c9a4e',
  COBBLE_GROUT: '6e6353', COBBLE_STONE: 'b3afa2', COBBLE_HILITE: 'd6d2c4',
  COBBLE_SHADE: '8a857a', COBBLE_GRASS: '7c9a4e',
  TUFT_ROOT: '3a5f24', TUFT_MID: '4d7730', TUFT_LIGHT: '6a9445', TUFT_FLOWER: 'b9c78e',
};

// A 青石冷调：草去黄压饱和（苔绿），石/路往青灰，沙土去暖。配深灰瓦 + 白墙。
const A = {
  GRASS: '5e7a4c', GRASS_L: '6a8455', GRASS_D: '546e44',
  PALE_DOT_0: '526b3e', PALE_DOT_1: '47603a',
  STONE: '8a908a', DIRT: '7f6d55',
  FIELD: '4e3b2c', LEAF: '456b31',
  SAND: 'c9b894', SAND_DARK: 'b2a07e', SAND_GRASS: '6d8a48',
  COBBLE_GROUT: '5f5c52', COBBLE_STONE: 'a7aaa1', COBBLE_HILITE: 'c8cbc2',
  COBBLE_SHADE: '7e8179', COBBLE_GRASS: '6d8a48',
  TUFT_ROOT: '33512a', TUFT_MID: '44602f', TUFT_LIGHT: '5c7f42', TUFT_FLOWER: 'b3bd90',
};

// B 暖夯土：草偏黄绿，路面暖褐、沙土更暖。配茅草老屋。
const B = {
  GRASS: '6f8a48', GRASS_L: '7d9a53', GRASS_D: '637d40',
  PALE_DOT_0: '67853f', PALE_DOT_1: '5a763a',
  STONE: '8e8a7e', DIRT: '8f7550',
  FIELD: '5c4330', LEAF: '527f36',
  SAND: 'ddc08d', SAND_DARK: 'c6a877', SAND_GRASS: '84993f',
  COBBLE_GROUT: '6d604d', COBBLE_STONE: 'b5ada0', COBBLE_HILITE: 'd9d0be',
  COBBLE_SHADE: '8b8271', COBBLE_GRASS: '84993f',
  TUFT_ROOT: '3f5e22', TUFT_MID: '54762e', TUFT_LIGHT: '739545', TUFT_FLOWER: 'c3c890',
};

const ALL = { BASE, A, B };
const key = process.argv[2];
const out = process.argv[3];
if (!ALL[key]) { console.error('need variant BASE|A|B'); process.exit(1); }
if (!out) { console.error('need out path'); process.exit(1); }

// 按常量名替换字面量。PALE_DOTS / 其他数组里的两个点单独处理。
const P = ALL[key];
let code = src;

const swap = (hexOld, hexNew) => {
  const re = new RegExp(hexOld, 'gi');
  if (!re.test(code)) console.warn('miss', hexOld);
  code = code.replace(new RegExp(hexOld, 'gi'), hexNew);
};

// 先处理数组里两个点（PALE_DOTS）——它们没有命名常量
if (key !== 'BASE') {
  code = code.replace(/hex\('5f8f42'\)/, `hex('${P.PALE_DOT_0}')`);
  code = code.replace(/hex\('547f39'\)/, `hex('${P.PALE_DOT_1}')`);
}

for (const name of Object.keys(BASE)) {
  if (name.startsWith('PALE_DOT')) continue;
  const oldHex = BASE[name], newHex = P[name];
  if (!newHex) continue;
  if (oldHex.toLowerCase() === newHex.toLowerCase()) continue;
  swap(oldHex, newHex);
}

// 防止误改输出路径逻辑：把写死默认值换掉
code = code.replace(/process\.argv\[2\] \|\| 'assets\/tiles_ground\.png'/, `'${out.replace(/\\/g, '/')}'`);

const tmp = path.join(__dirname, `_tmp_tiles_${key}.js`);
fs.writeFileSync(tmp, code);
try {
  const res = execFileSync(process.execPath, [tmp, out], { encoding: 'utf8' });
  console.log(res.trim().split('\n')[0]);
} finally {
  fs.unlinkSync(tmp);
}

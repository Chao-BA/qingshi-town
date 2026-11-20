const fs = require('fs');
const { execSync } = require('child_process');

const mainPath = 'main.gd';
let src = fs.readFileSync(mainPath, 'utf8');

// 从生成器拿 4 帧 ASCII
const out = execSync('node tools/gen_player.js render/player_chibi_preview.png 8').toString();
const frames = {};
for (const letter of ['A', 'B', 'C', 'D']) {
  const re = new RegExp(`const FRAME_${letter} := \\[([\\s\\S]*?)\\n\\]`);
  const m = out.match(re);
  if (!m) throw new Error('missing frame ' + letter);
  frames[letter] = m[1].trimEnd();
}

const block = `# 角色像素图（20×25，四帧：站立 A/B、迈步 A/B）
# 银白长发 + 蓝裙的小人（照用户给的 chibi 立绘重画，去掉手里的武器）
const SPRITE_PAL := {
	"H": Color("f9f6ee"), "h": Color("e8e1d3"), "g": Color("c4bcae"),
	"s": Color("f6ddd0"), "d": Color("deb5a8"), "k": Color("e89e94"),
	"e": Color("38313e"), "w": Color("ffffff"), "m": Color("c68580"),
	"r": Color("88a0c8"), "R": Color("63779e"), "l": Color("a6badd"),
	"c": Color("f0f2f7"), "t": Color("f1eae0"), "b": Color("48404e"),
	"o": Color("2a2530")
}
const FRAME_A := [${frames.A}
]
const FRAME_B := [${frames.B}
]
const FRAME_C := [${frames.C}
]
const FRAME_D := [${frames.D}
]


`;

let start = src.indexOf('# 角色像素图（12×18，两帧走路）');
if (start < 0) start = src.indexOf('# 角色像素图（20×25，四帧：站立 A/B、迈步 A/B）');
const endMark = '# ---------------- 通用绘制层 ----------------';
const end = src.indexOf(endMark);
if (start < 0 || end < 0) throw new Error('anchor not found');
src = src.slice(0, start) + block + src.slice(end);

// 尺寸 12×18 -> 20×25
src = src.replace('var w: float = 12.0 * SPRITE_SCALE', 'var w: float = 20.0 * SPRITE_SCALE');
src = src.replace('var h: float = 18.0 * SPRITE_SCALE', 'var h: float = 25.0 * SPRITE_SCALE');

// 四帧
src = src.replace('frames = [_make_tex(FRAME_A), _make_tex(FRAME_B)]',
  'frames = [_make_tex(FRAME_A), _make_tex(FRAME_B), _make_tex(FRAME_C), _make_tex(FRAME_D)]');

// 走路用 C/D 交替
src = src.replace('player_sprite.texture = frames[1] if int(mt * 4.0) % 2 == 1 else frames[0]',
  'player_sprite.texture = frames[2 + int(mt * 4.0) % 2]');

fs.writeFileSync(mainPath, src);
console.log('patched main.gd');

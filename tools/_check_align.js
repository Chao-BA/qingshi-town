#!/usr/bin/env node
// 编辑器 ↔ 游戏 坐标对账：两边每个物件的精灵世界坐标必须逐像素相等。
// 用法：node tools/_check_align.js [--tol=0.6]
// 依赖：tools/_dump_editor.gd（编辑器侧 JSON）、main.gd 的 --dump-props（游戏侧 JSON）
const { execFileSync } = require('child_process');
const path = require('path');

const GODOT = process.env.GODOT_EXE || 'D:/像素小游戏/2026-11-11-10-44-33/tools/godot/Godot_v4.7.2-stable_win64_console.exe';
const CWD = path.resolve(__dirname, '..');
const tol = Number((process.argv.find(a => a.startsWith('--tol=')) || '--tol=0.6').split('=')[1]);

function run(args) {
  try {
    return execFileSync(GODOT, ['--path', '.', ...args], { cwd: CWD, encoding: 'utf8', timeout: 120000 });
  } catch (e) {
    return String(e.stdout || '') + String(e.stderr || '');
  }
}
function grab(tag, out) {
  const line = out.split(/\r?\n/).find(l => l.includes(tag));
  if (!line) return null;
  return JSON.parse(line.slice(line.indexOf(tag) + tag.length).trim());
}

// --v2：对第二套地图（level_editor_v2 + layout_v2）做同一套对账
const v2 = process.argv.includes('--v2');
const scene = v2 ? 'res://scenes/editor/level_editor_v2.tscn' : 'res://scenes/editor/level_editor.tscn';
const layout = v2 ? 'res://assets/layout_v2.json' : 'res://assets/layout.json';
const ed = grab('[ED]', run(['--script', 'res://tools/_dump_editor.gd', '--', '--scene=' + scene, '--layout=' + layout]));
const gm = grab('[GAME]', run(['--', '--dump-props', '--nogrid', '--layout=' + layout]));
if (!ed || !gm) {
  console.error('取数失败：编辑器侧', !!ed, '游戏侧', !!gm);
  process.exit(2);
}

// 按 名字+格 配对（同名多份时用格区分；同格多份按出现顺序）
const key = o => `${o.name}@${o.grid[0]},${o.grid[1]}`;
const bucket = list => {
  const m = new Map();
  for (const o of list) {
    const k = key(o);
    if (!m.has(k)) m.set(k, []);
    m.get(k).push(o);
  }
  for (const v of m.values()) v.sort((a, b) => a.sprite[0] - b.sprite[0] || a.sprite[1] - b.sprite[1]);
  return m;
};
const em = bucket(ed), gmm = bucket(gm);

let fails = 0, checked = 0;
const rows = [];
for (const [k, ev] of em) {
  const gv = gmm.get(k) || [];
  if (gv.length !== ev.length) {
    rows.push([k, `${ev.length} 个`, `${gv.length} 个`, '数量不一致', 'FAIL']);
    fails++;
    continue;
  }
  for (let i = 0; i < ev.length; i++) {
    const a = ev[i], b = [...gv].sort((x, y) => x.sprite[0] - y.sprite[0] || x.sprite[1] - y.sprite[1])[i];
    const dx = b.sprite[0] - a.sprite[0], dy = b.sprite[1] - a.sprite[1];
    const ds = Math.max(Math.abs(b.scale[0] - a.scale[0]), Math.abs(b.scale[1] - a.scale[1]));
    const ok = Math.abs(dx) <= tol && Math.abs(dy) <= tol && ds <= 0.002;
    checked++;
    if (!ok) fails++;
    rows.push([k, `(${a.sprite[0].toFixed(1)}, ${a.sprite[1].toFixed(1)})`,
      `(${b.sprite[0].toFixed(1)}, ${b.sprite[1].toFixed(1)})`,
      `dx=${dx.toFixed(1)} dy=${dy.toFixed(1)} ds=${ds.toFixed(4)}`, ok ? 'OK' : 'FAIL']);
  }
}
const onlyGame = [...gmm.keys()].filter(k => !em.has(k));
for (const k of onlyGame) {
  rows.push([k, '—', `${gmm.get(k).length} 个`, '编辑器里没有', 'FAIL']);
  fails++;
}

const w = [26, 26, 26, 34, 6];
const head = ['物件@格', '编辑器精灵', '游戏精灵', '差值', '结果'];
const line = (cells) => cells.map((c, i) => String(c).padEnd(w[i])).join(' ');
console.log(line(head));
console.log('-'.repeat(w.reduce((a, b) => a + b + 1, 0)));
for (const r of rows) console.log(line(r));
console.log(`\n对齐检查：${checked} 项比对，fails=${fails}（容差 ${tol}px）`);
process.exit(fails === 0 ? 0 : 1);

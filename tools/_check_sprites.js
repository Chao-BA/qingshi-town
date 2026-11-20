// 校验每个物件的落点：mox/moy 必须正好落在贴图「最底部不透明像素」上。
//
// 为什么需要这个：工坊 `render --godot-prefab` 在导出预制体时会顺手把贴图改写成
// 「裁掉透明边」的版本（例：508×592 → 404×344），而 mox/moy 是按完整画布算出来的。
// 于是精灵整体被画歪（这次歪了 49,57 px），编辑器里青色占用格就整体跑到房子右下角
// 的草地上——看着像「格子没修」，其实是贴图被裁了。
//
// 用法：node tools/_check_sprites.js             # 校验 main.gd 里所有 PROPS
//       node tools/_check_sprites.js a.png 12 34 # 校验单张：图 mox moy
const fs = require('fs');
const path = require('path');
const { readPNG } = require('./_pnglib.js');

const ROOT = path.resolve(__dirname, '..');
const TOL = 2.0; // 容忍 2px：菱形底尖的像素取整误差

// 这几个物件的 mox/moy 本来就故意不等于「最底部像素」，不参与判定（只打出来看）：
//   民居墙体/屋顶 = 一栋房子拆两片，锚点按整栋取，屋顶还有 yOff=-129
//   包子        = 摆在桌面上的小件，yOff=-4.5 故意抬高
//   巨石        = 锚点放在石头「陷进地里」的位置，差 40tex × 0.229 ≈ 9 世界像素
const SKIP = new Set(['民居墙体', '民居屋顶', '包子', '巨石', '工坊民居']);
// 工坊民居（无台基版）：mox/moy 是占地矩形南顶点，两根廊柱之间那儿是空地，没有像素

function bottomTip(pngPath) {
  const s = readPNG(pngPath);
  for (let y = s.h - 1; y >= 0; y--) {
    let mn = 1e9, mx = -1;
    for (let x = 0; x < s.w; x++) {
      if (s.data[(y * s.w + x) * 4 + 3] > 16) {
        if (x < mn) mn = x;
        if (x > mx) mx = x;
      }
    }
    if (mx >= 0) return { w: s.w, h: s.h, y, x: (mn + mx) / 2 };
  }
  return { w: s.w, h: s.h, y: -1, x: -1 };
}

function check(label, pngPath, mox, moy) {
  const soft = SKIP.has(label);
  if (!fs.existsSync(pngPath)) {
    return { label, ok: soft, soft, msg: '缺文件 ' + pngPath };
  }
  const t = bottomTip(pngPath);
  if (t.y < 0) {
    return { label, ok: false, msg: '整张图全透明 ' + pngPath };
  }
  const dx = mox - t.x;
  const dy = moy - t.y;
  const tooSmall = moy > t.h + 0.5 || mox > t.w + 0.5;
  const ok = soft ? true : (Math.abs(dx) <= TOL && Math.abs(dy) <= TOL && !tooSmall);
  return {
    label, ok, soft, w: t.w, h: t.h, tipX: t.x, tipY: t.y, mox, moy, dx, dy, tooSmall,
  };
}

function report(r) {
  if (r.soft && r.msg) {
    console.log(`  SKIP ${r.label.padEnd(10)} ${r.msg}`);
  } else if (r.soft) {
    console.log(`  SKIP ${r.label.padEnd(10)} ${r.w}x${r.h}  底尖(${r.tipX},${r.tipY})  mox/moy(${r.mox},${r.moy})  d=(${r.dx.toFixed(1)},${r.dy.toFixed(1)})  (设计如此)`);
  } else if (r.ok) {
    console.log(`  OK   ${r.label.padEnd(10)} ${r.w}x${r.h}  底尖(${r.tipX},${r.tipY})  mox/moy(${r.mox},${r.moy})  d=(${r.dx.toFixed(1)},${r.dy.toFixed(1)})`);
  } else if (r.msg) {
    console.log(`  FAIL ${r.label.padEnd(10)} ${r.msg}`);
  } else {
    console.log(`  FAIL ${r.label.padEnd(10)} ${r.w}x${r.h}  底尖(${r.tipX},${r.tipY})  mox/moy(${r.mox},${r.moy})  d=(${r.dx.toFixed(1)},${r.dy.toFixed(1)})`
      + (r.tooSmall ? '  ← mox/moy 超出图幅，贴图八成被裁过' : '  ← 偏差 > ' + TOL + 'px'));
  }
}

function main() {
  const argv = process.argv.slice(2);
  const results = [];

  if (argv.length) {
    results.push(check(path.basename(argv[0]), path.resolve(argv[0]), +argv[1], +argv[2]));
  } else {
    const src = fs.readFileSync(path.join(ROOT, 'main.gd'), 'utf8');
    const re = /\{[^{}]*?"src":\s*"res:\/\/assets\/([^"]+)"[^{}]*?\}/g;
    let m;
    const seen = new Set();
    while ((m = re.exec(src)) !== null) {
      const block = m[0];
      const name = (block.match(/"name":\s*"([^"]+)"/) || [])[1];
      const mox = (block.match(/"mox":\s*(-?[\d.]+)/) || [])[1];
      const moy = (block.match(/"moy":\s*(-?[\d.]+)/) || [])[1];
      if (!name || mox === undefined || moy === undefined) continue;
      if (seen.has(name)) continue;
      seen.add(name);
      results.push(check(name, path.join(ROOT, 'assets', m[1]), +mox, +moy));
    }
  }

  results.forEach(report);
  const bad = results.filter((r) => !r.ok).length;
  console.log(bad === 0 ? `\n全部 ${results.length} 个落点正常` : `\n${bad} / ${results.length} 个落点异常`);
  process.exit(bad === 0 ? 0 : 1);
}

main();

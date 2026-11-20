// 横向拼接两张 PNG（用 _pnglib 的完整 PNG 解码，支持行滤波），中间留 12px 深色分隔。
// 用法：node tools/_cmp2.js out.png a.png b.png
const { readPNG, writePNG } = require('./_pnglib.js');

const [out, ...files] = process.argv.slice(2);
const imgs = files.map(readPNG);
const GAP = 12;
const W = imgs.reduce((s, i) => s + i.w, 0) + GAP * (imgs.length - 1);
const H = Math.max(...imgs.map((i) => i.h));
const buf = Buffer.alloc(W * H * 4, 0);
for (let i = 0; i < W * H; i++) buf[i * 4 + 3] = 255;

let ox = 0;
for (const im of imgs) {
  for (let y = 0; y < im.h; y++) {
    for (let x = 0; x < im.w; x++) {
      const si = (y * im.w + x) * 4;
      const di = (y * W + ox + x) * 4;
      buf[di] = im.data[si];
      buf[di + 1] = im.data[si + 1];
      buf[di + 2] = im.data[si + 2];
    }
  }
  ox += im.w + GAP;
}
writePNG(out, W, H, buf);
console.log('wrote', out, W + 'x' + H, imgs.map((i) => i.w + 'x' + i.h).join(' | '));

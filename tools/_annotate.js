// 在截图上画几个标注框（矩形），用来给用户指认"哪座是哪座"。
// 用法：node tools/_annotate.js in.png out.png "x,y,w,h,#rrggbb" "x,y,w,h,#rrggbb" ...
const { readPNG, writePNG } = require('./_pnglib.js');
const [inp, outp, ...boxes] = process.argv.slice(2);
const img = readPNG(inp);
const W = img.w, H = img.h, d = img.data;
const hex = s => [parseInt(s.slice(1, 3), 16), parseInt(s.slice(3, 5), 16), parseInt(s.slice(5, 7), 16)];
function px(x, y, c, a = 255) {
  if (x < 0 || y < 0 || x >= W || y >= H) return;
  const i = (y * W + x) * 4;
  const t = a / 255;
  d[i] = Math.round(d[i] * (1 - t) + c[0] * t);
  d[i + 1] = Math.round(d[i + 1] * (1 - t) + c[1] * t);
  d[i + 2] = Math.round(d[i + 2] * (1 - t) + c[2] * t);
  d[i + 3] = 255;
}
for (const b of boxes) {
  const [x, y, w, h, col] = b.split(',');
  const c = hex(col);
  const X = +x, Y = +y, Wd = +w, Hd = +h, th = 3;
  for (let i = 0; i < Wd; i++) for (let k = 0; k < th; k++) { px(X + i, Y + k, c); px(X + i, Y + Hd - 1 - k, c); }
  for (let j = 0; j < Hd; j++) for (let k = 0; k < th; k++) { px(X + k, Y + j, c); px(X + Wd - 1 - k, Y + j, c); }
}
writePNG(outp, W, H, d);
console.log('wrote', outp, W + 'x' + H, 'boxes=' + boxes.length);

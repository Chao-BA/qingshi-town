// 把若干张游戏截图按 1:1 裁同一块区域横排拼起来，用来对比不同 zoom 下的像素质量
const { readPNG, writePNG } = require("./_pnglib.js");

const zs = process.argv.slice(2);
if (zs.length === 0) {
  console.error("用法: node tools/_zoom_compare.js 1.0 0.75 0.6 0.5");
  process.exit(1);
}
const imgs = zs.map((z) => readPNG("render/_zoom_" + z + ".png"));
const CW = 420, CH = 300, PAD = 6;
const W = (CW + PAD) * zs.length + PAD, H = CH + PAD * 2;
const o = Buffer.alloc(W * H * 4);
for (let i = 0; i < W * H; i++) { o[i * 4] = 24; o[i * 4 + 1] = 26; o[i * 4 + 2] = 30; o[i * 4 + 3] = 255; }
imgs.forEach((img, fi) => {
  const x0 = Math.round(img.w / 2) - CW / 2, y0 = Math.round(img.h / 2) - CH / 2;
  const ox = PAD + fi * (CW + PAD);
  for (let y = 0; y < CH; y++) for (let x = 0; x < CW; x++) {
    const sx = Math.min(img.w - 1, x0 + x), sy = Math.min(img.h - 1, y0 + y);
    const si = (sy * img.w + sx) * 4, di = ((y + PAD) * W + ox + x) * 4;
    o[di] = img.data[si]; o[di + 1] = img.data[si + 1]; o[di + 2] = img.data[si + 2]; o[di + 3] = 255;
  }
});
writePNG("render/_zoom_compare.png", W, H, o);
console.log(W + "x" + H, "顺序 " + zs.join(" / "));

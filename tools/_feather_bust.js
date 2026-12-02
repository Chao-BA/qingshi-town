// 给立绘四周做 alpha 羽化：图片自带的棕色背景和深色卡片之间有矩形接缝，
// 把外沿淡出去，边就融进卡片底色里。
// 输入 hero_bust_src.png（原图/裁切图），输出 hero_bust.png。
// 用法：node tools/_feather_bust.js [左 右 上 下]（比例，缺省 0.045/0.045/0.03/0.04）
// 小图（如 382 方）别用 9%，那会把头发吃掉。
const { readPNG, writePNG } = require('./_pnglib');
const im = readPNG('assets/portraits/hero_bust_src.png');
const W = im.w, H = im.h;
const out = Buffer.from(im.data);
const a = process.argv.slice(2).map(Number);
const fade = {
  l: a[0] > 0 ? a[0] : 0.045,
  r: a[1] > 0 ? a[1] : 0.045,
  t: a[2] > 0 ? a[2] : 0.03,
  b: a[3] > 0 ? a[3] : 0.04,
};
const smooth = (t) => (t <= 0 ? 0 : t >= 1 ? 1 : t * t * (3 - 2 * t));
for (let y = 0; y < H; y++) {
  for (let x = 0; x < W; x++) {
    const dl = x / (W * fade.l), dr = (W - 1 - x) / (W * fade.r);
    const dt = y / (H * fade.t), db = (H - 1 - y) / (H * fade.b);
    const t = Math.min(smooth(dl), smooth(dr), smooth(dt), smooth(db));
    const i = (y * W + x) * 4 + 3;
    out[i] = Math.round(out[i] * t);
  }
}
writePNG('assets/portraits/hero_bust.png', W, H, out);
console.log('feathered', W, H, JSON.stringify(fade));

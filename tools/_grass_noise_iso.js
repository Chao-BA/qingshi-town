// 草地噪波色块预览 v2：在等距【世界格坐标】上采样低频噪声，色斑顺着菱形网格自然延展。
// 屏幕像素 -> 世界(x,y)：由草地菱形顶点反推仿射变换（全景相机 = 缩放+平移，无旋转）。
const { readPNG, writePNG } = require('./_pnglib');
const B = 'C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im = readPNG(B + 'render/house_matte_fixed.png');
const W = im.w, H = im.h;

// 从实测：草地菱形顶(579,60)底(700,674)，左顶点约(29,339)右顶点约(1137,339)(被bbox截断)
// 世界原点 (gx,gy)=(0,0) 对应菱形最上顶点。某格中心世界(0,0)->屏幕(579,60)。
// 等距：screenX = ox + (gx-gy)*HW*z ; screenY = oy + (gx+gy)*HH*z
// 用顶/底顶点：底=世界(27,22)中心附近 -> screenY差=674-60=614 = (27+22)*16*z=784z -> z≈0.783... 但x变化也要满足
// 直接用两对已知点解 z, ox, oy：取顶(0,0)->(579,60)，底(27,22)->(700,674)
//   ΔX = (27-22)*32*z = 160z = 121  -> z=0.756
//   ΔY = (27+22)*16*z = 784z = 614  -> z=0.783  取中 0.77
// 用更可靠的：左右最宽处。地图28x23，菱宽=(28+23)*32*z=1632z=1108 -> z=0.679
// 取 z=0.70 复算底: ΔY=784*0.70=549 vs 实测614. 说明全景相机有垂直拉伸? 不, 用格坐标反算更稳:
// 干脆：对每个像素按屏幕仿射求近似世界坐标，用顶(579,60)和底(700,674)定 Y 方向,
// 用 y=339 行的左右端(29,1137)定 X 方向。线性映射：
//   wx = (px - cx) / ax ; wy = (py - cy) / ay  然后把(wx,wy)当作等距合成坐标
// 等距合成坐标 u=gx-gy (正比屏幕x), v=gx+gy (正比屏幕y). 噪声直接用(u,v)采样即可保证沿网格延展。
const TOP = { x: 579, y: 60 }, BOT = { x: 700, y: 674 };
const MIDY = 339, LEFT = 29, RIGHT = 1137;
// u = gx-gy 轴：在 y=MIDY 行，u 从 -(行数) 到 +(行数)。用屏幕x线性映射到 u，scale 由菱形宽定
const uy = (MIDY - TOP.y);           // 279
const uxHalf = (RIGHT - LEFT) / 2;   // 554 对应 u 半幅
const vyHalf = (BOT.y - TOP.y) / 2;  // 307 对应 v 半幅
function isoUV(px, py) {
  const u = (px - (LEFT + RIGHT) / 2) / uxHalf;   // -1..1
  const v = (py - (TOP.y + BOT.y) / 2) / vyHalf;  // -1..1
  return { u, v };
}

function hash(x, y) { let h = x*374761393 + y*668265263; h = (h^(h>>13))*1274126177; return ((h^(h>>16))>>>0)/4294967295; }
function smooth(t){ return t*t*(3-2*t); }
function vn(x,y){ const xi=Math.floor(x),yi=Math.floor(y),xf=x-xi,yf=y-yi;
  const a=hash(xi,yi),b=hash(xi+1,yi),c=hash(xi,yi+1),d=hash(xi+1,yi+1); const u=smooth(xf),v=smooth(yf);
  return (a*(1-u)+b*u)*(1-v)+(c*(1-u)+d*u)*v; }
function fbm(x,y,oct=4){ let s=0,amp=.5,f=1,n=0; for(let i=0;i<oct;i++){s+=vn(x*f,y*f)*amp;n+=amp;amp*=.5;f*=2;} return s/n; }
const bayer=[0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5];
function isGrass(r,g,b){ return Math.abs(r-108)<=6&&Math.abs(g-149)<=6&&Math.abs(b-85)<=6; }

const CFG = [
  { name:'gentle', freq:2.2, pal:[[96,134,70],[108,149,85],[118,158,94]], th:[.42,.58], d:.06 },
  { name:'medium', freq:3.0, pal:[[85,120,58],[108,149,85],[120,160,96]], th:[.44,.56], d:.08 },
  { name:'strong', freq:4.0, pal:[[78,112,52],[108,149,85],[124,164,99]], th:[.46,.54], d:.10 },
];
for (const cfg of CFG) {
  const out = Buffer.from(im.data);
  for (let y=0;y<H;y++) for (let x=0;x<W;x++) {
    const i=(y*W+x)*4;
    if (!isGrass(im.data[i],im.data[i+1],im.data[i+2])) continue;
    const {u,v} = isoUV(x,y);
    // 在(u,v)世界轴上采样，freq=跨整张图的斑块数
    let n = fbm((u+1)*cfg.freq, (v+1)*cfg.freq, 4);
    const d = (bayer[(y&3)*4+(x&3)]/16 - .5)*cfg.d;
    const t = n+d;
    const idx = t<cfg.th[0] ? 0 : (t<cfg.th[1] ? 1 : 2);
    const c = cfg.pal[idx];
    out[i]=c[0]; out[i+1]=c[1]; out[i+2]=c[2];
  }
  writePNG(B+'render/grass_iso_'+cfg.name+'.png', W, H, out);
  console.log('wrote grass_iso_'+cfg.name+'.png');
}

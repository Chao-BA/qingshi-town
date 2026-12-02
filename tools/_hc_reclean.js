// 重抠房子素材：修掉屋顶边缘白棋盘格抗锯齿残留。
// 关键：输出必须 210x156、地基南尖仍在 (95,155)，这样游戏/编辑器已调好的 msx/msy/mox/moy 全部不用动。
// 做法：在原图的 alpha 抠图结果上，对"紧贴透明且低色差偏亮"的过渡像素做定向清除（迭代几圈），
//       屋顶主色(色差>18)与深色描边(mn<120)保留。缩放/量化参数完全沿用 _hc_clean.js + _hc_quant.js。
const {readPNG, writePNG} = require('./_pnglib');
const B = 'C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';

// ---------- 1. 从原图做基础抠图（与原 _hc_clean.js 一致） ----------
const src = readPNG(B + 'render/_house_candidate.png');
const W = src.w, H = src.h;
function bgLike(r, g, b) { const mx = Math.max(r,g,b), mn = Math.min(r,g,b); return (mx-mn) < 22 && mn > 170; }
const mark = new Uint8Array(W*H); const st = [];
for (let x=0;x<W;x++){ st.push(x); st.push((H-1)*W+x); }
for (let y=0;y<H;y++){ st.push(y*W); st.push(y*W+W-1); }
while (st.length) {
  const p = st.pop(); if (mark[p]) continue;
  const x = p%W, y = (p/W)|0, i = p*4;
  if (!bgLike(src.data[i], src.data[i+1], src.data[i+2])) continue;
  mark[p] = 1;
  if (x>0) st.push(p-1); if (x<W-1) st.push(p+1); if (y>0) st.push(p-W); if (y<H-1) st.push(p+W);
}
// alpha: 1=保留 0=透明
let alpha = new Uint8Array(W*H);
for (let i=0;i<W*H;i++) alpha[i] = mark[i] ? 0 : 1;

// ---------- 2. 边缘定向清除：迭代 N 圈，删"低色差+中亮"的灰白毛刺 ----------
// 只删贴着透明、且颜色符合"灰白过渡带"的像素；屋顶(色差>=18)、深色描边(mn<115)、米黄墙(色差>=18)都保留。
function haloLike(r,g,b){ const mx=Math.max(r,g,b), mn=Math.min(r,g,b); return (mx-mn) < 20 && mn >= 118; }
const PASSES = 3;
let removed = 0;
for (let pass=0; pass<PASSES; pass++) {
  const toDel = [];
  for (let y=1;y<H-1;y++) for (let x=1;x<W-1;x++) {
    const p=y*W+x; if (!alpha[p]) continue;
    // 贴着透明？
    let touch = false;
    if (!alpha[p-1]||!alpha[p+1]||!alpha[p-W]||!alpha[p+W]||!alpha[p-W-1]||!alpha[p-W+1]||!alpha[p+W-1]||!alpha[p+W+1]) touch = true;
    if (!touch) continue;
    const i=p*4; if (haloLike(src.data[i],src.data[i+1],src.data[i+2])) toDel.push(p);
  }
  for (const p of toDel) alpha[p]=0;
  removed += toDel.length;
  console.log('pass', pass, '删除灰白毛刺', toDel.length);
}
console.log('共删除', removed);

// ---------- 3. 取 bbox（应与原版一致，确认南尖不偏移） ----------
let minx=1e9,maxx=-1,miny=1e9,maxy=-1;
for (let y=0;y<H;y++) for (let x=0;x<W;x++) if (alpha[y*W+x]) {
  if(x<minx)minx=x; if(x>maxx)maxx=x; if(y<miny)miny=y; if(y>maxy)maxy=y;
}
const cw=maxx-minx+1, ch=maxy-miny+1;
console.log('抠图bbox', minx,miny,maxx,maxy, cw+'x'+ch, '(原版应为 0 0 1473 1066 附近)');

// ---------- 4. 缩放到 210xCH*210/CW —— 与原版完全相同的映射 ----------
const TW=210, TH=156;
const small = Buffer.alloc(TW*TH*4);
for (let y=0;y<TH;y++) for (let x=0;x<TW;x++) {
  let r=0,g=0,b=0,aw=0;
  const x0=Math.floor(x*cw/TW), x1=Math.floor((x+1)*cw/TW);
  const y0=Math.floor(y*ch/TH), y1=Math.floor((y+1)*ch/TH);
  for (let sy=y0;sy<y1;sy++) for (let sx=x0;sx<x1;sx++) {
    const p=(miny+sy)*W+minx+sx; if(!alpha[p])continue;
    const i=p*4; r+=src.data[i]; g+=src.data[i+1]; b+=src.data[i+2]; aw++;
  }
  const d=(y*TW+x)*4;
  if(aw){small[d]=Math.round(r/aw);small[d+1]=Math.round(g/aw);small[d+2]=Math.round(b/aw);small[d+3]=255;}
}
writePNG(B+'render/house_reclean_clean.png', TW, TH, small);
console.log('wrote house_reclean_clean.png', TW+'x'+TH);

// ---------- 5. 校验南尖不变 ----------
function southTip(im){const w=im.w,h=im.h;let L=[],R=[];
  for(let y=0;y<h;y++){let mn=-1,mx=-1;for(let x=0;x<w;x++)if(im.data[(y*w+x)*4+3]>128){if(mn<0)mn=x;mx=x;}L[y]=mn;R[y]=mx;}
  let yb=h-1;while(yb>0&&L[yb]<0)yb--;
  return {y:yb, x:Math.round((L[yb]+R[yb])/2), span:[L[yb],R[yb]]};
}
console.log('新素材南尖', JSON.stringify(southTip({w:TW,h:TH,data:small})));
console.log('目标南尖 {y:155,x:95}');

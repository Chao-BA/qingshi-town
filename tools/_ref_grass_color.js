const {readPNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im=readPNG(B+'render/_ref_grass_color.png');
console.log('ref size',im.w+'x'+im.h);
// 草地像素判定：绿色占优、非水(水b>g)、非石头(灰)、非深色草点
function grassy(r,g,b){return g>r+12 && g>b+18 && g>90 && r<160;}
// 全图直方图
const hist=new Map();let n=0,sr=0,sg=0,sb=0;
for(let i=0;i<im.w*im.h;i++){const r=im.data[i*4],g=im.data[i*4+1],b=im.data[i*4+2];if(!grassy(r,g,b))continue;n++;sr+=r;sg+=g;sb+=b;const k=`${r},${g},${b}`;hist.set(k,(hist.get(k)||0)+1);}
const top=[...hist.entries()].sort((a,b)=>b[1]-a[1]).slice(0,15);
console.log('grass pixels',n,'mean',[sr/n,sg/n,sb/n].map(v=>v.toFixed(1)).join(','));
console.log('top15 colors:');top.forEach(e=>console.log(' ',e[0],':',e[1]));
// 取中位数(抗JPEG噪点)：按g值排序的中位像素rgb
const greens=[];
for(let i=0;i<im.w*im.h;i++){const r=im.data[i*4],g=im.data[i*4+1],b=im.data[i*4+2];if(grassy(r,g,b))greens.push([r,g,b]);}
greens.sort((a,b)=>a[1]-b[1]);
const med=greens[Math.floor(greens.length/2)];
console.log('median-g grass color:',med.join(','));
// 纯草地区域众数：几块目测纯草地(避开水/石/草点)
const patches=[[10,10,120,60],[760,10,120,80],[300,300,80,60],[20,470,80,50],[820,470,70,60]];
patches.forEach((p,idx)=>{
  const h=new Map();let cnt=0;
  for(let y=p[1];y<p[1]+p[3];y++)for(let x=p[0];x<p[0]+p[2];x++){if(x>=im.w||y>=im.h)continue;const i=(y*im.w+x)*4;const r=im.data[i],g=im.data[i+1],b=im.data[i+2];if(!grassy(r,g,b))continue;cnt++;const k=`${r},${g},${b}`;h.set(k,(h.get(k)||0)+1);}
  const t=[...h.entries()].sort((a,b)=>b[1]-a[1]).slice(0,3);
  console.log(`patch${idx} (${p[0]},${p[1]},${p[2]}x${p[3]}) n=${cnt} top:`,t.map(e=>e[0]+':'+e[1]).join('  '));
});

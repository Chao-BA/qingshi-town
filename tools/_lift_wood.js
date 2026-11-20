// v4 只提木构：r-g>=14 判为木/墙暖色 → 提满；瓦(绿灰, r≈g)与石(中性)几乎不动
const fs=require('fs');
const {readPNG,writePNG}=require('./_pnglib.js');
const {w,h,data}=readPNG(process.argv[2]);
const out=Buffer.from(data);
for(let i=0;i<w*h;i++){
  if(data[i*4+3]<8)continue;
  let r=data[i*4],g=data[i*4+1],b=data[i*4+2];
  const rg=r-g;
  const amt = rg>=14 ? 1.0 : (rg>=8 ? 0.45 : 0.22);
  const L=(0.299*r+0.587*g+0.114*b)/255;
  const gamma=1-0.22*amt;
  const k=L>0.004?Math.pow(L,gamma)/L:1;
  r*=k;g*=k;b*=k;
  const gray=0.299*r+0.587*g+0.114*b;
  const s=1+0.42*amt;
  r=gray+(r-gray)*s; g=gray+(g-gray)*s; b=gray+(b-gray)*s;
  if(rg>=14){const wf=Math.min(1,rg/40);r+=10*wf;g+=2*wf;b-=4*wf;}
  out[i*4]=Math.max(0,Math.min(255,Math.round(r)));
  out[i*4+1]=Math.max(0,Math.min(255,Math.round(g)));
  out[i*4+2]=Math.max(0,Math.min(255,Math.round(b)));
}
writePNG(process.argv[3],w,h,out);
console.log('wrote',process.argv[3]);

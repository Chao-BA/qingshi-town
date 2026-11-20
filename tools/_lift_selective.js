// v3 分区提亮：暖色（木/墙/石）提满档；冷色（青瓦）只提 30%，保住瓦片层次
const fs=require('fs');
const {readPNG,writePNG}=require('./_pnglib.js');
const {w,h,data}=readPNG(process.argv[2]);
const out=Buffer.from(data);
for(let i=0;i<w*h;i++){
  if(data[i*4+3]<8)continue;
  let r=data[i*4],g=data[i*4+1],b=data[i*4+2];
  const warm=(r-b);                       // >0 偏暖（木/土墙），<=0 偏冷（瓦）
  const amt = warm>6 ? 1.0 : (warm>-6 ? 0.6 : 0.3);
  const L=(0.299*r+0.587*g+0.114*b)/255;
  const gamma = 1 - 0.22*amt;             // amt=1 → 0.78；amt=0.3 → 0.934
  const k = L>0.004 ? Math.pow(L,gamma)/L : 1;
  r*=k; g*=k; b*=k;
  const gray=0.299*r+0.587*g+0.114*b;
  const s=1+0.5*amt;
  r=gray+(r-gray)*s; g=gray+(g-gray)*s; b=gray+(b-gray)*s;
  if(warm>6){ const wf=Math.min(1,warm/55); r+=12*wf; g+=3*wf; b-=6*wf; }
  out[i*4]=Math.max(0,Math.min(255,Math.round(r)));
  out[i*4+1]=Math.max(0,Math.min(255,Math.round(g)));
  out[i*4+2]=Math.max(0,Math.min(255,Math.round(b)));
}
writePNG(process.argv[3],w,h,out);
console.log('wrote',process.argv[3]);

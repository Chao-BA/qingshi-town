// 给工坊出图做"暖化"分级：提亮 + 加饱和 + 偏暖，向老民居色域靠
const fs=require('fs'), zlib=require('zlib');
const {readPNG, writePNG} = require('./_pnglib.js');
const src=readPNG(process.argv[2]);
const amp=parseFloat(process.argv[4]||1.0);   // 强度 0..1
const {w,h,data}=src;
const out=Buffer.from(data);
for(let i=0;i<w*h;i++){
  const a=data[i*4+3]; if(a<8)continue;
  let r=data[i*4],g=data[i*4+1],b=data[i*4+2];
  // 1) 提亮（gamma，保留暗部层次）
  const L=(0.299*r+0.587*g+0.114*b)/255;
  const L2=Math.pow(L,0.82);
  const k=L>0.004? (L2/L):1;
  r*=k; g*=k; b*=k;
  // 2) 加饱和（绕灰度轴）
  const gray=0.299*r+0.587*g+0.114*b;
  const s=1+0.55*amp;
  r=gray+(r-gray)*s; g=gray+(g-gray)*s; b=gray+(b-gray)*s;
  // 3) 偏暖：R 提、B 压
  r+= 14*amp; g+= 4*amp; b-= 12*amp;
  out[i*4]=Math.max(0,Math.min(255,Math.round(r)));
  out[i*4+1]=Math.max(0,Math.min(255,Math.round(g)));
  out[i*4+2]=Math.max(0,Math.min(255,Math.round(b)));
}
writePNG(process.argv[3],w,h,out);
console.log('wrote',process.argv[3]);

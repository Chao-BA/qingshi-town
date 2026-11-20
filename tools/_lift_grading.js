// v2：提亮 + 加饱和 + 仅对"已偏暖"的像素加暖（瓦面保持青灰）
const fs=require('fs');
const {readPNG,writePNG}=require('./_pnglib.js');
const amp=parseFloat(process.argv[4]||1.0);
const {w,h,data}=readPNG(process.argv[2]);
const out=Buffer.from(data);
for(let i=0;i<w*h;i++){
  if(data[i*4+3]<8)continue;
  let r=data[i*4],g=data[i*4+1],b=data[i*4+2];
  const L=(0.299*r+0.587*g+0.114*b)/255;
  const k=L>0.004?Math.pow(L,0.78)/L:1;
  r*=k;g*=k;b*=k;
  const gray=0.299*r+0.587*g+0.114*b;
  const s=1+0.5*amp;
  r=gray+(r-gray)*s; g=gray+(g-gray)*s; b=gray+(b-gray)*s;
  // 仅暖色像素加暖：warmFactor 由 (r-b) 决定，冷/中性像素不动
  const wf=Math.max(0,Math.min(1,(r-b)/55));
  r+=12*amp*wf; g+=3*amp*wf; b-=6*amp*wf;
  out[i*4]=Math.max(0,Math.min(255,Math.round(r)));
  out[i*4+1]=Math.max(0,Math.min(255,Math.round(g)));
  out[i*4+2]=Math.max(0,Math.min(255,Math.round(b)));
}
writePNG(process.argv[3],w,h,out);
console.log('wrote',process.argv[3]);

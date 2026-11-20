// 面积平均降采样（预乘 alpha），模拟 Godot 线性过滤缩小的观感
const fs=require('fs');
const {readPNG,writePNG}=require('./_pnglib.js');
const src=readPNG(process.argv[2]);
const ratio=parseFloat(process.argv[4]);
const W=Math.max(1,Math.round(src.w*ratio)), H=Math.max(1,Math.round(src.h*ratio));
const out=Buffer.alloc(W*H*4,0);
const sx=src.w/W, sy=src.h/H;
for(let y=0;y<H;y++){
  const y0=Math.floor(y*sy), y1=Math.min(src.h,Math.ceil((y+1)*sy));
  for(let x=0;x<W;x++){
    const x0=Math.floor(x*sx), x1=Math.min(src.w,Math.ceil((x+1)*sx));
    let r=0,g=0,b=0,a=0,n=0;
    for(let yy=y0;yy<y1;yy++)for(let xx=x0;xx<x1;xx++){
      const i=(yy*src.w+xx)*4;
      const al=src.data[i+3]/255;
      r+=src.data[i]*al; g+=src.data[i+1]*al; b+=src.data[i+2]*al; a+=al; n++;
    }
    const o=(y*W+x)*4;
    if(a>0.0001){ out[o]=Math.round(r/a); out[o+1]=Math.round(g/a); out[o+2]=Math.round(b/a); }
    out[o+3]=Math.round(255*a/n);
  }
}
writePNG(process.argv[3],W,H,out);
console.log('downscaled →',W+'x'+H);

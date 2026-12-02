const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im=readPNG(B+'assets/raw/user_grass_tile_512x256.png');
const GW=64,GH=32,SX=im.w/GW,SY=im.h/GH;
// 标准区域平均缩放：每目标像素=源8x8区域不透明像素的RGB均值
const px=Buffer.alloc(GW*GH*4,0);
for(let gy=0;gy<GH;gy++)for(let gx=0;gx<GW;gx++){
  let r=0,g=0,b=0,n=0,trans=0;
  for(let y=Math.floor(gy*SY);y<Math.floor((gy+1)*SY);y++)for(let x=Math.floor(gx*SX);x<Math.floor((gx+1)*SX);x++){
    if(x>=im.w||y>=im.h)continue;const i=(y*im.w+x)*4;
    if(im.data[i+3]<100){trans++;continue;}
    r+=im.data[i];g+=im.data[i+1];b+=im.data[i+2];n++;
  }
  const d=(gy*GW+gx)*4;
  if(n===0){px[d+3]=0;continue;}
  px[d]=Math.round(r/n);px[d+1]=Math.round(g/n);px[d+2]=Math.round(b/n);px[d+3]=255;
}
writePNG(B+'render/compressed_64x32.png',GW,GH,px);
// 放大10倍显示（nearest，看压缩后的真实像素）
const S=10,bg=[26,28,26],W=GW*S,H=GH*S;
const big=Buffer.alloc(W*H*4);
for(let y=0;y<H;y++)for(let x=0;x<W;x++){const s=((y/S|0)*GW+(x/S|0))*4,d=(y*W+x)*4;if(px[s+3]<100){big[d]=bg[0];big[d+1]=bg[1];big[d+2]=bg[2];}else{big[d]=px[s];big[d+1]=px[s+1];big[d+2]=px[s+2];}big[d+3]=255;}
writePNG(B+'render/compressed_64x32_big.png',W,H,big);
// 平铺预览：13x9，全用压缩瓦片
const C=13,R=9,pad=40,pw=C*32+R*32+pad*2,ph=(C+R)*16+pad*2;
const cv=Buffer.alloc(pw*ph*4);for(let i=0;i<pw*ph;i++){cv[i*4]=26;cv[i*4+1]=28;cv[i*4+2]=26;cv[i*4+3]=255;}
for(let row=0;row<R;row++)for(let col=0;col<C;col++){
  const ox=pad+(col-row)*32+R*32,oy=pad+(col+row)*16;
  for(let y=0;y<GH;y++)for(let x=0;x<GW;x++){const s=(y*GW+x)*4;if(px[s+3]<100)continue;const X=ox+x,Y=oy+y;if(X<0||X>=pw||Y<0||Y>=ph)continue;const d=(Y*pw+X)*4;cv[d]=px[s];cv[d+1]=px[s+1];cv[d+2]=px[s+2];}
}
writePNG(B+'render/compressed_pave.png',pw,ph,cv);
console.log('done: compressed_64x32.png / _big.png / compressed_pave.png');

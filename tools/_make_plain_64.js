const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const W=64,H=32,BASE=[86,142,61];
const px=Buffer.alloc(W*H*4,0);
for(let y=0;y<H;y++)for(let x=0;x<W;x++){
  const d=Math.abs((x+0.5)-W/2)/(W/2)+Math.abs((y+0.5)-H/2)/(H/2);
  if(d<=1){const i=(y*W+x)*4;px[i]=BASE[0];px[i+1]=BASE[1];px[i+2]=BASE[2];px[i+3]=255;}
}
writePNG(B+'render/plain_grass_64x32.png',W,H,px);
// 8倍放大预览（方便查看，非交付主文件）
const S=8,bg=[26,28,26],bw=W*S,bh=H*S,dst=Buffer.alloc(bw*bh*4);
for(let y=0;y<bh;y++)for(let x=0;x<bw;x++){
  const sx=(x/S)|0,sy=(y/S)|0,si=(sy*W+sx)*4,di=(y*bw+x)*4;
  if(px[si+3]<100){dst[di]=bg[0];dst[di+1]=bg[1];dst[di+2]=bg[2];}
  else{dst[di]=px[si];dst[di+1]=px[si+1];dst[di+2]=px[si+2];}
  dst[di+3]=255;
}
writePNG(B+'render/plain_grass_64x32_big.png',bw,bh,dst);
// 自检
const c=readPNG(B+'render/plain_grass_64x32.png');
const hist=new Map();
for(let i=0;i<c.w*c.h;i++){if(c.data[i*4+3]<100)continue;const k=c.data[i*4]+','+c.data[i*4+1]+','+c.data[i*4+2];hist.set(k,(hist.get(k)||0)+1);}
console.log('size',c.w+'x'+c.h,'opaque colors:',JSON.stringify([...hist.entries()]));

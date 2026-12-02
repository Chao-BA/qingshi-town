// 把用户手绘 7 张瓦片的主体色换成参考图色，拼成图集 row3 素材(448x32)
// 草形/草色/透明完全不动；原件 assets/raw/*_64.png 保留不改
const {readPNG,writePNG}=require('./_pnglib');
const fs=require('fs');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const OLD=[86,142,61], NEW=[108,149,85];
const W=64,H=32,N=7;
const names=['user64','grass4','grass5','grass6','grass7','grass0','grass1'];
const atlas=Buffer.alloc(W*N*H*4,0);
names.forEach((n,c)=>{
  const im=readPNG(B+'assets/raw/'+n+'_64.png');
  if(im.w!==W||im.h!==H)throw new Error(n+' size '+im.w+'x'+im.h);
  const px=Buffer.alloc(W*H*4,0);
  let changed=0;
  for(let i=0;i<W*H;i++){
    const r=im.data[i*4],g=im.data[i*4+1],b=im.data[i*4+2],a=im.data[i*4+3];
    if(a>100&&r===OLD[0]&&g===OLD[1]&&b===OLD[2]){changed++;px[i*4]=NEW[0];px[i*4+1]=NEW[1];px[i*4+2]=NEW[2];px[i*4+3]=255;}
    else{px[i*4]=r;px[i*4+1]=g;px[i*4+2]=b;px[i*4+3]=a;}
  }
  // 留档换色版
  writePNG(B+'assets/raw/'+n+'_refcolor_64.png',W,H,px);
  for(let y=0;y<H;y++)for(let x=0;x<W;x++){
    const s=(y*W+x)*4,d=(y*(W*N)+c*W+x)*4;
    atlas[d]=px[s];atlas[d+1]=px[s+1];atlas[d+2]=px[s+2];atlas[d+3]=px[s+3];
  }
  console.log(c,n,'changed',changed);
});
writePNG(B+'assets/tiles_grass_new.png',W*N,H,atlas);
// 8倍放大总览
const S=8,bg=[26,28,26],bw=W*N*S,bh=H*S,big=Buffer.alloc(bw*bh*4);
for(let y=0;y<bh;y++)for(let x=0;x<bw;x++){
  const s=(((y/S|0)*W*N)+(x/S|0))*4,d=(y*bw+x)*4;
  if(atlas[s+3]<100){big[d]=bg[0];big[d+1]=bg[1];big[d+2]=bg[2];}
  else{big[d]=atlas[s];big[d+1]=atlas[s+1];big[d+2]=atlas[s+2];}
  big[d+3]=255;
}
writePNG(B+'render/refcolor7_atlas_big.png',bw,bh,big);
console.log('wrote tiles_grass_new.png 448x32 + render/refcolor7_atlas_big.png');

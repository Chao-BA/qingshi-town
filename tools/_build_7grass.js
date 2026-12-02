const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const paths=[
  'C:/Users/Nitongle/Downloads/a818a9ae-b349-4d23-a012-5bab885bb354-export.png',
  'D:/像素小游戏/DIYsucai/grass4-export.png',
  'D:/像素小游戏/DIYsucai/grass5-export.png',
  'D:/像素小游戏/DIYsucai/grass6-export.png',
  'D:/像素小游戏/DIYsucai/grass7-export.png',
  'D:/像素小游戏/DIYsucai/grass0-export.png',
  'D:/像素小游戏/DIYsucai/grass1-export.png',
];
const W=64,H=32,N=7;
// 保存原图到 assets/raw 留档
const names=['user64','grass4','grass5','grass6','grass7','grass0','grass1'];
const atlas=Buffer.alloc(W*N*H*4,0);
paths.forEach((p,c)=>{
  const im=readPNG(p);
  if(im.w!==W||im.h!==H)throw new Error(p+' size '+im.w+'x'+im.h);
  require('fs').copyFileSync(p,B+'assets/raw/'+names[c]+'_64.png');
  for(let y=0;y<H;y++)for(let x=0;x<W;x++){
    const s=(y*W+x)*4,d=(y*(W*N)+c*W+x)*4;
    atlas[d]=im.data[s];atlas[d+1]=im.data[s+1];atlas[d+2]=im.data[s+2];atlas[d+3]=im.data[s+3];
  }
});
writePNG(B+'assets/tiles_grass_new.png',W*N,H,atlas);
// 放大总览 7 格
const S=8,bg=[26,28,26],bw=W*N*S,bh=H*S,dst=Buffer.alloc(bw*bh*4);
for(let y=0;y<bh;y++)for(let x=0;x<bw;x++){const sx=(x/S)|0,sy=(y/S)|0,si=(sy*W*N+sx)*4,di=(y*bw+x)*4;if(atlas[si+3]<100){dst[di]=bg[0];dst[di+1]=bg[1];dst[di+2]=bg[2];}else{dst[di]=atlas[si];dst[di+1]=atlas[si+1];dst[di+2]=atlas[si+2];}dst[di+3]=255;}
writePNG(B+'render/grass7_atlas_big.png',bw,bh,dst);
console.log('wrote tiles_grass_new.png 448x32 + render/grass7_atlas_big.png');

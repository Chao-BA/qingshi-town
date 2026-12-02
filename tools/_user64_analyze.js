const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im=readPNG(B+'assets/raw/user_grass_64_v2.png');
const W=64,H=32;
// ASCII: D=深草 L=浅花 .=主体 空=外
function cls(r,g,b,a){if(a<100)return ' ';if(r===43||r===39)return 'D';if(r===106)return 'L';return '.';}
console.log('USER 64x32:');
for(let y=0;y<H;y++){let line='';for(let x=0;x<W;x++){const i=(y*W+x)*4;line+=cls(im.data[i],im.data[i+1],im.data[i+2],im.data[i+3]);}console.log(String(y).padStart(2,'0')+' '+line);}
// 放大10倍
const S=10,bg=[26,28,26],bw=W*S,bh=H*S,dst=Buffer.alloc(bw*bh*4);
for(let y=0;y<bh;y++)for(let x=0;x<bw;x++){const sx=(x/S)|0,sy=(y/S)|0,si=(sy*W+sx)*4,di=(y*bw+x)*4;if(im.data[si+3]<100){dst[di]=bg[0];dst[di+1]=bg[1];dst[di+2]=bg[2];}else{dst[di]=im.data[si];dst[di+1]=im.data[si+1];dst[di+2]=im.data[si+2];}dst[di+3]=255;}
writePNG(B+'render/user_grass_64_v2_big.png',bw,bh,dst);
// 平铺预览：全用此瓦片
const C=13,R=9,pad=40,pw=C*32+R*32+pad*2,ph=(C+R)*16+pad*2;
const cv=Buffer.alloc(pw*ph*4);for(let i=0;i<pw*ph;i++){cv[i*4]=26;cv[i*4+1]=28;cv[i*4+2]=26;cv[i*4+3]=255;}
for(let row=0;row<R;row++)for(let col=0;col<C;col++){
  const ox=pad+(col-row)*32+R*32,oy=pad+(col+row)*16;
  for(let y=0;y<H;y++)for(let x=0;x<W;x++){const si=(y*W+x)*4;if(im.data[si+3]<100)continue;const X=ox+x,Y=oy+y;if(X<0||X>=pw||Y<0||Y>=ph)continue;const di=(Y*pw+X)*4;cv[di]=im.data[si];cv[di+1]=im.data[si+1];cv[di+2]=im.data[si+2];}
}
writePNG(B+'render/user_grass_64_v2_pave.png',pw,ph,cv);
console.log('wrote big + pave');

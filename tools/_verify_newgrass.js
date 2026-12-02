const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im=readPNG(B+'assets/tiles_grass_new.png');
console.log('size',im.w,im.h,'cells',im.w/64);
// 每格统计深草/浅花像素数
for(let c=0;c<7;c++){let d=0,l=0,base=0;for(let y=0;y<32;y++)for(let x=0;x<64;x++){const i=(y*im.w+c*64+x)*4;const r=im.data[i],g=im.data[i+1];if(g<110&&r<90)d++;else if(g>155)l++;else base++;}console.log('cell',c,'深草',d,'浅花',l,'主体',base);}
// 放大9倍总览（深色底）
const S=9,bg=[30,30,30],w=im.w*S,h=im.h*S,dst=Buffer.alloc(w*h*4);
for(let y=0;y<h;y++)for(let x=0;x<w;x++){const sx=(x/S)|0,sy=(y/S)|0,si=(sy*im.w+sx)*4,di=(y*w+x)*4;if(im.data[si+3]<=0){dst[di]=bg[0];dst[di+1]=bg[1];dst[di+2]=bg[2];}else{dst[di]=im.data[si];dst[di+1]=im.data[si+1];dst[di+2]=im.data[si+2];}dst[di+3]=255;}
writePNG(B+'render/newgrass_atlas_big.png',w,h,dst);

const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const orig=readPNG(B+'assets/raw/user_grass_tile_512x256.png');
const v3=readPNG(B+'render/_usertile_64_v3.png');
// v3放大8倍 vs 原图
const up=Buffer.alloc(512*256*4);
for(let y=0;y<256;y++)for(let x=0;x<512;x++){const s=((y>>3)*64+(x>>3))*4,d=(y*512+x)*4;up[d]=v3.data[s];up[d+1]=v3.data[s+1];up[d+2]=v3.data[s+2];up[d+3]=255;}
// 颜色分类差异统计
function k(r,g,b){if(r===43)return'D';if(r===106)return'L';if(r===86)return'.';return'?';}
let diff=0;for(let i=0;i<512*256;i++){if(k(orig.data[i*4],orig.data[i*4+1],orig.data[i*4+2])!==k(up[i*4],up[i*4+1],up[i*4+2]))diff++;}
console.log('v3放大8x vs 原图 分类差异 =',diff,'/',512*256,'('+(diff/(512*256)*100).toFixed(2)+'%)');
// 并排图：原图 | v3放大
const W=512*2+24,H=256;const cv=Buffer.alloc(W*H*4);
for(let i=0;i<W*H;i++){cv[i*4]=26;cv[i*4+1]=28;cv[i*4+2]=26;cv[i*4+3]=255;}
function blit(px,ox){for(let y=0;y<256;y++)for(let x=0;x<512;x++){const s=(y*512+x)*4,d=(y*W+ox+x)*4;if(px[s+3]<100){cv[d]=26;cv[d+1]=28;cv[d+2]=26;}else{cv[d]=px[s];cv[d+1]=px[s+1];cv[d+2]=px[s+2];}}}
blit(orig.data,0);blit(up,512+24);
writePNG(B+'render/_verify_v3_compare.png',W,H,cv);

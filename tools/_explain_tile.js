const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const orig=readPNG(B+'assets/raw/user_grass_tile_512x256.png');   // 用户原图 512x256
const atlas=readPNG(B+'assets/tiles_ground.png');                  // 图集 512x128
// 游戏实际瓦片 = 图集 row3 col1 (64x32)，放大8倍显示
function cell8(im,ox,oy){const out=Buffer.alloc(512*256*4);for(let y=0;y<256;y++)for(let x=0;x<512;x++){const sx=ox+(x>>3),sy=oy+(y>>3);const s=(sy*im.w+sx)*4,d=(y*512+x)*4;out[d]=im.data[s];out[d+1]=im.data[s+1];out[d+2]=im.data[s+2];out[d+3]=im.data[s+3];}return out;}
const gameTile=cell8(atlas,64,96);
// 并排：左=用户原图 右=游戏瓦片放大8倍；上下各占 512x256
const W=512*2+24,H=256+40;
const cv=Buffer.alloc(W*H*4);for(let i=0;i<W*H;i++){cv[i*4]=26;cv[i*4+1]=28;cv[i*4+2]=26;cv[i*4+3]=255;}
function blit(px,ox,oy,w,h){for(let y=0;y<h;y++)for(let x=0;x<w;x++){const s=(y*w+x)*4,d=((oy+y)*W+ox+x)*4;const a=px[s+3];if(a<100){cv[d]=26;cv[d+1]=28;cv[d+2]=26;}else{cv[d]=px[s];cv[d+1]=px[s+1];cv[d+2]=px[s+2];}cv[d+3]=255;}}
blit(orig.data,0,40,512,256);
blit(gameTile,512+24,40,512,256);
writePNG(B+'render/_explain_orig_vs_game.png',W,H,cv);
// 逐像素比较两张
let diff=0;for(let i=0;i<512*256;i++){if(Math.abs(orig.data[i*4]-gameTile[i*4])>2||Math.abs(orig.data[i*4+1]-gameTile[i*4+1])>2||Math.abs(orig.data[i*4+2]-gameTile[i*4+2])>2)diff++;}
console.log('左(你的原图) vs 右(游戏瓦片放大8x) 差异像素 =',diff,'/',512*256);

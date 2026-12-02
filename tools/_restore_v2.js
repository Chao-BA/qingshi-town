const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im=readPNG(B+'assets/raw/user_grass_tile_512x256.png');
const GW=64,GH=32,SX=im.w/GW,SY=im.h/GH;
// 每个目标像素 = 源图 SX×SY 区域。策略：
//  - 菱形外(源像素为透明/极暗黑底) → 透明
//  - 区域内若有草像素(深草或浅花) → 取草色(深优先，因细线细，宁可保留)
//  - 否则取主体色
const BASE=[86,142,61],DARK=[43,80,33],LIGHT=[106,164,79];
function isGrass(r,g,b,a){if(a<100)return null;if(r<90&&g<110&&b<80)return 'D';if(r<130&&g>155&&b<120)return 'L';return null;}
const px=Buffer.alloc(GW*GH*4,0);
for(let gy=0;gy<GH;gy++)for(let gx=0;gx<GW;gx++){
  let nD=0,nL=0,nBody=0,nTrans=0;
  for(let y=Math.floor(gy*SY);y<Math.floor((gy+1)*SY);y++)for(let x=Math.floor(gx*SX);x<Math.floor((gx+1)*SX);x++){
    if(x>=im.w||y>=im.h)continue;const i=(y*im.w+x)*4;const g=isGrass(im.data[i],im.data[i+1],im.data[i+2],im.data[i+3]);
    if(g==='D')nD++;else if(g==='L')nL++;else if(g===null){if(im.data[i+3]<100||im.data[i+1]<40)nTrans++;else nBody++;}
  }
  const d=(gy*GW+gx)*4;
  if(nBody===0&&nD===0&&nL===0){px[d+3]=0;continue;}   // 全透明区
  let c=BASE;
  if(nD>0)c=DARK; else if(nL>0)c=LIGHT;
  px[d]=c[0];px[d+1]=c[1];px[d+2]=c[2];px[d+3]=255;
}
writePNG(B+'render/_usertile_64_v2.png',GW,GH,px);
// 打印ASCII核对
console.log('RESTORED v2 (D=深草 L=浅花 .=主体 空=透明):');
for(let y=0;y<GH;y++){let line='';for(let x=0;x<GW;x++){const i=(y*GW+x)*4;line+=px[i+3]<100?' ':px[i]<90?'D':px[i+1]>155?'L':'.';}console.log(String(y).padStart(2,'0')+' '+line);}

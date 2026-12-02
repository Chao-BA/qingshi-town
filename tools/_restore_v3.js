const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im=readPNG(B+'assets/raw/user_grass_tile_512x256.png');
const GW=64,GH=32,SX=im.w/GW,SY=im.h/GH;
const BASE=[86,142,61],DARK=[43,80,33],LIGHT=[106,164,79];
// 精确4色匹配；区域里只要出现草色就保留（草线细，宁可保留）
function kind(r,g,b,a){if(a<100)return 'T';if(r===43&&g===80&&b===33)return 'D';if(r===106&&g===164&&b===79)return 'L';if(r===86&&g===142&&b===61)return '.';return '?';}
const px=Buffer.alloc(GW*GH*4,0);
const count={};
for(let gy=0;gy<GH;gy++)for(let gx=0;gx<GW;gx++){
  let n={T:0,D:0,L:0,'.':0,'?':0};
  for(let y=Math.floor(gy*SY);y<Math.floor((gy+1)*SY);y++)for(let x=Math.floor(gx*SX);x<Math.floor((gx+1)*SX);x++){
    if(x>=im.w||y>=im.h)continue;const i=(y*im.w+x)*4;n[kind(im.data[i],im.data[i+1],im.data[i+2],im.data[i+3])]++;
  }
  for(const k in n)count[k]=(count[k]||0)+n[k];
  const d=(gy*GW+gx)*4;
  if(n.T>n['.']+n.D+n.L){px[d+3]=0;continue;} // 主要透明 → 外
  let c=BASE;
  if(n.D>0)c=DARK;else if(n.L>0)c=LIGHT;
  px[d]=c[0];px[d+1]=c[1];px[d+2]=c[2];px[d+3]=255;
}
console.log('pixel kind counts',JSON.stringify(count));
writePNG(B+'render/_usertile_64_v3.png',GW,GH,px);
console.log('\nRESTORED v3:');
for(let y=0;y<GH;y++){let line='';for(let x=0;x<GW;x++){const i=(y*GW+x)*4;line+=px[i+3]<100?' ':px[i+1]<110?'D':px[i+1]>155?'L':'.';}console.log(String(y).padStart(2,'0')+' '+line);}

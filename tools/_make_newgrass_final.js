// 生成最终 tiles_grass_new.png：7 格 (448x32) = row3
//   col0,2,4,6 = 纯色草地 (86,142,61) 无草
//   col1,3,5   = 用户自制的山字草瓦片（草簇位置做镜像/偏移变体）
// 素材：render/_usertile_64.png (用户瓦片精确还原 64x32)，纯色由主体色填充
const {readPNG,writePNG}=require('./_pnglib');
const OUT='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const user=readPNG(OUT+'render/_usertile_64.png'); // 64x32
const W=64,H=32,N=7;
const BASE=[86,142,61];
function diamond(x,y){return Math.abs((x+0.5)-W/2)/(W/2)+Math.abs((y+0.5)-H/2)/(H/2)<=1;}
// 取用户瓦片像素（含草），变体：0=原样 1=水平镜像 2=垂直翻转
function tileUser(variant){
  const px=Buffer.alloc(W*H*4,0);
  for(let y=0;y<H;y++)for(let x=0;x<W;x++){
    let sx=x,sy=y;
    if(variant===1)sx=W-1-x;        // 水平镜像
    if(variant===2)sy=H-1-y;        // 垂直翻转
    const si=(sy*W+sx)*4,di=(y*W+x)*4;
    px[di]=user.data[si];px[di+1]=user.data[si+1];px[di+2]=user.data[si+2];px[di+3]=user.data[si+3];
  }
  return px;
}
function tilePlain(){
  const px=Buffer.alloc(W*H*4,0);
  for(let y=0;y<H;y++)for(let x=0;x<W;x++)if(diamond(x,y)){const i=(y*W+x)*4;px[i]=BASE[0];px[i+1]=BASE[1];px[i+2]=BASE[2];px[i+3]=255;}
  return px;
}
// 7 格组合：prim 纯色 / 山字草 交替
const layout=[
  {t:'plain'},
  {t:'user',v:0},
  {t:'plain'},
  {t:'user',v:1},
  {t:'plain'},
  {t:'user',v:2},
  {t:'plain'},
];
const atlas=Buffer.alloc(W*N*H*4,0);
layout.forEach((spec,c)=>{
  const px=spec.t==='plain'?tilePlain():tileUser(spec.v);
  for(let y=0;y<H;y++)for(let x=0;x<W;x++){
    const si=(y*W+x)*4,di=(y*(W*N)+c*W+x)*4;
    px.copy(atlas,di,si,si+4);
  }
});
writePNG(OUT+'assets/tiles_grass_new.png',W*N,H,atlas);
console.log('wrote tiles_grass_new.png',W*N+'x'+H,'layout=',layout.map(l=>l.t+(l.v??'')).join('|'));

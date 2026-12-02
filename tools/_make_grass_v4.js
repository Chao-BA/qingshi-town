const {writePNG}=require('./_pnglib');
const OUT='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render/';
const W=64,H=32;
const BASE=[86,142,61], DARK=[43,80,33], LIGHT=[106,164,79];
function diamond(x,y){return Math.abs((x+0.5)-W/2)/(W/2)+Math.abs((y+0.5)-H/2)/(H/2);}
function hash(a,b,s){let h=(a*374761393+b*668265263+s*1274126177)|0;h=(h^(h>>>13))*1274126177|0;return ((h^(h>>>16))>>>0)/4294967296;}
function blank(){return Buffer.alloc(W*H*4,0);}
function put(px,x,y,c){if(x<0||x>=W||y<0||y>=H)return;if(diamond(x,y)>0.98)return;const i=(y*W+x)*4;px[i]=c[0];px[i+1]=c[1];px[i+2]=c[2];px[i+3]=255;}

// 深草：山字形——三条1px细竖线，中间高两边低，底部起点齐平(y=ty)
function drawDarkTuft(px,cx,ty,seed){
  const xs=[cx-2,cx,cx+2];        // 三条竖线横坐标
  const lens=[3,5,3];             // 两边低、中间高（山字）
  for(let k=0;k<3;k++){
    const len=lens[k] + (hash(seed,k,11)>0.85?1:0);
    for(let t=0;t<len;t++){
      put(px,xs[k],ty-t,DARK);    // 从底向上生长，1px细线
    }
  }
}
// 浅草：像素点堆成的小花（点状不连续），3x3 花瓣 + 中心
const FLOWER=[
  ".L.L.",
  "L.L.L",
  ".LLL.",
  "L.L.L",
  ".L.L.",
];
function drawFlower(px,cx,ty){
  for(let r=0;r<FLOWER.length;r++)for(let c=0;c<FLOWER[r].length;c++){
    if(FLOWER[r][c]==='L')put(px,cx+(c-2),ty+r,LIGHT);
  }
}
function makeTile(seed){
  const px=blank();
  for(let y=0;y<H;y++)for(let x=0;x<W;x++)if(diamond(x,y)<=1){const i=(y*W+x)*4;px[i]=BASE[0];px[i+1]=BASE[1];px[i+2]=BASE[2];px[i+3]=255;}
  // 深草簇（三斜线）——按参考图还原的落点
  const dark=[[20,9],[33,7],[50,13],[18,17],[12,20],[34,20],[47,25],[23,26],[40,26],[17,21],[29,10]];
  dark.forEach((p,i)=>{if(diamond(p[0],p[1]+1)<0.72)drawDarkTuft(px,p[0],p[1],seed*20+i);});
  // 浅草小花（点花）
  const light=[[30,5],[21,6],[46,10],[36,13],[36,17],[50,17],[25,24],[54,22],[15,13],[44,21],[28,18]];
  light.forEach((p,i)=>{if(diamond(p[0],p[1]+2)<0.74)drawFlower(px,p[0],p[1]);});
  return px;
}
function makePlain(){const px=blank();for(let y=0;y<H;y++)for(let x=0;x<W;x++)if(diamond(x,y)<=1){const i=(y*W+x)*4;px[i]=BASE[0];px[i+1]=BASE[1];px[i+2]=BASE[2];px[i+3]=255;}return px;}
writePNG(OUT+'grass_tile_plain.png',W,H,makePlain());
writePNG(OUT+'grass_tile_tuft.png',W,H,makeTile(1));
function upscale(px,s,bg){const w=W*s,h=H*s,d=Buffer.alloc(w*h*4);for(let y=0;y<h;y++)for(let x=0;x<w;x++){const sx=(x/s)|0,sy=(y/s)|0,si=(sy*W+sx)*4,di=(y*w+x)*4;if(px[si+3]<=0){d[di]=bg[0];d[di+1]=bg[1];d[di+2]=bg[2];}else{d[di]=px[si];d[di+1]=px[si+1];d[di+2]=px[si+2];}d[di+3]=255;}return{w,h,data:d};}
const BG=[30,30,30];
let b=upscale(makePlain(),8,BG);writePNG(OUT+'grass_tile_plain_big.png',b.w,b.h,b.data);
b=upscale(makeTile(1),8,BG);writePNG(OUT+'grass_tile_tuft_big.png',b.w,b.h,b.data);
const C=13,R=9,pad=40,pw=C*32+R*32+pad*2,ph=(C+R)*16+pad*2;
const cv=Buffer.alloc(pw*ph*4);for(let i=0;i<pw*ph;i++){cv[i*4]=BG[0];cv[i*4+1]=BG[1];cv[i*4+2]=BG[2];cv[i*4+3]=255;}
function blit(px,ox,oy){for(let y=0;y<H;y++)for(let x=0;x<W;x++){const si=(y*W+x)*4;if(px[si+3]<=0)continue;const X=ox+x,Y=oy+y;if(X<0||X>=pw||Y<0||Y>=ph)continue;const di=(Y*pw+X)*4;cv[di]=px[si];cv[di+1]=px[si+1];cv[di+2]=px[si+2];cv[di+3]=255;}}
for(let row=0;row<R;row++)for(let col=0;col<C;col++){const ox=pad+(col-row)*32+R*32,oy=pad+(col+row)*16;const g=hash(col,row,99)<0.25;blit(g?makeTile(Math.floor(hash(col,row,55)*8)+1):makePlain(),ox,oy);}
writePNG(OUT+'grass_pave_preview.png',pw,ph,cv);
console.log('done v4');

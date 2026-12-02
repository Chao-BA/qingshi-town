const {writePNG}=require('./_pnglib');
const OUT='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render/';
const W=64,H=32;
const BASE=[86,142,61], DARK=[43,80,33], LIGHT=[106,164,79];
function diamond(x,y){return Math.abs((x+0.5)-W/2)/(W/2)+Math.abs((y+0.5)-H/2)/(H/2);}
function hash(a,b,s){let h=(a*374761393+b*668265263+s*1274126177)|0;h=(h^(h>>>13))*1274126177|0;return ((h^(h>>>16))>>>0)/4294967296;}
function blank(){return Buffer.alloc(W*H*4,0);}
function put(px,x,y,c){if(x<0||x>=W||y<0||y>=H)return; if(diamond(x,y)>0.97)return; const i=(y*W+x)*4;px[i]=c[0];px[i+1]=c[1];px[i+2]=c[2];px[i+3]=255;}

// 三齿下垂爪：从参考图看，草簇像 3 根短线从一点向下散开/或直立三齿
// 图案以“顶部中心”为锚，向下生长（草在等距图上呈下垂小爪）
const SHAPES=[
  ["#.#.#", ".###.", "..#..", "..#.."],   // 三齿下收
  ["#...#", ".#.#.", "..#..", "..#.."],   // V形爪
  [".###.", "..#..", "..#..", ".#.#."],   // 伞状
  ["#.#.#", "..#..", ".###.", "..#.."],   // 分叉
  ["..#..", ".#.#.", "#.#.#", "..#.."],   // 散开爪
];
// 锚点(top center)画：shape[r][c], c相对中心2, r向下
function drawCluster(px,shape,tx,ty,color){
  for(let r=0;r<shape.length;r++)for(let c=0;c<shape[r].length;c++){
    if(shape[r][c]==='#')put(px,tx+(c-2),ty+r,color);
  }
}
function makeTile(seed){
  const px=blank();
  for(let y=0;y<H;y++)for(let x=0;x<W;x++)if(diamond(x,y)<=1)put2(px,x,y,BASE);
  // 用宽松填充（含边缘1px抗锯齿轮廓）
  for(let y=0;y<H;y++)for(let x=0;x<W;x++){const d=diamond(x,y);if(d<=1){const i=(y*W+x)*4;px[i]=BASE[0];px[i+1]=BASE[1];px[i+2]=BASE[2];px[i+3]=255;}}
  // 深簇：中部到下部，菱形内部
  const dark=[[20,8],[33,5],[34,11],[12,17],[16,23],[30,26],[40,28],[53,13],[50,20],[9,16],[22,21],[45,25]];
  const light=[[31,1],[21,3],[13,8],[47,9],[46,15],[15,11],[26,24],[39,27],[56,22],[37,2],[29,16]];
  dark.forEach((p,i)=>{if(diamond(p[0],p[1]+1)<0.85)drawCluster(px,SHAPES[Math.floor(hash(seed,i,3)*SHAPES.length)],p[0],p[1],DARK);});
  light.forEach((p,i)=>{if(diamond(p[0],p[1]+1)<0.85)drawCluster(px,SHAPES[Math.floor(hash(seed,i,7)*SHAPES.length)],p[0],p[1],LIGHT);});
  return px;
}
function put2(){}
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
console.log('done v3');

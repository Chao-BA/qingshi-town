const {writePNG}=require('./_pnglib');
const OUT='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render/';
const W=64,H=32;
// ===== 精确取自参考图的色板 =====
const BASE=[86,142,61];       // 主体
const DARK=[43,80,33];        // 深草
const LIGHT=[106,164,79];     // 浅草高光
const SHADOW=[64,112,48];     // 深草与主体间的过渡(可选)

function diamond(x,y){return Math.abs((x+0.5)-W/2)/(W/2)+Math.abs((y+0.5)-H/2)/(H/2);}
function hash(a,b,s){let h=(a*374761393+b*668265263+s*1274126177)|0;h=(h^(h>>>13))*1274126177|0;return ((h^(h>>>16))>>>0)/4294967296;}
function blank(){return Buffer.alloc(W*H*4,0);}
function put(px,x,y,c,a=255){if(x<0||x>=W||y<0||y>=H)return;const i=(y*W+x)*4;if(a>=255){px[i]=c[0];px[i+1]=c[1];px[i+2]=c[2];px[i+3]=255;}else{const oa=px[i+3]/255,na=a/255,t=na/(oa+na||1);px[i]=Math.round(px[i]*(1-t)+c[0]*t);px[i+1]=Math.round(px[i+1]*(1-t)+c[1]*t);px[i+2]=Math.round(px[i+2]*(1-t)+c[2]*t);px[i+3]=Math.round((oa+na)*255);}}

// 爪字形草簇：从参考图字符图还原。每个簇=一个5x4的像素图案（相对根点）
// 深簇样例(从图读出)：
//   .G.G.     G.G.
//   G.G.G 或 .GGG.   像 3 根小叉
// 定义几种簇形（1=草像素），以根为底部中心
const SHAPES=[
  ["..#..", ".#.#.", ".#.#.", "##.##"],  // Y形/爪
  ["#.#.#", ".#.#.", "..#..", "..#.."],  // 散叉
  ["..#..", "..#..", ".###.", "#...#"],  // 小树
  [".#.#.", ".#.#.", "##.##", "..#.."],  // 倒叉
  ["..#..", ".###.", "..#..", ".#.#."],  // 十字草
];
// 画一个簇：bx,by=底部中心, color
function drawCluster(px,shape,bx,by,color){
  for(let r=0;r<shape.length;r++)for(let c=0;c<shape[r].length;c++){
    if(shape[r][c]==='#'){
      const x=bx+(c-2), y=by-(shape.length-1-r);
      put(px,x,y,color);
    }
  }
}
// 生成有草瓦片
function makeTile(seed){
  const px=blank();
  for(let y=0;y<H;y++)for(let x=0;x<W;x++){
    const d=diamond(x,y);
    if(d<=1)put(px,x,y,BASE);
    else if(d<=1.04)put(px,x,y,BASE,Math.round(255*(1.04-d)/0.04));
  }
  // 草簇布局：从参考图字符图读出的大致位置 (gx,gy) + 深/浅属性
  // 深簇位置(底部根点近似)：
  const darkSeeds=[[20,11],[33,6],[12,19],[16,26],[30,31],[37,32],[54,16],[51,24],[9,17],[23,26]];
  const lightSeeds=[[31,2],[21,5],[13,10],[47,11],[46,18],[15,14],[26,28],[39,29],[56,26]];
  darkSeeds.forEach((p,i)=>{
    if(diamond(p[0],p[1])<0.9){
      const sh=SHAPES[Math.floor(hash(seed,i,3)*SHAPES.length)];
      drawCluster(px,sh,p[0],p[1],DARK);
    }
  });
  lightSeeds.forEach((p,i)=>{
    if(diamond(p[0],p[1])<0.9){
      const sh=SHAPES[Math.floor(hash(seed,i,7)*SHAPES.length)];
      drawCluster(px,sh,p[0],p[1],LIGHT);
    }
  });
  return px;
}
function makePlain(){const px=blank();for(let y=0;y<H;y++)for(let x=0;x<W;x++){const d=diamond(x,y);if(d<=1)put(px,x,y,BASE);else if(d<=1.04)put(px,x,y,BASE,Math.round(255*(1.04-d)/0.04));}return px;}

writePNG(OUT+'grass_tile_plain.png',W,H,makePlain());
writePNG(OUT+'grass_tile_tuft.png',W,H,makeTile(1));

function upscale(px,scale,bg){const w=W*scale,h=H*scale,d=Buffer.alloc(w*h*4);for(let y=0;y<h;y++)for(let x=0;x<w;x++){const sx=Math.floor(x/scale),sy=Math.floor(y/scale),si=(sy*W+sx)*4,di=(y*w+x)*4;const a=px[si+3]/255;if(a<=0){d[di]=bg[0];d[di+1]=bg[1];d[di+2]=bg[2];d[di+3]=255;}else{d[di]=px[si];d[di+1]=px[si+1];d[di+2]=px[si+2];d[di+3]=255;}}return {w,h,data:d};}
const BG=[30,30,30];
const b1=upscale(makePlain(),8,BG),b2=upscale(makeTile(1),8,BG);
writePNG(OUT+'grass_tile_plain_big.png',b1.w,b1.h,b1.data);
writePNG(OUT+'grass_tile_tuft_big.png',b2.w,b2.h,b2.data);

// 平铺预览（混入少量有草瓦片变体）
const COLS=13,ROWS=9,TW=64,TH=32,padX=40,padY=40;
const pw=COLS*32+ROWS*32+padX*2,ph=(COLS+ROWS)*16+padY*2;
const cv=Buffer.alloc(pw*ph*4);for(let i=0;i<pw*ph;i++){cv[i*4]=BG[0];cv[i*4+1]=BG[1];cv[i*4+2]=BG[2];cv[i*4+3]=255;}
function blit(px,ox,oy){for(let y=0;y<H;y++)for(let x=0;x<W;x++){const si=(y*W+x)*4,a=px[si+3]/255;if(a<=0)continue;const X=ox+x,Y=oy+y;if(X<0||X>=pw||Y<0||Y>=ph)continue;const di=(Y*pw+X)*4;cv[di]=px[si];cv[di+1]=px[si+1];cv[di+2]=px[si+2];cv[di+3]=255;}}
for(let row=0;row<ROWS;row++)for(let col=0;col<COLS;col++){
  const ox=padX+(col-row)*32+ROWS*32,oy=padY+(col+row)*16;
  const g=hash(col,row,99)<0.22; blit(g?makeTile(Math.floor(hash(col,row,55)*8)+1):makePlain(),ox,oy);
}
writePNG(OUT+'grass_pave_preview.png',pw,ph,cv);
console.log('done v2');

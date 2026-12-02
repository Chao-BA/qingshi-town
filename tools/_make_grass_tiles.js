const {writePNG}=require('./_pnglib');
const OUT='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render/';
const W=64,H=32;

// ===== 当前游戏草地主体色 =====
const BASE=[86,143,62];           // 主体绿（取样自 tiles_grass_new.png）
const TUFT_DARK=[56,102,40];      // 小草暗部（参考图深绿小簇）
const TUFT_LIT=[72,120,50];       // 小草亮部
const ALPHA_EDGE=1;               // 边缘过渡像素

// 菱形内判定：归一化到 [-1,1]，<=1 在菱形内
function diamond(x,y){ return Math.abs((x+0.5)-W/2)/(W/2) + Math.abs((y+0.5)-H/2)/(H/2); }

// 确定性伪随机
function hash(a,b,s){ let h=(a*374761393 + b*668265263 + s*1274126177)|0; h=(h^(h>>>13))*1274126177|0; return ((h^(h>>>16))>>>0)/4294967296; }

// 建空画布
function blank(){ return Buffer.alloc(W*H*4,0); }
function put(px,x,y,c,a=255){
  if(x<0||x>=W||y<0||y>=H)return;
  const i=(y*W+x)*4;
  if(a>=255){ px[i]=c[0];px[i+1]=c[1];px[i+2]=c[2];px[i+3]=255; }
  else { const oa=px[i+3]/255, na=a/255, t=na/(oa+na||1);
    px[i]=Math.round(px[i]*(1-t)+c[0]*t); px[i+1]=Math.round(px[i+1]*(1-t)+c[1]*t);
    px[i+2]=Math.round(px[i+2]*(1-t)+c[2]*t); px[i+3]=Math.round((oa+na)*255); }
}

// 画一簇草：cx,cy 为簇根，向上长 2~4px，2~3 根，轻微倾斜
function tuft(px,cx,cy,seed){
  const blades=2+Math.floor(hash(seed,1,7)*2); // 2~3 根
  for(let k=0;k<blades;k++){
    const dx=(k-(blades-1)/2);
    const hgt=2+Math.floor(hash(seed,k,13)*3); // 2~4 px
    const lean = hash(seed,k,29)>0.5?1:-1;
    for(let t=0;t<hgt;t++){
      const x=Math.round(cx+dx*(t>1?1:0) + (t>=2?lean:0));
      const y=cy-t;
      const col = (t===hgt-1)?TUFT_LIT:TUFT_DARK;
      put(px,x,y,col);
    }
  }
}

// 生成瓦片：withGrass=false 纯色；true 稀疏几簇
function makeTile(withGrass,seed){
  const px=blank();
  // 主体：完全均匀，无描边、无渐变 —— 保证拼接连顺
  for(let y=0;y<H;y++)for(let x=0;x<W;x++){
    const d=diamond(x,y);
    if(d<=1) put(px,x,y,BASE);
    else if(d<=1+0.04){ // 边缘 1px 抗锯齿轮廓，颜色同主体
      put(px,x,y,BASE,Math.round(255*(1+0.04-d)/0.04));
    }
  }
  if(withGrass){
    // 稀疏 3~4 簇，避开边缘（d<0.72 才放），位置确定性
    const clusters=[[18,20],[42,17],[31,24],[50,22]];
    clusters.forEach((c,idx)=>{
      const cx=c[0]+Math.round((hash(seed,idx,3)-0.5)*4);
      const cy=c[1]+Math.round((hash(seed,idx,5)-0.5)*3);
      if(diamond(cx,cy)<0.78) tuft(px,cx,cy,seed*10+idx);
    });
  }
  return px;
}

// 写原始 64x32 瓦片
writePNG(OUT+'grass_tile_plain.png',W,H,makeTile(false,0));
writePNG(OUT+'grass_tile_tuft.png',W,H,makeTile(true,1));

// ===== 放大展示（8x， nearest）=====
function upscale(px,scale,bg){
  const w=W*scale,h=H*scale,dst=Buffer.alloc(w*h*4);
  for(let y=0;y<h;y++)for(let x=0;x<w;x++){
    const sx=Math.floor(x/scale),sy=Math.floor(y/scale),si=(sy*W+sx)*4,di=(y*w+x)*4;
    const a=px[si+3]/255;
    if(a<=0){ dst[di]=bg[0];dst[di+1]=bg[1];dst[di+2]=bg[2];dst[di+3]=255; }
    else { dst[di]=px[si];dst[di+1]=px[si+1];dst[di+2]=px[si+2];dst[di+3]=255; }
  }
  return {w,h,data:dst};
}
const BG=[46,52,48];
const upPlain=upscale(makeTile(false,0),8,BG);
const upTuft=upscale(makeTile(true,1),8,BG);
writePNG(OUT+'grass_tile_plain_big.png',upPlain.w,upPlain.h,upPlain.data);
writePNG(OUT+'grass_tile_tuft_big.png',upTuft.w,upTuft.h,upTuft.data);

// ===== 平铺效果图：12x8 菱形，稀疏混入有草瓦片 =====
const COLS=13, ROWS=9, TW=64, TH=32;
const padX=40, padY=40;
const pw=COLS*32+ROWS*32+padX*2, ph=(COLS+ROWS)*16+padY*2;
const canvas=Buffer.alloc(pw*ph*4);
for(let i=0;i<pw*ph;i++){canvas[i*4]=BG[0];canvas[i*4+1]=BG[1];canvas[i*4+2]=BG[2];canvas[i*4+3]=255;}
function blit(px,ox,oy){
  for(let y=0;y<H;y++)for(let x=0;x<W;x++){
    const si=(y*W+x)*4, a=px[si+3]/255; if(a<=0)continue;
    const X=ox+x,Y=oy+y; if(X<0||X>=pw||Y<0||Y>=ph)continue;
    const di=(Y*pw+X)*4;
    canvas[di]=px[si];canvas[di+1]=px[si+1];canvas[di+2]=px[si+2];canvas[di+3]=255;
  }
}
const grassPool=[1,2,3,4,5];
for(let row=0;row<ROWS;row++)for(let col=0;col<COLS;col++){
  const ox=padX+(col-row)*32 + ROWS*32;
  const oy=padY+(col+row)*16;
  // 每 6 块里约 1 块有草，且用不同 seed 变体
  const isGrass = hash(col,row,99)<0.17;
  const seed = isGrass ? grassPool[Math.floor(hash(col,row,77)*grassPool.length)] : 0;
  blit(makeTile(isGrass,seed),ox,oy);
}
writePNG(OUT+'grass_pave_preview.png',pw,ph,canvas);
console.log('done. tiles 64x32, big 512x256, pave',pw+'x'+ph);

const {writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const W=64,H=32,N=16;
// 游戏现有色板
const GRASS=[86,142,61], GRASS_D=[43,80,33], GRASS_L=[106,164,79];
const SAND=[213,195,156], SAND_L=[231,213,177], SAND_D=[193,175,137];
function hash(x,y,s){let h=(x*374761393+y*668265263+s*1274126177)|0;h=(h^(h>>>13))*1274126177|0;return ((h^(h>>>16))>>>0)/4294967296;}
// 像素(px,py) -> 归一化菱形 s,t ; 缩放后 m,n ∈[-0.5,0.5]
function mn(px,py){const s=(px+0.5-W/2)/(W/2),t=(py+0.5-H/2)/(H/2);return [(s+t)/2,(s-t)/2,Math.abs(s)+Math.abs(t)];}
// 四顶点: T(-.5,.5) R(.5,.5) Bo(.5,-.5) L(-.5,-.5)，按 idx 位 T=8 R=4 Bo=2 L=1 (1=草)
function makeTile(idx){
  const px=Buffer.alloc(W*H*4,0);
  const T=(idx&8)?1:-1,R=(idx&4)?1:-1,BO=(idx&2)?1:-1,L=(idx&1)?1:-1;
  for(let y=0;y<H;y++)for(let x=0;x<W;x++){
    const [m,n,ds]=mn(x,y);
    if(ds>1)continue; // 菱形外透明
    const u=m+0.5,v=n+0.5;
    // 双线性插值：边界必落在边中点 -> 相邻瓦片必然对接
    const val = L*(1-u)*(1-v) + BO*u*(1-v) + R*u*v + T*(1-u)*v;
    let col;
    const r=hash(x,y,idx);
    if(val>0.001){
      col=GRASS;
      // 草区：稀疏深绿/浅绿碎点（小草感）
      if(r<0.035)col=GRASS_D; else if(r<0.055)col=GRASS_L;
      // 边界带（草侧）：散入沙点，越靠边越密
      if(val<0.30 && r<0.12+0.35*(0.30-val))col=(r<0.06)?SAND_D:SAND;
    }else if(val<-0.001){
      col=SAND;
      // 沙区：细颗粒
      if(r<0.045)col=SAND_D; else if(r<0.085)col=SAND_L;
      // 边界带（沙侧）：散入草点
      if(val>-0.30 && r<0.12+0.35*(0.30+val))col=(r<0.06)?GRASS_D:GRASS;
    }else{
      // 恰在边界：交替碎点
      col=(r<0.5)?GRASS:SAND;
    }
    const d=(y*W+x)*4;px[d]=col[0];px[d+1]=col[1];px[d+2]=col[2];px[d+3]=255;
  }
  return px;
}
// 拼16格图集 1024x32
const atlas=Buffer.alloc(W*N*H*4,0);
for(let idx=0;idx<N;idx++){const px=makeTile(idx);for(let y=0;y<H;y++)for(let x=0;x<W;x++){const s=(y*W+x)*4,d=(y*W*N+idx*W+x)*4;px.copy(atlas,d,s,s+4);}}
writePNG(B+'render/terrain16_atlas.png',W*N,H,atlas);
// 放大6倍
const S=6,bg=[26,28,26],bw=W*N*S,bh=H*S,big=Buffer.alloc(bw*bh*4);
for(let y=0;y<bh;y++)for(let x=0;x<bw;x++){const sx=(x/S)|0,sy=(y/S)|0,si=(sy*W*N+sx)*4,di=(y*bw+x)*4;if(atlas[si+3]<100){big[di]=bg[0];big[di+1]=bg[1];big[di+2]=bg[2];}else{big[di]=atlas[si];big[di+1]=atlas[si+1];big[di+2]=atlas[si+2];}big[di+3]=255;}
writePNG(B+'render/terrain16_atlas_big.png',bw,bh,big);
// 平铺验证：一片圆形沙地嵌在草地上，按格点地形选16瓦片
const C=15,R=11,pad=40,pw=C*32+R*32+pad*2,ph=(C+R)*16+pad*2;
const cv=Buffer.alloc(pw*ph*4);for(let i=0;i<pw*ph;i++){cv[i*4]=26;cv[i*4+1]=28;cv[i*4+2]=26;cv[i*4+3]=255;}
// 格点地形 gv(i,j)：沙地中心(8,6) 半径3.6
function gv(i,j){const dx=i-8,dy=j-6;return (dx*dx+dy*dy < 3.6*3.6)?-1:1;} // -1沙 +1草
for(let row=0;row<R;row++)for(let col=0;col<C;col++){
  // 格(c,r)四顶点：T=gv(c,r) R=gv(c+1,r) BO=gv(c+1,r+1) L=gv(c,r+1)
  const T=gv(col,row),RR=gv(col+1,row),BO=gv(col+1,row+1),LL=gv(col,row+1);
  const idx=((T>0)?8:0)|((RR>0)?4:0)|((BO>0)?2:0)|((LL>0)?1:0);
  const px=makeTile(idx);
  const ox=pad+(col-row)*32+R*32,oy=pad+(col+row)*16;
  for(let y=0;y<H;y++)for(let x=0;x<W;x++){const si=(y*W+x)*4;if(px[si+3]<100)continue;const X=ox+x,Y=oy+y;if(X<0||X>=pw||Y<0||Y>=ph)continue;const di=(Y*pw+X)*4;cv[di]=px[si];cv[di+1]=px[si+1];cv[di+2]=px[si+2];}
}
writePNG(B+'render/terrain16_pave.png',pw,ph,cv);
console.log('wrote terrain16_atlas.png / _big / terrain16_pave.png');

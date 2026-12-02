// 从原图切割 7 块等距草地瓦片，忠实缩放对齐成 64×32，生成正式素材。
// 用法: node tools/_grass_build2.js
//   读 assets/raw/grass_tiles_src.png（JPG 转的 PNG，1536×1024）→ 输出 assets/tiles_grass_new.png（448×32，7 格）
//   再跑 node tools/gen_tileset.js 会把这 7 格附加成图集 row3。
//
// 关键：每块瓦片的连通域 bbox 紧贴菱形（N/S/W/E 四顶点在 bbox 四边中点）。
// 把 bbox 直接缩放填满 64×32 格，菱形四顶点自然落在 (32,0)(32,31)(0,15.5)(63,15.5)，
// 与现有瓦片同口径、铺地无缝。黑底转透明，保留原图鲜绿配色与小草纹理。
const fs = require('fs');
const { readPNG, writePNG } = require('./_pnglib.js');
const TW = 64, TH = 32;
const src = readPNG('assets/raw/grass_tiles_src.png');
const { w: SW, h: SH, data: SD } = src;
// 前景 = 非黑底（JPG 黑底 0,0,0；菱形含深绿描边要保留）。阈值滤 JPG 噪点。
const isFG = (x, y) => { const o=(y*SW+x)*4; return SD[o]+SD[o+1]+SD[o+2] > 24; };

// 8 邻域连通域找 7 块
const seen = new Uint8Array(SW*SH), blobs = [];
for (let y=0;y<SH;y++) for(let x=0;x<SW;x++){
  const si=y*SW+x; if(seen[si]||!isFG(x,y)) continue;
  const st=[si]; seen[si]=1;
  let minx=x,maxx=x,miny=y,maxy=y,area=0;
  while(st.length){
    const i=st.pop(), px=i%SW, py=(i/SW)|0; area++;
    if(px<minx)minx=px; if(px>maxx)maxx=px; if(py<miny)miny=py; if(py>maxy)maxy=py;
    for(let dy=-1;dy<=1;dy++) for(let dx=-1;dx<=1;dx++){
      const nx=px+dx, ny=py+dy;
      if(nx<0||ny<0||nx>=SW||ny>=SH) continue;
      const ni=ny*SW+nx;
      if(!seen[ni] && isFG(nx,ny)){ seen[ni]=1; st.push(ni); }
    }
  }
  if(area>500) blobs.push({minx,maxx,miny,maxy,area});
}
// 上排 3 块（miny<400）、下排 4 块，各按 x 排序
blobs.sort((a,b)=> (a.miny<400?0:1)-(b.miny<400?0:1) || a.minx-b.minx);
if(blobs.length!==7){ console.error('期望 7 块，实际 '+blobs.length+' 块，中止'); process.exit(1); }
blobs.forEach((b,i)=>console.log(`tile_${i} bbox=(${b.minx},${b.miny})-(${b.maxx},${b.maxy}) ${b.maxx-b.minx+1}x${b.maxy-b.miny+1}`));

// bbox 直接缩放填满格子；双线性取色，黑底透明
const AW=7*TW;
const atlas=Buffer.alloc(AW*TH*4,0);
const floor=(v)=>Math.floor(v);
for(let i=0;i<7;i++){
  const b=blobs[i], bw=b.maxx-b.minx+1, bh=b.maxy-b.miny+1;
  for(let ty=0;ty<TH;ty++) for(let tx=0;tx<TW;tx++){
    // 目标像素中心映射到源 bbox（缩放系数 bw/TW, bh/TH）
    const fx=b.minx+(tx+0.5)*bw/TW-0.5;
    const fy=b.miny+(ty+0.5)*bh/TH-0.5;
    const x0=floor(fx), y0=floor(fy), ax=fx-x0, ay=fy-y0;
    let r=0,g=0,bl=0,wsum=0;
    for(let dy=0;dy<=1;dy++) for(let dx=0;dx<=1;dx++){
      const px=x0+dx, py=y0+dy;
      if(px<0||py<0||px>=SW||py>=SH) continue;
      const o=(py*SW+px)*4;
      if(SD[o]+SD[o+1]+SD[o+2]<=24) continue; // 黑底不参与插值
      const wx=dx?ax:(1-ax), wy=dy?ay:(1-ay), w=wx*wy;
      r+=SD[o]*w; g+=SD[o+1]*w; bl+=SD[o+2]*w; wsum+=w;
    }
    if(wsum<=0) continue;
    const d=(ty*AW+i*TW+tx)*4;
    atlas[d]=Math.round(r/wsum); atlas[d+1]=Math.round(g/wsum); atlas[d+2]=Math.round(bl/wsum); atlas[d+3]=255;
  }
}
// —— 消除暗描边，做到"连成一片、几乎无菱形线"（用户参考图目标）——
// 原图菱形轮廓(含四个角内侧)自带一圈暗边(g≈68,内部g≈142)。之前的版本只处理"4邻域有透明"
// 的最外一圈，漏掉了菱形四角内侧的暗像素（那些点 4 邻域不透明），铺开时四角交汇处连成网格线。
// 新做法：按到菱形中心的归一化距离 r=|u|+|v|（r=1 在边界），对 r>0.78 的边缘带里所有
// g<EDGE_THRESH 的像素，沿法线往内找第一个草地色像素替换；内部(r<=0.78)的小草完全不动。
// 这样六个角/斜边的暗边全部提亮成草地色，铺开严丝合缝，同时保留内部小草纹理。
const alphaOf=(buf,x,y)=>buf[(y*AW+x)*4+3];
const cxG=31.5, cyG=15.5;
const EDGE_THRESH=118, EDGE_R=0.78;
for(let i=0;i<7;i++){
  const bx=i*TW;
  // 快照该格 g 值，避免边替换时读到已改值
  const gSnap=new Uint8Array(TW*TH);
  for(let y=0;y<TH;y++)for(let x=0;x<TW;x++) gSnap[y*TW+x]=atlas[(y*AW+bx+x)*4+1];
  let fixed=0;
  for(let y=0;y<TH;y++) for(let x=0;x<TW;x++){
    const o=(y*AW+bx+x)*4; if(atlas[o+3]===0) continue;
    if(gSnap[y*TW+x]>=EDGE_THRESH) continue;
    // 归一化菱形距离：r=1 在菱形边界，r=0 在中心
    const u=Math.abs(x-cxG)/31.5, v=Math.abs(y-cyG)/15.5, r=u+v;
    if(r<=EDGE_R) continue; // 内部暗像素 = 小草，保留
    let dx=cxG-x, dy=cyG-y; const len=Math.hypot(dx,dy)||1; dx/=len; dy/=len;
    let best=-1;
    for(let s=1;s<=12;s++){
      const nx=Math.round(x+dx*s), ny=Math.round(y+dy*s);
      if(nx<0||ny<0||nx>=TW||ny>=TH||atlas[(ny*AW+bx+nx)*4+3]===0) break;
      if(gSnap[ny*TW+nx]>=EDGE_THRESH){ best=(ny*AW+bx+nx)*4; break; }
    }
    if(best>=0){ atlas[o]=atlas[best]; atlas[o+1]=atlas[best+1]; atlas[o+2]=atlas[best+2]; fixed++; }
  }
  console.log(`tile_${i} 边缘提亮像素=${fixed}`);
}

// —— 边缘补草：消除"中央有草、边缘光秃"的纯色环（用户 2026-11-21 指出的"边边和中央颜色不一样"）——
// 描边提亮后边缘变成无纹理纯色，中央却有小草，铺开后每块菱形呈"中间有草四周光秃"，连成规则环带。
// 做法：中央小草原样不动；从每块自身提取小草簇(保形/保色)，在边缘带按中央的草密度补种，
// 使小草覆盖整个菱形、密度处处均匀。落点用确定性 hash，重建逐字节一致。
const rOf = (x,y) => Math.abs((x-cxG)/31.5) + Math.abs((y-cyG)/15.5);
const inDia = (x,y) => rOf(x,y) <= 0.99;
const isT = (bx,x,y) => { const o=(y*AW+bx+x)*4; return atlas[o+3]>0 && atlas[o+1]<125; };
function extractTufts(bx){
  const vis=new Uint8Array(TW*TH), tufts=[];
  for(let y=0;y<TH;y++) for(let x=0;x<TW;x++){
    if(vis[y*TW+x] || !isT(bx,x,y)) continue;
    const st=[[x,y]], pts=[]; vis[y*TW+x]=1;
    while(st.length){
      const [px,py]=st.pop(); pts.push([px,py]);
      for(let dy=-1;dy<=1;dy++) for(let dx=-1;dx<=1;dx++){
        const nx=px+dx, ny=py+dy;
        if(nx<0||ny<0||nx>=TW||ny>=TH||vis[ny*TW+nx]) continue;
        if(isT(bx,nx,ny)){ vis[ny*TW+nx]=1; st.push([nx,ny]); }
      }
    }
    // 大簇拆成 <=5 像素的小簇
    for(let s=0;s<pts.length;s+=5){
      const chunk=pts.slice(s,s+5);
      let mx=0,my=0; chunk.forEach(([px,py])=>{mx+=px;my+=py;}); mx/=chunk.length; my/=chunk.length;
      tufts.push(chunk.map(([px,py])=>({
        dx:px-mx, dy:py-my,
        c:[atlas[(py*AW+bx+px)*4],atlas[(py*AW+bx+px)*4+1],atlas[(py*AW+bx+px)*4+2]]
      })));
    }
  }
  return tufts;
}
function hash2(x,y,s){ let h=(x*374761393+y*668265263+s*2246822519)>>>0; h=Math.imul(h^(h>>>13),1274126177)>>>0; return (h^(h>>>16))>>>0; }
for(let i=0;i<7;i++){
  const bx=i*TW, tufts=extractTufts(bx);
  let tuftPx=0, centerArea=0, edgeArea=0;
  for(let y=0;y<TH;y++) for(let x=0;x<TW;x++){
    if(!inDia(x,y)) continue;
    const r=rOf(x,y);
    if(r<0.6){ centerArea++; if(isT(bx,x,y)) tuftPx++; }
    else edgeArea++;
  }
  const density = centerArea ? tuftPx/centerArea : 0;
  const needPx = Math.round(edgeArea*density);
  let added=0;
  for(let a=0;a<3000 && added<needPx && tufts.length;a++){
    const h=hash2(a,i,13), x=h%TW, y=(h>>>8)%TH, r=rOf(x,y);
    if(r<0.6 || r>0.97) continue; // 只补边缘带
    const t=tufts[(h>>>16)%tufts.length];
    let fit=true;
    for(const p of t){ if(!inDia(Math.round(x+p.dx), Math.round(y+p.dy))){ fit=false; break; } }
    if(!fit) continue;
    for(const p of t){
      const px=Math.round(x+p.dx), py=Math.round(y+p.dy);
      if(isT(bx,px,py)) continue; // 已有小草不覆盖
      const o=(py*AW+bx+px)*4;
      atlas[o]=p.c[0]; atlas[o+1]=p.c[1]; atlas[o+2]=p.c[2]; added++;
    }
  }
  console.log(`tile_${i} 边缘补草=${added}px`);
}
writePNG('assets/tiles_grass_new.png',AW,TH,atlas);
console.log('-> assets/tiles_grass_new.png', AW, 'x', TH, '(含描边淡化 + 边缘补草)');

// 等距铺片预览（render，可删）
const GW=8,GH=6,PW=TW/2,PH=TH/2;
const VW=(GW+GH)*PW, VH=(GW+GH)*PH+TH;
const pv=Buffer.alloc(VW*VH*4,0);
for(let gy=0;gy<GH;gy++) for(let gx=0;gx<GW;gx++){
  const idx=(gx*7+gy*3+((gx*gy)%5))%7;
  const ox=(gx-gy)*PW+(GH-1)*PW, oy=(gx+gy)*PH;
  for(let y=0;y<TH;y++) for(let x=0;x<TW;x++){
    const s=(y*AW+idx*TW+x)*4; if(atlas[s+3]===0) continue;
    const d=((oy+y)*VW+ox+x)*4;
    pv[d]=atlas[s];pv[d+1]=atlas[s+1];pv[d+2]=atlas[s+2];pv[d+3]=255;
  }
}
fs.mkdirSync('render', { recursive: true });
writePNG('render/grass_preview.png',VW,VH,pv);
console.log('-> render/grass_preview.png', VW, 'x', VH);

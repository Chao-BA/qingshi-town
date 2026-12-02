const {readPNG,writePNG}=require('./_pnglib');
const im=readPNG('render/_trans12_src.png');
const cells=[
  [17,87],[392,81],[774,79],[1158,79],
  [4,401],[392,401],[780,396],[1156,393],
  [12,716],[389,724],[775,716],[1154,716],
];
const CW=384,CH=230,GW=64,GH=32;
// 压缩策略：区域平均（保留噪点混合色）——每目标像素=源 6x7 区域的非背景像素均值
function isBg(r,g,b){const sat=Math.max(r,g,b)-Math.min(r,g,b);return sat<=18 && !(r<150&&g<150&&b<130);}
const tiles=[];
cells.forEach((c,idx)=>{
  const px=Buffer.alloc(GW*GH*4,0);
  for(let gy=0;gy<GH;gy++)for(let gx=0;gx<GW;gx++){
    let r=0,g=0,b=0,n=0;
    const x0=Math.floor(gx*CW/GW),x1=Math.floor((gx+1)*CW/GW);
    const y0=Math.floor(gy*CH/GH),y1=Math.floor((gy+1)*CH/GH);
    for(let y=y0;y<y1;y++)for(let x=x0;x<x1;x++){
      const sx=c[0]+x,sy=c[1]+y;if(sx>=im.w||sy>=im.h)continue;
      const i=(sy*im.w+sx)*4;const R=im.data[i],G=im.data[i+1],B=im.data[i+2];
      if(isBg(R,G,B))continue;r+=R;g+=G;b+=B;n++;
    }
    const d=(gy*GW+gx)*4;
    if(n===0)continue;
    px[d]=Math.round(r/n);px[d+1]=Math.round(g/n);px[d+2]=Math.round(b/n);px[d+3]=255;
  }
  tiles.push(px);
});
// 12格横向拼成图集 768x32
const atlas=Buffer.alloc(GW*12*GH*4,0);
tiles.forEach((px,c)=>{for(let y=0;y<GH;y++)for(let x=0;x<GW;x++){const s=(y*GW+x)*4,d=(y*GW*12+c*GW+x)*4;px.copy(atlas,d,s,s+4);}});
writePNG('render/trans12_64atlas.png',GW*12,GH,atlas);
// 12格放大8倍总览
const S=8,bg=[26,28,26],bw=GW*12*S,bh=GH*S,big=Buffer.alloc(bw*bh*4);
for(let y=0;y<bh;y++)for(let x=0;x<bw;x++){const sx=(x/S)|0,sy=(y/S)|0,si=(sy*GW*12+sx)*4,di=(y*bw+x)*4;if(atlas[si+3]<100){big[di]=bg[0];big[di+1]=bg[1];big[di+2]=bg[2];}else{big[di]=atlas[si];big[di+1]=atlas[si+1];big[di+2]=atlas[si+2];}big[di+3]=255;}
writePNG('render/trans12_64atlas_big.png',bw,bh,big);
// 平铺预览：全用第7块( grass多沙少, idx6) + 混几块沙多 → 看过渡拼接
const C=13,R=9,pad=40,pw=C*32+R*32+pad*2,ph=(C+R)*16+pad*2;
const cv=Buffer.alloc(pw*ph*4);for(let i=0;i<pw*ph;i++){cv[i*4]=26;cv[i*4+1]=28;cv[i*4+2]=26;cv[i*4+3]=255;}
function hash(a,b){let h=(a*374761393+b*668265263)|0;h=(h^(h>>>13))*1274126177|0;return ((h^(h>>>16))>>>0)/4294967296;}
for(let row=0;row<R;row++)for(let col=0;col<C;col++){
  const ox=pad+(col-row)*32+R*32,oy=pad+(col+row)*16;
  // 左半区域放沙多(idx0-3)、右半放草多(idx4-11)，看交界
  const idx = col < C/2 ? [0,1,2,3][Math.floor(hash(col,row)*4)] : [5,6,7,8,9,10,11][Math.floor(hash(col,row)*7)];
  const px=tiles[idx];
  for(let y=0;y<GH;y++)for(let x=0;x<GW;x++){const si=(y*GW+x)*4;if(px[si+3]<100)continue;const X=ox+x,Y=oy+y;if(X<0||X>=pw||Y<0||Y>=ph)continue;const di=(Y*pw+X)*4;cv[di]=px[si];cv[di+1]=px[si+1];cv[di+2]=px[si+2];}
}
writePNG('render/trans12_pave.png',pw,ph,cv);
console.log('wrote trans12_64atlas.png / _big / trans12_pave.png');

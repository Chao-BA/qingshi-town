const {readPNG,writePNG}=require('./_pnglib');
const im=readPNG('render/_trans12_src.png');
// 12块按视觉行/列（从上到下、每行从左到右）
const cells=[
  [17,87],[392,81],[774,79],[1158,79],
  [4,401],[392,401],[780,396],[1156,393],
  [12,716],[389,724],[775,716],[1154,716],
];
const CW=384,CH=230;
// 拼成 4x3 总览（缩到每块384x230原尺寸并排）
const OW=CW*4,OH=CH*3;const cv=Buffer.alloc(OW*OH*4);
for(let i=0;i<OW*OH;i++){cv[i*4]=128;cv[i*4+1]=128;cv[i*4+2]=128;cv[i*4+3]=255;}
cells.forEach((c,idx)=>{
  const col=idx%4,row=(idx/4)|0,ox=col*CW,oy=row*CH;
  for(let y=0;y<CH;y++)for(let x=0;x<CW;x++){
    const sx=c[0]+x,sy=c[1]+y;if(sx>=im.w||sy>=im.h)continue;
    const s=(sy*im.w+sx)*4,d=((oy+y)*OW+ox+x)*4;
    cv[d]=im.data[s];cv[d+1]=im.data[s+1];cv[d+2]=im.data[s+2];cv[d+3]=255;
  }
});
writePNG('render/_trans12_overview.png',OW,OH,cv);
// 单块放大：取第2块(col2,row0)边界细节 4x
const bc=cells[5];const S=4;
const bw=CW*S,bh=CH*S,big=Buffer.alloc(bw*bh*4);
for(let y=0;y<bh;y++)for(let x=0;x<bw;x++){const sx=bc[0]+(x/S|0),sy=bc[1]+(y/S|0);if(sx>=im.w||sy>=im.h)continue;const s=(sy*im.w+sx)*4,d=(y*bw+x)*4;big[d]=im.data[s];big[d+1]=im.data[s+1];big[d+2]=im.data[s+2];big[d+3]=255;}
writePNG('render/_trans12_detail.png',bw,bh,big);
console.log('wrote overview + detail');

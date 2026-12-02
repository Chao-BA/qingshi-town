const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const OLD=[86,142,61];        // 用户当前草地主体色
const NEW=[108,149,85];       // 参考图 b7d8c8d9 提取的草地主体色
const W=64,H=32;

// 把一张用户瓦片的主体色换成参考图色，其余(草/透明)完全不动
function recolor(n){
  const im=readPNG(B+'assets/raw/'+n+'_64.png');
  const px=Buffer.alloc(W*H*4,0);
  let changed=0;
  for(let i=0;i<W*H;i++){
    const r=im.data[i*4],g=im.data[i*4+1],b=im.data[i*4+2],a=im.data[i*4+3];
    if(a>100&&r===OLD[0]&&g===OLD[1]&&b===OLD[2]){changed++;px[i*4]=NEW[0];px[i*4+1]=NEW[1];px[i*4+2]=NEW[2];px[i*4+3]=255;}
    else{px[i*4]=r;px[i*4+1]=g;px[i*4+2]=b;px[i*4+3]=a;}
  }
  return {px,changed};
}

// 放大8倍(nearest)，菱形外填深灰
function upscale(px,S){
  const bw=W*S,bh=H*S,bg=[26,28,26],dst=Buffer.alloc(bw*bh*4);
  for(let y=0;y<bh;y++)for(let x=0;x<bw;x++){
    const s=((y/S|0)*W+(x/S|0))*4,d=(y*bw+x)*4;
    if(px[s+3]<100){dst[d]=bg[0];dst[d+1]=bg[1];dst[d+2]=bg[2];}
    else{dst[d]=px[s];dst[d+1]=px[s+1];dst[d+2]=px[s+2];}
    dst[d+3]=255;
  }
  return {w:bw,h:bh,data:dst};
}

const names=['user64','grass4','grass5','grass6','grass7','grass0','grass1'];
const tiles=names.map(n=>recolor(n));
console.log('changed pixels per tile:',tiles.map(t=>t.changed).join(','));

// ① 纯色瓦片放大（grass0 是纯色块）
let b=upscale(tiles[5].px,8);
writePNG(B+'render/refcolor_plain_big.png',b.w,b.h,b.data);
// ② 有草瓦片放大（user64 是多草块）
b=upscale(tiles[0].px,8);
writePNG(B+'render/refcolor_tuft_big.png',b.w,b.h,b.data);
// ③ 平铺预览：7张换色后随机铺 13x9
const C=13,R=9,pad=40,pw=C*32+R*32+pad*2,ph=(C+R)*16+pad*2;
const cv=Buffer.alloc(pw*ph*4);
for(let i=0;i<pw*ph;i++){cv[i*4]=26;cv[i*4+1]=28;cv[i*4+2]=26;cv[i*4+3]=255;}
function hash(a,b){let h=(a*374761393+b*668265263)|0;h=(h^(h>>>13))*1274126177|0;return ((h^(h>>>16))>>>0)/4294967296;}
for(let row=0;row<R;row++)for(let col=0;col<C;col++){
  const ox=pad+(col-row)*32+R*32,oy=pad+(col+row)*16;
  const px=tiles[Math.floor(hash(col,row)*7)].px;
  for(let y=0;y<H;y++)for(let x=0;x<W;x++){
    const s=(y*W+x)*4;if(px[s+3]<100)continue;
    const X=ox+x,Y=oy+y;if(X<0||X>=pw||Y<0||Y>=ph)continue;
    const d=(Y*pw+X)*4;cv[d]=px[s];cv[d+1]=px[s+1];cv[d+2]=px[s+2];cv[d+3]=255;
  }
}
writePNG(B+'render/refcolor_pave.png',pw,ph,cv);
// 自检：换色后每张瓦片的颜色集合
function hist(px){const h=new Map();for(let i=0;i<W*H;i++){if(px[i*4+3]<100)continue;const k=px[i*4]+','+px[i*4+1]+','+px[i*4+2];h.set(k,(h.get(k)||0)+1);}return [...h.entries()].sort((a,b)=>b[1]-a[1]);}
console.log('refcolor user64 colors:',hist(tiles[0].px).slice(0,6).map(e=>e[0]+':'+e[1]).join('  '));
console.log('wrote refcolor_plain_big.png / refcolor_tuft_big.png / refcolor_pave.png');

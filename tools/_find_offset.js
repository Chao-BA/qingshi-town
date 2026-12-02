const {readPNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im=readPNG(B+'assets/raw/user_grass_tile_512x256.png');
// 尝试所有 8x8 对齐偏移 dx,dy(0..7)：把图按块取众数降采样到64x32，再放大8倍，与原图比差异
function colOf(r,g,b,a){if(a<100)return 0;if(r<90&&g<110)return 1;if(r<130&&g>155)return 2;return 3;} // 0透明 1深草 2浅花 3主体
const N=im.w*im.h;
let best=null;
for(let dy=0;dy<8;dy++)for(let dx=0;dx<8;dx++){
  let diff=0;
  for(let y=0;y<256;y++)for(let x=0;x<512;x++){
    // 该像素所属原始格
    const gx=Math.floor((x-dx)/8),gy=Math.floor((y-dy)/8);
    if(gx<0||gx>=64||gy<0||gy>=32){diff++;continue;}
    // 该格的众数色（用格中心块判断）
    const cx=dx+gx*8+4,cy=dy+gy*8+4;
    let R,G,Bb,A;
    if(cx>=0&&cx<512&&cy>=0&&cy<256){const i=(cy*512+cx)*4;R=im.data[i];G=im.data[i+1];Bb=im.data[i+2];A=im.data[i+3];}else{A=0;}
    const i=(y*512+x)*4;
    if(colOf(im.data[i],im.data[i+1],im.data[i+2],im.data[i+3])!==colOf(R,G,Bb,A))diff++;
  }
  if(!best||diff<best.diff)best={dx,dy,diff};
}
console.log('best offset',JSON.stringify(best));
// 也列出前5
let arr=[];for(let dy=0;dy<8;dy++)for(let dx=0;dx<8;dx++){let diff=0;for(let y=0;y<256;y++)for(let x=0;x<512;x++){const gx=Math.floor((x-dx)/8),gy=Math.floor((y-dy)/8);if(gx<0||gx>=64||gy<0||gy>=32){diff++;continue;}const cx=dx+gx*8+4,cy=dy+gy*8+4;let R=0,G=0,Bb=0,A=0;if(cx>=0&&cx<512&&cy>=0&&cy<256){const i=(cy*512+cx)*4;R=im.data[i];G=im.data[i+1];Bb=im.data[i+2];A=im.data[i+3];}const i=(y*512+x)*4;if(colOf(im.data[i],im.data[i+1],im.data[i+2],im.data[i+3])!==colOf(R,G,Bb,A))diff++;}arr.push([diff,dx,dy]);}
arr.sort((a,b)=>a[0]-b[0]);console.log('top5',JSON.stringify(arr.slice(0,5)));

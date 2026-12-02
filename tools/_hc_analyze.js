const {readPNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im=readPNG(B+'render/_house_candidate_crop.png');
const W=im.w,H=im.h;
// 有效色块：把相近色归并(量化到32级/通道)后统计，看实际用了多少种"色块"
const q=new Map();let fg=0;
for(let i=0;i<W*H;i++){if(im.data[i*4+3]<128)continue;const r=im.data[i*4],g=im.data[i*4+1],b=im.data[i*4+2];
  const k=(r>>4)+','+(g>>4)+','+(b>>4);q.set(k,(q.get(k)||0)+1);fg++;}
const s=[...q.entries()].sort((a,b)=>b[1]-a[1]);
console.log('前景像素',fg,'归并后色块数(4bit/通道)',q.size);
console.log('top16色块:',s.slice(0,16).map(e=>e[0]+':'+e[1]).join('  '));
// 累计覆盖率：前N个色块占多少像素
let acc=0;const total=fg;
[6,8,12,16,24,32].forEach(n=>{acc=s.slice(0,n).reduce((a,e)=>a+e[1],0);console.log('前'+n+'色覆盖',(acc/total*100).toFixed(1)+'%');});
// 地基菱形比例：找房子最底部轮廓的左右顶点(y接近底部)
// 墙体底边大约在图下部，找最低点x,再找该高度左右延伸
let bottomY=-1;for(let y=H-1;y>=0;y--){for(let x=0;x<W;x++){if(im.data[(y*W+x)*4+3]>128){bottomY=y;break;}}if(bottomY>=0)break;}
console.log('最低点y',bottomY,'图高',H);
// 中列顶部(屋脊最高点)
let topY=-1;for(let y=0;y<H;y++){for(let x=0;x<W;x++){if(im.data[(y*W+x)*4+3]>128){topY=y;break;}}if(topY>=0)break;}
console.log('最高点y',topY);
// 墙体底边南顶点应该在x中间；量菱形:取底部1/3区域最宽处
let wideY=Math.floor(H*0.8),lx=-1,rx=-1;
for(let x=0;x<W;x++){if(im.data[(wideY*W+x)*4+3]>128){if(lx<0)lx=x;rx=x;}}
console.log('y='+wideY+'处宽',rx-lx+1);
// 整体宽高
console.log('整体 w/h',W+'/'+H,'=',(W/H).toFixed(3));

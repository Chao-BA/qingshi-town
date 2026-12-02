const {readPNG}=require('./_pnglib');
const im=readPNG('render/_trans12_src.png');
// 单独统计"草地绿色主体"色（饱和绿 g在120-170, r<120）和"深草"色
const bodyHist=new Map(),deepHist=new Map();
for(let i=0;i<im.w*im.h;i++){const r=im.data[i*4],g=im.data[i*4+1],b=im.data[i*4+2];
  if(g>120&&g<175&&r<130&&g>r+30){const k=`${r},${g},${b}`;bodyHist.set(k,(bodyHist.get(k)||0)+1);}
  if(g>=70&&g<120&&r<100&&g>r+20){const k=`${r},${g},${b}`;deepHist.set(k,(deepHist.get(k)||0)+1);}
}
function top(h,n){return [...h.entries()].sort((a,b)=>b[1]-a[1]).slice(0,n);}
console.log('green BODY top:',JSON.stringify(top(bodyHist,8)));
console.log('green DEEP(top deep=grass detail) top:',JSON.stringify(top(deepHist,8)));
// 尺寸比：block约374x223。游戏瓦片64x32。374/64=5.84, 223/32=6.97 —— 非整数倍
console.log('block ~ 374x223; /64 =',(374/64).toFixed(2),' /32 =',(223/32).toFixed(2));

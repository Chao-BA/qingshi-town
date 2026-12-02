// 诊断：采样图集里几个格子的浅色像素，看"白边噪点"和"物体米白"的色差分布
const { readPNG } = require('./_pnglib');
const B = 'C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im = readPNG(B + 'assets/raw/icons_a.png');
const W = im.w, H = im.h, N = 4, cw = W/N, ch = H/N;
// 采样格子: 铜钱(row0col3), 包子(row0col2), 碗(row3col3), 止血草(row1col1)
const cells = [[0,3,'copper_coin'],[0,2,'baozi'],[3,3,'bowl'],[1,1,'herb']];
for (const [row,col,name] of cells) {
  const x0=Math.floor(col*cw),x1=Math.floor((col+1)*cw),y0=Math.floor(row*ch),y1=Math.floor((row+1)*ch);
  const hist = {};
  let samples = [];
  for(let y=y0;y<y1;y++)for(let x=x0;x<x1;x++){
    const i=(y*W+x)*4, r=im.data[i],g=im.data[i+1],b=im.data[i+2];
    const mx=Math.max(r,g,b),mn=Math.min(r,g,b);
    if(mn<190) continue; // 只看浅色
    const spread=mx-mn;
    const bucket=Math.floor(spread/5)*5;
    hist[bucket]=(hist[bucket]||0)+1;
    if(spread<=20 && samples.length<8) samples.push([r,g,b,x-x0,y-y0]);
  }
  console.log('===',name,'浅色像素 spread 分布 ===');
  console.log(JSON.stringify(hist));
  console.log('中性浅色样例:',JSON.stringify(samples));
}

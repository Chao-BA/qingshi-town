const {readPNG}=require('./_pnglib');
const paths=[
  'C:/Users/Nitongle/Downloads/a818a9ae-b349-4d23-a012-5bab885bb354-export.png',
  'D:/像素小游戏/DIYsucai/grass4-export.png',
  'D:/像素小游戏/DIYsucai/grass5-export.png',
  'D:/像素小游戏/DIYsucai/grass6-export.png',
  'D:/像素小游戏/DIYsucai/grass7-export.png',
  'D:/像素小游戏/DIYsucai/grass0-export.png',
  'D:/像素小游戏/DIYsucai/grass1-export.png',
];
for(let n=0;n<paths.length;n++){
  const im=readPNG(paths[n]);
  const hist=new Map();let d=0,l=0,base=0,trans=0;
  for(let i=0;i<im.w*im.h;i++){
    const r=im.data[i*4],g=im.data[i*4+1],b=im.data[i*4+2],a=im.data[i*4+3];
    const k=`${r},${g},${b},${a}`;hist.set(k,(hist.get(k)||0)+1);
    if(a<100){trans++;continue;}
    if(r===43||r===39)d++; else if(r===106)l++; else base++;
  }
  const s=[...hist.entries()].sort((a,b)=>b[1]-a[1]);
  console.log(`--- ${n} ${paths[n].split('/').pop()} size=${im.w}x${im.h} 深草=${d} 浅花=${l} 主体=${base} 透明=${trans}`);
  console.log('  colors:',s.slice(0,6).map(e=>e[0]+':'+e[1]).join('  '));
}

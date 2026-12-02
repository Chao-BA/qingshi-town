const {readPNG}=require('./_pnglib');
const im=readPNG('C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/assets/tiles_grass_new.png');
// 统计暗像素（小草）颜色：g<125 且不透明
const hist=new Map(); let dark=0,total=0;
for(let i=0;i<im.w*im.h;i++){
  const a=im.data[i*4+3]; if(a<200)continue; total++;
  const r=im.data[i*4],g=im.data[i*4+1],b=im.data[i*4+2];
  if(g<125){dark++; const key=`${r},${g},${b}`;hist.set(key,(hist.get(key)||0)+1);}
}
console.log('total opaque',total,'dark(g<125)',dark,'ratio',(dark/total*100).toFixed(1)+'%');
const sorted=[...hist.entries()].sort((a,b)=>b[1]-a[1]);
console.log('top dark colors:');
for(let k=0;k<15;k++)console.log(sorted[k][0],':',sorted[k][1]);
// 打印 tile0 (x0..63) 的 ASCII 亮度图，看小草分布
console.log('tile0 luminance map (#=dark .=light, space=transparent):');
for(let y=0;y<32;y++){
  let line='';
  for(let x=0;x<64;x++){
    const i=(y*im.w+x)*4; const a=im.data[i+3];
    if(a<200){line+=' ';continue;}
    const g=im.data[i+1];
    line+= g<115?'#': g<130?'+': g<138?'o': '.';
  }
  console.log(line);
}

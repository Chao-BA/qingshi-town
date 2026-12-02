const {readPNG}=require('./_pnglib');
const base='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render/';
const src=readPNG(base+'_ref_full.png');
// 主体色约 (107,147,84)。小草=明显更暗。逐级阈值统计
for(const th of [135,125,115,105,95,85]){
  let n=0; const hist=new Map();
  for(let y=60;y<210;y++)for(let x=20;x<240;x++){
    const i=(y*src.w+x)*4; const r=src.data[i],g=src.data[i+1],b=src.data[i+2];
    if(g<th && g>r+8 && r<120){n++;const k=`${r},${g},${b}`;hist.set(k,(hist.get(k)||0)+1);}
  }
  const s=[...hist.entries()].sort((a,b)=>b[1]-a[1]);
  console.log(`--- g<${th}: n=${n} ---`, s.slice(0,6).map(e=>e[0]+':'+e[1]).join('  '));
}
// 打印局部亮度图 (x20-120,y80-140) 每2像素采样，找小草字符形状
console.log('\ntuft shape map (region x=30..110,y=85..135, 1px=1char):');
for(let y=85;y<135;y++){
  let line='';
  for(let x=30;x<110;x++){
    const i=(y*src.w+x)*4; const r=src.data[i],g=src.data[i+1],b=src.data[i+2];
    line += g<100?'#': g<118?'+': g<135?'o': g<142?'.':' ';
  }
  console.log(line);
}

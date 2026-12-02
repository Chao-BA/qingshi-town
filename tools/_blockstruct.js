const {readPNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im=readPNG(B+'assets/raw/user_grass_tile_512x256.png');
// 检查每个8x8块内颜色种类
let pure=0,mixed=0;const mixExamples=[];
for(let by=0;by<32;by++)for(let bx=0;bx<64;bx++){
  const set=new Set();
  for(let y=0;y<8;y++)for(let x=0;x<8;x++){const i=((by*8+y)*512+bx*8+x)*4;set.add(im.data[i]+','+im.data[i+1]+','+im.data[i+2]);}
  if(set.size===1)pure++;else{mixed++;if(mixExamples.length<8)mixExamples.push({bx,by,colors:[...set]});}
}
console.log('pure blocks',pure,'mixed blocks',mixed,'total',64*32);
console.log('mixed examples:');mixExamples.forEach(e=>console.log(' block',e.bx,e.by,'colors',e.colors.slice(0,6).join(' | ')));
// 重新用「块众数」降采样到64x32，打印山字草区域ASCII
function modeColor(bx,by){const cnt=new Map();for(let y=0;y<8;y++)for(let x=0;x<8;x++){const i=((by*8+y)*512+bx*8+x)*4;const k=im.data[i]+','+im.data[i+1]+','+im.data[i+2];cnt.set(k,(cnt.get(k)||0)+1);}let best=null,n=0;for(const[k,v]of cnt)if(v>n){best=k;n=v;}return best.split(',').map(Number);}
function cls(r,g){if(r<90&&g<110)return 'D';if(r<130&&g>155)return 'L';return '.';}
console.log('\nMODE sampling 64x32:');
for(let by=0;by<32;by++){let line='';for(let bx=0;bx<64;bx++){const c=modeColor(bx,by);line+=cls(c[0],c[1]);}console.log(String(by).padStart(2,'0')+' '+line);}

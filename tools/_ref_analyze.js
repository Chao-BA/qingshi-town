const {readPNG,writePNG}=require('./_pnglib');
const base='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render/';
const src=readPNG(base+'_ref_full.png');
console.log('ref size',src.w,src.h);
function cropUpscale(x0,y0,w,h,scale,out){
  const dst=Buffer.alloc(w*scale*h*scale*4);
  for(let y=0;y<h*scale;y++)for(let x=0;x<w*scale;x++){
    const sx=x0+Math.floor(x/scale), sy=y0+Math.floor(y/scale);
    const si=(sy*src.w+sx)*4, di=(y*w*scale+x)*4;
    dst[di]=src.data[si];dst[di+1]=src.data[si+1];dst[di+2]=src.data[si+2];dst[di+3]=255;
  }
  writePNG(base+out,w*scale,h*scale,dst);
}
cropUpscale(20,60,220,150,4,'_ref_grass_crop1.png');
cropUpscale(560,380,260,140,4,'_ref_grass_crop2.png');
// 采样左上纯草地区域：主色 与 小草深色
const hist=new Map(); let dark=0,total=0;
for(let y=60;y<210;y++)for(let x=20;x<240;x++){
  const i=(y*src.w+x)*4; const r=src.data[i],g=src.data[i+1],b=src.data[i+2];
  total++;
  // 小草：明显比草地暗且偏绿 g>r
  if(g<150 && g>50 && g>r+10 && r<130){dark++;const k=`${r},${g},${b}`;hist.set(k,(hist.get(k)||0)+1);}
}
console.log('grass region total',total,'dark(tuft)',dark,'ratio',(dark/total*100).toFixed(1)+'%');
const s=[...hist.entries()].sort((a,b)=>b[1]-a[1]);
console.log('top tuft colors:');for(let k=0;k<12;k++)console.log(s[k][0],':',s[k][1]);

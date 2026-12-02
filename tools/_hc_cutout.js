const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im=readPNG(B+'render/_house_candidate.png');
const W=im.w,H=im.h;
// 棋盘格背景：r≈g≈b 且亮(>170)。房子像素：饱和色或偏暗
function isBg(r,g,b){const neutral=Math.abs(r-g)<10&&Math.abs(g-b)<10&&Math.abs(r-b)<10;return neutral&&r>165;}
// 先做bbox：非背景范围
let minx=1e9,maxx=-1,miny=1e9,maxy=-1;
for(let y=0;y<H;y++)for(let x=0;x<W;x++){const i=(y*W+x)*4;if(!isBg(im.data[i],im.data[i+1],im.data[i+2])){if(x<minx)minx=x;if(x>maxx)maxx=x;if(y<miny)miny=y;if(y>maxy)maxy=y;}}
console.log('bbox',minx,miny,maxx,maxy,'w',maxx-minx+1,'h',maxy-miny+1,'ratio',((maxx-minx+1)/(maxy-miny+1)).toFixed(3));
// 抠图：背景透明，房子保留（边缘半透明羽化过渡）
const out=Buffer.alloc(W*H*4);
for(let y=0;y<H;y++)for(let x=0;x<W;x++){
  const i=(y*W+x)*4,d=i;
  const r=im.data[i],g=im.data[i+1],b=im.data[i+2];
  if(isBg(r,g,b)){out[d+3]=0;continue;}
  out[d]=r;out[d+1]=g;out[d+2]=b;out[d+3]=255;
}
writePNG(B+'render/_house_candidate_cut.png',W,H,out);
// 裁到bbox
const cw=maxx-minx+1,ch=maxy-miny+1,cr=Buffer.alloc(cw*ch*4);
for(let y=0;y<ch;y++)for(let x=0;x<cw;x++){const s=((miny+y)*W+minx+x)*4,d=(y*cw+x)*4;cr[d]=out[s];cr[d+1]=out[s+1];cr[d+2]=out[s+2];cr[d+3]=out[s+3];}
writePNG(B+'render/_house_candidate_crop.png',cw,ch,cr);
console.log('wrote cut + crop',cw+'x'+ch);

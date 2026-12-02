// 新房子 -> 干净游戏素材：精修抠图(flood-fill去棋盘格) -> 缩放到游戏尺度 -> 量化到干净色板
const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im=readPNG(B+'render/_house_candidate.png');
const W=im.w,H=im.h;
// 棋盘格/背景色判定：中性(rgb接近)且偏亮。墙面米黄(r-g差>20)不会被误判
function bgLike(r,g,b){const mx=Math.max(r,g,b),mn=Math.min(r,g,b);return (mx-mn)<22 && mn>170;}
// flood fill 从四条边出发，只删连通到边缘的背景
const mark=new Uint8Array(W*H);const st=[];
for(let x=0;x<W;x++){st.push(x);st.push((H-1)*W+x);}
for(let y=0;y<H;y++){st.push(y*W);st.push(y*W+W-1);}
while(st.length){const p=st.pop();if(mark[p])continue;
  const x=p%W,y=(p/W)|0;const i=p*4;
  if(!bgLike(im.data[i],im.data[i+1],im.data[i+2]))continue;
  mark[p]=1;
  if(x>0)st.push(p-1);if(x<W-1)st.push(p+1);if(y>0)st.push(p-W);if(y<H-1)st.push(p+W);
}
// 输出抠图(背景透明)
const cut=Buffer.alloc(W*H*4);
for(let i=0;i<W*H;i++){if(mark[i])continue;const s=i*4,d=i*4;cut[d]=im.data[s];cut[d+1]=im.data[s+1];cut[d+2]=im.data[s+2];cut[d+3]=255;}
// bbox
let minx=1e9,maxx=-1,miny=1e9,maxy=-1;
for(let y=0;y<H;y++)for(let x=0;x<W;x++){if(cut[(y*W+x)*4+3]){if(x<minx)minx=x;if(x>maxx)maxx=x;if(y<miny)miny=y;if(y>maxy)maxy=y;}}
const cw=maxx-minx+1,ch=maxy-miny+1;
console.log('抠图bbox',minx,miny,maxx,maxy,cw+'x'+ch);
// 缩放到游戏尺度：2x2 footprint地面菱形宽=4*32=128px，屋檐略宽 -> 目标宽 210px
const TW=210,TH=Math.round(ch*TW/cw);
const small=Buffer.alloc(TW*TH*4);
for(let y=0;y<TH;y++)for(let x=0;x<TW;x++){
  // 区域平均，按alpha加权
  let r=0,g=0,b=0,aw=0;
  const x0=Math.floor(x*cw/TW),x1=Math.floor((x+1)*cw/TW);
  const y0=Math.floor(y*ch/TH),y1=Math.floor((y+1)*ch/TH);
  for(let sy=y0;sy<y1;sy++)for(let sx=x0;sx<x1;sx++){
    const s=((miny+sy)*W+minx+sx)*4;if(cut[s+3]<128)continue;
    r+=cut[s];g+=cut[s+1];b+=cut[s+2];aw++;
  }
  const d=(y*TW+x)*4;
  if(aw){small[d]=Math.round(r/aw);small[d+1]=Math.round(g/aw);small[d+2]=Math.round(b/aw);small[d+3]=255;}
}
// alpha二值化已在缩放时完成(有覆盖即不透明)
writePNG(B+'render/house_candidate_clean.png',TW,TH,small);
console.log('wrote house_candidate_clean.png',TW+'x'+TH);
// 检查残留背景色(纯白/纯灰点)
let white=0,gray=0;
for(let i=0;i<TW*TH;i++){const r=small[i*4],g=small[i*4+1],b=small[i*4+2];
  if(r>250&&g>250&&b>250)white++;if(Math.abs(r-g)<5&&Math.abs(g-b)<5&&r>200)gray++;}
console.log('残留纯白点',white,'浅灰点',gray);

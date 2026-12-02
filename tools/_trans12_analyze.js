const {readPNG,writePNG}=require('./_pnglib');
const im=readPNG('render/_trans12_src.png');
const W=im.w,H=im.h;
// 前景判定：绿色(g>r且g>b且g>70) 或 沙黄(r>g>b且r>140) ；背景棋盘=灰白(r≈g≈b)
function fg(r,g,b){const grass=(g>r+8&&g>b+8&&g>70);const sand=(r>g+5&&g>b+5&&r>150);return grass||sand;}
function kind(r,g,b){if(g>r+8&&g>b+8&&g>70)return 'G';if(r>g+5&&g>b+5&&r>150)return 'S';return null;}
// 颜色直方图（前景）
const hist=new Map();let gN=0,sN=0;
for(let i=0;i<W*H;i++){const r=im.data[i*4],g=im.data[i*4+1],b=im.data[i*4+2];const k=kind(r,g,b);if(!k)continue;const kk=`${r},${g},${b}`;hist.set(kk,(hist.get(kk)||0)+1);if(k==='G')gN++;else sN++;}
const s=[...hist.entries()].sort((a,b)=>b[1]-a[1]);
console.log('fg pixels grass',gN,'sand',sN);
console.log('top colors:');for(let k=0;k<10;k++)console.log(' ',s[k][0],':',s[k][1]);
// 连通域找12块（用格点采样加速：按前景像素做 flood fill，4邻接）
const seen=new Uint8Array(W*H);const comps=[];
for(let y=0;y<H;y++)for(let x=0;x<W;x++){
  const i=y*W+x;if(seen[i])continue;const r=im.data[i*4],g=im.data[i*4+1],b=im.data[i*4+2];
  if(!fg(r,g,b)){seen[i]=1;continue;}
  // flood
  const st=[i];seen[i]=1;let minx=x,maxx=x,miny=y,maxy=y,n=0,gcount=0,scount=0;
  while(st.length){const p=st.pop();const cx=p%W,cy=(p/W)|0;n++;
    const R=im.data[p*4],G=im.data[p*4+1],B=im.data[p*4+2];const kk=kind(R,G,B);if(kk==='G')gcount++;else if(kk==='S')scount++;
    if(cx<minx)minx=cx;if(cx>maxx)maxx=cx;if(cy<miny)miny=cy;if(cy>maxy)maxy=cy;
    const nb=[cx>0?p-1:-1,cx<W-1?p+1:-1,cy>0?p-W:-1,cy<H-1?p+W:-1];
    for(const q of nb){if(q<0||seen[q])continue;const rr=im.data[q*4],gg=im.data[q*4+1],bb=im.data[q*4+2];if(fg(rr,gg,bb)){seen[q]=1;st.push(q);}}
  }
  if(n>500)comps.push({minx,maxx,miny,maxy,n,gcount,scount});
}
comps.sort((a,b)=>a.miny-b.miny||a.minx-b.minx);
console.log('\ncomponents',comps.length);
comps.forEach((c,i)=>console.log(`#${i} bbox x${c.minx}-${c.maxx} y${c.miny}-${c.maxy} w${c.maxx-c.minx+1} h${c.maxy-c.miny+1} n=${c.n} grass${(c.gcount/c.n*100).toFixed(0)}% sand${(c.scount/c.n*100).toFixed(0)}%`));

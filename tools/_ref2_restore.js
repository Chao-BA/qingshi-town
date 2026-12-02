const {readPNG}=require('./_pnglib');
const src=readPNG('C:/Users/Nitongle/.workbuddy/clipboard-images/clipboard-2026-11-21T12-29-49-266Z-b3b625e8.png');
const GW=64,GH=32;
const BX=src.w/GW, BY=src.h/GH;
// 每格取像素分类众数：D=深草(g<105), L=浅草(g>158), .=主体, 空=菱形外
function classify(g,r){ if(g<40)return null; if(g<105)return 'D'; if(g>158)return 'L'; return '.'; }
const grid=[];
for(let gy=0;gy<GH;gy++){let row=[];
  for(let gx=0;gx<GW;gx++){
    const x0=Math.floor(gx*BX),x1=Math.floor((gx+1)*BX),y0=Math.floor(gy*BY),y1=Math.floor((gy+1)*BY);
    const cnt={D:0,L:0,'.':0,n:0};
    for(let y=y0;y<y1;y++)for(let x=x0;x<x1;x++){if(x>=src.w||y>=src.h)continue;const i=(y*src.w+x)*4;const c=classify(src.data[i+1],src.data[i]);if(c)cnt[c]++;else cnt.n++;}
    // 取主色（深/浅优先于主体，只要有>=2像素就算草）
    let best='.';
    if(cnt.D>=2||cnt.L>=2){ best=cnt.D>=cnt.L?'D':'L'; }
    row.push(best);
  }grid.push(row);}
console.log('RESTORED 64x32 (D=深草 L=浅草 .=主体):');
for(let y=0;y<GH;y++)console.log(String(y).padStart(2,'0')+' '+grid[y].join(''));
// 打印每簇深草的局部 6宽x5高 邻域（找到D像素后扩展）
console.log('\nDARK clusters (local 7x5, #:D):');
const seen=new Set();
for(let y=0;y<GH;y++)for(let x=0;x<GW;x++){
  if(grid[y][x]!=='D')continue;
  const key=x+','+y; if(seen.has(key))continue;
  // 收集连通D簇
  const comp=[];const st=[[x,y]];seen.add(key);
  while(st.length){const [cx,cy]=st.pop();comp.push([cx,cy]);
    for(const [dx,dy] of [[1,0],[-1,0],[0,1],[0,-1]]){const nx=cx+dx,ny=cy+dy,k=nx+','+ny;if(nx>=0&&nx<GW&&ny>=0&&ny<GH&&grid[ny][nx]==='D'&&!seen.has(k)){seen.add(k);st.push([nx,ny]);}}}
  if(comp.length<2)continue;
  const xs=comp.map(p=>p[0]),ys=comp.map(p=>p[1]);
  const mnx=Math.min(...xs)-1,mxx=Math.max(...xs)+1,mny=Math.min(...ys)-1,mxy=Math.max(...ys)+1;
  console.log(`cluster size=${comp.length} bbox x${mnx}-${mxx} y${mny}-${mxy}`);
  for(let yy=mny;yy<=mxy;yy++){let line='  ';for(let xx=mnx;xx<=mxx;xx++)line+=(grid[yy]&&grid[yy][xx]==='D')?'#':'.';console.log(line);}
}

const {readPNG,writePNG}=require('./_pnglib');
const p='C:/Users/Nitongle/AppData/Local/Temp/MicrosoftEdgeDownloads/a8002b04-e7d0-4df9-945f-ba30ef3e6782/c0a84de0-1b3c-4128-8605-494afb08b99f-export.png';
const src=readPNG(p);
console.log('size',src.w,src.h);
// 每8px块中心采样 -> 64x32
const GW=64,GH=32,CX=src.w/GW,CY=src.h/GH;
function cls(r,g,b,a){if(a<128||g<50)return ' ';if(g<110&&r<90)return 'D';if(g>155)return 'L';return '.';}
const grid=[];
for(let gy=0;gy<GH;gy++){let row='';for(let gx=0;gx<GW;gx++){
  const x=Math.floor((gx+0.5)*CX),y=Math.floor((gy+0.5)*CY),i=(y*src.w+x)*4;
  row+=cls(src.data[i],src.data[i+1],src.data[i+2],src.data[i+3]);
}grid.push(row);}
console.log('\nUSER TILE restored 64x32 (D=深草 L=浅花 .=主体 空=外):');
for(let y=0;y<GH;y++)console.log(String(y).padStart(2,'0')+' '+grid[y]);
// 提取深草/浅草簇连通域，打印局部
function clusters(ch){const seen=new Set();const out=[];
  for(let y=0;y<GH;y++)for(let x=0;x<GW;x++){if(grid[y][x]!==ch)continue;const k=x+','+y;if(seen.has(k))continue;
    const comp=[],st=[[x,y]];seen.add(k);
    while(st.length){const [cx,cy]=st.pop();comp.push([cx,cy]);for(const[dx,dy]of[[1,0],[-1,0],[0,1],[0,-1],[1,1],[-1,-1],[1,-1],[-1,1]]){const nx=cx+dx,ny=cy+dy,kk=nx+','+ny;if(nx>=0&&nx<GW&&ny>=0&&ny<GH&&grid[ny][nx]===ch&&!seen.has(kk)){seen.add(kk);st.push([nx,ny]);}}}
    out.push(comp);}
  return out;}
for(const [ch,name] of [['D','DARK'],['L','LIGHT']]){
  const cs=clusters(ch).filter(c=>c.length>=2);
  console.log(`\n${name} clusters: ${cs.length}`);
  cs.forEach((c,i)=>{const xs=c.map(p=>p[0]),ys=c.map(p=>p[1]);const mnx=Math.max(0,Math.min(...xs)-1),mxx=Math.min(GW-1,Math.max(...xs)+1),mny=Math.max(0,Math.min(...ys)-1),mxy=Math.min(GH-1,Math.max(...ys)+1);
    console.log(` #${i} size=${c.length} @(${Math.round(xs.reduce((a,b)=>a+b)/xs.length)},${Math.round(ys.reduce((a,b)=>a+b)/ys.length)})`);
    for(let yy=mny;yy<=mxy;yy++){let l='   ';for(let xx=mnx;xx<=mxx;xx++)l+=grid[yy][xx]===ch?'#':'.';console.log(l);}});
}
// 同时导出8x缩小的64x32 RGBA（精确还原，供后续导入）
const out=Buffer.alloc(GW*GH*4);
const cols={' ':null,'.':[86,142,61],'D':[43,80,33],'L':[106,164,79]};
for(let gy=0;gy<GH;gy++)for(let gx=0;gx<GW;gx++){const c=cols[grid[gy][gx]];const i=(gy*GW+gx)*4;if(c){out[i]=c[0];out[i+1]=c[1];out[i+2]=c[2];out[i+3]=255;}}
writePNG('C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render/_usertile_64.png',GW,GH,out);
console.log('\nwrote _usertile_64.png');

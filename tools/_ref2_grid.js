const {readPNG}=require('./_pnglib');
const src=readPNG('C:/Users/Nitongle/.workbuddy/clipboard-images/clipboard-2026-11-21T12-29-49-266Z-b3b625e8.png');
// 采样函数：块内取平均
function avg(cx,cy,bw,bh){let r=0,g=0,b=0,n=0;for(let y=cy;y<cy+bh;y++)for(let x=cx;x<cx+bw;x++){if(x>=src.w||y>=src.h)continue;const i=(y*src.w+x)*4;r+=src.data[i];g+=src.data[i+1];b+=src.data[i+2];n++;}return [r/n,g/n,b/n];}
// 先找菱形在图中的bbox：非黑像素范围
let minx=1e9,maxx=-1,miny=1e9,maxy=-1;
for(let y=0;y<src.h;y++)for(let x=0;x<src.w;x++){const i=(y*src.w+x)*4;if(src.data[i+1]>50){if(x<minx)minx=x;if(x>maxx)maxx=x;if(y<miny)miny=y;if(y>maxy)maxy=y;}}
console.log('green bbox',minx,miny,maxx,maxy,'w',maxx-minx+1,'h',maxy-miny+1);
// 把bbox映射到 64x32 网格采样
const GW=64,GH=32;
const grid=[];
for(let gy=0;gy<GH;gy++){let row=[];for(let gx=0;gx<GW;gx++){
  const cx=Math.floor(minx+(gx+0.5)*(maxx-minx+1)/GW)-3;
  const cy=Math.floor(miny+(gy+0.5)*(maxy-miny+1)/GH)-3;
  row.push(avg(cx,cy,6,6));
}grid.push(row);}
// 颜色分类：先看整体分布
let all=[];for(const row of grid)for(const c of row)if(c[1]>50)all.push(c);
// 按g排序分档
const gs=all.map(c=>Math.round(c[1])).sort((a,b)=>a-b);
console.log('g percentiles', [0,5,15,30,50,70,90,98,100].map(p=>gs[Math.floor((gs.length-1)*p/100)]).join(','));
// 打印字符图：#深草 +中深 o中 .主体 空浅草/透明(用空格)
console.log('\nGRID 64x32 (G=深草暗, +=中暗, o=中, .=主体亮, ~=高光浅草,  =菱形外):');
for(let gy=0;gy<GH;gy++){
  let line='';
  for(let gx=0;gx<GW;gx++){
    const c=grid[gy][gx],g=c[1],r=c[0];
    if(g<40){line+=' ';continue;}
    if(g<95){line+='G';continue;}
    if(g<115){line+='+';continue;}
    if(g<135){line+='o';continue;}
    if(g<152){line+='.';continue;}
    line+='~';
  }
  console.log(line);
}

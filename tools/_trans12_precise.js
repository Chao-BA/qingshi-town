const {readPNG}=require('./_pnglib');
const im=readPNG('render/_trans12_src.png');
const W=im.w,H=im.h;
// 判定瓦片像素：非棋盘格背景。棋盘格是灰白(r≈g≈b且亮)，瓦片是绿/沙/深描边
function isTile(r,g,b){const sat=Math.max(r,g,b)-Math.min(r,g,b);return sat>18 || (r<150&&g<150&&b<130);}
// 逐行扫描第1块(右上col3,row0 bbox约 x1158-1531 y79-301)找彩色像素左右边界
function rowExtent(x0,x1,y){let mn=1e9,mx=-1;for(let x=x0;x<x1;x++){const i=(y*W+x)*4;if(isTile(im.data[i],im.data[i+1],im.data[i+2])){if(x<mn)mn=x;if(x>mx)mx=x;}}return [mn,mx];}
// 取第0块(左上纯沙) x0-380 y80-305
console.log('=== tile0 rows (纯沙) ===');
for(let y=85;y<=300;y+=20){const e=rowExtent(0,385,y);console.log('y',y,'x',e[0],'-',e[1],'w',e[1]-e[0]+1);}
// 找菱形四顶点：上下扫描彩色像素存在的行范围
function colHas(x,y0,y1){for(let y=y0;y<y1;y++){const i=(y*W+x)*4;if(isTile(im.data[i],im.data[i+1],im.data[i+2]))return y;}return -1;}
// 顶点y：中列 x≈190
let topY=-1,botY=-1;for(let y=70;y<320;y++){const i=(y*W+190)*4;if(isTile(im.data[i],im.data[i+1],im.data[i+2])){if(topY<0)topY=y;botY=y;}}
console.log('tile0 中列 x=190: topY',topY,'botY',botY,'h',botY-topY+1);
// 左右顶点：中行 y≈195
let lx=-1,rx=-1;for(let x=0;x<385;x++){const i=(195*W+x)*4;if(isTile(im.data[i],im.data[i+1],im.data[i+2])){if(lx<0)lx=x;rx=x;}}
console.log('tile0 中行 y=195: lx',lx,'rx',rx,'w',rx-lx+1,'ratio w/h',((rx-lx+1)/(botY-topY+1)).toFixed(3));

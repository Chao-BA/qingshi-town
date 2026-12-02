const {readPNG}=require('./_pnglib');
const p='C:/Users/Nitongle/AppData/Local/Temp/MicrosoftEdgeDownloads/eeadc03e-4caf-4c31-a76b-7d107268443b/a818a9ae-b349-4d23-a012-5bab885bb354-export.png';
const im=readPNG(p);
console.log('size',im.w+'x'+im.h);
// 颜色直方图
const hist=new Map();
for(let i=0;i<im.w*im.h;i++){const a=im.data[i*4+3],r=im.data[i*4],g=im.data[i*4+1],b=im.data[i*4+2];const k=`${r},${g},${b},${a}`;hist.set(k,(hist.get(k)||0)+1);}
const s=[...hist.entries()].sort((a,b)=>b[1]-a[1]);
console.log('top colors (r,g,b,a):count');for(let k=0;k<15;k++)console.log(' ',s[k][0],':',s[k][1]);
// bbox 非透明
let minx=1e9,maxx=-1,miny=1e9,maxy=-1;
for(let y=0;y<im.h;y++)for(let x=0;x<im.w;x++){if(im.data[(y*im.w+x)*4+3]>100){if(x<minx)minx=x;if(x>maxx)maxx=x;if(y<miny)miny=y;if(y>maxy)maxy=y;}}
console.log('opaque bbox',minx,miny,maxx,maxy,'w',maxx-minx+1,'h',maxy-miny+1);
console.log('scale ratio', (im.w/64).toFixed(2),(im.h/32).toFixed(2));

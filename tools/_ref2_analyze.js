const {readPNG}=require('./_pnglib');
const src=readPNG('C:/Users/Nitongle/.workbuddy/clipboard-images/clipboard-2026-11-21T12-29-49-266Z-b3b625e8.png');
console.log('size',src.w,src.h);
// 找马赛克块尺寸：扫描一行/列颜色跳变间距
function runsLine(y,x0,x1){let runs=[],last=null,start=x0;for(let x=x0;x<x1;x++){const i=(y*src.w+x)*4;const k=`${src.data[i]},${src.data[i+1]},${src.data[i+2]}`;if(k!==last){if(last!==null)runs.push(x-start);last=k;start=x;}}return runs;}
let r=runsLine(200,0,src.w); console.log('row200 run lengths first40:',r.slice(0,40).join(','));
// 用众数估计块宽
function mode(a){const m={};a.forEach(v=>m[v]=(m[v]||0)+1);return Object.entries(m).sort((x,y)=>y[1]-x[1]).slice(0,6);}
console.log('row200 run mode:',JSON.stringify(mode(r)));
// 期望每像素约 13~14px（884/64）。用块宽B对菱形内区域降采样成字符图
const B=Math.round(src.w/64);
console.log('assumed block B=',B,' -> grid',Math.floor(src.w/B),'x',Math.floor(src.h/B));

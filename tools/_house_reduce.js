// 房子减色降饱和样品：只改RGB，尺寸/alpha/锚点全不动
// 流程：HSL降饱和(k) -> k-means量化到24色 -> 输出样品 + 前后对比
const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const SAT=0.58;       // 降饱和系数
const K=24;            // 量化色数
const srcs=['house6_base.png','house6_roof.png','tb_house_6x4.png'];

function rgb2hsl(r,g,b){r/=255;g/=255;b/=255;const mx=Math.max(r,g,b),mn=Math.min(r,g,b),d=mx-mn;let h=0,s=0,l=(mx+mn)/2;
 if(d){s=d/(1-Math.abs(2*l-1)||1);if(mx===r)h=((g-b)/d+6)%6;else if(mx===g)h=(b-r)/d+2;else h=(r-g)/d+4;h*=60;}
 return [h,s,l];}
function hsl2rgb(h,s,l){const c=(1-Math.abs(2*l-1))*s,x=c*(1-Math.abs((h/60)%2-1)),m=l-c/2;let r,g,b;
 if(h<60){r=c;g=x;b=0;}else if(h<120){r=x;g=c;b=0;}else if(h<180){r=0;g=c;b=x;}else if(h<240){r=0;g=x;b=c;}else if(h<300){r=x;g=0;b=c;}else{r=c;g=0;b=x;}
 return [Math.round((r+m)*255),Math.round((g+m)*255),Math.round((b+m)*255)];}
function desat(c){const[h,s,l]=rgb2hsl(c[0],c[1],c[2]);return hsl2rgb(h,s*SAT,l);}
function d2(a,b){const dr=a[0]-b[0],dg=a[1]-b[1],db=a[2]-b[2];return dr*dr+dg*dg+db*db;}

function process(im){
  const W=im.w,H=im.h;
  const colors=[]; // [r,g,b] 降饱和后
  const owner=new Int32Array(W*H).fill(-1);
  const uniq=new Map();
  for(let i=0;i<W*H;i++){
    if(im.data[i*4+3]<100){owner[i]=-2;continue;}
    const c=desat([im.data[i*4],im.data[i*4+1],im.data[i*4+2]]);
    const k=c[0]+','+c[1]+','+c[2];
    let id=uniq.get(k);if(id===undefined){id=colors.length;uniq.set(k,id);colors.push(c);}
    owner[i]=id;
  }
  // k-means：初始中心按频率取前K个分散色
  const freq=new Map();for(let i=0;i<W*H;i++){if(owner[i]>=0)freq.set(owner[i],(freq.get(owner[i])||0)+1);}
  const order=[...freq.entries()].sort((a,b)=>b[1]-a[1]).map(e=>e[0]);
  const centers=[];
  for(const id of order){if(centers.length>=K)break;
    if(centers.every(c=>d2(colors[id],c)>900))centers.push(colors[id].slice());}
  for(let i=0;centers.length<K&&i<order.length;i++){if(!centers.includes(colors[order[i]]))centers.push(colors[order[i]].slice());}
  // 迭代
  for(let it=0;it<10;it++){
    const sum=Array.from({length:centers.length},()=>[0,0,0,0]);
    for(let i=0;i<W*H;i++){const o=owner[i];if(o<0)continue;
      let bi=0,bd=1e9;const c=colors[o];
      for(let j=0;j<centers.length;j++){const dd=d2(c,centers[j]);if(dd<bd){bd=dd;bi=j;}}
      sum[bi][0]+=c[0];sum[bi][1]+=c[1];sum[bi][2]+=c[2];sum[bi][3]++;
    }
    let moved=false;
    sum.forEach((s,j)=>{if(s[3]){const nc=[Math.round(s[0]/s[3]),Math.round(s[1]/s[3]),Math.round(s[2]/s[3])];if(d2(nc,centers[j])>0){centers[j]=nc;moved=true;}}});
    if(!moved)break;
  }
  // 输出：每像素取最近中心
  const out=Buffer.alloc(W*H*4);
  for(let i=0;i<W*H;i++){
    if(owner[i]<0){out[i*4]=im.data[i*4];out[i*4+1]=im.data[i*4+1];out[i*4+2]=im.data[i*4+2];out[i*4+3]=im.data[i*4+3];continue;}
    const c=colors[owner[i]];let bi=0,bd=1e9;
    for(let j=0;j<centers.length;j++){const dd=d2(c,centers[j]);if(dd<bd){bd=dd;bi=j;}}
    out[i*4]=centers[bi][0];out[i*4+1]=centers[bi][1];out[i*4+2]=centers[bi][2];out[i*4+3]=im.data[i*4+3];
  }
  const used=new Set();for(let i=0;i<W*H;i++)if(out[i*4+3]>=100)used.add(out[i*4]+','+out[i*4+1]+','+out[i*4+2]);
  return {out,colors:used.size,palette:centers};
}

// 逐张处理 + 出对比图
const results=[];
srcs.forEach(n=>{
  const im=readPNG(B+'assets/'+n);
  const r=process(im);
  writePNG(B+'render/house_reduced_'+n,im.w,im.h,r.out); // 同画布尺寸
  console.log(n,im.w+'x'+im.h,'颜色数 ->',r.colors);
  results.push({n,im,out:r.out});
});
// 前后对比：每张缩到宽520并排，上下3行
const DISPW=480,GAP=20;
function scale(im,px,dw){const dh=Math.round(im.h*dw/im.w);const dst=Buffer.alloc(dw*dh*4);
  for(let y=0;y<dh;y++)for(let x=0;x<dw;x++){const sx=Math.floor(x*im.w/dw),sy=Math.floor(y*im.h/dh);const s=(sy*im.w+sx)*4,d=(y*dw+x)*4;
    dst[d]=px[s];dst[d+1]=px[s+1];dst[d+2]=px[s+2];dst[d+3]=px[s+3];}
  return {w:dw,h:dh,data:dst};}
const heads=[];
results.forEach(r=>heads.push({h:Math.round(r.im.h*DISPW/r.im.w)}));
const rowh=Math.max(...heads.map(x=>x.h));
const W=DISPW*2+GAP*3,H=(rowh+GAP)*3+GAP;
const cv=Buffer.alloc(W*H*4);for(let i=0;i<W*H;i++){cv[i*4]=38;cv[i*4+1]=40;cv[i*4+2]=38;cv[i*4+3]=255;}
results.forEach((r,idx)=>{
  const oy=GAP+idx*(rowh+GAP);
  const a=scale(r.im,r.im.data,DISPW),b=scale(r.im,r.out,DISPW);
  [[a,GAP],[b,DISPW+GAP*2]].forEach(([img,ox])=>{
    for(let y=0;y<img.h;y++)for(let x=0;x<img.w;x++){const s=(y*img.w+x)*4,d=((oy+y)*W+ox+x)*4;
      if(img.data[s+3]<100)continue;cv[d]=img.data[s];cv[d+1]=img.data[s+1];cv[d+2]=img.data[s+2];}
  });
});
writePNG(B+'render/house_reduce_compare.png',W,H,cv);
console.log('wrote house_reduced_*.png + house_reduce_compare.png');

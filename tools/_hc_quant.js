// 把 clean 房子量化到干净色板(像手绘草地的有限色)，出对比
const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im=readPNG(B+'render/house_candidate_clean.png');
const W=im.w,H=im.h;
function d2(a,b){const dr=a[0]-b[0],dg=a[1]-b[1],db=a[2]-b[2];return dr*dr+dg*dg+db*db;}
function quant(K){
  const colors=[],owner=new Int32Array(W*H).fill(-1),uniq=new Map();
  for(let i=0;i<W*H;i++){if(im.data[i*4+3]<128)continue;
    const c=[im.data[i*4],im.data[i*4+1],im.data[i*4+2]];
    const k=c.join(',');let id=uniq.get(k);if(id===undefined){id=colors.length;uniq.set(k,id);colors.push(c);}owner[i]=id;}
  const freq=new Map();for(let i=0;i<W*H;i++)if(owner[i]>=0)freq.set(owner[i],(freq.get(owner[i])||0)+1);
  const order=[...freq.entries()].sort((a,b)=>b[1]-a[1]).map(e=>e[0]);
  const centers=[];
  for(const id of order){if(centers.length>=K)break;if(centers.every(c=>d2(colors[id],c)>500))centers.push(colors[id].slice());}
  for(let i=0;centers.length<K&&i<order.length;i++)if(!centers.includes(colors[order[i]]))centers.push(colors[order[i]].slice());
  for(let it=0;it<12;it++){
    const sum=Array.from({length:centers.length},()=>[0,0,0,0]);
    for(let i=0;i<W*H;i++){const o=owner[i];if(o<0)continue;const c=colors[o];let bi=0,bd=1e9;
      for(let j=0;j<centers.length;j++){const dd=d2(c,centers[j]);if(dd<bd){bd=dd;bi=j;}}
      sum[bi][0]+=c[0];sum[bi][1]+=c[1];sum[bi][2]+=c[2];sum[bi][3]++;}
    let moved=false;sum.forEach((s,j)=>{if(s[3]){const nc=[Math.round(s[0]/s[3]),Math.round(s[1]/s[3]),Math.round(s[2]/s[3])];if(d2(nc,centers[j])>0){centers[j]=nc;moved=true;}}});
    if(!moved)break;
  }
  const out=Buffer.alloc(W*H*4);const used=new Set();
  for(let i=0;i<W*H;i++){if(owner[i]<0){out[i*4+3]=im.data[i*4+3];continue;}
    const c=colors[owner[i]];let bi=0,bd=1e9;
    for(let j=0;j<centers.length;j++){const dd=d2(c,centers[j]);if(dd<bd){bd=dd;bi=j;}}
    const cc=centers[bi];out[i*4]=cc[0];out[i*4+1]=cc[1];out[i*4+2]=cc[2];out[i*4+3]=255;used.add(cc.join(','));}
  return {out,colors:used.size,palette:centers};
}
const r=quant(20);
writePNG(B+'render/house_candidate_final.png',W,H,r.out);
console.log('量化后颜色数',r.colors,'色板:',r.palette.map(c=>c.join(',')).join(' | '));
// 前后对比放大4倍：左clean(缩放原始) 右final(量化)
const S=4,GAP=16,cw=W*S,ch=H*S,tw=cw*2+GAP*3,th=ch+GAP*2;
const cv=Buffer.alloc(tw*th*4);for(let i=0;i<tw*th;i++){cv[i*4]=38;cv[i*4+1]=40;cv[i*4+2]=38;cv[i*4+3]=255;}
[im,r.out].forEach((px,idx)=>{const ox=GAP+idx*(cw+GAP);
  for(let y=0;y<ch;y++)for(let x=0;x<cw;x++){const s=((y/S|0)*W+(x/S|0))*4;if(px[s+3]<128)continue;const d=((GAP+y)*tw+ox+x)*4;cv[d]=px[s];cv[d+1]=px[s+1];cv[d+2]=px[s+2];}});
writePNG(B+'render/house_candidate_quant_compare.png',tw,th,cv);
console.log('wrote house_candidate_final.png + quant_compare');

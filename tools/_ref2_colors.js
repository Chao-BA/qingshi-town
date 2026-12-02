const {readPNG}=require('./_pnglib');
const src=readPNG('C:/Users/Nitongle/.workbuddy/clipboard-images/clipboard-2026-11-21T12-29-49-266Z-b3b625e8.png');
// 从字符图已知草簇中心(gx,gy)，映射到原图采样小块均值
function samp(gx,gy){const x=Math.floor((gx+0.5)*src.w/64),y=Math.floor((gy+0.5)*src.h/32);let r=0,g=0,b=0,n=0;for(let yy=y-3;yy<=y+3;yy++)for(let xx=x-3;xx<=x+3;xx++){if(xx<0||xx>=src.w||yy<0||yy>=src.h)continue;const i=(yy*src.w+xx)*4;r+=src.data[i];g+=src.data[i+1];b+=src.data[i+2];n++;}return [Math.round(r/n),Math.round(g/n),Math.round(b/n)];}
const darkPts=[[20,9],[33,4],[33,9],[9,17],[14,24],[29,29],[36,31],[53,14],[50,22],[30,30],[22,24]];
const lightPts=[[30,0],[20,3],[12,8],[46,9],[45,16],[14,12],[25,26],[38,28],[55,24]];
const bodyPts=[[10,5],[40,5],[30,15],[20,20],[45,20]];
console.log('DARK tuft samples:');darkPts.forEach(p=>console.log(p.join(','),samp(...p).join(',')));
console.log('LIGHT tuft samples:');lightPts.forEach(p=>console.log(p.join(','),samp(...p).join(',')));
console.log('BODY samples:');bodyPts.forEach(p=>console.log(p.join(','),samp(...p).join(',')));
// 全图按g值聚类：统计 g<100(深草) / g>155(浅草) 的均值色
let d=[0,0,0,0],l=[0,0,0,0],b=[0,0,0,0];
for(let i=0;i<src.w*src.h;i++){const R=src.data[i*4],G=src.data[i*4+1],B=src.data[i*4+2];if(G<40)continue;
  if(G<100){d[0]+=R;d[1]+=G;d[2]+=B;d[3]++;}
  else if(G>156){l[0]+=R;l[1]+=G;l[2]+=B;l[3]++;}
  else {b[0]+=R;b[1]+=G;b[2]+=B;b[3]++;}
}
console.log('cluster DARK g<100 avg:',d.slice(0,3).map(v=>Math.round(v/d[3])).join(','),'n=',d[3]);
console.log('cluster LIGHT g>156 avg:',l.slice(0,3).map(v=>Math.round(v/l[3])).join(','),'n=',l[3]);
console.log('cluster BODY avg:',b.slice(0,3).map(v=>Math.round(v/b[3])).join(','),'n=',b[3]);

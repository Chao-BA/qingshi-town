const {readPNG}=require('./_pnglib');
const im=readPNG('C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/assets/tiles_grass_new.png');
console.log('size',im.w,im.h);
// 直方图（只统计不透明像素）
const hist=new Map();
for(let i=0;i<im.w*im.h;i++){
  const a=im.data[i*4+3]; if(a<200)continue;
  const r=im.data[i*4],g=im.data[i*4+1],b=im.data[i*4+2];
  const key=`${r},${g},${b}`;
  hist.set(key,(hist.get(key)||0)+1);
}
const sorted=[...hist.entries()].sort((a,b)=>b[1]-a[1]);
console.log('top colors (r,g,b):count');
for(let k=0;k<20;k++)console.log(sorted[k][0],':',sorted[k][1]);
// 取第一块菱形中心附近主体色 (tile0: x 0..64, center 32,16)
function px(x,y){const i=(y*im.w+x)*4;return [im.data[i],im.data[i+1],im.data[i+2],im.data[i+3]];}
console.log('center samples tile0:');
for(const [x,y] of [[32,16],[30,14],[34,18],[28,16],[36,16],[32,10],[32,22],[20,16],[44,16]])console.log(x,y,px(x,y));

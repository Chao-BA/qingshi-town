const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
// 用户7张(已留档)
const userPaths=['user64','grass4','grass5','grass6','grass7','grass0','grass1'].map(n=>B+'assets/raw/'+n+'_64.png');
// terrain16 图集：全草块=idx15 (x=15*64..16*64)，全沙块=idx0
const t16=readPNG(B+'render/terrain16_atlas.png');
function cell(im,ox,oy){const px=Buffer.alloc(64*32*4);for(let y=0;y<32;y++)for(let x=0;x<64;x++){const s=((oy+y)*im.w+ox+x)*4,d=(y*64+x)*4;px[d]=im.data[s];px[d+1]=im.data[s+1];px[d+2]=im.data[s+2];px[d+3]=im.data[s+3];}return px;}
function hist(px){const h=new Map();for(let i=0;i<64*32;i++){if(px[i*4+3]<100)continue;const k=px[i*4]+','+px[i*4+1]+','+px[i*4+2];h.set(k,(h.get(k)||0)+1);}return [...h.entries()].sort((a,b)=>b[1]-a[1]);}
console.log('=== 用户7张瓦片颜色 ===');
const allH=new Map();
userPaths.forEach((p,n)=>{const h=hist(readPNG(p).data);console.log(' '+n,p.split('/').pop(),h.slice(0,5).map(e=>e[0]+':'+e[1]).join('  '));h.forEach((v,k)=>allH.set(k,(allH.get(k)||0)+v));});
console.log('\n用户7张合计 top12:',[...allH.entries()].sort((a,b)=>b[1]-a[1]).slice(0,12).map(e=>e[0]+':'+e[1]).join('  '));
const tGrass=hist(cell(t16,15*64,0));
console.log('\n=== terrain16 全草块(idx15) ===');
console.log(' top12:',tGrass.slice(0,12).map(e=>e[0]+':'+e[1]).join('  '));
// 对比主体色
const uBody=[...allH.entries()].sort((a,b)=>b[1]-a[1])[0];
const tBody=tGrass[0];
console.log('\n主体色 用户=',uBody[0],' terrain16=',tBody[0],' 一致?',uBody[0]===tBody[0]);
// 出并排对比：用户grass0纯色块 | 用户user64多草 | terrain16全草块 —— 放大8倍
const items=[['用户纯色草',cell(readPNG(userPaths[5]),0,0)],['用户多草',cell(readPNG(userPaths[0]),0,0)],['terrain16全草',cell(t16,15*64,0)]];
const S=8,GAP=16,W=3*64*S+2*GAP,H=32*S,cv=Buffer.alloc(W*H*4);
for(let i=0;i<W*H;i++){cv[i*4]=26;cv[i*4+1]=28;cv[i*4+2]=26;cv[i*4+3]=255;}
items.forEach((it,idx)=>{const px=it[1],ox=idx*(64*S+GAP);for(let y=0;y<32*S;y++)for(let x=0;x<64*S;x++){const s=((y/S|0)*64+(x/S|0))*4,d=(y*W+ox+x)*4;if(px[s+3]<100)continue;cv[d]=px[s];cv[d+1]=px[s+1];cv[d+2]=px[s+2];}});
writePNG(B+'render/_cmp_grass_color.png',W,H,cv);
console.log('wrote render/_cmp_grass_color.png');

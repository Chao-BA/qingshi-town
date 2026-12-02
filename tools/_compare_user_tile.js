const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const USER='C:/Users/Nitongle/AppData/Local/Temp/MicrosoftEdgeDownloads/a8002b04-e7d0-4df9-945f-ba30ef3e6782/c0a84de0-1b3c-4128-8605-494afb08b99f-export.png';
const userBig=readPNG(USER);          // 512x256
const user64=readPNG(B+'render/_usertile_64.png');   // 64x32 还原
const grassNew=readPNG(B+'assets/tiles_grass_new.png'); // 448x32
const atlas=readPNG(B+'assets/tiles_ground.png');    // 512x128
// 取某图 64x32 区域
function cell(im,ox,oy){const px=Buffer.alloc(64*32*4);for(let y=0;y<32;y++)for(let x=0;x<64;x++){const s=((oy+y)*im.w+ox+x)*4,d=(y*64+x)*4;px[d]=im.data[s];px[d+1]=im.data[s+1];px[d+2]=im.data[s+2];px[d+3]=im.data[s+3];}return px;}
// 用户原图 512x256 缩到 64x32（块均值）
function shrink8(im){const px=Buffer.alloc(64*32*4);for(let y=0;y<32;y++)for(let x=0;x<64;x++){let r=0,g=0,b=0,n=0;for(let yy=y*8;yy<y*8+8;yy++)for(let xx=x*8;xx<x*8+8;xx++){const i=(yy*im.w+xx)*4;r+=im.data[i];g+=im.data[i+1];b+=im.data[i+2];n++;}const d=(y*64+x)*4;px[d]=Math.round(r/n);px[d+1]=Math.round(g/n);px[d+2]=Math.round(b/n);px[d+3]=255;}return px;}
// 拼 4 张 + 标题间隔，放大6倍
const items=[
  ['用户原图缩64', shrink8(userBig)],
  ['还原_64', cell(user64,0,0)],
  ['素材col1', cell(grassNew,64,0)],
  ['图集row3col1', cell(atlas,64,96)],
];
const S=6,GAP=16,W=4*64*S+3*GAP,H=32*S;
const cv=Buffer.alloc(W*H*4);for(let i=0;i<W*H;i++){cv[i*4]=30;cv[i*4+1]=30;cv[i*4+2]=30;cv[i*4+3]=255;}
items.forEach((it,idx)=>{const px=it[1],ox=idx*(64*S+GAP);for(let y=0;y<32*S;y++)for(let x=0;x<64*S;x++){const sx=(x/S)|0,sy=(y/S)|0,si=(sy*64+sx)*4,di=((y)*W+ox+x)*4;if(px[si+3]<100){cv[di]=30;cv[di+1]=30;cv[di+2]=30;}else{cv[di]=px[si];cv[di+1]=px[si+1];cv[di+2]=px[si+2];}cv[di+3]=255;}});
writePNG(B+'render/_compare_user_tile.png',W,H,cv);
// 逐像素比对 还原 vs 素材col1 vs 图集
function diff(a,b){let n=0;for(let i=0;i<64*32;i++){if(a[i*4]!==b[i*4]||a[i*4+1]!==b[i*4+1]||a[i*4+2]!==b[i*4+2])n++;}return n;}
const red=cell(user64,0,0),gn=cell(grassNew,64,0),at=cell(atlas,64,96);
console.log('diff 还原 vs 素材col1 =',diff(red,gn),'px');
console.log('diff 素材col1 vs 图集row3col1 =',diff(gn,at),'px');

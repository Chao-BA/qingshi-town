const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const cand=readPNG(B+'render/_house_candidate_crop.png');  // 新房子 1355x1009
const scene=readPNG(B+'render/house_orig_scene.png');       // 场景全图 1280x800，取草地做底
// 目标画布：并排两块，每块 560x420，草地底
const PW=560,PH=420,GAP=20,W=PW*2+GAP*3,H=PH+GAP*2;
const cv=Buffer.alloc(W*H*4);
// 草地底：从场景取一块均匀草地色 + 草点（取 x=200,y=200 附近 300x200 平铺）
for(let i=0;i<W*H;i++){cv[i*4]=108;cv[i*4+1]=149;cv[i*4+2]=85;cv[i*4+3]=255;}
// 撒一点草点模拟
function hash(a,b){let h=(a*374761393+b*668265263)|0;h=(h^(h>>>13))*1274126177|0;return ((h^(h>>>16))>>>0)/4294967296;}
for(let y=0;y<H;y++)for(let x=0;x<W;x++){if(hash(x,y)<0.012){const i=(y*W+x)*4;cv[i*4]=43;cv[i*4+1]=80;cv[i*4+2]=33;}}
// 缩放贴图(保持alpha)
function blit(im,dw,x0,y0){
  const dh=Math.round(im.h*dw/im.w);
  for(let y=0;y<dh;y++)for(let x=0;x<dw;x++){
    const sx=Math.floor(x*im.w/dw),sy=Math.floor(y*im.h/dh);
    const s=(sy*im.w+sx)*4,d=((y0+y)*W+x0+x)*4;
    const a=im.data[s+3]/255;if(a<0.5)continue;
    cv[d]=Math.round(cv[d]*(1-a)+im.data[s]*a);
    cv[d+1]=Math.round(cv[d+1]*(1-a)+im.data[s+1]*a);
    cv[d+2]=Math.round(cv[d+2]*(1-a)+im.data[s+2]*a);
  }
  return dh;
}
// 右：新房子 缩到宽430
blit(cand,430,GAP*2+PW,GAP+(PH-320)/2);
// 左：现有大瓦房素材(墙体+屋顶叠一起) 缩到相当高度做对比
const base=readPNG(B+'assets/house6_base.png'),roof=readPNG(B+'assets/house6_roof.png');
blit(base,430,GAP,GAP+40);
blit(roof,430,GAP,GAP+40-78);
writePNG(B+'render/house_candidate_preview.png',W,H,cv);
console.log('wrote house_candidate_preview.png',W+'x'+H,'(left现有大屋 right新房子候选)');

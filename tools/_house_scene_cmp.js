const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/render/';
const orig=readPNG(B+'house_orig_scene.png'),red=readPNG(B+'house_reduce_scene.png');
console.log('sizes',orig.w,orig.h,red.w,red.h);
// 房子区域：全图内大约 x415-710 y240-420（从截图观察）
const X=410,Y=235,W=310,H=195,S=3;
const bw=W*S,bh=H*S,GAP=16,totalW=bw*2+GAP*3,totalH=bh+GAP*2;
const cv=Buffer.alloc(totalW*totalH*4);
for(let i=0;i<totalW*totalH;i++){cv[i*4]=38;cv[i*4+1]=40;cv[i*4+2]=38;cv[i*4+3]=255;}
function blit(im,ox){for(let y=0;y<bh;y++)for(let x=0;x<bw;x++){
  const sx=X+(x/S|0),sy=Y+(y/S|0);if(sx>=im.w||sy>=im.h)return;
  const s=(sy*im.w+sx)*4,d=((GAP+y)*totalW+ox+x)*4;
  cv[d]=im.data[s];cv[d+1]=im.data[s+1];cv[d+2]=im.data[s+2];}}
blit(orig,GAP);blit(red,GAP*2+bw);
writePNG(B+'house_scene_compare.png',totalW,totalH,cv);
console.log('wrote house_scene_compare.png',totalW+'x'+totalH,'(left原版 right减色)');

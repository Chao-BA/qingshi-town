// 把量化后的新房子放到现有场景，看真实搭配效果（不动游戏文件）
const {readPNG,writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const house=readPNG(B+'render/house_candidate_final.png'); // 210x156
const scene=readPNG(B+'render/house_orig_scene.png');       // 1280x800 全图
const W=scene.w,H=scene.h;
const cv=Buffer.alloc(W*H*4);scene.data.copy(cv);
// 放到空地（草地上，路右侧空旷处），缩放到比现有房子略小
const DW=190,DH=Math.round(house.h*DW/house.w);
const X=760,Y=330;
for(let y=0;y<DH;y++)for(let x=0;x<DW;x++){
  const s=((Math.floor(y*house.h/DH))*house.w+Math.floor(x*house.w/DW))*4;
  if(house.data[s+3]<128)continue;
  const d=((Y+y)*W+X+x)*4;
  cv[d]=house.data[s];cv[d+1]=house.data[s+1];cv[d+2]=house.data[s+2];cv[d+3]=255;
}
writePNG(B+'render/house_candidate_in_scene.png',W,H,cv);
console.log('wrote house_candidate_in_scene.png');

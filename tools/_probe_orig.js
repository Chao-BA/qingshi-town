const {readPNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
const im=readPNG(B+'assets/raw/user_grass_tile_512x256.png');
function p(x,y){const i=(y*im.w+x)*4;return [im.data[i],im.data[i+1],im.data[i+2],im.data[i+3]].join(',');}
console.log('center (256,128):',p(256,128));
console.log('center-ish (256,100):',p(256,100));
console.log('(200,128):',p(200,128));
console.log('(300,128):',p(300,128));
console.log('(128,128):',p(128,128));
console.log('(50,128) near left tip:',p(50,128));
console.log('(256,20) near top:',p(256,20));
console.log('(256,240) near bottom:',p(256,240));
console.log('corner (10,10):',p(10,10));
// 直方图全部
const hist=new Map();for(let i=0;i<im.w*im.h;i++){const k=im.data[i*4]+','+im.data[i*4+1]+','+im.data[i*4+2]+','+im.data[i*4+3];hist.set(k,(hist.get(k)||0)+1);}
const s=[...hist.entries()].sort((a,b)=>b[1]-a[1]);console.log('top colors:');for(let k=0;k<10;k++)console.log(' ',s[k][0],':',s[k][1]);

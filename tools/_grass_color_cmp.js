const {writePNG}=require('./_pnglib');
const B='C:/Users/Nitongle/WorkBuddy/2026-11-11-10-44-33/godot-game/';
function hsl(r,g,b){r/=255;g/=255;b/=255;const mx=Math.max(r,g,b),mn=Math.min(r,g,b),d=mx-mn;let h=0,s=0,l=(mx+mn)/2;
 if(d){s=d/(1-Math.abs(2*l-1));if(mx===r)h=((g-b)/d)%6;else if(mx===g)h=(b-r)/d+2;else h=(r-g)/d+4;h*=60;if(h<0)h+=360;}
 return {h:h.toFixed(0),s:(s*100).toFixed(0),l:(l*100).toFixed(0),lum:(0.299*r+0.587*g+0.114*b).toFixed(3)};}
const cols=[['参考图主体',[108,149,85]],['你的草地(当前)',[86,142,61]],['参考图中位',[107,149,83]]];
cols.forEach(([n,c])=>console.log(n,c.join(','),JSON.stringify(hsl(...c))));
// 并排色块：每块 200x120，上=参考 下=用户，标注用不同色块本身
const W=200*2,H=140;const cv=Buffer.alloc(W*H*4);
function fill(x0,y0,w,h,c){for(let y=y0;y<y0+h;y++)for(let x=x0;x<x0+w;x++){const i=(y*W+x)*4;cv[i]=c[0];cv[i+1]=c[1];cv[i+2]=c[2];cv[i+3]=255;}}
fill(0,0,200,140,[108,149,85]);fill(200,0,200,140,[86,142,61]);
writePNG(B+'render/_grass_color_cmp.png',W,H,cv);

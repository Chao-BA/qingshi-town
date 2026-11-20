const fs=require('fs'), zlib=require('zlib');
function readPNG(p){
  const b=fs.readFileSync(p); let o=8,W=0,H=0,ct=0; const idat=[];
  while(o<b.length){const len=b.readUInt32BE(o),t=b.toString('ascii',o+4,o+8),d=b.slice(o+8,o+8+len);
    if(t==='IHDR'){W=d.readUInt32BE(0);H=d.readUInt32BE(4);ct=d[9];}
    if(t==='IDAT')idat.push(d); o+=12+len;}
  const raw=zlib.inflateSync(Buffer.concat(idat)); const ch=ct===6?4:ct===2?3:1; const st=W*ch;
  const out=Buffer.alloc(W*H*4,255);
  for(let y=0;y<H;y++){
    const f=raw[y*(st+1)]; const line=raw.slice(y*(st+1)+1,(y+1)*(st+1));
    for(let x=0;x<st;x++){
      const aOff=(y*W*ch)+x;
      const a = x>=ch ? out[aOff-ch] : 0;
      const bb = y>0 ? out[aOff-W*ch] : 0;
      const c = (x>=ch&&y>0)? out[aOff-W*ch-ch] : 0;
      let v=line[x];
      if(f===1)v+=a; else if(f===2)v+=bb; else if(f===3)v+=(a+bb)>>1;
      else if(f===4){const pp=a+bb-c,pa=Math.abs(pp-a),pb=Math.abs(pp-bb),pc=Math.abs(pp-c);v+=(pa<=pb&&pa<=pc)?a:(pb<=pc?bb:c);}
      out[aOff]=v&255;
    }
  }
  // 转 RGBA
  const rgba=Buffer.alloc(W*H*4,0);
  for(let i=0;i<W*H;i++){
    if(ch===4){rgba[i*4]=out[i*4];rgba[i*4+1]=out[i*4+1];rgba[i*4+2]=out[i*4+2];rgba[i*4+3]=out[i*4+3];}
    else if(ch===3){rgba[i*4]=out[i*3];rgba[i*4+1]=out[i*3+1];rgba[i*4+2]=out[i*3+2];rgba[i*4+3]=255;}
    else {rgba[i*4]=rgba[i*4+1]=rgba[i*4+2]=out[i];rgba[i*4+3]=255;}
  }
  return {w:W,h:H,data:rgba};
}
function hex(r,g,b){return '#'+[r,g,b].map(v=>v.toString(16).padStart(2,'0')).join('');}
function stats(p,label){
  const {w,h,data}=readPNG(p);
  const hist=new Map(); let n=0,sumL=0,sumS=0,sumWarm=0;
  for(let i=0;i<w*h;i++){
    const a=data[i*4+3]; if(a<16)continue;
    const r=data[i*4],g=data[i*4+1],b=data[i*4+2];
    const k=((r>>3)<<10)|((g>>3)<<5)|(b>>3);
    hist.set(k,(hist.get(k)||0)+1);
    const mx=Math.max(r,g,b),mn=Math.min(r,g,b);
    sumL+=(0.299*r+0.587*g+0.114*b);
    sumS+= mx===0?0:(mx-mn)/mx;
    sumWarm += (r-b);
    n++;
  }
  const top=[...hist.entries()].sort((a,b)=>b[1]-a[1]).slice(0,8);
  console.log('\n=='+label+' ('+w+'x'+h+', 不透明像素 '+n+')');
  console.log('  平均明度', (sumL/n).toFixed(1), ' 平均饱和', (sumS/n).toFixed(3), ' 暖度(R-B)', (sumWarm/n).toFixed(1));
  console.log('  主色:', top.map(([k,c])=>{const r=((k>>10)&31)<<3,g=((k>>5)&31)<<3,b=(k&31)<<3;return hex(r,g,b)+'('+(100*c/n).toFixed(0)+'%)';}).join(' '));
}
stats(process.argv[2], process.argv[3]||'A');
stats(process.argv[4], process.argv[5]||'B');

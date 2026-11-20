// 把多张 PNG 横向拼成一张（带透明底），用于对比
const fs=require('fs'), zlib=require('zlib');
function readPNG(p){
  const b=fs.readFileSync(p); let o=8,W=0,H=0,ct=0; const idat=[];
  while(o<b.length){const len=b.readUInt32BE(o),t=b.toString('ascii',o+4,o+8),d=b.slice(o+8,o+8+len);
    if(t==='IHDR'){W=d.readUInt32BE(0);H=d.readUInt32BE(4);ct=d[9];}
    if(t==='IDAT')idat.push(d); o+=12+len;}
  const raw=zlib.inflateSync(Buffer.concat(idat)); const ch=ct===6?4:ct===2?3:4; const st=W*ch;
  const out=Buffer.alloc(W*H*4,0); let pos=0;
  for(let y=0;y<H;y++){const f=raw[pos++];const line=raw.slice(pos,pos+st);pos+=st;
    for(let x=0;x<W;x++){
      let r,g,bb,a=255; const i=x*ch;
      if(ch===4){r=line[i];g=line[i+1];bb=line[i+2];a=line[i+3];}else{r=line[i];g=line[i+1];bb=line[i+2];}
      const o2=(y*W+x)*4; out[o2]=r;out[o2+1]=g;out[o2+2]=bb;out[o2+3]=a;
    }
  }
  return {w:W,h:H,data:out};
}
function writePNG(p,w,h,data){
  const raw=Buffer.alloc((w*4+1)*h);
  for(let y=0;y<h;y++){raw[y*(w*4+1)]=0; data.copy(raw,y*(w*4+1)+1,y*w*4,(y+1)*w*4);}
  const idat=zlib.deflateSync(raw);
  const chunks=[];
  const crcTable=[];for(let n=0;n<256;n++){let c=n;for(let k=0;k<8;k++)c=c&1?0xedb88320^(c>>>1):c>>>1;crcTable[n]=c>>>0;}
  const crc=buf=>{let c=0xffffffff;for(const x of buf)c=crcTable[(c^x)&0xff]^(c>>>8);return (c^0xffffffff)>>>0;};
  const chunk=(t,d)=>{const len=Buffer.alloc(4);len.writeUInt32BE(d.length);const tb=Buffer.from(t,'ascii');
    const cb=Buffer.concat([tb,d]);const c=Buffer.alloc(4);c.writeUInt32BE(crc(cb));return Buffer.concat([len,cb,c]);};
  const ihdr=Buffer.alloc(13); ihdr.writeUInt32BE(w,0); ihdr.writeUInt32BE(h,4); ihdr[8]=8; ihdr[9]=6;
  chunks.push(Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',ihdr),chunk('IDAT',idat),chunk('IEND',Buffer.alloc(0)));
  fs.writeFileSync(p,Buffer.concat(chunks));
}
const files=process.argv.slice(3); const out=process.argv[2];
const imgs=files.map(readPNG);
const W=imgs.reduce((s,i)=>s+i.w,0)+16*(imgs.length-1), H=Math.max(...imgs.map(i=>i.h));
const data=Buffer.alloc(W*H*4,0);
let ox=0;
for(const im of imgs){ for(let y=0;y<im.h;y++) im.data.copy(data,(y*W+ox)*4,y*im.w*4,(y+1)*im.w*4); ox+=im.w+16; }
writePNG(out,W,H,data);
console.log('wrote',out,W+'x'+H);

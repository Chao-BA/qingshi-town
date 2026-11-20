const fs=require('fs'), zlib=require('zlib');
function readPNG(p){
  const b=fs.readFileSync(p); let o=8,W=0,H=0,ct=0,bt=8; const idat=[];
  while(o<b.length){const len=b.readUInt32BE(o),t=b.toString('ascii',o+4,o+8),d=b.slice(o+8,o+8+len);
    if(t==='IHDR'){W=d.readUInt32BE(0);H=d.readUInt32BE(4);bt=d[8];ct=d[9];}
    if(t==='IDAT')idat.push(d); o+=12+len;}
  const raw=zlib.inflateSync(Buffer.concat(idat));
  const ch=ct===6?4:ct===2?3:1; const st=W*ch; const bpp=ch;
  const px=Buffer.alloc(W*H*ch);
  for(let y=0;y<H;y++){
    const f=raw[y*(st+1)]; const line=raw.slice(y*(st+1)+1,(y+1)*(st+1));
    for(let x=0;x<st;x++){
      const i=y*W*ch+x;
      const a=x>=ch?px[i-ch]:0, bb=y>0?px[i-W*ch]:0, c=(x>=ch&&y>0)?px[i-W*ch-ch]:0;
      let v=line[x];
      if(f===1)v+=a; else if(f===2)v+=bb; else if(f===3)v+=(a+bb)>>1;
      else if(f===4){const pp=a+bb-c,pa=Math.abs(pp-a),pb=Math.abs(pp-bb),pc=Math.abs(pp-c);v+=(pa<=pb&&pa<=pc)?a:(pb<=pc?bb:c);}
      px[i]=v&255;
    }
  }
  const rgba=Buffer.alloc(W*H*4,0);
  for(let i=0;i<W*H;i++){
    if(ch===4){rgba[i*4]=px[i*4];rgba[i*4+1]=px[i*4+1];rgba[i*4+2]=px[i*4+2];rgba[i*4+3]=px[i*4+3];}
    else if(ch===3){rgba[i*4]=px[i*3];rgba[i*4+1]=px[i*3+1];rgba[i*4+2]=px[i*3+2];rgba[i*4+3]=255;}
    else {rgba[i*4]=rgba[i*4+1]=rgba[i*4+2]=px[i];rgba[i*4+3]=255;}
  }
  return {w:W,h:H,data:rgba};
}
const crcTable=[];for(let n=0;n<256;n++){let c=n;for(let k=0;k<8;k++)c=c&1?0xedb88320^(c>>>1):c>>>1;crcTable[n]=c>>>0;}
const crc=buf=>{let c=0xffffffff;for(const x of buf)c=crcTable[(c^x)&0xff]^(c>>>8);return (c^0xffffffff)>>>0;};
function writePNG(p,w,h,rgba){
  const raw=Buffer.alloc((w*4+1)*h);
  for(let y=0;y<h;y++){raw[y*(w*4+1)]=0; rgba.copy(raw,y*(w*4+1)+1,y*w*4,(y+1)*w*4);}
  const chunk=(t,d)=>{const len=Buffer.alloc(4);len.writeUInt32BE(d.length);const tb=Buffer.from(t,'ascii');
    const cb=Buffer.concat([tb,d]);const c=Buffer.alloc(4);c.writeUInt32BE(crc(cb));return Buffer.concat([len,cb,c]);};
  const ihdr=Buffer.alloc(13); ihdr.writeUInt32BE(w,0); ihdr.writeUInt32BE(h,4); ihdr[8]=8; ihdr[9]=6;
  fs.writeFileSync(p,Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',ihdr),chunk('IDAT',zlib.deflateSync(raw)),chunk('IEND',Buffer.alloc(0))]));
}
module.exports={readPNG,writePNG};

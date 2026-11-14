const fs = require("fs"); const zlib = require("zlib");
function readPNG(p) {
  const b = fs.readFileSync(p);
  let o = 8, W = 0, H = 0, ct = 0;
  const idat = [];
  while (o < b.length) {
    const len = b.readUInt32BE(o);
    const type = b.toString('ascii', o + 4, o + 8);
    const d = b.slice(o + 8, o + 8 + len);
    if (type === 'IHDR') { W = d.readUInt32BE(0); H = d.readUInt32BE(4); ct = d[9]; }
    if (type === 'IDAT') idat.push(d);
    o += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const ch = ct === 6 ? 4 : 3;
  const stride = W * ch;
  const out = Buffer.alloc(W * H * ch);
  let pos = 0;
  for (let y = 0; y < H; y++) {
    const f = raw[pos++];
    const line = raw.slice(pos, pos + stride); pos += stride;
    for (let x = 0; x < stride; x++) {
      const a = x >= ch ? out[y * W * ch + x - ch] : 0;
      const bb = y > 0 ? out[(y - 1) * W * ch + x] : 0;
      const c = x >= ch && y > 0 ? out[(y - 1) * W * ch + x - ch] : 0;
      let v = line[x];
      if (f === 1) v += a; else if (f === 2) v += bb; else if (f === 3) v += (a + bb) >> 1;
      else if (f === 4) { const pp = a + bb - c; const pa = Math.abs(pp - a), pb = Math.abs(pp - bb), pc = Math.abs(pp - c); v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? bb : c); }
      out[y * W * ch + x] = v & 255;
    }
  }
  let rgba;
  if (ch === 4) rgba = out;
  else {
    rgba = Buffer.alloc(W * H * 4);
    for (let i = 0; i < W * H; i++) {
      rgba[i * 4] = out[i * 3]; rgba[i * 4 + 1] = out[i * 3 + 1]; rgba[i * 4 + 2] = out[i * 3 + 2]; rgba[i * 4 + 3] = 255;
    }
  }
  return { w: W, h: H, rgba };
}
function measureDiamond(img) {
  const { w, h, rgba } = img;
  let syMax = -1, syMin = 1e9, sx = 0, nx = 0, wx = 1e9, ex = -1, wy = 0, ey = 0;
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      const o = (y * w + x) * 4;
      const r = rgba[o], g = rgba[o + 1], b = rgba[o + 2];
      if (!(r > 150 && r - g > 50 && r - b > 50)) continue;
      if (y > syMax) { syMax = y; sx = x; }
      if (y < syMin) { syMin = y; nx = x; }
      if (x < wx) { wx = x; wy = y; }
      if (x > ex) { ex = x; ey = y; }
    }
  return { S: [sx, syMax], N: [nx, syMin], W: [wx, wy], E: [ex, ey] };
}

const img = readPNG(process.argv[2]);
const { w, h, rgba } = img;
const pts = [];
for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
  const o = (y * w + x) * 4;
  const r = rgba[o], g = rgba[o + 1], b = rgba[o + 2];
  if (r > 150 && r - g > 50 && r - b > 50) pts.push([x, y]);
}
console.log('red px total', pts.length);
const grid = {};
for (const [x, y] of pts) { const k = Math.floor(x / 64) + ',' + Math.floor(y / 64); grid[k] = (grid[k] || 0) + 1; }
const keys = Object.keys(grid).sort((a, b) => grid[b] - grid[a]);
for (const k of keys.slice(0, 20)) console.log('cell', k, grid[k]);
const dia = measureDiamond(img);
const rowScan = [
  'for(let y=735;y<=915;y+=10){',
  '  let runs=[],cur=null;',
  '  for(let x=0;x<w;x++){const o=(y*w+x)*4;const r=rgba[o],g=rgba[o+1],b=rgba[o+2];',
  '    const isR=r>150&&r-g>50&&r-b>50;',
  '    if(isR&&!cur)cur=[x,x];else if(isR)cur[1]=x;else if(cur){runs.push(cur.join("-"));cur=null;}}',
  '  if(cur)runs.push(cur.join("-"));',
  '  if(runs.length)console.log("y="+y, runs.join("  "));',
  '} dirend;',
].join('\n');
eval(rowScan);

// 诊断成品图集：每个单元的连通域数量、白色孤立像素
const fs = require('fs');
const zlib = require('zlib');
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
  return { w: W, h: H, ch, data: out };
}
const img = readPNG('assets/hero_sheet.png');
const SW = img.w, CH = img.ch, D = img.data;
const cellW = 20, cellH = 28;
for (let r = 0; r < 4; r++)
  for (let c = 0; c < 4; c++) {
    const alpha = new Uint8Array(cellW * cellH);
    for (let y = 0; y < cellH; y++)
      for (let x = 0; x < cellW; x++) {
        const i = ((r * cellH + y) * SW + c * cellW + x) * CH;
        alpha[y * cellW + x] = D[i + 3] > 0 ? 1 : 0;
      }
    const seen = new Uint8Array(cellW * cellH);
    let comps = 0;
    const sizes = [];
    for (let y = 0; y < cellH; y++)
      for (let x = 0; x < cellW; x++) {
        const k = y * cellW + x;
        if (!alpha[k] || seen[k]) continue;
        comps++;
        let s = 0;
        const q = [k];
        seen[k] = 1;
        while (q.length) {
          const cur = q.pop();
          s++;
          const cx = cur % cellW, cy = (cur / cellW) | 0;
          for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1],[1,1],[-1,1],[1,-1],[-1,-1]]) {
            const nx = cx + dx, ny = cy + dy;
            if (nx < 0 || ny < 0 || nx >= cellW || ny >= cellH) continue;
            const nk = ny * cellW + nx;
            if (alpha[nk] && !seen[nk]) { seen[nk] = 1; q.push(nk); }
          }
        }
        sizes.push(s);
      }
    let whites = 0, whiteIsolated = 0;
    for (let y = 0; y < cellH; y++)
      for (let x = 0; x < cellW; x++) {
        const i = ((r * cellH + y) * SW + c * cellW + x) * CH;
        if (D[i] > 200 && D[i + 1] > 200 && D[i + 2] > 200 && D[i + 3] > 0) {
          whites++;
          let n = 0;
          for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1]]) {
            const nx = x + dx, ny = y + dy;
            if (nx < 0 || ny < 0 || nx >= cellW || ny >= cellH) continue;
            const j = ((r * cellH + ny) * SW + c * cellW + nx) * CH;
            if (D[j + 3] > 0) n++;
          }
          if (n === 0) whiteIsolated++;
        }
      }
    if (comps > 1 || whiteIsolated > 0)
      console.log('r' + r + 'c' + c, 'comps', comps, 'sizes', sizes.join(','), 'whitePx', whites, 'whiteIsolated', whiteIsolated);
  }
console.log('诊断完成');

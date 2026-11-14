// 生成逐行红区间扫描脚本
const fs = require('fs');
let src = fs.readFileSync('tools/_redscan.js', 'utf8');
src = src.replace("console.log('dia', JSON.stringify(dia));",
  "const rowScan = [\n" +
  "  'for(let y=735;y<=915;y+=10){',\n" +
  "  '  let runs=[],cur=null;',\n" +
  "  '  for(let x=0;x<w;x++){const o=(y*w+x)*4;const r=rgba[o],g=rgba[o+1],b=rgba[o+2];',\n" +
  "  '    const isR=r>150&&r-g>50&&r-b>50;',\n" +
  "  '    if(isR&&!cur)cur=[x,x];else if(isR)cur[1]=x;else if(cur){runs.push(cur.join(\"-\"));cur=null;}}',\n" +
  "  '  if(cur)runs.push(cur.join(\"-\"));',\n" +
  "  '  if(runs.length)console.log(\"y=\"+y, runs.join(\"  \"));',\n" +
  "  '} dirend;',\n" +
  "].join('\\n');\n" +
  "eval(rowScan);");
fs.writeFileSync('tools/_redscan2.js', src);
console.log('written');

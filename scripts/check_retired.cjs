// 只接受提交口导出的机器码，每行八位十六进制。默认要求整机全部覆盖。
const fs=require('node:fs');
const path=require('node:path');
const refs=fs.readFileSync(path.join(__dirname,'reference_42.txt'),'ascii').trim().split(/\r?\n/);
if (refs.length!==42) throw Error('reference count');
const ops=refs.map((row,i)=>{
    const [word,name]=row.split(' ');
    // 根据独立参考向量和指令格式分类，不读硬件译码结果。
    const width = i>=28 && i<=38 ? 6 : i===21 || i===22 ? 7 :
        [2,15,16,23,24,25,26,27].includes(i) ? 10 : 17;
    return {name,shift:32-width,code:parseInt(word,16)>>>(32-width),count:0};
});
const [file,mode]=process.argv.slice(2);
if (!file || (mode && mode!=='--a')) throw Error('node scripts/check_retired.cjs trace.hex [--a]');
for (const line of fs.readFileSync(file,'ascii').trim().split(/\r?\n/)) {
    if (!/^[0-9a-f]{8}$/i.test(line)) throw Error('bad word '+line);
    const word=parseInt(line,16);
    const matches=ops.filter(o=>(word>>>o.shift)===o.code);
    if (matches.length!==1) throw Error('unknown or ambiguous '+line);
    matches[0].count++;
}
const required=mode==='--a'?ops.slice(0,21):ops;
console.log(ops.map(o=>o.name+'='+o.count).join(' '));
const missing=required.filter(o=>!o.count);
if (missing.length) throw Error('missing '+missing.map(o=>o.name).join(', '));
console.log('PASS required='+required.length+' total distinct='+ops.filter(o=>o.count).length);

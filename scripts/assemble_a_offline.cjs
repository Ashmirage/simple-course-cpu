// 拼接正式的 A 段和仿真桥接段，不改写板上 ROM。
const {assemble,rom}=require('./generate_demo.cjs');
const {labels,rows}=assemble([
    ['common/boot','boot'], ['a/selftest','a_start'], ['common/after_a','a_done'],
    ['test/a_bridge','b_start'], ['common/after_b','b_done'], ['a/j1','j1'],
    ['a/j3','j3'], ['common/finish','fail'], ['a/show','a_show']
]);
const lines=[rom('rom_a_offline',rows)];
for (const name of ['a_check_01','a_show_return','fail_stop','a_show','j3']) {
    if(!Number.isInteger(labels[name])) throw Error(name);
    lines.push('`define AO_'+name+' '+labels[name]);
}
require('node:fs').writeFileSync(require('node:path').join(__dirname,
    '../sim/rom_a_offline.vh'),lines.join('\n')+'\n');

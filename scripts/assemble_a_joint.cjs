// 只拼接 A 的联合段，独立仿真不覆盖整机程序。
const {assemble, rom} = require('./generate_demo.cjs');
const {labels, rows} = assemble([
    ['test/a_entry','boot'], ['test/j_bridge','a_start'],
    ['a/j1','j1'], ['a/j3','j3']
]);
const lines = [rom('rom_a_joint', rows)];
for (const name of ['j1_store','j1_use','j4','fail']) {
    if (!Number.isInteger(labels[name])) throw Error(name);
    lines.push('`define AJ_' + name + ' ' + labels[name]);
}
require('node:fs').writeFileSync(require('node:path').join(__dirname,
    '../sim/rom_a_joint.vh'), lines.join('\n') + '\n');

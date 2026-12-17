// 只输出到仿真源目录，避免覆盖正式 ROM。
const fs = require('node:fs');
const { assemble, rom } = require('./generate_demo.cjs');
const { labels, rows } = assemble([
    ['test/a_entry', 'boot'], ['a/selftest', 'a_start'], ['test/a_exit', 'a_done']
]);
const lines = [rom('rom_a_check', rows),
    '`define A_OK_PC ' + labels.a_done, '`define A_FAIL_PC ' + labels.fail];
for (let i = 1; i <= 21; i++) {
    const pc = labels['a_check_' + String(i).padStart(2, '0')];
    if (!Number.isInteger(pc)) throw Error('missing check ' + i);
    lines.push('`define A_LOCAL_CHECK_' + i + ' ' + pc);
}
fs.writeFileSync(require('node:path').join(__dirname, '../sim/rom_a_check.vh'), lines.join('\n') + '\n');

'use strict';
// node scripts/test_encode.cjs 在临时目录测试生成器，不写正式 ROM。
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const { spawnSync } = require('node:child_process');
const encode = require('./encode.cjs');
const root = path.resolve(__dirname, '..');

// 独立常量，不从硬件宏生成。PC=16，back=12，next=24。
const vectors = fs.readFileSync(path.join(__dirname, 'reference_42.txt'), 'ascii').trim().split(/\r?\n/);
const names = new Set();
for (const line of vectors) {
    const [word, op, args] = line.split(' ');
    assert.equal(encode(op, args.split(','), 16, {back:12, next:24}), parseInt(word,16), line);
    names.add(op);
}
assert.equal(names.size, 42);
for (const [op,n,args] of [['bl',26,[]],['bnez',21,['r1']],['blt',16,['r1','r2']]]) {
    const range = 2 ** (n+1);
    const branch = delta => encode(op,[...args,'L'],0x20000000,{L:0x20000000+delta});
    branch(-range);
    branch(range-4);
    for (const d of [range,-range-4,2]) assert.throws(() => branch(d));
}
assert.equal(encode('beqz',['r7','L'],0,{L:0x40000}),0x400000e1);
assert.equal(encode('bl',['L'],0,{L:0x40000}),0x54000001);
for (const [op,k] of [['slli.w','32'],['srli.w','-1'],['addi.w','2048'],['slti','-2049'],
    ['ori','-1'],['andi','4096'],['jirl','2'],['jirl','131072'],['mod.w','r32']]) {
    assert.throws(() => encode(op,['r1','r2',k],0));
}
assert.throws(() => encode('pcaddu12i',['r1','0x100000'],0));
assert.throws(() => encode('nop',[],0));

// 独立反解旧版 12 条机器码，重新编码后必须逐字相同。
const old = fs.readFileSync(path.join(root,'legacy/sim/program_rom_v1.v'),'ascii');
const reg = n => 'r' + (n & 31);
const signed = (n,b) => (n << (32-b)) >> (32-b);
let count = 0;
for (const [,addr,hex] of old.matchAll(/32'd(\d+):\s*inst\s*=\s*32'h(\w+)/g)) {
    const pc = Number(addr), w = parseInt(hex,16);
    const rd = reg(w), rj = reg(w >>> 5), rk = reg(w >>> 10);
    const rr = {32:'add.w',34:'sub.w',41:'and',42:'or',43:'xor'}[w >>> 15];
    const ri = {10:'addi.w',162:'ld.w',166:'st.w'}[w >>> 22];
    let actual;
    if (rr) actual = encode(rr,[rd,rj,rk],pc);
    else if (ri) actual = encode(ri,[rd,rj,String(signed(w >>> 10,12))],pc);
    else if ((w >>> 25) === 10) actual = encode('lu12i.w',[rd,String(signed(w >>> 5,20))],pc);
    else if ((w >>> 26) === 20) {
        const off = signed(((w & 1023) << 16) | ((w >>> 10) & 65535),26);
        actual = encode('b',['L'],pc,{L:pc+4*off});
    } else {
        const op = {22:'beq',23:'bne'}[w >>> 26];
        actual = encode(op,[rj,rd,'L'],pc,{L:pc+4*signed(w >>> 10,16)});
    }
    assert.equal(pc,4*count++);
    assert.equal(actual,w,hex);
}
assert.equal(count,150);
console.log('PASS: 42 opcodes, branch limits, 150 legacy ROM words');

const tmp = fs.mkdtempSync(path.join(os.tmpdir(),'cpu-encode-'));
const file = name => path.join(tmp,name);
const put = (name,text) => {
    fs.mkdirSync(path.dirname(file(name)),{recursive:true});
    fs.writeFileSync(file(name),text);
};
const run = (...args) => spawnSync(process.execPath,['scripts/generate_demo.cjs',...args],
    {cwd:tmp,encoding:'utf8'});
const ok = (...args) => {
    const proc = run(...args);
    assert.equal(proc.status,0,proc.stderr);
};
try {
    for (const rel of ['rtl/cpu_defs.vh','scripts/encode.cjs','scripts/generate_demo.cjs']) {
        put(rel,fs.readFileSync(path.join(root,rel)));
    }
    fs.mkdirSync(file('sim'));
    const boot = 'program/common/boot.s';
    const files = {
        'common/boot':'boot: b a_start',
        'a/selftest':'a_start: addi.w r21,r0,1\na_inject: add.w r6,r2,r3\nb a_done',
        'common/after_a':'a_done: b b_start',
        'b/selftest':'b_start: bnez r6,fail\nb b_done',
        'common/after_b':'b_done: b j1',
        'a/j1':'j1: b j2','b/j2':'j2: b j3','a/j3':'j3: b j4','b/j4':'j4: b pass',
        'common/finish':'fail: b fail\npass: b demo_init',
        'b/demo':'demo_init: bl a_show\nb demo_init','a/show':'a_show: jirl r0,r1,0',
    };
    for (const [name,text] of Object.entries(files)) put('program/'+name+'.s',text);
    ok();
    const outputs = ['rtl/program_rom.v','program/program.lst','sim/program_labels.vh'];
    const snapshot = () => outputs.map(name=>fs.readFileSync(file(name),'ascii'));
    const original = snapshot();
    assert.match(original[0],/default: inst = 32'h50000000/);
    assert.match(original[1],/00000014\t44001cc0\tprogram\/b\/selftest.s:1/);
    assert.match(original[2],/A_INJECT 32'h00000008/);
    ok();
    assert.deepEqual(snapshot(),original);
    for (const bad of ['b absent','b boot\nboot: b boot','addi.w r1,r0,2048',
        'add.w r32,r2,r3','jirl r1,r2,3','bad r0','.org 0x134','b boot\n'.repeat(1025)]) {
        put(boot,'boot: '+bad);
        const proc = run();
        assert.notEqual(proc.status,0);
        assert.match(proc.stderr,/program\/common\/boot.s:\d+/);
        assert.deepEqual(snapshot(),original);
    }
    put(boot,files['common/boot']);
    put('program/test/b.s','b_loop: b b_loop\n'+'b b_loop\n'.repeat(1023));
    ok('--test','b');
    assert.match(fs.readFileSync(file('sim/rom_b.v'),'ascii'),/32'd4092:/);
    for (const name of ['perf_a','perf_b']) {
        put('program/test/'+name+'.s','p1_begin: b p1_end\np1_end: addi.w r0,r0,0\np2_begin: b p2_end\np2_end: addi.w r0,r0,0');
        ok('--test',name);
    }
    ok();
    for (const key of ['A_INJECT','PERF_A_P1_BEGIN','PERF_B_P2_END','TEST_B_B_LOOP']) {
        assert.ok(snapshot()[2].includes(key));
    }
    console.log('PASS: continuous board layout, labels, deterministic outputs, 1024 words, rollback');
} finally {
    fs.rmSync(tmp,{recursive:true,force:true});
}

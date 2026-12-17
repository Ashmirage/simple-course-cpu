'use strict';

// 直接复用硬件头文件中的操作码，按字段宽度左移到指令最高位。
const fs = require('node:fs');
const path = require('node:path');
const defs = new TextDecoder('gb2312', { fatal: true }).decode(
    fs.readFileSync(path.join(__dirname, '../rtl/cpu_defs.vh'))
);
const opcodes = new Map();
for (const [, name, width, hex] of defs.matchAll(/^\s*\x60define\s+OP_(\w+)\s+(\d+)'h([\da-f]+)/gim)) {
    const mnemonic = name.toLowerCase().replace('_', '.');
    opcodes.set(mnemonic, { width: Number(width), prefix: parseInt(hex, 16) << (32 - width) });
}

function register(text) {
    if (!/^r([0-9]|[12][0-9]|3[01])$/.test(text)) throw Error('\u975e\u6cd5\u5bc4\u5b58\u5668 ' + text);
    return Number(text.slice(1));
}

function number(text) {
    if (!/^-?(0x[\da-f]+|\d+)$/i.test(text)) throw Error('\u975e\u6cd5\u6574\u6570 ' + text);
    return text.startsWith('-') ? -Number(text.slice(1)) : Number(text);
}

// 有符号数先检查范围，再截取补码低位，防止溢出被静默截断。
function field(value, bits, signed = true) {
    const limit = 2 ** (signed ? bits - 1 : bits);
    if (!Number.isSafeInteger(value) || value < (signed ? -limit : 0) || value >= limit) {
        throw Error(value + ' \u8d85\u51fa ' + bits + ' \u4f4d' + (signed ? '\u6709\u7b26\u53f7' : '\u65e0\u7b26\u53f7') + '\u8303\u56f4');
    }
    return value & (2 ** bits - 1);
}

function address(value) {
    if (!Number.isInteger(value) || value < 0 || value > 0xffffffff || value % 4) {
        throw Error('\u65e0\u6548\u6216\u672a\u5bf9\u9f50\u7684\u6307\u4ee4\u5730\u5740 ' + value);
    }
    return value;
}

function encode(mnemonic, operands, pc, labels = {}) {
    const op = opcodes.get(mnemonic);
    if (!op) throw Error('\u672a\u77e5\u6307\u4ee4 ' + mnemonic);
    address(pc);
    const direct = mnemonic === 'b' || mnemonic === 'bl';
    const zeroBranch = mnemonic === 'beqz' || mnemonic === 'bnez';
    const upper = mnemonic === 'lu12i.w' || mnemonic === 'pcaddu12i';
    const count = direct ? 1 : (upper || zeroBranch) ? 2 : 3;
    if (!Array.isArray(operands) || operands.some(x => typeof x !== 'string')) {
        throw Error('\u64cd\u4f5c\u6570\u5e94\u4e3a\u5b57\u7b26\u4e32\u6570\u7ec4');
    }
    if (operands.length !== count) throw Error(mnemonic + ' \u9700\u8981 ' + count + ' \u4e2a\u64cd\u4f5c\u6570');
    const [first, second, third] = operands;
    function target(name) {
        if (!Object.hasOwn(labels, name)) throw Error('\u672a\u5b9a\u4e49\u6807\u7b7e ' + name);
        return address(labels[name]);
    }

    let word = op.prefix;
    if (direct) {
        // B26 的低 16 位放在 [25:10]，高 10 位放在 [9:0]。
        const offset = field((target(first) - pc) / 4, 26);
        word |= ((offset & 0xffff) << 10) | (offset >>> 16);
    } else if (zeroBranch) {
        // B21 中间留出 rj，偏移的高 5 位放在最低位。
        const offset = field((target(second) - pc) / 4, 21);
        word |= ((offset & 0xffff) << 10) | (register(first) << 5) | (offset >>> 16);
    } else if (['beq', 'bne', 'blt', 'bge', 'bltu', 'bgeu'].includes(mnemonic)) {
        const offset = field((target(third) - pc) / 4, 16);
        word |= (offset << 10) | (register(first) << 5) | register(second);
    } else if (upper) {
        // 支持有符号立即数和原始 20 位字段，不能静默截断。
        const value = number(second);
        const high = field(value, 20, value < 0);
        word |= (high << 5) | register(first);
    } else {
        word |= (register(second) << 5) | register(first);
        if (['slli.w', 'srli.w', 'srai.w'].includes(mnemonic)) {
            // 与 rk 同位置，按无符号 5 位数编码，越界直接报错。
            word |= field(number(third), 5, false) << 10;
        } else if (op.width === 17) {
            word |= register(third) << 10;
        } else if (mnemonic === 'jirl') {
            const bytes = number(third);
            if (bytes % 4) throw Error('jirl \u5b57\u8282\u504f\u79fb\u5fc5\u987b\u662f 4 \u7684\u500d\u6570');
            word |= field(bytes / 4, 16) << 10;
        } else {
            // 访存偏移直接编码为字节数。只有逻辑立即数按无符号处理。
            const value = mnemonic === 'addi.w' && third.startsWith('@')
                ? target(third.slice(1)) : number(third);
            const signed = !['andi', 'ori', 'xori'].includes(mnemonic);
            word |= field(value, 12, signed) << 10;
        }
    }
    return word >>> 0;
}

const limit = defs.match(/^\x60define\s+IMEM_LAST\s+32'h([\da-f_]+)/im);
if (!limit || opcodes.size !== 42) throw Error('\u6307\u4ee4\u8868\u6216 ROM \u5730\u5740\u4e0a\u9650\u4e0d\u5b8c\u6574');
encode.imemLast = parseInt(limit[1].replaceAll('_', ''), 16);
module.exports = encode;
module.exports.encode = encode;

'use strict';

// 直接复用硬件头文件中的操作码，按字段宽度左移到指令最高位。
const fs = require('node:fs');
const path = require('node:path');
const defs = fs.readFileSync(path.join(__dirname, '../rtl/cpu_defs.vh'), 'utf8');
const opcodes = new Map();
for (const [, name, width, hex] of defs.matchAll(/^\s*\x60define\s+OP_(\w+)\s+(\d+)'h([\da-f]+)/gim)) {
    const mnemonic = name.toLowerCase().replace('_', '.');
    opcodes.set(mnemonic, { width: Number(width), prefix: parseInt(hex, 16) << (32 - width) });
}

function register(text) {
    if (!/^r([0-9]|[12][0-9]|3[01])$/.test(text)) throw Error('非法寄存器 ' + text);
    return Number(text.slice(1));
}

function number(text) {
    if (!/^-?(0x[\da-f]+|\d+)$/i.test(text)) throw Error('非法整数 ' + text);
    return text.startsWith('-') ? -Number(text.slice(1)) : Number(text);
}

// 有符号数先检查范围，再截取补码低位，防止溢出被静默截断。
function field(value, bits, signed = true) {
    const limit = 2 ** (signed ? bits - 1 : bits);
    if (!Number.isSafeInteger(value) || value < (signed ? -limit : 0) || value >= limit) {
        throw Error(value + ' 超出 ' + bits + ' 位' + (signed ? '有符号' : '无符号') + '范围');
    }
    return value & (2 ** bits - 1);
}

function address(value) {
    if (!Number.isInteger(value) || value < 0 || value > 0xffffffff || value % 4) {
        throw Error('无效或未对齐的指令地址 ' + value);
    }
    return value;
}

function encode(mnemonic, operands, pc, labels = {}) {
    const op = opcodes.get(mnemonic);
    if (!op) throw Error('未知指令 ' + mnemonic);
    address(pc);
    const count = mnemonic === 'b' ? 1 : mnemonic === 'lu12i.w' ? 2 : 3;
    if (operands.length !== count) throw Error(mnemonic + ' 需要 ' + count + ' 个操作数');
    const [first, second, third] = operands;
    function target(name) {
        if (!Object.hasOwn(labels, name)) throw Error('未定义标签 ' + name);
        return address(labels[name]);
    }

    let word = op.prefix;
    if (mnemonic === 'b') {
        // B26 的低 16 位放在 [25:10]，高 10 位放在 [9:0]。
        const offset = field((target(first) - pc) / 4, 26);
        word |= ((offset & 0xffff) << 10) | (offset >>> 16);
    } else if (mnemonic === 'beq' || mnemonic === 'bne') {
        const offset = field((target(third) - pc) / 4, 16);
        word |= (offset << 10) | (register(first) << 5) | register(second);
    } else if (mnemonic === 'lu12i.w') {
        const high = field(number(second), 20, !/^0x/i.test(second));
        word |= (high << 5) | register(first);
    } else {
        word |= (register(second) << 5) | register(first);
        if (op.width === 17) {
            word |= register(third) << 10;
        } else if (mnemonic === 'jirl') {
            const bytes = number(third);
            if (bytes % 4) throw Error('jirl 字节偏移必须是 4 的倍数');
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

module.exports = encode;
module.exports.encode = encode;

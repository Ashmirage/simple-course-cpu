`ifndef CPU_DEFS_VH
`define CPU_DEFS_VH

// V2 指令编码。OP_* 与机器码高位比较，后面的 A/B 编号对应分工表。
// 三寄存器型：inst[31:15]，其余字段依次为 rk、rj、rd。
`define OP_ADD_W     17'h020  // A01 加法
`define OP_SUB_W     17'h022  // A02 减法，rj - rk
`define OP_AND       17'h029  // A04 按位与
`define OP_OR        17'h02A  // A05 按位或
`define OP_XOR       17'h02B  // A06 按位异或
`define OP_NOR       17'h028  // A07 按位或后取反
`define OP_SLL_W     17'h02E  // A08 逻辑左移，三种移位均取 rk 的低 5 位作为移位量
`define OP_SRL_W     17'h02F  // A09 逻辑右移，高位补零
`define OP_SRA_W     17'h030  // A10 算术右移，高位补符号位
`define OP_MUL_W     17'h038  // A11 乘积取低 32 位
`define OP_DIV_W     17'h040  // A12 有符号除法，商向零截断
`define OP_SLT       17'h024  // B07 有符号比较，rj < rk 时写 1
`define OP_SLTU      17'h025  // B08 无符号比较，rj < rk 时写 1

// 12 位立即数型：inst[31:22]，立即数字段为 inst[21:10]。
`define OP_ADDI_W    10'h00A  // A03 加法，立即数符号扩展
`define OP_LD_W      10'h0A2  // B02 从 rj 加有符号字节偏移处读一个字到 rd
`define OP_ST_W      10'h0A6  // B03 地址算法同上，rd 提供待写数据
`define OP_ANDI      10'h00D  // B09 立即数按位与，以下三条逻辑立即数均零扩展
`define OP_ORI       10'h00E  // B10 立即数按位或
`define OP_XORI      10'h00F  // B11 立即数按位异或

// 高位立即数型：inst[31:25]。
`define OP_LU12I_W   7'h0A    // B01 将 inst[24:5] 放入结果高 20 位，低 12 位补零

// 分支与跳转：inst[31:26]。编码偏移以字为单位，左移两位换算为字节。
`define OP_BEQ       6'h16    // B04 rj 与 rd 相等时跳转
`define OP_BNE       6'h17    // B05 rj 与 rd 不等时跳转
`define OP_B         6'h14    // B06 无条件跳转，偏移字段按 {inst[9:0], inst[25:10]} 拼接
`define OP_JIRL      6'h13    // B12 以 rj 为基址跳转，将 PC+4 写入 rd

// 译码器输出的内部运算控制码。加法、加载和存储共用 ALU_ADD。
`define ALU_ADD      4'h0
`define ALU_SUB      4'h1
`define ALU_AND      4'h2
`define ALU_OR       4'h3
`define ALU_XOR      4'h4
`define ALU_NOR      4'h5
`define ALU_SLT      4'h6
`define ALU_SLTU     4'h7
`define ALU_SLL      4'h8
`define ALU_SRL      4'h9
`define ALU_SRA      4'hA
`define ALU_PASS_B   4'hB
`define ALU_MUL      4'hC    // 选择迭代乘法，结果由独立乘除单元提供
`define ALU_DIV      4'hD    // 选择迭代除法，E 和 F 保留

// 写回选择只决定数据来源，实际写入还受写使能和目的寄存器编号控制。
`define WB_ALU       2'd0    // 执行结果，含乘除结果
`define WB_MEM       2'd1    // ld.w 读回的数据
`define WB_PC4       2'd2    // jirl 的返回地址

// 分支类型供跳转逻辑使用。NONE 表示顺序执行。
`define BR_NONE      3'd0
`define BR_BEQ       3'd1
`define BR_BNE       3'd2
`define BR_B         3'd3
`define BR_JIRL      3'd4
// 旧版预留值，V2 的 24 条指令不使用这两项。
`define BR_BLT       3'd5
`define BR_BGE       3'd6

// 单周期基线的字节地址范围，LAST 包含末字节。
`define RESET_PC     32'h0000_0000
`define IMEM_BASE    32'h0000_0000
`define IMEM_LAST    32'h0000_03FF
`define DMEM_BASE    32'h1000_0000
`define DMEM_LAST    32'h1000_03FF

// 内存映射外设和自测状态。失败时将 TEST_FAIL 与失败编号按位或。
`define MMIO_LED     32'h1FFF_0000
`define MMIO_DISPLAY 32'h1FFF_0004
`define MMIO_STATUS  32'h1FFF_0008
`define TEST_RUNNING 32'h0000_0000
`define TEST_PASS    32'h0000_0001
`define TEST_FAIL    32'h8000_0000
`define SELF_LOOP    32'h5000_0000

`endif

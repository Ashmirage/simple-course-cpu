`timescale 1ns / 1ps
`include "cpu_defs.vh"

// 单周期核心。沿着 PC、译码、读寄存器、运算、写回的顺序追踪一条指令。
module cpu_core (
    input  wire        clk, reset, enable,

    // 取指接口：PC 送往 ROM，机器码从 imem_rdata 返回。
    output wire [31:0] imem_addr,
    input  wire [31:0] imem_rdata,
    input  wire        imem_error,

    // 数据接口：写选通的每一位对应一个字节。
    output wire        dmem_en,
    output wire [ 3:0] dmem_wstrb,
    output wire [31:0] dmem_addr, dmem_wdata,
    input  wire [31:0] dmem_rdata,
    input  wire        dmem_error,

    // 故障与调试接口，可在仿真中按提交沿追踪指令。
    output reg         fault,
    output wire        debug_commit,
    output wire [31:0] debug_pc, debug_inst,
    output wire        debug_wen,
    output wire [ 4:0] debug_wnum,
    output wire [31:0] debug_wdata
);

    // 译码控制信号、寄存器编号和数据通路。
    wire valid, reg_we, use_imm, mem_en, mem_we;
    wire [4:0] raddr1, raddr2, waddr;
    wire [3:0] alu_op;
    wire [1:0] wb_sel;
    wire [2:0] br_type;
    wire [31:0] imm, br_offset, rdata1, rdata2, alu_result, pc;

    // 只有运行中且无错误的指令才能提交。存储和分支也会提交。
    wire running = enable && !reset && !fault;
    wire bad = imem_error || !valid || (mem_en && dmem_error);
    wire commit = running && !bad;

    // 无条件跳转直接取目标地址，条件分支比较两个读口的值。
    wire taken = (br_type == `BR_B) ||
                 ((br_type == `BR_BEQ) && (rdata1 == rdata2)) ||
                 ((br_type == `BR_BNE) && (rdata1 != rdata2));
    wire [31:0] next_pc = taken ? pc + br_offset : pc + 32'd4;

    // 加载写回内存数据，普通运算写回 ALU 结果，PC+4 留给链接指令。
    wire [31:0] wb_data = (wb_sel == `WB_MEM) ? dmem_rdata :
                          (wb_sel == `WB_PC4) ? pc + 32'd4 :
                                                alu_result;

    // 故障在上升沿锁存，复位后才能恢复执行。
    always @(posedge clk)
        if (reset) fault <= 0;
        else if (running && bad) fault <= 1;

    // 提交时更新 PC。暂停或出错时保持当前指令地址。
    pc_reg u_pc (
        .clk    (clk),
        .reset  (reset),
        .enable (commit),
        .next_pc(next_pc),
        .pc     (pc)
    );

    // 源使用标志留给流水线冒险检测，单周期版本暂时空接。
    decoder u_decoder (
        .inst     (imem_rdata),
        .valid    (valid),
        .raddr1   (raddr1),
        .raddr2   (raddr2),
        .src1_used(),
        .src2_used(),
        .waddr    (waddr),
        .reg_we   (reg_we),
        .alu_op   (alu_op),
        .use_imm  (use_imm),
        .imm      (imm),
        .mem_en   (mem_en),
        .mem_we   (mem_we),
        .wb_sel   (wb_sel),
        .br_type  (br_type),
        .br_offset(br_offset)
    );

    // 双口组合读，上升沿写。reg_we 表示写意图，commit 决定本拍能否写入。
    regfile u_regfile (
        .clk   (clk),
        .reset (reset),
        .raddr1(raddr1),
        .raddr2(raddr2),
        .rdata1(rdata1),
        .rdata2(rdata2),
        .we    (commit && reg_we),
        .waddr (waddr),
        .wdata (wb_data)
    );

    // 访存时 ALU 计算基址加偏移量，第二读口仍保留待存的数据。
    alu32 u_alu (
        .a     (rdata1),
        .b     (use_imm ? imm : rdata2),
        .op    (alu_op),
        .result(alu_result)
    );

    // 例如 PC=60 的 st.w 将 r6 写到 r1+8，四个字节同时写入。
    assign dmem_en = running && valid && !imem_error && mem_en;
    assign dmem_wstrb = (dmem_en && mem_we) ? 4'b1111 : 4'b0000;
    assign dmem_addr = alu_result;
    assign dmem_wdata = rdata2;
    assign imem_addr = pc;

    // debug_wen 只记录实际写入，写 r0 的指令仍可提交。
    assign debug_commit = commit;
    assign debug_pc = pc;
    assign debug_inst = imem_rdata;
    assign debug_wen = commit && reg_we && (waddr != 0);
    assign debug_wnum = waddr;
    assign debug_wdata = wb_data;
endmodule

// 程序计数器, 保存当前执行的指令地址
`timescale 1ns / 1ps
`include "cpu_defs.vh"

module pc_reg (
    input  wire        clk,
    input  wire        reset,
    input  wire        enable,
    input  wire [31:0] next_pc,
    output reg  [31:0] pc
);

    // 同步复位优先。使能为低时，寄存器保留原地址。
    always @(posedge clk) begin
        if (reset) pc <= `RESET_PC;
        else if (enable) pc <= next_pc;
    end
endmodule

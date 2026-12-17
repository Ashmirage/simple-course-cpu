`timescale 1ns / 1ps

// 每个 EX 源各实例化一次。关闭前递只关闭 EX 选择器，ID 的同拍旁路始终保留。
module a_forward #(parameter integer FWD_EN = 1) (
    input  wire        active, mem_writer, mem_load, wb_writer,
    input  wire [4:0]  rs, mem_rd, wb_rd,
    input  wire [31:0] snapshot, mem_value, wb_value,
    output wire [1:0]  sel,
    output wire [31:0] value
);
    wire check = FWD_EN && active && rs != 0;
    wire mem_hit = mem_writer && mem_rd == rs;
    wire wb_hit  = wb_writer  && wb_rd == rs;

    // 新加载占用同名目的时禁止退回旧 WB，正常执行由 ID 提前停一拍。
    assign sel = !check  ? 2'd0 :
                 mem_hit ? (mem_load ? 2'd0 : 2'd2) :
                 wb_hit  ? 2'd1 : 2'd0;
    assign value = sel == 2 ? mem_value : sel == 1 ? wb_value : snapshot;
endmodule

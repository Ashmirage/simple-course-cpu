`timescale 1ns / 1ps

// ID 只检查真正的源。WB 写入可以在 ID 同拍旁路，所以无需等 WB 离开。
module a_hazard #(parameter integer FWD_EN = 1) (
    input  wire       id_active, use1, use2,
    input  wire [4:0] rs1, rs2, ex_rd, mem_rd,
    input  wire       ex_writer, ex_load, mem_writer,
    output wire       stall_raw
);
    wire need_ex = ex_writer && ex_rd != 0 &&
                   ((use1 && rs1 == ex_rd) || (use2 && rs2 == ex_rd));
    wire need_mem = mem_writer && mem_rd != 0 &&
                    ((use1 && rs1 == mem_rd) || (use2 && rs2 == mem_rd));

    // 判定下一拍的 EX 是否拿得到数据。加载在 EX 只算出了地址。
    assign stall_raw = id_active && (FWD_EN ? (need_ex && ex_load)
                                             : (need_ex || need_mem));
endmodule

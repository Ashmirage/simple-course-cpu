`timescale 1ns / 1ps
// 译码阶段只看当前指令和地址。执行阶段再根据真实操作数核对预测。
module b_next_pc #(
    parameter integer PRED_BACK  = 1, // 条件分支向低地址跳转时预测成立
    parameter integer EARLY_JUMP = 1  // 提前计算 b 和 bl 的目标
)(
    input  wire [31:0] pc,
    input  wire [31:0] inst,
    output reg  [31:0] pred_pc
);
    localparam [5:0] OP_BEQZ = 6'h10, OP_BNEZ = 6'h11,
                     OP_B    = 6'h14, OP_BL   = 6'h15,
                     OP_BEQ  = 6'h16, OP_BNE  = 6'h17,
                     OP_BLT  = 6'h18, OP_BGE  = 6'h19,
                     OP_BLTU = 6'h1a, OP_BGEU = 6'h1b;

    // 按指令格式拼接偏移量，符号扩展并乘 4，换算为字节。
    wire [31:0] offset16 = {{14{inst[25]}}, inst[25:10], 2'b00};
    wire [31:0] offset21 = {{9{inst[4]}}, inst[4:0], inst[25:10], 2'b00};
    wire [31:0] offset26 = {{4{inst[9]}}, inst[9:0], inst[25:10], 2'b00};

    always @(*) begin
        pred_pc = pc + 32'd4;
        case (inst[31:26])
            OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU:
                if (PRED_BACK && offset16[31])
                    pred_pc = pc + offset16;
            OP_BEQZ, OP_BNEZ:
                if (PRED_BACK && offset21[31])
                    pred_pc = pc + offset21;
            OP_B, OP_BL:
                if (EARLY_JUMP)
                    pred_pc = pc + offset26;
            // jirl 的目标依赖寄存器，和普通指令一样先选顺序地址。
            default: pred_pc = pc + 32'd4;
        endcase
    end
endmodule

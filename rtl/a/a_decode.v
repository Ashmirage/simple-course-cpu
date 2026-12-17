`timescale 1ns / 1ps
`include "cpu_defs.vh"

// A01～A21。hit 只表示指令归属，乘除还要交给独立单元。
module a_decode (
    input  wire [31:0] inst,
    output reg         hit, long_op, use_imm,
    output wire        use1, use2, we,
    output wire [4:0]  rs1, rs2, rd,
    output reg  [3:0]  op,
    output reg  [31:0] imm
);
    assign we   = hit;
    assign use1 = hit;
    assign use2 = hit && !use_imm;
    assign rs1  = use1 ? inst[9:5] : 0;
    assign rs2  = use2 ? inst[14:10] : 0;
    assign rd   = hit ? inst[4:0] : 0;

    always @* begin
        hit = 1;
        long_op = 0;
        use_imm = 0;
        imm = 0;
        op = `ALU_ADD;
        case (inst[31:22])
            `OP_ADDI_W, `OP_SLTI, `OP_SLTUI: begin
                // 三条都按有符号数扩展，比较时才区分有无符号。
                use_imm = 1;
                imm = {{20{inst[21]}}, inst[21:10]};
                if (inst[31:22] == `OP_SLTI)  op = `ALU_SLT;
                if (inst[31:22] == `OP_SLTUI) op = `ALU_SLTU;
            end
            default: begin
                case (inst[31:15])
                    `OP_ADD_W: op = `ALU_ADD;
                    `OP_SUB_W: op = `ALU_SUB;
                    `OP_AND:   op = `ALU_AND;
                    `OP_OR:    op = `ALU_OR;
                    `OP_XOR:   op = `ALU_XOR;
                    `OP_NOR:   op = `ALU_NOR;
                    `OP_SLT:   op = `ALU_SLT;
                    `OP_SLTU:  op = `ALU_SLTU;
                    `OP_SLL_W: op = `ALU_SLL;
                    `OP_SRL_W: op = `ALU_SRL;
                    `OP_SRA_W: op = `ALU_SRA;
                    `OP_SLLI_W, `OP_SRLI_W, `OP_SRAI_W: begin
                        // 移位量占用 rk 位段，关闭第二源，避免虚假的加载等待。
                        use_imm = 1;
                        imm = {27'b0, inst[14:10]};
                        case (inst[31:15])
                            `OP_SLLI_W: op = `ALU_SLL;
                            `OP_SRLI_W: op = `ALU_SRL;
                            default:    op = `ALU_SRA;
                        endcase
                    end
                    `OP_MUL_W, `OP_MULH_W: begin
                        long_op = 1;
                        op = `ALU_MUL;
                    end
                    `OP_DIV_W, `OP_MOD_W: begin
                        long_op = 1;
                        op = `ALU_DIV;
                    end
                    default: hit = 0;
                endcase
            end
        endcase
    end
endmodule

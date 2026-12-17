`timescale 1ns / 1ps
`include "cpu_defs.vh"

// b 已由核心在前递值和立即数之间选好，两类移位共用同一套运算逻辑。
module a_execute (
    input  wire [31:0] a, b,
    input  wire [3:0]  op,
    output reg  [31:0] result
);
    wire [31:0] base_result;
    alu32 u_base (.a(a), .b(b), .op(op), .result(base_result));

    always @* begin
        case (op)
            `ALU_NOR:  result = ~(a | b);
            // 比较得到 1 位布尔值，高 31 位固定写零。
            `ALU_SLT:  result = {31'b0, $signed(a) < $signed(b)};
            `ALU_SLTU: result = {31'b0, a < b};
            // 字长为 32，移位量只取低 5 位。算术右移用最高位补齐。
            `ALU_SLL:  result = a << b[4:0];
            `ALU_SRL:  result = a >> b[4:0];
            `ALU_SRA:  result = $signed(a) >>> b[4:0];
            default:   result = base_result;
        endcase
    end
endmodule

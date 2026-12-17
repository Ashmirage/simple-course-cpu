`timescale 1ns / 1ps
// B 组无符号乘除法单元。启动后只使用内部寄存器中的操作数。
module b_muldiv (
    input  wire        clk,
    input  wire        reset,
    input  wire        enable,
    input  wire        cancel,
    input  wire        start,
    input  wire [31:0] inst,
    input  wire [31:0] src1,
    input  wire [31:0] src2,
    input  wire        accept,
    output reg         busy,
    output reg         done,
    output reg  [31:0] result
);
    localparam [16:0] OP_MULH_WU = 17'h03A,
                      OP_DIV_WU  = 17'h042,
                      OP_MOD_WU  = 17'h043;

    reg [16:0] op;
    reg [31:0] divisor;
    reg [31:0] quotient;  // 初值为被除数，逐位移出被除数、移入商
    reg [31:0] remainder;
    reg [4:0] round;      // 从 0 数到 31，共 32 轮

    // 乘法复用启动时锁存的两个操作数，完整乘积为 64 位。
    wire [63:0] product = quotient * divisor;

    // 二进制竖式除法。多留一位，避免左移时丢掉最高位。
    wire [32:0] trial = {remainder, quotient[31]};
    wire enough = trial >= {1'b0, divisor};
    wire [32:0] reduced = enough ? trial - {1'b0, divisor} : trial;
    wire [31:0] next_q = {quotient[30:0], enough};

    always @(posedge clk) begin
        // 即使正在暂停，复位或取消也必须丢弃旧任务。
        if (reset || cancel) begin
            busy <= 0;
            done <= 0;
            result <= 0;
            op <= 0;
            divisor <= 0;
            quotient <= 0;
            remainder <= 0;
            round <= 0;
        end else if (enable) begin
            if (done) begin
                // 未接收时保持结果，不能被新任务覆盖。
                if (accept)
                    done <= 0;
            end else if (busy) begin
                if (op == OP_MULH_WU) begin
                    result <= product[63:32];
                    busy <= 0;
                    done <= 1;
                end else if (divisor == 0) begin
                    // 项目约定：除零时商全为 1，余数为原被除数。
                    result <= (op == OP_DIV_WU) ? 32'hFFFFFFFF : quotient;
                    busy <= 0;
                    done <= 1;
                end else begin
                    quotient <= next_q;
                    remainder <= reduced[31:0];
                    if (round == 31) begin
                        // 最后一轮直接取本轮新值，寄存器中仍是上一轮的值。
                        result <= (op == OP_DIV_WU) ? next_q : reduced[31:0];
                        busy <= 0;
                        done <= 1;
                    end else begin
                        round <= round + 5'd1;
                    end
                end
            end else if (start) begin
                case (inst[31:15])
                    OP_MULH_WU, OP_DIV_WU, OP_MOD_WU: begin
                        op <= inst[31:15];
                        quotient <= src1;
                        divisor <= src2;
                        remainder <= 0;
                        round <= 0;
                        busy <= 1;
                    end
                    default: busy <= 0; // 忽略不属于本模块的指令
                endcase
            end
        end
        // enable 为 0 时，所有寄存器保持不变。
    end
endmodule

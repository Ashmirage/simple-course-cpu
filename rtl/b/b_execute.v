`timescale 1ns / 1ps

// 执行阶段：计算本条指令的结果和真实的下一条指令地址。
module b_execute (
    input  wire [31:0] pc,        // 当前执行指令的地址
    input  wire [31:0] inst,      // 与 pc 对应的机器码
    input  wire [31:0] src1,      // 前递后的第一个源寄存器值
    input  wire [31:0] src2,      // 前递后的第二个源寄存器值
    output reg  [31:0] result,    // 单拍结果、访存地址或链接地址
    output reg  [31:0] actual_pc  // 执行后实际应访问的下一条指令地址
);
    localparam [6:0] OP_LU12I_W   = 7'h0A;
    localparam [6:0] OP_PCADDU12I = 7'h0E;

    localparam [9:0] OP_ANDI = 10'h00D;
    localparam [9:0] OP_ORI  = 10'h00E;
    localparam [9:0] OP_XORI = 10'h00F;
    localparam [9:0] OP_LD_W = 10'h0A2;
    localparam [9:0] OP_ST_W = 10'h0A6;

    localparam [5:0] OP_JIRL = 6'h13;
    localparam [5:0] OP_B    = 6'h14;
    localparam [5:0] OP_BL   = 6'h15;
    localparam [5:0] OP_BEQZ = 6'h10;  // 等于零
    localparam [5:0] OP_BNEZ = 6'h11;  // 不等于零
    localparam [5:0] OP_BEQ  = 6'h16;  // 相等
    localparam [5:0] OP_BNE  = 6'h17;  // 不相等
    localparam [5:0] OP_BLT  = 6'h18;  // 有符号小于
    localparam [5:0] OP_BGE  = 6'h19;  // 有符号大于等于
    localparam [5:0] OP_BLTU = 6'h1A;  // 无符号小于
    localparam [5:0] OP_BGEU = 6'h1B;  // 无符号大于等于

    // 取出 20 位立即数，右侧拼接 12 个零，得到完整的 32 位数。
    wire [31:0] high_imm = {inst[24:5], 12'b0};

    // 同一段 12 位立即数，逻辑运算在高位补零，访存偏移在高位复制符号位。
    wire [31:0] logic_imm  = {20'b0, inst[21:10]};
    wire [31:0] mem_offset = {{20{inst[21]}}, inst[21:10]};

    // 分支偏移以指令为单位。末尾补两个零，换算成字节偏移。
    wire [31:0] offset16 = {{14{inst[25]}}, inst[25:10], 2'b00};
    // 判零分支的偏移分成两段，高 5 位在指令低端，符号位是 inst[4]。
    wire [31:0] offset21 = {{9{inst[4]}}, inst[4:0], inst[25:10], 2'b00};
    // b 和 bl 把偏移量高 10 位放在指令最低端，符号位是 inst[9]。
    wire [31:0] offset26 = {{4{inst[9]}}, inst[9:0], inst[25:10], 2'b00};
    wire [31:0] pc_plus4 = pc + 32'd4;
    wire [5:0] op6 = inst[31:26];
    wire zero_branch = (op6 == OP_BEQZ) || (op6 == OP_BNEZ);
    wire [31:0] branch_offset = zero_branch ? offset21 : offset16;
    reg branch_taken;

    // 两个输入默认是无符号数。比较有符号数时，两边都按补码解释。
    always @(*) begin
        case (op6)
            OP_BEQ:  branch_taken = (src1 == src2);
            OP_BNE:  branch_taken = (src1 != src2);
            OP_BLT:  branch_taken = ($signed(src1) <  $signed(src2));
            OP_BGE:  branch_taken = ($signed(src1) >= $signed(src2));
            OP_BLTU: branch_taken = (src1 <  src2);
            OP_BGEU: branch_taken = (src1 >= src2);
            OP_BEQZ: branch_taken = (src1 == 32'd0);
            OP_BNEZ: branch_taken = (src1 != 32'd0);
            default: branch_taken = 1'b0;
        endcase
    end

    always @(*) begin
        // 条件分支按比较结果选地址。无条件跳转在下面单独处理。
        actual_pc = branch_taken ? (pc + branch_offset) : pc_plus4;

        case (inst[31:25])
            OP_LU12I_W:   result = high_imm;
            OP_PCADDU12I: result = pc + high_imm; // 基准是当前 pc
            default: begin
                case (inst[31:22])
                    OP_ANDI: result = src1 & logic_imm; // 提取指定位
                    OP_ORI:  result = src1 | logic_imm; // 将指定位设为 1
                    OP_XORI: result = src1 ^ logic_imm; // 翻转指定位

                    // 偏移量单位为字节。存储数据 src2 由核心另行传到访存阶段。
                    OP_LD_W, OP_ST_W: result = src1 + mem_offset;
                    default: result = 32'd0;
                endcase
            end
        endcase

        // 目标地址送往取指控制，链接地址送往寄存器写回。
        case (op6)
            OP_B, OP_BL: begin
                actual_pc = pc + offset26;
                result = (op6 == OP_BL) ? pc_plus4 : 32'd0;
            end
            OP_JIRL: begin
                // 即使源和目的同号，也用写回前的源值计算目标。
                actual_pc = src1 + offset16;
                result = pc_plus4;
            end
            default: begin
                // 其他指令沿用上面算出的地址和结果。
            end
        endcase
    end
endmodule

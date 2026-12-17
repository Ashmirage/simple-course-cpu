`timescale 1ns / 1ps

// 译码阶段：识别 B 负责的指令，告诉流水线需要读取和写回哪些寄存器。
module b_decode (
    input  wire [31:0] inst,    // 当前指令的 32 位机器码
    output reg         hit,     // 命中 B 的指令时置 1，未命中时所有输出清零

    // 读 r0 也算使用源寄存器，不能只根据编号判断是否需要读取。
    output reg         use1,    // 是否使用第一个源寄存器
    output reg         use2,    // 是否使用第二个源寄存器
    output reg  [4:0]  rs1,     // 第一个源寄存器编号
    output reg  [4:0]  rs2,     // 第二个源寄存器编号

    output reg         we,      // 指令是否要求写回寄存器，核心会屏蔽对 r0 的写入
    output reg  [4:0]  rd,      // 目标寄存器编号

    output reg         load,    // 从内存读取数据
    output reg         store,   // 向内存写入数据
    output reg         long_op  // mulh.wu、div.wu、mod.wu 交给乘除法单元，等待结果
);
    // 高位立即数指令：7 位操作码 + 20 位立即数 + 5 位目标寄存器编号。
    localparam [6:0] OP_LU12I_W  = 7'h0A;
    localparam [6:0] OP_PCADDU12I = 7'h0E;

    // 逻辑立即数和访存指令共用 10 位操作码格式。
    localparam [9:0] OP_ANDI = 10'h00D;
    localparam [9:0] OP_ORI  = 10'h00E;
    localparam [9:0] OP_XORI = 10'h00F;
    localparam [9:0] OP_LD_W = 10'h0A2;
    localparam [9:0] OP_ST_W = 10'h0A6;

    // 跳转和条件分支由高 6 位识别。
    localparam [5:0] OP_JIRL = 6'h13;  // 寄存器间接跳转并链接
    localparam [5:0] OP_B    = 6'h14;  // 直接跳转
    localparam [5:0] OP_BL   = 6'h15;  // 直接跳转并链接
    localparam [5:0] OP_BEQZ = 6'h10;  // 等于零
    localparam [5:0] OP_BNEZ = 6'h11;  // 不等于零
    localparam [5:0] OP_BEQ  = 6'h16;  // 相等
    localparam [5:0] OP_BNE  = 6'h17;  // 不相等
    localparam [5:0] OP_BLT  = 6'h18;  // 有符号小于
    localparam [5:0] OP_BGE  = 6'h19;  // 有符号大于等于
    localparam [5:0] OP_BLTU = 6'h1A;  // 无符号小于
    localparam [5:0] OP_BGEU = 6'h1B;  // 无符号大于等于

    // 三寄存器格式：高 17 位为操作码，低 15 位依次为 rk、rj、rd。
    localparam [16:0] OP_MULH_WU = 17'h03A;
    localparam [16:0] OP_DIV_WU  = 17'h042;
    localparam [16:0] OP_MOD_WU  = 17'h043;

    always @(*) begin
        // 每次译码先给出默认值，避免沿用上一条指令的控制信号。
        hit     = 1'b0;
        use1    = 1'b0;
        use2    = 1'b0;
        rs1     = 5'd0;
        rs2     = 5'd0;
        we      = 1'b0;
        rd      = 5'd0;
        load    = 1'b0;
        store   = 1'b0;
        long_op = 1'b0;

        case (inst[31:26])
            OP_B: begin
                // 目标由 PC 和偏移量确定，不读写通用寄存器。
                hit = 1'b1;
            end
            OP_BL: begin
                // 返回地址 PC + 4 固定写入 r1，低 5 位属于偏移量。
                hit = 1'b1;
                we  = 1'b1;
                rd  = 5'd1;
            end
            OP_JIRL: begin
                // 用 rj 的旧值计算目标。即使 rd 与 rj 相同也要读 rj。
                hit  = 1'b1;
                use1 = 1'b1;
                rs1  = inst[9:5];
                // PC + 4 写入 rd。返回时常用 rd = r0，由核心屏蔽写入。
                we   = 1'b1;
                rd   = inst[4:0];
            end
            OP_BEQ, OP_BNE, OP_BLT, OP_BGE, OP_BLTU, OP_BGEU: begin
                // 两个寄存器都要读取。低 5 位提供第二个源编号，不写回。
                hit  = 1'b1;
                use1 = 1'b1;
                rs1  = inst[9:5];
                use2 = 1'b1;
                rs2  = inst[4:0];
            end
            OP_BEQZ, OP_BNEZ: begin
                // 与常数 0 比较。低 5 位属于跳转偏移量，不读第二个源。
                hit  = 1'b1;
                use1 = 1'b1;
                rs1  = inst[9:5];
            end
            default: begin
                if (inst[31:15] == OP_MULH_WU ||
                    inst[31:15] == OP_DIV_WU  ||
                    inst[31:15] == OP_MOD_WU) begin
                    // 两个源都要读。除法和取余中 rj 是被除数，rk 是除数。
                    hit     = 1'b1;
                    use1    = 1'b1;
                    rs1     = inst[9:5];
                    use2    = 1'b1;
                    rs2     = inst[14:10];
                    we      = 1'b1;
                    rd      = inst[4:0];
                    // 仅标记长运算，启动和接收由执行阶段控制。
                    long_op = 1'b1;
                end else if (inst[31:25] == OP_LU12I_W || inst[31:25] == OP_PCADDU12I) begin
                    // 两条都不读通用寄存器。pcaddu12i 使用的 PC 由流水线单独提供。
                    hit = 1'b1;
                    we  = 1'b1;
                    rd  = inst[4:0];
                end else begin
                    case (inst[31:22])
                        OP_ANDI, OP_ORI, OP_XORI: begin
                            // 第二个操作数是指令中的立即数，只需要读取 rj。
                            hit  = 1'b1;
                            use1 = 1'b1;
                            rs1  = inst[9:5];
                            we   = 1'b1;
                            rd   = inst[4:0];
                        end
                        OP_LD_W: begin
                            // ld.w：只读基址寄存器，低 5 位指定接收数据的寄存器。
                            hit  = 1'b1;
                            use1 = 1'b1;
                            rs1  = inst[9:5];
                            we   = 1'b1;
                            rd   = inst[4:0];
                            load = 1'b1;
                        end
                        OP_ST_W: begin
                            // st.w：读取基址和待存数据，低 5 位指定第二个源寄存器。
                            hit   = 1'b1;
                            use1  = 1'b1;
                            rs1   = inst[9:5];
                            use2  = 1'b1;
                            rs2   = inst[4:0];
                            store = 1'b1;
                        end
                        default: begin
                            // 未识别的指令保持默认输出。
                        end
                    endcase
                end
            end
        endcase
    end
endmodule

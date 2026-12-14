`timescale 1ns / 1ps

// 译码器模块

`include "cpu_defs.vh"

module decoder (
    input wire [31:0] inst,

    output reg valid,

    output reg [4:0] raddr1,
    output reg [4:0] raddr2,
    output reg       src1_used,
    output reg       src2_used,

    output reg [4:0] waddr,
    output reg       reg_we,

    output reg [ 3:0] alu_op,
    output reg        use_imm,
    output reg [31:0] imm,

    output reg mem_en,
    output reg mem_we,

    output reg [1:0] wb_sel,

    output reg [ 2:0] br_type,
    output reg [31:0] br_offset
);

    always @(*) begin

        // 先给所有输出默认值。未识别的指令保持无效，避免组合逻辑产生锁存器。
        valid = 1'b0;

        raddr1 = 5'd0;
        raddr2 = 5'd0;
        src1_used = 1'b0;
        src2_used = 1'b0;

        waddr = 5'd0;
        reg_we = 1'b0;

        alu_op = `ALU_ADD;
        use_imm = 1'b0;
        imm = 32'd0;

        mem_en = 1'b0;
        mem_we = 1'b0;

        wb_sel = `WB_ALU;

        br_type = `BR_NONE;
        br_offset = 32'd0;

        // 算术和逻辑指令共用 rj 和 rd。寄存器型再读 rk，立即数型只读 rj。
        if (inst[31:15] == 17'h20 || inst[31:15] == 17'h22 || inst[31:15] == 17'h29 ||
            inst[31:15] == 17'h2a || inst[31:15] == 17'h2b || inst[31:22] == 10'h00a) begin
            valid = 1;
            raddr1 = inst[9:5];
            src1_used = 1;
            waddr = inst[4:0];
            reg_we = 1;

            // addi.w 将 12 位立即数的符号位复制到高 20 位。
            if (inst[31:22] == 10'h00a) begin
                use_imm = 1;
                imm = {{20{inst[21]}}, inst[21:10]};
            end else begin
                raddr2 = inst[14:10];
                src2_used = 1;
            end

            // 把指令操作码转换成内部控制码。例如 sub.w 的 17'h22 对应 ALU_SUB。
            case (inst[31:15])
                17'h22:  alu_op = `ALU_SUB;
                17'h29:  alu_op = `ALU_AND;
                17'h2a:  alu_op = `ALU_OR;
                17'h2b:  alu_op = `ALU_XOR;
                default: alu_op = `ALU_ADD;
            endcase
        end else if (inst[31:26] == 6'b010100) begin
            valid = 1;

            // b 的偏移量分成两段存放，拼接并左移两位得到字节偏移。
            br_type = `BR_B;
            br_offset = {{4{inst[9]}}, inst[9:0], inst[25:10], 2'b00};
        end else if (inst[31:26] == 6'b010110 || inst[31:26] == 6'b010111) begin
            valid = 1;
            raddr1 = inst[9:5];
            raddr2 = inst[4:0];
            src1_used = 1;
            src2_used = 1;

            // beq 和 bne 读取 rj、rd 两个寄存器进行比较。
            br_type = (inst[31:26] == 6'b010110) ? `BR_BEQ : `BR_BNE;
            br_offset = {{14{inst[25]}}, inst[25:10], 2'b00};
        end else if (inst[31:25] == 7'b0001010) begin
            valid = 1'b1;

            waddr = inst[4:0];
            reg_we = 1'b1;

            // lu12i.w 把立即数放在高 20 位，低 12 位补零。
            alu_op = `ALU_PASS_B;
            use_imm = 1'b1;
            imm = {inst[24:5], 12'b0};

            wb_sel = `WB_ALU;
        end else if (inst[31:22] == 10'b0010100110) begin
            // st.w 用 rj 算地址，rd 是要写入内存的数据来源。
            valid = 1'b1;

            raddr1 = inst[9:5];
            src1_used = 1'b1;

            raddr2 = inst[4:0];
            src2_used = 1'b1;

            waddr = 5'd0;
            reg_we = 1'b0;

            alu_op = `ALU_ADD;
            use_imm = 1'b1;

            imm = {{20{inst[21]}}, inst[21:10]};

            mem_en = 1'b1;
            mem_we = 1'b1;
        end else if (inst[31:22] == 10'b0010100010) begin
            // ld.w 用 rj 加有符号偏移量算地址，读回的数据写入 rd。
            valid = 1'b1;

            raddr1 = inst[9:5];
            src1_used = 1'b1;

            raddr2 = 5'd0;
            src2_used = 1'b0;

            waddr = inst[4:0];
            reg_we = 1'b1;

            alu_op = `ALU_ADD;
            use_imm = 1'b1;

            imm = {{20{inst[21]}}, inst[21:10]};

            mem_en = 1'b1;
            mem_we = 1'b0;

            wb_sel = `WB_MEM;
        end
    end
endmodule

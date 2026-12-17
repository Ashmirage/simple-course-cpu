`timescale 1ns / 1ps
// 机器码和预期值独立列出，不引用 DUT 操作码宏。连续发射并核对每次 WB。
module tb_a_arith;
    reg clk = 0, reset = 1;
    always #5 clk = ~clk;
    reg [31:0] rom[0:63], expected[0:63];
    integer total = 0, retired = 0, cycles = 0;
    wire [31:0] pc, wb_pc, wb_inst, result;
    wire [4:0] dest;
    wire fault, commit, wen, en;
    wire [31:0] inst = pc < total*4 ? rom[pc[7:2]] : 32'h50000000;
    cpu_core dut (
        .clk(clk), .reset(reset), .enable(1'b1), .fault(fault),
        .imem_addr(pc), .imem_rdata(inst), .imem_error(1'b0),
        .dmem_en(en), .dmem_rdata(32'b0), .dmem_error(1'b0),
        .debug_commit(commit), .debug_pc(wb_pc), .debug_inst(wb_inst),
        .debug_wen(wen), .debug_wnum(dest), .debug_wdata(result)
    );

    task check_word;
        input [31:0] code, value;
        begin
            rom[total] = code;
            expected[total] = value;
            total = total + 1;
        end
    endtask

    reg [31:0] probe;
    wire hit, long_op, use2;
    wire [4:0] rs2;
    a_decode decoder_test (.inst(probe), .hit(hit), .long_op(long_op),
                           .use2(use2), .rs2(rs2));
    task ownership;
        input [31:0] code;
        input is_long;
        begin
            probe = code;
            #1;
            if (hit !== is_long || long_op !== is_long)
                $fatal(1, "decode ownership %h", code);
        end
    endtask

    initial begin
        check_word(32'h02800401, 32'h00000001); // addi.w r1,r0,1
        check_word(32'h0040b422, 32'h00002000); // slli.w r2,r1,13
        check_word(32'h02880042, 32'h00002200); // addi.w r2,r2,512
        check_word(32'h029fa803, 32'h000007ea); // addi.w r3,r0,2026
        check_word(32'h00100c44, 32'h000029ea); // add.w r4,r2,r3
        check_word(32'h00110805, 32'hffffde00); // sub.w r5,r0,r2
        check_word(32'h00110866, 32'hffffe5ea); // sub.w r6,r3,r2
        check_word(32'h00148c47, 32'h00000200); // and r7,r2,r3
        check_word(32'h00150c48, 32'h000027ea); // or r8,r2,r3
        check_word(32'h00158c49, 32'h000025ea); // xor r9,r2,r3
        check_word(32'h00140c4a, 32'hffffd815); // nor r10,r2,r3
        check_word(32'h0017044b, 32'h00004400); // sll.w r11,r2,r1
        check_word(32'h001784ac, 32'h7fffef00); // srl.w r12,r5,r1
        check_word(32'h001804ad, 32'hffffef00); // sra.w r13,r5,r1
        check_word(32'h0040fc2e, 32'h80000000); // slli.w r14,r1,31
        check_word(32'h0044fdcf, 32'h00000001); // srli.w r15,r14,31
        check_word(32'h0048fdd0, 32'hffffffff); // srai.w r16,r14,31
        check_word(32'h00120a11, 32'h00000001); // slt r17,r16,r2
        check_word(32'h00128a12, 32'h00000000); // sltu r18,r16,r2
        check_word(32'h023ffc53, 32'h00000000); // slti r19,r2,-1
        check_word(32'h027ffc54, 32'h00000001); // sltui r20,r2,-1
        check_word(32'h02808015, 32'h00000020); // addi.w r21,r0,32
        check_word(32'h00175456, 32'h00002200); // sll.w r22,r2,r21
        check_word(32'h0017d4b6, 32'hffffde00); // srl.w r22,r5,r21
        check_word(32'h001854b6, 32'hffffde00); // sra.w r22,r5,r21
        check_word(32'h00408056, 32'h00002200); // slli.w r22,r2,0
        check_word(32'h00448056, 32'h00002200); // srli.w r22,r2,0
        check_word(32'h004880b6, 32'hffffde00); // srai.w r22,r5,0
        check_word(32'h00120856, 32'h00000000); // slt r22,r2,r2
        check_word(32'h0012c056, 32'h00000001); // sltu r22,r2,r16
        check_word(32'h022000b6, 32'h00000001); // slti r22,r5,-2048
        check_word(32'h027ffe16, 32'h00000000); // sltui r22,r16,-1
        check_word(32'h0014c056, 32'h00002200); // and r22,r2,r16
        check_word(32'h00150056, 32'h00002200); // or r22,r2,r0
        check_word(32'h00158856, 32'h00000000); // xor r22,r2,r2
        check_word(32'h00140016, 32'hffffffff); // nor r22,r0,r0
        check_word(32'h00100c40, 32'h00000000); // add.w r0,r2,r3
        check_word(32'h02bffc16, 32'hffffffff); // addi.w r22,r0,-1

        // B01～B21 不应命中，四条有符号乘除类指令只检查长操作标记。
        ownership(32'h14000000, 0); // B1
        ownership(32'h1c000000, 0); // B2
        ownership(32'h03400000, 0); // B3
        ownership(32'h03800000, 0); // B4
        ownership(32'h03c00000, 0); // B5
        ownership(32'h28800000, 0); // B6
        ownership(32'h29800000, 0); // B7
        ownership(32'h58000000, 0); // B8
        ownership(32'h5c000000, 0); // B9
        ownership(32'h60000000, 0); // B10
        ownership(32'h64000000, 0); // B11
        ownership(32'h68000000, 0); // B12
        ownership(32'h6c000000, 0); // B13
        ownership(32'h40000000, 0); // B14
        ownership(32'h44000000, 0); // B15
        ownership(32'h50000000, 0); // B16
        ownership(32'h54000000, 0); // B17
        ownership(32'h4c000000, 0); // B18
        ownership(32'h001d0000, 0); // B19
        ownership(32'h00210000, 0); // B20
        ownership(32'h00218000, 0); // B21
        ownership(32'h001c0000, 1);
        ownership(32'h001c8000, 1);
        ownership(32'h00200000, 1);
        ownership(32'h00208000, 1);
        probe = 32'h0040fc2e; // slli.w r14,r1,31，不读 r31
        #1;
        if (use2 !== 0 || rs2 !== 0) $fatal(1, "false source");
        @(negedge clk);
        reset = 0;
        repeat (60) @(posedge clk);
        $fatal(1, "timeout");
    end

    always @(posedge clk) if (!reset) begin
        cycles = cycles + 1;
        if (fault || en || dut.stall_raw) $fatal(1, "unexpected side effect");
        if (commit) begin
            // 写 r0 的指令正常提交，但调试写使能与数据必须清零。
            if (cycles != retired + 5 || wb_pc !== retired*4 ||
                wb_inst !== rom[retired] || dest !== wb_inst[4:0] ||
                wen !== (wb_inst[4:0] != 0) || result !== expected[retired])
                $fatal(1, "PC=%d inst=%h rd=%d got=%h expected=%h",
                       wb_pc, wb_inst, dest, result, expected[retired]);
            retired = retired + 1;
            if (retired == total) begin
                $display("A2 PASS: %0d commits, 17 ops, 21 B misses, 4 long tags", retired);
                $finish;
            end
        end
    end
endmodule

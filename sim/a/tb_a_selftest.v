`timescale 1ns / 1ps
`include "rom_a_check.vh"

// 第零轮正常运行，随后每轮把一条待测指令替换为写入错误常数的指令。
module tb_a_selftest;
    reg clk = 0, reset = 1;
    always #5 clk = ~clk;
    integer i, cycles;
    reg [31:0] target [0:21];
    reg [31:0] regs [0:31];
    wire [31:0] pc, raw, retired, result;
    wire [4:0] rd;
    wire commit, wen, fault, en;
    wire [31:0] inst = pc == target[i] ? 32'h02818c04 : raw; // addi.w r4,r0,99
    rom_a_check rom (.pc(pc), .inst(raw));
    cpu_core dut (
        .clk(clk), .reset(reset), .enable(!reset), .fault(fault),
        .imem_addr(pc), .imem_rdata(inst), .imem_error(1'b0),
        .dmem_en(en), .dmem_rdata(32'b0), .dmem_error(1'b0),
        .debug_commit(commit), .debug_pc(retired), .debug_wen(wen),
        .debug_wnum(rd), .debug_wdata(result)
    );
    initial begin
        target[0] = 32'hffffffff;
        target[1] = `A_LOCAL_CHECK_1;
        target[2] = `A_LOCAL_CHECK_2;
        target[3] = `A_LOCAL_CHECK_3;
        target[4] = `A_LOCAL_CHECK_4;
        target[5] = `A_LOCAL_CHECK_5;
        target[6] = `A_LOCAL_CHECK_6;
        target[7] = `A_LOCAL_CHECK_7;
        target[8] = `A_LOCAL_CHECK_8;
        target[9] = `A_LOCAL_CHECK_9;
        target[10] = `A_LOCAL_CHECK_10;
        target[11] = `A_LOCAL_CHECK_11;
        target[12] = `A_LOCAL_CHECK_12;
        target[13] = `A_LOCAL_CHECK_13;
        target[14] = `A_LOCAL_CHECK_14;
        target[15] = `A_LOCAL_CHECK_15;
        target[16] = `A_LOCAL_CHECK_16;
        target[17] = `A_LOCAL_CHECK_17;
        target[18] = `A_LOCAL_CHECK_18;
        target[19] = `A_LOCAL_CHECK_19;
        target[20] = `A_LOCAL_CHECK_20;
        target[21] = `A_LOCAL_CHECK_21;

        for (i = 0; i <= 21; i = i + 1) begin
            reset = 1;
            regs[21] = 0;
            repeat (3) @(negedge clk);
            reset = 0;
            begin : run_case
                for (cycles = 0; cycles < 2000; cycles = cycles + 1) begin
                    @(posedge clk);
                    if (fault || en) $fatal(1,"fault or memory access pc=%h",pc);
                    if (commit && wen) regs[rd] = result;
                    if (commit && (retired == `A_OK_PC || retired == `A_FAIL_PC)) begin
                        if (retired !== (i == 0 ? `A_OK_PC : `A_FAIL_PC) ||
                            regs[21] !== (i == 0 ? 21 : i))
                            $fatal(1,"case=%d exit=%h r21=%d",i,retired,regs[21]);
                        if (regs[20] !== 32'h1fff0000 || regs[22] !== 32'h10000000 ||
                            regs[23] !== 8704 || regs[24] !== 7887)
                            $fatal(1,"reserved register changed");
                        disable run_case;
                    end
                end
                $fatal(1,"timeout case=%d",i);
            end
            @(negedge clk);
        end
        $display("A6 PASS: normal and 21 injected failures");
        $finish;
    end
endmodule

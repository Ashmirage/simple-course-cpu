`timescale 1ns / 1ps
`include "program_labels.vh"

// 直接运行汇编工具生成的 ROM，防止编码表与流水线各自测试通过却无法配合。
module encoded_case #(parameter integer PERF = 0) (
    input wire clk, reset,
    output reg passed
);
    wire [31:0] pc, inst, retired, result;
    wire commit, wen, fault, en;
    wire [4:0] rd;
    integer n;
    reg [31:0] expected[0:21];
    initial begin
        n = 0;
        passed = 0;
        expected[0] = 17;       expected[1] = 8704;
        expected[2] = 13;       expected[3] = 8717;
        expected[4] = -8704;    expected[5] = 0;
        expected[6] = 8717;     expected[7] = 8717;
        expected[8] = -8718;    expected[9] = 106496;
        expected[10] = 524286;  expected[11] = -2;
        expected[12] = 32'h7fffef00; expected[13] = -4352;
        expected[14] = 1;       expected[15] = 0;
        expected[16] = 0;       expected[17] = 1;
        expected[18] = 113152;  expected[19] = -1;
        expected[20] = 669;     expected[21] = 7;
    end
    generate
        if (PERF) begin : perf_rom
            rom_perf_a rom (.pc(pc), .inst(inst));
        end else begin : individual_rom
            rom_a rom (.pc(pc), .inst(inst));
        end
    endgenerate
    cpu_core dut (
        .clk(clk), .reset(reset), .enable(!passed), .fault(fault),
        .imem_addr(pc), .imem_rdata(inst), .imem_error(1'b0),
        .dmem_en(en), .dmem_rdata(32'b0), .dmem_error(1'b0),
        .debug_commit(commit), .debug_pc(retired), .debug_wen(wen),
        .debug_wnum(rd), .debug_wdata(result)
    );
    always @(posedge clk) if (!reset && !passed) begin
        if (fault || en) $fatal(1,"unexpected fault or memory request");
        if (commit) begin
            if (retired !== n*4) $fatal(1,"wrong PC %h",retired);
            if (!PERF) begin
                if (wen !== 1 || rd !== (n == 0 ? 2 : n+1) || result !== expected[n])
                    $fatal(1,"pc=%h rd=%d result=%h",retired,rd,result);
                if (retired == `TEST_A_A_END) begin
                    if (n != 21) $fatal(1,"incomplete test");
                    passed <= 1;
                end
            end else if (retired == `PERF_A_P1_END) begin
                if (dut.u_regfile.regs[2] !== 8736 || dut.u_regfile.regs[3] !== 8712 ||
                    dut.u_regfile.regs[4] !== 8712 || dut.u_regfile.regs[5] !== 8712 ||
                    dut.u_regfile.regs[6] !== 8712) $fatal(1,"P1");
            end else if (retired == `PERF_A_P2_END) begin
                if (dut.u_regfile.regs[12] !== 0 || dut.u_regfile.regs[13] !== 13 ||
                    dut.u_regfile.regs[14] !== -8704 || dut.u_regfile.regs[15] !== 0 ||
                    dut.u_regfile.regs[16] !== -669 || dut.u_regfile.regs[17] !== -7 ||
                    dut.u_regfile.regs[18] !== -8704 || dut.u_regfile.regs[19] !== 0 ||
                    dut.u_regfile.regs[20] !== -8 || dut.u_regfile.regs[21] !== -512 ||
                    dut.u_regfile.regs[22] !== 1 || dut.u_regfile.regs[23] !== 0)
                    $fatal(1,"P2");
                passed <= 1;
            end
            n = n + 1;
        end
    end
endmodule

module tb_a_encoder;
    reg clk = 0, reset = 1;
    wire a_ok, perf_ok;
    always #5 clk = ~clk;
    encoded_case #(0) a(clk,reset,a_ok);
    encoded_case #(1) perf(clk,reset,perf_ok);
    initial begin
        repeat (2) @(negedge clk);
        reset = 0;
        repeat (1000) begin
            @(negedge clk);
            if (a_ok && perf_ok) begin
                $display("A5 PASS: A=%0d PERF_A=%0d",a.n,perf.n);
                $finish;
            end
        end
        $fatal(1,"encoder timeout");
    end
endmodule

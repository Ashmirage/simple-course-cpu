`timescale 1ns / 1ps
`include "program_labels.vh"

// 三套配置共用同一份机器码。各自按提交顺序与手算值核对，不要求同拍提交。
module perf_a_run #(parameter FWD=0, FAST=0)(input clk, reset, output reg done);
    wire [31:0] pc, inst, retired, word, data, reference;
    wire [4:0] rd;
    wire commit, wen, fault, en;
    integer tick, start1, start2, count, stalls, hits, waits, quick, launch, k;
    integer c1, c2, n1, n2;
    reg [31:0] expected [0:31];
    reg [4:0] dest;
    rom_perf_a rom(pc,inst);
    rom_perf_a check_rom(retired,reference);
    cpu_core #(.FWD_EN(FWD),.DIV_FAST(FAST),.PRED_BACK(0),.EARLY_JUMP(0)) dut (
        .clk(clk),.reset(reset),.enable(!done),.fault(fault),
        .imem_addr(pc),.imem_rdata(inst),.imem_error(1'b0),
        .dmem_en(en),.dmem_rdata(32'b0),.dmem_error(1'b0),
        .debug_commit(commit),.debug_pc(retired),.debug_inst(word),
        .debug_wen(wen),.debug_wnum(rd),.debug_wdata(data)
    );
    initial begin
        done=0;
        tick=0; count=0; start1=0; start2=0;
        stalls=0; hits=0; waits=0; quick=0; launch=0; n1=0; n2=0;
        for (k=0;k<32;k=k+1) expected[k]=0;
        expected[1]=8704;
        for (k=2;k<=6;k=k+1) expected[k]=8704;
        expected[7]=13; expected[8]=1; expected[9]=-8704;
        expected[10]=-1; expected[11]=1024;
        // 六组商余，奇数寄存器存余数。
        expected[12]=0; expected[13]=13;
        expected[14]=-8704; expected[15]=0;
        expected[16]=-669; expected[17]=-7;
        expected[18]=-8704; expected[19]=0;
        expected[20]=-8; expected[21]=-512;
        expected[22]=1; expected[23]=0;
    end

    always @(posedge clk) if (!reset && !done) begin
        tick=tick+1;
        if (fault || en) $fatal(1,"unexpected fault/access at %h",pc);
        // 两段首尾在流水线中重叠，分别计时。停顿时重复出现的取指地址只计一次。
        if (dut.if_accept && pc==`PERF_A_P1_BEGIN && !start1) start1=tick;
        if (dut.if_accept && pc==`PERF_A_P2_BEGIN && !start2) start2=tick;
        if (dut.ctrl_case==6 && dut.id_pc>=`PERF_A_P1_BEGIN && dut.id_pc<`PERF_A_P1_END)
            stalls=stalls+1;
        if (dut.ex_valid && dut.ex_pc>=`PERF_A_P1_BEGIN && dut.ex_pc<`PERF_A_P1_END &&
            dut.fwd_sel1!=0) hits=hits+1;
        if (dut.md_start) launch=tick;
        if (dut.md_wait) waits=waits+1;
        if (dut.md_accept) begin
            if (tick-launch==1) quick=quick+1;
            else if (tick-launch!=33) $fatal(1,"bad latency");
        end
        if (commit) begin
            if (retired!==count*4 || word!==reference) $fatal(1,"order %d pc=%h",count,retired);
            count=count+1;
            dest=word[4:0];
            if (retired>=`PERF_A_P1_BEGIN && retired<=`PERF_A_P1_END) begin
                n1=n1+1;
                if (retired<`PERF_A_P1_END) expected[dest]=expected[dest]+1;
            end
            if (retired>=`PERF_A_P2_BEGIN) n2=n2+1;
            if (wen!==(dest!=0) || rd!==dest ||
                (wen && data!==(retired==0 ? 32'd17 : expected[dest])))
                $fatal(1,"writeback pc=%h rd=%d data=%h",retired,rd,data);
            if (retired==`PERF_A_P1_END) begin
                c1=tick-start1+1;
                if (!start1 || n1!=65 || expected[2]!=8736) $fatal(1,"P1 range");
                for (k=3;k<=6;k=k+1) if (expected[k]!=8712) $fatal(1,"rotate");
            end
            if (retired==`PERF_A_P2_END) begin
                c2=tick-start2+1;
                if (!start2 || n2!=13 || count!=90) $fatal(1,"P2 range");
                for (k=1;k<=23;k=k+1)
                    if (dut.u_regfile.regs[k]!==expected[k]) $fatal(1,"final r%d",k);
                $display("RESULT FWD=%0d FAST=%0d P1 C=%0d N=%0d stalls=%0d hits=%0d CPI=%0.3f P2 C=%0d N=%0d waits=%0d quick=%0d CPI=%0.3f",
                    FWD,FAST,c1,n1,stalls,hits,1.0*c1/n1,c2,n2,waits,quick,1.0*c2/n2);
                done<=1;
            end
        end
    end
endmodule

module tb_perf_a;
    reg clk=0, reset=1;
    always #5 clk=~clk;
    wire a,b,c;
    perf_a_run #(0,0) baseline(clk,reset,a);
    perf_a_run #(1,0) forwarding(clk,reset,b);
    perf_a_run #(0,1) division(clk,reset,c);
    initial begin
        repeat(3) @(negedge clk);
        reset=0;
        repeat(1500) begin
            @(negedge clk);
            if (a && b && c) begin
                $display("PERF A PASS");
                $finish;
            end
        end
        $fatal(1,"timeout");
    end
endmodule

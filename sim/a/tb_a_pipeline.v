`timescale 1ns / 1ps
// 只验证流水线时序，读口固定返回学号数据，真实 RAM 由 tb_cpu_twelve 覆盖。
module tb_a_pipeline;
    reg clk = 0, reset = 1, enable = 1;
    always #5 clk = ~clk;
    wire [31:0] pc, addr, wd, retired, instruction, result;
    wire [4:0] dest;
    wire commit, wen, fault, en;
    wire [3:0] strb;
    reg [31:0] inst;
    always @* begin
        case (pc)
             0: inst = 32'h14000042; // lu12i.w r2,2，得到 8192
             4: inst = 32'h02880042; // addi.w r2,r2,512，得到 8704
             8: inst = 32'h00100843; // add.w r3,r2,r2，两个源均选最新的 r2
            12: inst = 32'h29800003; // st.w r3,r0,0，写入 17408
            16: inst = 32'h28800004; // ld.w r4,r0,0，模拟返回 2026
            20: inst = 32'h00100885; // add.w r5,r4,r2，需等待一拍
            24: inst = 32'h50000c00; // b +12，跳过非法指令和错误写入
            32: inst = 32'h29800002;
            36: inst = 32'h02800406; // addi.w r6,r0,1，故障沿仍须写回
            default: inst = 32'hffffffff;
        endcase
    end
    // 本用例按 EX 纠错计数，固定关闭提前改向。
    cpu_core #(.EARLY_JUMP(0)) dut (
        .clk(clk), .reset(reset), .enable(enable), .fault(fault),
        .imem_addr(pc), .imem_rdata(inst), .imem_error(1'b0),
        .dmem_en(en), .dmem_addr(addr), .dmem_wstrb(strb), .dmem_wdata(wd),
        .dmem_rdata(32'd2026), .dmem_error(1'b0),
        .debug_commit(commit), .debug_pc(retired), .debug_inst(instruction),
        .debug_wen(wen), .debug_wnum(dest), .debug_wdata(result)
    );
    integer cycle = 0, count = 0, stores = 0, stalls = 0, jumps = 0;
    // 与寄存器堆同沿检查，暂停的时钟不计入有效周期。
    always @(posedge clk) if (!reset) begin
        if (!enable && {commit, wen, en} !== 0) $fatal(1,"pause");
        if (enable) begin
            cycle = cycle + 1;
            if (dut.stall_raw) stalls = stalls + 1;
            if (dut.redirect) jumps = jumps + 1;
            if (en && |strb) begin
                stores = stores + 1;
                if (wd !== 17408 || addr !== 0) $fatal(1,"store");
            end
            if (commit) begin
                if (count < 5 && cycle != count + 5) $fatal(1,"timing");
                if (retired !== (count == 7 ? 36 : count*4)) $fatal(1,"order");
                if (retired == 20 && (!wen || dest != 5 || result !== 10730))
                    $fatal(1,"load use");
                count = count + 1;
            end
        end
    end
    initial begin
        repeat (2) @(negedge clk);
        reset = 0;
        repeat (6) @(negedge clk);
        enable = 0; // 暂停在存储即将生效的周期，恢复后只允许写一次。
        repeat (3) @(negedge clk);
        enable = 1;
        repeat (24) @(negedge clk);
        if (!fault || count != 8 || stores != 1 || stalls != 1 || jumps != 1 ||
            dut.u_regfile.regs[6] !== 1) $fatal(1,"pipeline counts or fault");
        $display("A1 PIPELINE PASS: first=5 commits=8 stalls=1 redirects=1 stores=1");
        $finish;
    end
endmodule

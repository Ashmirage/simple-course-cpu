`timescale 1ns / 1ps

// 四个实例共用同一时钟，每种程序各跑开、关两种配置。
// 初始化和填充指令留在测量区间外，入口 PC=32，出口 PC=160。
module a_fwd_case #(parameter integer FWD = 0, ROTATE = 0) (
    input wire clk, reset,
    output reg done
);
    wire [31:0] pc, retired, code, result;
    wire [4:0] rd;
    wire wen, commit, en, fault;
    reg [31:0] rom[0:63];
    integer i, r, k, cycles, count, stalls, hits;
    integer model[0:31];
    reg measuring;
    initial begin
        done = 0;
        measuring = 0;
        cycles = 0;
        count = 0;
        hits = 0;
        stalls = 0;
        for (i=0; i<32; i=i+1) model[i] = 0;
        for (i=0; i<64; i=i+1) rom[i] = 32'h02800000; // addi.w r0,r0,0
        rom[0] = 32'h14000041; // lu12i.w r1,2
        for (i=0; i<4; i=i+1) begin
            rom[1+i] = 32'h02880022 + i; // r2～r5 = r1 + 512
            model[2+i] = 8704;
        end
        model[1] = 8192;
        // p1_begin：每次只改变目的和源寄存器编号，加数均为 1。
        for (i=0; i<32; i=i+1) begin
            r = ROTATE ? 2 + i%4 : 2;
            rom[8+i] = 32'h02800400 | (r << 5) | r;
        end
        // p1_end：rom[40] 的空操作也计一次提交。
    end

    cpu_core #(.FWD_EN(FWD), .DIV_FAST(0), .PRED_BACK(0), .EARLY_JUMP(0)) dut (
        .clk(clk), .reset(reset), .enable(!done), .fault(fault),
        .imem_addr(pc), .imem_rdata(rom[pc[7:2]]), .imem_error(1'b0),
        .dmem_en(en), .dmem_rdata(32'b0), .dmem_error(1'b0),
        .debug_commit(commit), .debug_pc(retired), .debug_inst(code),
        .debug_wen(wen), .debug_wnum(rd), .debug_wdata(result)
    );

    always @(posedge clk) if (!reset && !done) begin
        if (fault !== 0 || en !== 0) $fatal(1,"fault or memory action");
        if (dut.if_accept && pc == 32) measuring = 1;
        if (measuring) begin
            cycles = cycles + 1;
            if (dut.ctrl_case == 6) stalls = stalls + 1;
            if (dut.ex_valid && dut.ex_pc >= 32 && dut.ex_pc < 160 &&
                dut.fwd_sel1 != 0) hits = hits + 1;
            // 入口前已取出的初始化指令不纳入提交数。
            if (commit && retired >= 32) begin
                if (retired !== 32 + 4*count || code !== rom[8+count])
                    $fatal(1,"commit order pc=%d",retired);
                if (count < 32) begin
                    k = ROTATE ? 2 + count%4 : 2;
                    model[k] = model[k]+1;
                    if (wen !== 1 || rd !== k || result !== model[k])
                        $fatal(1,"FWD=%d pc=%d got=%d expected=%d",FWD,retired,result,model[k]);
                end else begin
                    if (wen !== 0) $fatal(1,"r0 write");
                    for (k=1; k<32; k=k+1)
                        if (dut.u_regfile.regs[k] !== model[k]) $fatal(1,"reg %d",k);
                    if (stalls != ((!FWD && !ROTATE) ? 62 : 0) ||
                        hits != ((FWD && !ROTATE) ? 31 : 0) || cycles != 37+stalls)
                        $fatal(1,"C=%d stalls=%d hits=%d",cycles,stalls,hits);
                    done <= 1;
                end
                count = count + 1;
            end
        end
    end
endmodule

module tb_a_forward;
    reg clk = 0, reset = 1;
    always #5 clk = ~clk;
    wire [5:0] done;
    a_mix_case #(0) mix_off(clk,reset,done[4]);
    a_mix_case #(1) mix_on (clk,reset,done[5]);
    a_fwd_case #(0,0) chain_off(clk,reset,done[0]);
    a_fwd_case #(1,0) chain_on (clk,reset,done[1]);
    a_fwd_case #(0,1) round_off(clk,reset,done[2]);
    a_fwd_case #(1,1) round_on (clk,reset,done[3]);
    initial begin
        repeat (2) @(negedge clk);
        reset = 0;
        repeat (150) begin
            @(negedge clk);
            if (&done) begin
                $display("chain off/on C=%0d/%0d N=%0d/%0d stalls=%0d/%0d hits=%0d/%0d",
                    chain_off.cycles,chain_on.cycles,chain_off.count,chain_on.count,
                    chain_off.stalls,chain_on.stalls,chain_off.hits,chain_on.hits);
                $display("round off/on C=%0d/%0d N=%0d/%0d stalls=%0d/%0d hits=%0d/%0d",
                    round_off.cycles,round_on.cycles,round_off.count,round_on.count,
                    round_off.stalls,round_on.stalls,round_off.hits,round_on.hits);
                $display("A3 PASS: chain=%0d round=%0d",chain_on.model[2],round_on.model[2]);
                $finish;
            end
        end
        $fatal(1,"forward timeout");
    end
endmodule

// 两个源分别来自 WB 和 MEM，随后转存、加载，再立即消费加载结果。
module a_mix_case #(parameter integer FWD = 1) (
    input wire clk, reset,
    output reg done
);
    wire [31:0] pc, addr, wd, retired, result;
    wire en, fault, commit, wen;
    wire [3:0] strb;
    wire [4:0] rd;
    reg [31:0] inst, cell_data;
    integer stores, loads, commits, waits;
    initial begin
        done = 0;
        stores = 0;
        loads = 0;
        commits = 0;
        waits = 0;
        cell_data = 0;
    end
    always @* begin
        case (pc)
             0: inst = 32'h02800401; // r1 = 1
             4: inst = 32'h029fa802; // r2 = 2026
             8: inst = 32'h00100823; // r3 = r1 + r2，分别命中 WB、MEM
            12: inst = 32'h29800003; // 存入 2027
            16: inst = 32'h02802404; // r4 = 9，下一条覆盖旧值
            20: inst = 32'h28800004; // r4 = 2027
            24: inst = 32'h00100485; // r5 = r4 + r1 = 2028
            default: inst = 32'h02800000;
        endcase
    end
    cpu_core #(.FWD_EN(FWD)) dut (
        .clk(clk), .reset(reset), .enable(!done), .fault(fault),
        .imem_addr(pc), .imem_rdata(inst), .imem_error(1'b0),
        .dmem_en(en), .dmem_wstrb(strb), .dmem_addr(addr), .dmem_wdata(wd),
        .dmem_rdata(cell_data), .dmem_error(1'b0), .debug_commit(commit),
        .debug_pc(retired), .debug_wen(wen), .debug_wnum(rd), .debug_wdata(result)
    );
    always @(posedge clk) if (!reset && !done) begin
        if (fault) $fatal(1,"mixed fault");
        if (dut.ex_valid && dut.ex_pc == 8 &&
            {dut.fwd_sel1,dut.fwd_sel2} !== (FWD ? 4'b0110 : 4'b0000))
            $fatal(1,"mixed forwarding");
        if (dut.ctrl_case == 6 && dut.id_pc == 24) waits = waits + 1;
        if (en) begin
            if (addr !== 0) $fatal(1,"address");
            if (strb == 15) begin
                stores = stores + 1;
                cell_data <= wd;
            end else if (strb == 0) loads = loads + 1;
            else $fatal(1,"bad mask");
        end
        if (commit) begin
            if (retired !== 4*commits) $fatal(1,"mixed order");
            commits = commits + 1;
            if (retired == 24) begin
                if (cell_data !== 2027 || result !== 2028 || rd !== 5 || wen !== 1 ||
                    stores != 1 || loads != 1 || waits != (FWD ? 1 : 2))
                    $fatal(1,"mixed data or load delay");
                $display("mixed PASS FWD=%0d waits=%0d data=%0d", FWD, waits, result);
                done <= 1;
            end
        end
    end
endmodule

`timescale 1ns / 1ps

// 整核对照：商立刻参与减法，随后用商乘除数，再检验 q*b+r=a。
module div_core_case #(parameter integer FWD = 1, FAST = 0) (
    input wire clk, reset,
    output reg passed
);
    reg [31:0] inst;
    wire [31:0] pc, retired, value;
    wire [4:0] dest;
    wire fault, en, commit, wen;
    integer count, starts, accepts, waits;
    initial begin
        passed = 0;
        count = 0;
        starts = 0;
        accepts = 0;
        waits = 0;
    end
    always @* begin
        case (pc)
             0: inst = 32'h14000042; // lu12i.w r2,2
             4: inst = 32'h02880042; // addi.w r2,r2,512
             8: inst = 32'h02803403; // addi.w r3,r0,13
            12: inst = 32'h00200c44; // div.w r4,r2,r3
            16: inst = 32'h00110c85; // sub.w r5,r4,r3
            20: inst = 32'h00208c46; // mod.w r6,r2,r3
            24: inst = 32'h001c0c87; // mul.w r7,r4,r3
            28: inst = 32'h001018e8; // add.w r8,r7,r6
            32: inst = 32'h00110809; // sub.w r9,r0,r2
            36: inst = 32'h00200d2a; // div.w r10,r9,r3
            40: inst = 32'h00208d2b; // mod.w r11,r9,r3
            44: inst = 32'h00200860; // div.w r0,r3,r2，快速完成也禁止写 r0
            48: inst = 32'h0280040c; // addi.w r12,r0,1
            52: inst = 32'h0020906d; // mod.w r13,r3,r4，13 % -8704 = 13
            56: inst = 32'h028005ae; // addi.w r14,r13,1，立即使用快速结果
            default: inst = 32'h50000000;
        endcase
    end
    cpu_core #(.FWD_EN(FWD), .DIV_FAST(FAST)) dut (
        .clk(clk), .reset(reset), .enable(!passed), .fault(fault),
        .imem_addr(pc), .imem_rdata(inst), .imem_error(1'b0),
        .dmem_en(en), .dmem_rdata(32'b0), .dmem_error(1'b0),
        .debug_commit(commit), .debug_pc(retired), .debug_wen(wen),
        .debug_wnum(dest), .debug_wdata(value)
    );
    task verify;
        input [4:0] regno;
        input [31:0] expected;
        begin
            if (wen !== (regno != 0) || dest !== regno || value !== expected)
                $fatal(1,"pc=%d rd=%d got=%h expect=%h",retired,dest,value,expected);
        end
    endtask
    always @(posedge clk) if (!reset && !passed) begin
        if (fault || en) $fatal(1,"unexpected fault or memory request");
        if (dut.md_start) starts = starts+1;
        if (dut.md_accept) accepts = accepts+1;
        if (dut.ctrl_case == 5) waits = waits+1;
        if (dut.ex_valid && dut.ex_pc == 16 && dut.fwd_sel1 !== (FWD ? 2 : 0))
            $fatal(1,"div to sub bypass");
        if (commit) begin
            if (retired !== count*4) $fatal(1,"retire order");
            count = count+1;
            case (retired)
                 0: verify(2,8192);
                 4: verify(2,8704);
                 8: verify(3,13);
                12: verify(4,669);
                16: verify(5,656);
                20: verify(6,7);
                24: verify(7,8697);
                28: verify(8,8704);
                32: verify(9,-8704);
                36: verify(10,-669);
                40: verify(11,-7);
                44: verify(0,0);
                48: verify(12,1);
                52: verify(13,13);
                56: begin
                    verify(14,14);
                    if (starts != 7 || accepts != 7 || waits != (FAST ? 167 : 231)) $fatal(1,"handshake");
                    $display("CORE DIV PASS FWD=%0d starts=%0d accepts=%0d waits=%0d",FWD,starts,accepts,waits);
                    passed <= 1;
                end
            endcase
        end
    end
endmodule

module tb_a_div #(parameter integer FAST = 0);
    reg clk = 0, reset = 1, unit_reset = 1;
    reg start = 0, accept = 0, enable = 1, cancel = 0;
    reg [31:0] a, b, inst;
    wire busy, done, off_ok, on_ok;
    wire [31:0] result;
    integer checks = 0, i;
    reg [31:0] x, y;
    always #5 clk = ~clk;
    div_core_case #(0,FAST) off_case(clk,reset,off_ok);
    div_core_case #(1,FAST) on_case(clk,reset,on_ok);
    a_muldiv #(.DIV_FAST(FAST)) unit_test (
        .clk(clk), .reset(unit_reset), .enable(enable), .cancel(cancel),
        .start(start), .accept(accept), .inst(inst), .src1(a), .src2(b),
        .busy(busy), .done(done), .result(result)
    );

    task run_one;
        input [31:0] lhs, rhs, expected;
        input rem;
        integer j, rounds, k;
        reg signed [63:0] wide_a, wide_b;
        begin
            a = lhs; b = rhs;
            inst = rem ? 32'h00208000 : 32'h00200000;
            start = 1;
            @(negedge clk);
            start = 0;
            a = 0; b = 0; inst = 0;
            // 扩到 64 位再求绝对值，最小负数也能按正数进行参考比较。
            wide_a = $signed(lhs);
            wide_b = $signed(rhs);
            if (wide_a < 0) wide_a = -wide_a;
            if (wide_b < 0) wide_b = -wide_b;
            // 用枚举独立检查哪些除数应走快速路径，不复用硬件的掩码判断。
            rounds = 32;
            if (FAST && rhs != 0) begin
                if (lhs == rhs || wide_a < wide_b) rounds = 0;
                for (k=0; k<32; k=k+1)
                    if (wide_b == (64'd1 << k)) rounds = 0;
            end
            for (j=0; j<rounds; j=j+1) begin
                if ({busy,done} !== 2'b10) $fatal(1,"round %d",j);
                if (checks == 0 && j == 12) begin
                    enable = 0;
                    repeat (4) @(negedge clk);
                    enable = 1;
                end
                @(negedge clk);
            end
            if ({busy,done} !== 2'b01 || result !== expected)
                $fatal(1,"a=%h b=%h mod=%b got=%h expected=%h",lhs,rhs,rem,result,expected);
            accept = 1;
            enable = 0;
            @(negedge clk);
            if (done !== 1 || result !== expected) $fatal(1,"hold");
            enable = 1;
            @(negedge clk);
            accept = 0;
            if ({busy,done} !== 0) $fatal(1,"accept");
            checks = checks+1;
        end
    endtask

    // 除号和取余只用于独立参考模型，边界值按双方约定显式指定。
    task pair;
        input signed [31:0] lhs,rhs;
        reg signed [31:0] q,r;
        begin
            if (rhs == 0) begin
                q = -1; r = lhs;
            end else if (lhs == 32'h80000000 && rhs == -1) begin
                q = 32'h80000000; r = 0;
            end else begin
                q = lhs / rhs;
                r = lhs % rhs;
            end
            run_one(lhs,rhs,q,0);
            run_one(lhs,rhs,r,1);
        end
    endtask

    initial begin
        repeat (2) @(negedge clk);
        reset = 0;
        unit_reset = 0;
        // 运算中复位或取消，即使暂停也必须清掉在途结果。
        for (i=0; i<2; i=i+1) begin
            a = 8704; b = 13; inst = 32'h00200000; start = 1;
            @(negedge clk);
            start = 0;
            repeat (6) @(negedge clk);
            enable = 0; cancel = i == 0; unit_reset = i == 1;
            @(negedge clk);
            if ({busy,done} !== 0) $fatal(1,"cancel/reset");
            enable = 1; cancel = 0; unit_reset = 0;
        end
        pair(8704,13); pair(-8704,13); pair(8704,-13); pair(-8704,-13);
        pair(13,8704); pair(-8704,1); pair(0,13); pair(13,13);
        pair(0,0); pair(-8704,0); pair(8704,0); pair(32'h80000000,0);
        pair(32'h80000000,-1); pair(32'h80000000,1); pair(32'h80000000,13);
        pair(32'h80000000,32'h80000000); pair(32'h7fffffff,32'h80000000);
        // 正负、非整除、相等、条件重叠，以及紧邻 2 的幂的普通除数。
        pair(8704,-1); pair(-8704,-1); pair(-1,-1); pair(1,1);
        pair(-8704,-8704); pair(8704,-8704); pair(-8704,8704);
        pair(-17,4); pair(-17,-4); pair(17,-4); pair(17,4);
        pair(-8704,1023); pair(-8704,1024); pair(-8704,1025);
        // 2^31 在有符号 32 位下只有负数形式。最小负数确保走非小幅值分支。
        for (i=0; i<32; i=i+1) begin
            y = 32'd1 << i;
            pair(32'h80000000,y);
            pair(32'h7fffffff,y);
            pair(-32'sd2147483647,y);
            if (i < 31) begin
                pair(32'h80000000,-y);
                pair(32'h7fffffff,-y);
                pair(-32'sd2147483647,-y);
            end
        end
        for (i=0; i<256; i=i+1) begin
            x = $random;
            y = $random;
            pair(x,y);
            // 再测小除数，避免随机样例中商多为 0 或 1。
            pair(x,{{24{y[7]}},y[7:0]});
        end
        if (FAST) begin
            pair(-13,8704); pair(-13,-8704); pair(13,-8704);
            pair(0,1); pair(-8704,-1); pair(-13,13);
            // 快速完成后、下游还未接收时，取消优先于全局暂停。
            a = -13; b = 8704; inst = 32'h00208000; start = 1;
            @(negedge clk);
            if (done !== 1 || result !== -13) $fatal(1,"fast remainder");
            start = 0; cancel = 1; enable = 0;
            @(negedge clk);
            if ({busy,done} !== 0) $fatal(1,"fast cancel");
        end
        if ({off_ok,on_ok} !== 2'b11) $fatal(1,"core timeout");
        $display("DIV PASS FAST=%0d: %0d checks; signed, boundaries, pause, reset, cancel",FAST,checks);
        $finish;
    end
endmodule

module tb_a_div_fast;
    tb_a_div #(.FAST(1)) test();
endmodule

// A-4.4 对照实验。只改变 DIV_FAST，测量区间包含 6 或 12 条运算和一条结束标记。
module div_perf_case #(parameter integer FAST = 0, EXT = 0) (
    input wire clk, reset,
    output reg passed
);
    localparam OPS = EXT ? 12 : 6;
    reg [31:0] rom[0:31], expected[0:31];
    wire [31:0] pc, retired, code, value;
    wire [4:0] rd;
    wire en, fault, commit, wen;
    integer i, cycles, count, starts, accepts, hits, waits, launch, latency;
    reg measuring, pending;
    initial begin
        passed = 0;
        measuring = 0;
        pending = 0;
        cycles = 0;
        count = 0;
        starts = 0;
        accepts = 0;
        hits = 0;
        waits = 0;
        for (i=0; i<32; i=i+1) begin
            rom[i] = 32'h02800000;
            expected[i] = 0;
        end
        rom[0] = 32'h14000042; // r2 = 8192
        rom[1] = 32'h02880042; // r2 = 8704
        rom[2] = 32'h02803403; // r3 = 13
        rom[3] = 32'h00110804; // r4 = -8704
        rom[4] = 32'h02800405; // r5 = 1
        // p2_begin，PC=32。各组商、余数分别写不同目的，消除组间 RAW。
        rom[8]  = 32'h00200866; // div.w r6,r3,r2
        rom[9]  = 32'h00208867; // mod.w r7,r3,r2
        rom[10] = 32'h00201488; // div.w r8,r4,r5
        rom[11] = 32'h00209489; // mod.w r9,r4,r5
        rom[12] = 32'h00200c8a; // div.w r10,r4,r3
        rom[13] = 32'h00208c8b; // mod.w r11,r4,r3
        // 保留原实验，扩展版再加入三组商余。结束标记分别位于 PC=56 和 80。
        if (EXT) begin
            rom[5] = 32'h02bffc12;  // r18 = -1
            rom[6] = 32'h02900013;  // r19 = 1024
            rom[14] = 32'h0020484c; // div.w r12,r2,r18
            rom[15] = 32'h0020c84d; // mod.w r13,r2,r18
            rom[16] = 32'h00204c8e; // div.w r14,r4,r19
            rom[17] = 32'h0020cc8f; // mod.w r15,r4,r19
            rom[18] = 32'h00201090; // div.w r16,r4,r4
            rom[19] = 32'h00209091; // mod.w r17,r4,r4
            expected[12] = -8704; expected[13] = 0;
            expected[14] = -8; expected[15] = -512;
            expected[16] = 1; expected[17] = 0;
            expected[18] = -1; expected[19] = 1024;
        end
        expected[2] = 8704; expected[3] = 13; expected[4] = -8704; expected[5] = 1;
        expected[6] = 0; expected[7] = 13;
        expected[8] = -8704; expected[9] = 0;
        expected[10] = -669; expected[11] = -7;
    end
    cpu_core #(.FWD_EN(0), .DIV_FAST(FAST), .PRED_BACK(0), .EARLY_JUMP(0)) dut (
        .clk(clk), .reset(reset), .enable(!passed), .fault(fault),
        .imem_addr(pc), .imem_rdata(rom[pc[6:2]]), .imem_error(1'b0),
        .dmem_en(en), .dmem_rdata(32'b0), .dmem_error(1'b0),
        .debug_commit(commit), .debug_pc(retired), .debug_inst(code),
        .debug_wen(wen), .debug_wnum(rd), .debug_wdata(value)
    );

    always @(posedge clk) if (!reset && !passed) begin
        if (fault !== 0 || en !== 0) $fatal(1,"unexpected fault/memory action");
        if (dut.if_accept && pc == 32) measuring = 1;
        if (measuring) begin
            cycles = cycles + 1;
            if (dut.ctrl_case == 5) waits = waits + 1;
            if (dut.md_start) begin
                if (pending) $fatal(1,"duplicate start");
                pending = 1;
                launch = cycles;
                starts = starts + 1;
            end
            if (dut.md_accept) begin
                latency = cycles - launch;
                if (!pending || latency != ((FAST && (accepts < 4 || accepts >= 6)) ? 1 : 33))
                    $fatal(1,"bad latency at %h",dut.ex_pc);
                if (latency == 1) hits = hits + 1;
                pending = 0;
                accepts = accepts + 1;
            end
            if (commit && retired >= 32) begin
                if (retired !== 32+count*4 || code !== rom[8+count]) $fatal(1,"order");
                if (count < OPS) begin
                    if (wen !== 1 || rd !== 6+count || value !== expected[6+count])
                        $fatal(1,"bad result at %h",retired);
                end else begin
                    if (wen !== 0 || pending || starts != OPS || accepts != OPS)
                        $fatal(1,"bad final state");
                    for (i=1; i<32; i=i+1)
                        if (dut.u_regfile.regs[i] !== expected[i]) $fatal(1,"r%0d",i);
                    if (cycles != OPS+5+waits || hits != (FAST ? OPS-2 : 0)) $fatal(1,"counts");
                    passed <= 1;
                end
                count = count+1;
            end
        end
    end
endmodule

module tb_a_div_perf #(parameter integer EXT = 0);
    reg clk = 0, reset = 1;
    wire off_ok, on_ok;
    always #5 clk = ~clk;
    div_perf_case #(0,EXT) baseline(clk,reset,off_ok);
    div_perf_case #(1,EXT) optimized(clk,reset,on_ok);
    initial begin
        repeat (2) @(negedge clk);
        reset = 0;
        repeat (480) begin
            @(negedge clk);
            if (off_ok && on_ok) begin
                $display("DIV_FAST PASS C=%0d/%0d N=%0d/%0d waits=%0d/%0d hits=%0d/%0d",
                         baseline.cycles,optimized.cycles,baseline.count,optimized.count,
                         baseline.waits,optimized.waits,baseline.hits,optimized.hits);
                $finish;
            end
        end
        $fatal(1,"performance timeout");
    end
endmodule

module tb_a_div_extended;
    tb_a_div_perf #(.EXT(1)) test();
endmodule

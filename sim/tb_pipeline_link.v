`timescale 1ns / 1ps
// 两个真实核心使用独立 RAM 和相同的短程序。只检查接线，不替代 42 条指令验收。
module tb_pipeline_link;
    reg clk = 0, reset = 1;
    wire base_pass, opt_pass;
    always #5 clk = ~clk;
    link_case #(.OPT(0)) base(clk, reset, base_pass);
    link_case #(.OPT(1)) opt(clk, reset, opt_pass);
    initial begin
        repeat (2) @(negedge clk);
        reset = 0;
        repeat (400) begin
            @(negedge clk);
            if (base_pass && opt_pass) begin
                $display("PIPELINE LINK PASS: 2/2");
                $finish;
            end
        end
        $fatal(1, "timeout base=%b opt=%b",base_pass,opt_pass);
    end
endmodule

module link_case #(parameter integer OPT=1) (
    input wire clk, reset,
    output reg passed
);
    wire [31:0] pc, addr, wd, rd, debug_pc, debug_inst, debug_wdata;
    wire [4:0] debug_wnum;
    wire [3:0] strb;
    wire en, err, fault, debug_commit, debug_wen;
    reg [31:0] inst;
    // 地址 24、40、84、96 均为错误路径，若未冲刷就会多写 RAM。
    always @* begin
        case (pc)
              0: inst = 32'h14200014; // lu12i.w r20,65536
              4: inst = 32'h14000043; // lu12i.w r3,2
              8: inst = 32'h02bb3c63; // addi.w r3,r3,-305
             12: inst = 32'h29801283; // st.w r3,r20,4
             16: inst = 32'h28801284; // ld.w r4,r20,4
             20: inst = 32'h58000883; // beq r4,r3,divide
             24: inst = 32'h29801280; // st.w r0,r20,4
             28: inst = 32'h02803405; // addi.w r5,r0,13
             32: inst = 32'h00211486; // div.wu r6,r4,r5
             36: inst = 32'h440008c0; // bnez r6,rem
             40: inst = 32'h29801280; // st.w r0,r20,4
             44: inst = 32'h00219487; // mod.wu r7,r4,r5
             48: inst = 32'h001c14c8; // mul.w r8,r6,r5
             52: inst = 32'h00101d09; // add.w r9,r8,r7
             56: inst = 32'h0280080a; // addi.w r10,r0,2
             60: inst = 32'h02bffd4a; // addi.w r10,r10,-1
             64: inst = 32'h47fffd5f; // bnez r10,loop
             68: inst = 32'h54001400; // bl sub
             72: inst = 32'h2980228b; // st.w r11,r20,8
             76: inst = 32'h2880228c; // ld.w r12,r20,8
             80: inst = 32'h50001400; // b finish
             84: inst = 32'h29801280; // st.w r0,r20,4
             88: inst = 32'h0280052b; // addi.w r11,r9,1
             92: inst = 32'h4c000020; // jirl r0,r1,0
             96: inst = 32'h29801280; // st.w r0,r20,4
            100: inst = 32'h02bffd8d; // addi.w r13,r12,-1
            104: inst = 32'h50000000; // b stop
            default: inst = 32'hffffffff;
        endcase
    end

    cpu_core #(.FWD_EN(OPT),.DIV_FAST(OPT),.PRED_BACK(OPT),.EARLY_JUMP(OPT)) dut (
        .clk(clk), .reset(reset), .enable(!passed), .fault(fault),
        .imem_addr(pc), .imem_rdata(inst), .imem_error(1'b0),
        .dmem_en(en), .dmem_wstrb(strb), .dmem_addr(addr), .dmem_wdata(wd),
        .dmem_rdata(rd), .dmem_error(err), .debug_commit(debug_commit),
        .debug_pc(debug_pc), .debug_inst(debug_inst), .debug_wen(debug_wen),
        .debug_wnum(debug_wnum), .debug_wdata(debug_wdata)
    );
    demo_memory mem(.clk(clk), .reset(reset), .en(en), .wstrb(strb),
        .addr(addr), .wdata(wd), .switches(8'd0), .key_pulse(5'd0),
        .rdata(rd), .error(err), .led_out(), .status_out(), .display_left(),
        .display_right(), .mode());

    integer commits, writes, starts, accepts, load_stalls, early, corrections;
    task check_commit;
        input [31:0] at_pc;
        input [4:0] dest;
        input [31:0] value;
        begin
            if (debug_pc !== at_pc || debug_wen !== (dest != 0) ||
                debug_wnum !== dest || debug_wdata !== value)
                $fatal(1,"OPT=%0d commit=%0d pc=%h r%0d=%h expected pc=%h r%0d=%h",
                       OPT,commits,debug_pc,debug_wnum,debug_wdata,at_pc,dest,value);
        end
    endtask

    // 在提交沿核对顺序、写回和实际总线写入；忽略取指过程中的错误路径。
    always @(posedge clk) begin
        if (reset) begin
            passed <= 0;
            commits=0; writes=0; starts=0; accepts=0;
            load_stalls=0; early=0; corrections=0;
        end else if (!passed) begin
            if (fault !== 0 || err !== 0) $fatal(1,"OPT=%0d fault pc=%h",OPT,pc);
            if (dut.md_start) starts=starts+1;
            if (dut.md_accept) accepts=accepts+1;
            if (dut.ctrl_case==6 && dut.id_pc==20) load_stalls=load_stalls+1;
            if (dut.id_redirect && dut.id_pc!=104) early=early+1;
            if (dut.redirect && dut.ex_pc!=104) corrections=corrections+1;
            if (en && |strb) begin
                if (strb !== 4'hf || writes>=2 ||
                    addr !== (writes==0 ? 32'h10000004 : 32'h10000008) ||
                    wd !== (writes==0 ? 7887 : 7888))
                    $fatal(1,"OPT=%0d store addr=%h data=%h",OPT,addr,wd);
                writes=writes+1;
            end
            if (debug_commit) begin
                case (commits)
                 0: check_commit(0, 20, 268435456);
                 1: check_commit(4, 3, 8192);
                 2: check_commit(8, 3, 7887);
                 3: check_commit(12, 0, 0);
                 4: check_commit(16, 4, 7887);
                 5: check_commit(20, 0, 0);
                 6: check_commit(28, 5, 13);
                 7: check_commit(32, 6, 606);
                 8: check_commit(36, 0, 0);
                 9: check_commit(44, 7, 9);
                10: check_commit(48, 8, 7878);
                11: check_commit(52, 9, 7887);
                12: check_commit(56, 10, 2);
                13: check_commit(60, 10, 1);
                14: check_commit(64, 0, 0);
                15: check_commit(60, 10, 0);
                16: check_commit(64, 0, 0);
                17: check_commit(68, 1, 72);
                18: check_commit(88, 11, 7888);
                19: check_commit(92, 0, 0);
                20: check_commit(72, 0, 0);
                21: check_commit(76, 12, 7888);
                22: check_commit(80, 0, 0);
                23: check_commit(100, 13, 7887);
                    default: $fatal(1,"unexpected commit");
                endcase
                commits=commits+1;
                if (commits==24) begin
                    if (writes!=2 || starts!=3 || accepts!=3 ||
                        load_stalls!=(OPT ? 1 : 2) || early!=(OPT ? 4 : 0) ||
                        corrections!=(OPT ? 4 : 6))
                        $fatal(1,"OPT=%0d stores=%0d start=%0d accept=%0d stalls=%0d early=%0d corrections=%0d",
                               OPT,writes,starts,accepts,load_stalls,early,corrections);
                    passed <= 1;
                    $display("LINK OPT=%0d commits=%0d stores=%0d result=%0d",OPT,commits,writes,debug_wdata);
                end
            end
        end
    end
endmodule

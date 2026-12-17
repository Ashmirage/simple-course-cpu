`timescale 1ns / 1ps
`include "program_labels.vh"
// 三个实例只改变一个优化开关。按提交序号比较，允许完成时间不同。
module perf_b_run #(parameter BACK=0, EARLY=0)(input clk,reset,output reg done);
    wire [31:0] pc,inst,rpc,word,data,refword;
    wire [4:0] rd;
    wire commit,wen,en,fault;
    rom_perf_b rom(pc,inst);
    rom_perf_b check_rom(rpc,refword);
    cpu_core #(.FWD_EN(0),.DIV_FAST(0),.PRED_BACK(BACK),.EARLY_JUMP(EARLY)) dut(
        .clk(clk),.reset(reset),.enable(!done),.fault(fault),
        .imem_addr(pc),.imem_rdata(inst),.imem_error(1'b0),
        .dmem_en(en),.dmem_addr(),.dmem_wdata(),.dmem_wstrb(),.dmem_rdata(0),.dmem_error(1'b0),
        .debug_commit(commit),.debug_pc(rpc),.debug_inst(word),
        .debug_wen(wen),.debug_wnum(rd),.debug_wdata(data));
    reg [101:0] trace[0:255];
    integer tick,n,k,calls,returns;
    integer first[0:3],cycles[0:3],retired[0:3],wrong[0:3],killed[0:3],early_count;
    reg [31:0] lo[0:3],hi[0:3],link;
    initial begin
        done=0; tick=0; n=0; calls=0; returns=0; early_count=0; link=0;
        lo[0]=`PERF_B_P1_BEGIN; hi[0]=`PERF_B_LOOP_END;
        lo[1]=`PERF_B_FORWARD_BEGIN; hi[1]=`PERF_B_FORWARD_END;
        lo[2]=`PERF_B_MISS_BEGIN; hi[2]=`PERF_B_P1_END;
        lo[3]=`PERF_B_P2_BEGIN; hi[3]=`PERF_B_P2_END;
        for(k=0;k<4;k=k+1) begin
            first[k]=0; cycles[k]=0; retired[k]=0; wrong[k]=0; killed[k]=0;
        end
    end
    always @(posedge clk) if(!reset && !done) begin
        tick=tick+1;
        if(fault!==0 || en!==0) $fatal(1,"fault or unexpected memory access pc=%h",pc);
        for(k=0;k<4;k=k+1) begin
            // 从首条指令首次有效取指，到结束标记提交，首尾均计入。
            if(!first[k] && dut.if_accept && pc==lo[k]) first[k]=tick;
            if(first[k] && !cycles[k]) begin
                if(commit && rpc>=lo[k] && (rpc<=hi[k] ||
                   (k==3 && (rpc==`PERF_B_SUB_B || rpc==`PERF_B_SUB_B+4))))
                    retired[k]=retired[k]+1;
                // 统计区间内的分支或直接跳转，排除函数返回的固定代价。
                if(dut.redirect && dut.ex_pc>=lo[k] && dut.ex_pc<hi[k]) begin
                    wrong[k]=wrong[k]+1;
                    killed[k]=killed[k]+1+dut.id_valid;
                end
                if(dut.id_redirect && dut.id_pc>=lo[k] && dut.id_pc<hi[k]) begin
                    killed[k]=killed[k]+1;
                    if(k==3) early_count=early_count+1;
                end
                if(commit && rpc==hi[k]) cycles[k]=tick-first[k]+1;
            end
        end
        if(commit) begin
            if(n>=256 || ^{rpc,word,wen,rd,data}===1'bx || word!==refword)
                $fatal(1,"bad commit pc=%h",rpc);
            trace[n]={rpc,word,wen,rd,data}; n=n+1;
            if(word[31:26]==6'h15) begin
                if(!wen || rd!=1 || data!=rpc+4) $fatal(1,"bad link");
                link=data; calls=calls+1;
            end
            if(rpc==`PERF_B_SUB_B+4) returns=returns+1;
            if(n>1 && trace[n-2][101:70]==`PERF_B_SUB_B+4 && rpc!=link)
                $fatal(1,"wrong return pc=%h",rpc);
            if(rpc==`PERF_B_P2_END) begin
                if(calls!=8 || returns!=8 || retired[0]!=65 || retired[1]!=9 ||
                   retired[2]!=9 || retired[3]!=41 || dut.u_regfile.regs[1]!==`PERF_B_RET7 ||
                   dut.u_regfile.regs[2]!==0 || dut.u_regfile.regs[3]!==7887 ||
                   dut.u_regfile.regs[4]!==8 || dut.u_regfile.regs[5]!==0)
                    $fatal(1,"bad state or path n=%d",n);
                for(k=0;k<4;k=k+1) if(!cycles[k]) $fatal(1,"missing marker %d",k);
                done<=1;
            end
        end
    end
endmodule

module tb_perf_b;
    reg clk=0,reset=1;
    wire a,b,c;
    always #5 clk=~clk;
    perf_b_run #(0,0) base(clk,reset,a);
    perf_b_run #(1,0) pred(clk,reset,b);
    perf_b_run #(0,1) early(clk,reset,c);
    integer i;
    initial begin
        repeat(3) @(negedge clk); reset=0;
        repeat(3000) begin
            @(negedge clk);
            if(a && b && c) begin
                if(base.n!=pred.n || base.n!=early.n) $fatal(1,"trace length");
                for(i=0;i<base.n;i=i+1)
                    if(base.trace[i]!==pred.trace[i] || base.trace[i]!==early.trace[i])
                        $fatal(1,"commit mismatch %d",i);
                for(i=0;i<32;i=i+1)
                    if(base.dut.u_regfile.regs[i]!==pred.dut.u_regfile.regs[i] ||
                       base.dut.u_regfile.regs[i]!==early.dut.u_regfile.regs[i])
                        $fatal(1,"register mismatch r%d",i);
                $display("PRED 0=loop 1=forward 2=backward_not_taken; baseline -> optimized");
                for(i=0;i<3;i=i+1)
                    $display("PRED %0d commits=%0d cycles=%0d->%0d misses=%0d->%0d discarded=%0d->%0d",i,base.retired[i],base.cycles[i],pred.cycles[i],base.wrong[i],pred.wrong[i],base.killed[i],pred.killed[i]);
                $display("JUMP commits=%0d cycles=%0d->%0d EX_redirect=%0d->%0d ID_redirect=%0d->%0d discarded=%0d->%0d",base.retired[3],base.cycles[3],early.cycles[3],base.wrong[3],early.wrong[3],base.early_count,early.early_count,base.killed[3],early.killed[3]);
                $display("PERF B PASS");
                $finish;
            end
        end
        $fatal(1,"timeout");
    end
endmodule

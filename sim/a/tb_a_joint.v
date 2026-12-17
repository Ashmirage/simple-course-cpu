`timescale 1ns / 1ps
`include "rom_a_joint.vh"
module tb_a_joint;
    reg clk=0, reset=1;
    always #5 clk=~clk;
    wire [31:0] pc, inst, addr, wd, rd, retired;
    wire en, err, fault, commit;
    wire [3:0] mask;
    rom_a_joint rom(pc,inst);
    wire corrupt;
    data_mem ram(.clk(clk),.reset(reset),.en(en),.wstrb(mask),
        .addr(addr),.wdata(wd ^ {31'b0,corrupt}),.rdata(rd),.error(err));
    cpu_core dut(.clk(clk),.reset(reset),.enable(!reset),.fault(fault),
        .imem_addr(pc),.imem_rdata(inst),.imem_error(1'b0),
        .dmem_en(en),.dmem_addr(addr),.dmem_wstrb(mask),.dmem_wdata(wd),
        .dmem_rdata(rd),.dmem_error(err),.debug_commit(commit),.debug_pc(retired));
    integer round, writes, reads, stalls, starts, accepts, forwarded;
    // 正常轮之后分别翻转两段写数据的最低位，验证公共失败出口。
    assign corrupt = (round==1 && addr==32'h10000200) ||
                   (round==2 && addr==32'h10000284);
    initial begin
        for (round=0;round<3;round=round+1) begin
            reset=1;
            writes=0; reads=0; stalls=0; starts=0; accepts=0; forwarded=0;
            repeat(3) @(negedge clk);
            reset=0;
            begin : run
                repeat(300) begin
                    @(posedge clk);
                    if (fault || err) $fatal(1,"fault pc=%h",pc);
                    if (dut.ex_valid && dut.ex_pc==`AJ_j1_store && dut.fwd_sel2==2)
                        forwarded=forwarded+1;
                    if (dut.id_pc==`AJ_j1_use && dut.ctrl_case==6) stalls=stalls+1;
                    if (dut.md_start) starts=starts+1;
                    if (dut.md_accept && dut.md_done) accepts=accepts+1;
                    if (en) begin
                        if (mask===4'hf) begin
                            case(writes)
                                0: if (addr!==32'h10000200 || wd!==9913) $fatal(1,"J1");
                                1: if (addr!==32'h10000280 || wd!==8704 || !dut.md_start) $fatal(1,"before div");
                                2: if (addr!==32'h10000284 || wd!==670) $fatal(1,"after div");
                                default: $fatal(1,"duplicate store");
                            endcase
                            writes=writes+1;
                        end else if (mask===0) reads=reads+1;
                        else $fatal(1,"byte mask");
                    end
                    if (commit && (retired==`AJ_j4 || retired==`AJ_fail)) begin
                        if (retired!==(round==0 ? `AJ_j4 : `AJ_fail) ||
                            dut.u_regfile.regs[21]!==(round==1 ? 43 : 45))
                            $fatal(1,"exit round=%d",round);
                        if (writes!=(round==1 ? 1 : 3) || reads!=writes ||
                            forwarded!=1 || stalls!=1 || starts!=(round==1 ? 0 : 1) ||
                            accepts!=starts) $fatal(1,"counts %d %d %d %d %d %d",writes,reads,forwarded,stalls,starts,accepts);
                        $display("PASS round=%d writes=%d stalls=%d div=%d",round,writes,stalls,accepts);
                        disable run;
                    end
                end
                $fatal(1,"timeout");
            end
            @(negedge clk);
        end
        $finish;
    end
endmodule

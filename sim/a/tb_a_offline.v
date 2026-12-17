`timescale 1ns / 1ps
`include "rom_a_offline.vh"
module tb_a_offline #(parameter OPT=1);
    reg clk=0,reset=1;
    always #5 clk=~clk;
    integer round, clears, finals, stops;
    wire [31:0] pc, raw, addr, wd, rd, retired, word, status, display;
    wire [15:0] led;
    wire en,err,fault,commit;
    wire [3:0] mask;
    rom_a_offline rom(pc,raw);
    // 本地核心尚无 jirl。只在仿真取指口替换为原地循环，核对原机器码。
    wire [31:0] inst = pc==`AO_a_show_return ? 32'h50000000 :
        round==1 && pc==`AO_a_check_01 ? 32'h02818c04 : raw;
    wire corrupt = round==2 && addr==32'h10000284;
    data_mem ram(.clk(clk),.reset(reset),.en(en),.wstrb(mask),
        .addr(addr),.wdata(wd^{31'b0,corrupt}),.rdata(rd),.error(err),
        .led_out(led),.display_out(display),.status_out(status));
    cpu_core #(.FWD_EN(OPT),.DIV_FAST(OPT),.PRED_BACK(OPT),.EARLY_JUMP(OPT)) dut(.clk(clk),.reset(reset),.enable(!reset),.fault(fault),
        .imem_addr(pc),.imem_rdata(inst),.imem_error(1'b0),
        .dmem_en(en),.dmem_addr(addr),.dmem_wstrb(mask),.dmem_wdata(wd),
        .dmem_rdata(rd),.dmem_error(err),.debug_commit(commit),
        .debug_pc(retired),.debug_inst(word));
    integer trace;
    initial begin
        trace=$fopen("a_retired.hex","w");
        for(round=0;round<3;round=round+1) begin
            reset=1; clears=0; finals=0; stops=0;
            repeat(3) @(negedge clk);
            reset=0;
            begin : run
                repeat(3000) begin
                    @(posedge clk);
                    if (fault || err) $fatal(1,"fault %h",pc);
                    if (pc==`AO_a_show_return && raw!==32'h4c000020) $fatal(1,"jirl");
                    if (en && mask==15 && addr==32'h1fff0008) begin
                        if (wd==0) clears=clears+1;
                        else begin
                            finals=finals+1;
                            if (clears!=1 || (round==0 && display!==8704) ||
                                (round!=0 && led!==(round==1 ? 1 : 45))) $fatal(1,"MMIO order");
                        end
                    end
                    if (commit && !round && retired!=`AO_a_show_return)
                        $fdisplay(trace,"%08h",word);
                    if (commit && (retired==`AO_fail_stop || retired==`AO_a_show_return)) begin
                        stops=stops+1;
                        if (retired!==(round==0 ? `AO_a_show_return : `AO_fail_stop) ||
                            finals!=1 || clears!=1 ||
                            status!==(round==0 ? 1 : round==1 ? 32'h80000001 : 32'h8000002d))
                            $fatal(1,"exit %d %h",round,status);
                        if (!round && (dut.u_regfile.regs[4]!==669 || dut.u_regfile.regs[5]!==7 ||
                            ram.ram[128]!==9913 || ram.ram[160]!==8704 || ram.ram[161]!==670))
                            $fatal(1,"RAM or demo");
                        if (stops==3) begin
                            $display("PASS round=%d status=%h display=%d led=%h",round,status,display,led);
                            disable run;
                        end
                    end
                end
                $fatal(1,"timeout");
            end
            @(negedge clk);
        end
        $fclose(trace);
        $finish;
    end
endmodule

module tb_a_offline_base;
    tb_a_offline #(.OPT(0)) base();
endmodule

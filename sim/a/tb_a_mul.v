`timescale 1ns / 1ps

// 整核测试：同一程序分别开关前递，乘法后立即使用结果。
module mul_core_case #(parameter integer FWD = 1) (
    input wire clk, reset,
    output reg passed
);
    wire [31:0] pc, addr, wd, rd, wb_pc, value;
    wire [3:0] mask;
    wire en, err, fault, commit, wen;
    wire [4:0] dest;
    reg [31:0] inst;
    integer starts, accepts, stores, retired, waits;
    initial begin
        passed = 0;
        starts = 0;
        accepts = 0;
        stores = 0;
        retired = 0;
        waits = 0;
    end
    always @* begin
        case (pc)
             0: inst = 32'h14200001; // r1 = RAM 基址
             4: inst = 32'h14000042; // r2 = 8192
             8: inst = 32'h02880042; // r2 = 8704
            12: inst = 32'h02803403; // r3 = 13
            16: inst = 32'h001c0c44; // mul.w  r4,r2,r3
            20: inst = 32'h29800024; // st.w   r4,r1,0
            24: inst = 32'h00110805; // sub.w  r5,r0,r2
            28: inst = 32'h001c8ca6; // mulh.w r6,r5,r3
            32: inst = 32'h001c14c7; // mul.w  r7,r6,r5
            36: inst = 32'h028004e8; // addi.w r8,r7,1
            default: inst = 32'h50000000;
        endcase
    end
    cpu_core #(.FWD_EN(FWD)) dut (
        .clk(clk), .reset(reset), .enable(!passed), .fault(fault),
        .imem_addr(pc), .imem_rdata(inst), .imem_error(1'b0),
        .dmem_en(en), .dmem_wstrb(mask), .dmem_addr(addr), .dmem_wdata(wd),
        .dmem_rdata(rd), .dmem_error(err), .debug_commit(commit),
        .debug_pc(wb_pc), .debug_wen(wen), .debug_wnum(dest), .debug_wdata(value)
    );
    data_mem ram (.clk(clk), .reset(reset), .en(en), .addr(addr),
                  .wstrb(mask), .wdata(wd), .rdata(rd), .error(err));

    always @(posedge clk) if (!reset && !passed) begin
        if (fault || err) $fatal(1,"fault at %h",pc);
        if (dut.md_start) starts = starts + 1;
        if (dut.md_accept) accepts = accepts + 1;
        if (dut.ctrl_case == 5) waits = waits + 1;
        if (en) begin
            if (mask !== 15 || addr !== 32'h10000000 || wd !== 113152)
                $fatal(1,"store after multiply");
            stores = stores + 1;
        end
        if (commit) begin
            if (wb_pc !== retired*4) $fatal(1,"commit order");
            retired = retired + 1;
            case (wb_pc)
                16: if ({wen,dest,value} !== {1'b1,5'd4,32'd113152}) $fatal(1,"low");
                28: if ({wen,dest,value} !== {1'b1,5'd6,32'hffffffff}) $fatal(1,"high");
                32: if ({wen,dest,value} !== {1'b1,5'd7,32'd8704}) $fatal(1,"back-to-back");
                36: begin
                    if (value !== 8705 || ram.ram[0] !== 113152 || stores != 1 ||
                        starts != 3 || accepts != 3 || waits != 99) $fatal(1,"counts");
                    $display("CORE MUL PASS FWD=%0d starts=%0d accepts=%0d stores=%0d waits=%0d",
                             FWD, starts, accepts, stores, waits);
                    passed <= 1;
                end
            endcase
        end
    end
endmodule

module tb_a_mul;
    reg clk = 0, reset = 1, enable = 1, start = 0, accept = 0, cancel = 0;
    always #5 clk = ~clk;
    wire off_ok, on_ok, busy, done;
    reg [31:0] a, b, inst;
    wire [31:0] result;
    mul_core_case #(0) off_test(clk,reset,off_ok);
    mul_core_case #(1) on_test(clk,reset,on_ok);
    a_muldiv unit_test (.clk(clk), .reset(reset), .enable(enable), .start(start),
        .accept(accept), .cancel(cancel), .inst(inst), .src1(a), .src2(b),
        .busy(busy), .done(done), .result(result));

    integer checks = 0, i;
    reg [31:0] x, y;
    task check_half;
        input [31:0] lhs, rhs;
        input high;
        reg signed [63:0] reference;
        reg [31:0] expected;
        integer j;
        begin
            // 仅测试台使用乘号计算独立参考值。
            reference = $signed(lhs) * $signed(rhs);
            expected = high ? reference[63:32] : reference[31:0];
            a = lhs;
            b = rhs;
            inst = high ? 32'h001c8000 : 32'h001c0000;
            start = 1;
            @(negedge clk);
            start = 0;
            a = 0;
            b = 0;
            inst = 0;
            for (j=0; j<32; j=j+1) begin
                if ({busy,done} !== 2'b10) $fatal(1,"iteration %d",j);
                if (j == 7 && checks == 0) begin
                    enable = 0;
                    repeat (3) @(negedge clk);
                    enable = 1;
                end
                @(negedge clk);
            end
            if ({busy,done} !== 2'b01 || result !== expected)
                $fatal(1,"a=%h b=%h high=%b got=%h want=%h",lhs,rhs,high,result,expected);
            accept = 1;
            enable = 0;
            @(negedge clk);
            if (done !== 1 || result !== expected) $fatal(1,"hold");
            enable = 1;
            @(negedge clk);
            accept = 0;
            if ({busy,done} !== 0) $fatal(1,"accept");
            checks = checks + 1;
        end
    endtask
    task pair;
        input [31:0] lhs,rhs;
        begin
            check_half(lhs,rhs,0);
            check_half(lhs,rhs,1);
        end
    endtask
    initial begin
        repeat (2) @(negedge clk);
        reset = 0;
        // 暂停时取消仍应立即生效。
        start = 1; inst = 32'h001c0000; a = 9; b = 7;
        @(negedge clk);
        start = 0;
        repeat (5) @(negedge clk);
        enable = 0; cancel = 1;
        @(negedge clk);
        if ({busy,done} !== 0) $fatal(1,"cancel");
        cancel = 0; enable = 1;
        pair(8704,13);
        pair(-8704,13);
        pair(8704,-13);
        pair(-8704,-13);
        pair(0,-1);
        pair(32'h80000000,2);
        pair(32'h80000000,-1);
        pair(32'h80000000,32'h80000000);
        pair(32'h7fffffff,32'h7fffffff);
        for (i=0; i<128; i=i+1) begin
            x = $random;
            y = $random;
            pair(x,y);
        end
        if ({off_ok,on_ok} !== 2'b11) $fatal(1,"core timeout");
        $display("A4.1 MUL PASS: %0d half checks; pause, cancel, hold", checks);
        $finish;
    end
endmodule

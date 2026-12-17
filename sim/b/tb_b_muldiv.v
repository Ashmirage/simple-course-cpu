`timescale 1ns / 1ps
module tb_b_muldiv;
    localparam [31:0] MUL = 32'h001d0823, DIVU = 32'h00210823,
                      MODU = 32'h00218823, MAXU = 32'hffffffff;
    reg clk, reset, enable, cancel, start, accept;
    reg [31:0] inst, src1, src2, expected;
    wire busy, done;
    wire [31:0] result;
    integer test_id, errors;

    b_muldiv dut(.clk(clk), .reset(reset), .enable(enable), .cancel(cancel),
        .start(start), .inst(inst), .src1(src1), .src2(src2), .accept(accept),
        .busy(busy), .done(done), .result(result));

    // 在下降沿驱动输入，检查上升沿更新后的稳定输出。
    task tick;
        begin
            #5 clk = 1;
            #5 clk = 0;
        end
    endtask

    task verify;
        input ok;
        input [7:0] phase;
        begin
            if (ok !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL id=%0d phase=%0d t=%0t busy=%b done=%b result=%h expected=%h",
                         test_id, phase, $time, busy, done, result, expected);
            end
        end
    endtask

    task launch;
        input [31:0] code, a, b, answer;
        begin
            test_id = test_id + 1;
            inst = code; src1 = a; src2 = b; expected = answer;
            verify(!busy && !done, 1);
            start = 1;
            tick;
            start = 0;
            verify(busy && !done, 2);
        end
    endtask

    // 按预期拍数检查，既能发现提前结束，也不会因等不到 done 而卡住。
    task finish_op;
        input integer cycles;
        input hold_done;
        begin
            repeat (cycles-1) begin
                tick;
                verify(busy && !done, 3);
            end
            tick;
            verify(!busy && done && result == expected, 4);
            if (hold_done) begin
                // 暂停时即使给出接收信号也不能清除结果。
                enable = 0; accept = 1;
                repeat (3) begin
                    tick;
                    verify(!busy && done && result == expected, 5);
                end
                enable = 1; accept = 0;
                repeat (2) begin
                    tick;
                    verify(!busy && done && result == expected, 6);
                end
            end
            accept = 1;
            tick;
            accept = 0;
            verify(!busy && !done, 7);
        end
    endtask

    task check;
        input [31:0] code, a, b, answer;
        input integer cycles;
        begin
            launch(code,a,b,answer);
            finish_op(cycles,0);
        end
    endtask

    task abort_op;
        input by_reset;
        begin
            enable = 0; reset = by_reset; cancel = !by_reset;
            tick;
            verify(!busy && !done && result == 0, 8);
            reset = 0; cancel = 0; enable = 1;
            repeat (2) begin
                tick;
                verify(!busy && !done && result == 0, 9);
            end
        end
    endtask

    initial begin
        clk = 0; reset = 1; enable = 0; cancel = 0; start = 0; accept = 0;
        test_id = 0; errors = 0; expected = 0; inst = 0; src1 = 0; src2 = 0;
        tick;
        verify(!busy && !done && result == 0, 0);
        reset = 0; enable = 1;

        // 1～3：学号数据；接收后下一拍直接启动下一条。
        check(MUL, MAXU, 7887, 7886, 1);
        check(DIVU, 7887, 13, 606, 32);
        check(MODU, 7887, 13, 9, 32);
        // 4～11：无符号边界、高位为 1、被除数较小、相等、零和一。
        check(MUL, MAXU, MAXU, 32'hfffffffe, 1);
        check(DIVU, MAXU, 2, 32'h7fffffff, 32);
        check(MODU, MAXU, 2, 1, 32);
        check(DIVU, 7887, MAXU, 0, 32);
        check(MODU, 7887, MAXU, 7887, 32);
        check(DIVU, MAXU, MAXU, 1, 32);
        check(MODU, 0, 13, 0, 32);
        check(DIVU, MAXU, 1, MAXU, 32);
        // 12～13：项目约定的除零结果。
        check(DIVU, 7887, 0, MAXU, 1);
        check(MODU, 7887, 0, 7887, 1);

        // 14：运算中暂停，改变外部输入并尝试重复启动。
        launch(DIVU,7887,13,606);
        repeat (8) tick;
        enable = 0; inst = MUL; src1 = 0; src2 = 0;
        repeat (3) begin
            tick;
            verify(busy && !done && dut.round == 8, 10);
        end
        enable = 1; start = 1;
        tick;
        start = 0;
        verify(busy && !done && dut.round == 9, 11);
        finish_op(23,0);
        // 15：运算完成后暂停，再延迟接收。
        launch(MODU,7887,13,9);
        finish_op(32,1);
        // 16～18：运算中取消、中途复位、完成未接收时取消。
        launch(DIVU,7887,13,606);
        repeat (8) tick;
        abort_op(0);
        launch(MODU,7887,13,9);
        repeat (8) tick;
        abort_op(1);
        launch(MUL,MAXU,7887,7886);
        tick;
        verify(!busy && done && result == expected,12);
        abort_op(0);
        // 19：目的寄存器为 r0 时仍完成运算，屏蔽写回由整机验证。
        check(32'h00210820,7887,13,606,32);
        // 20：普通指令不能启动本单元。
        test_id = test_id + 1;
        inst = 32'h00100823; start = 1;
        tick;
        start = 0;
        verify(!busy && !done,13);
        if (errors != 0 || test_id != 20)
            $fatal(1,"B_MULDIV FAIL: %0d errors",errors);
        else
            $display("B_MULDIV PASS: %0d/20",test_id);
        $finish;
    end
endmodule

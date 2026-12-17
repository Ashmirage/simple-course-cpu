`timescale 1ns / 1ps
// 独立验证预测器。下面的流水寄存器和冲刷控制只是测试模型，整机仍需联调。
module tb_b_front;
    reg clk, pause, id_valid, ex_valid;
    reg [31:0] if_pc, id_pc, inst, src1, src2;
    reg [31:0] ex_pc, ex_inst, ex_src1, ex_src2, ex_pred;
    wire [31:0] pred_00, pred_10, pred_01, pred_pc, actual_pc;
    integer test_id, errors;
    // 下标依次表示向后预测、直接跳转提前改向。四路同时看同一条指令。
    b_next_pc #(.PRED_BACK(0), .EARLY_JUMP(0)) p00(id_pc, inst, pred_00);
    b_next_pc #(.PRED_BACK(1), .EARLY_JUMP(0)) p10(id_pc, inst, pred_10);
    b_next_pc #(.PRED_BACK(0), .EARLY_JUMP(1)) p01(id_pc, inst, pred_01);
    b_next_pc dut(id_pc, inst, pred_pc);
    b_execute alu(.pc(ex_pc), .inst(ex_inst), .src1(ex_src1), .src2(ex_src2),
                  .result(), .actual_pc(actual_pc));

    // 只用双开一路驱动简化前端。必须比较同一条指令锁存的预测和实际地址。
    wire flush = !pause && ex_valid && (ex_pred != actual_pc);
    wire redirect = !pause && !flush && id_valid && (pred_pc != id_pc + 32'd4);
    always @(posedge clk) begin
        if (flush) begin
            if_pc <= actual_pc;
            id_valid <= 0;
            ex_valid <= 0;
        end else if (!pause) begin
            ex_valid <= id_valid;
            ex_pc <= id_pc;
            ex_inst <= inst;
            ex_src1 <= src1;
            ex_src2 <= src2;
            ex_pred <= pred_pc;
            if_pc <= redirect ? pred_pc : if_pc + 32'd4;
            id_valid <= !redirect;
            id_pc <= if_pc;
            inst <= 32'h02800000; // 后续取指用普通顺序指令占位
        end
    end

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
                $display("FAIL case=%0d phase=%0d time=%0t", test_id, phase, $time);
            end
        end
    endtask

    // 每组从 ID 地址 100、IF 地址 104 开始，手算期望地址。
    task check;
        input [31:0] code, a, b, back_only, jump_only, both, target;
        input freeze;
        reg early, miss;
        begin
            test_id = test_id + 1;
            id_pc = 100; if_pc = 104; id_valid = 1; ex_valid = 0;
            inst = code; src1 = a; src2 = b;
            early = (both != 104); miss = (both != target);
            if (freeze) begin
                pause = 1;
                repeat (2) begin
                    tick;
                    verify(!redirect && !flush && if_pc == 104 && id_valid &&
                           id_pc == 100 && inst == code && !ex_valid, 1);
                end
                pause = 0;
            end
            #2;
            verify(pred_00 == 104 && pred_10 == back_only && pred_01 == jump_only &&
                   pred_pc == both && redirect == early, 2);
            #3 clk = 1;
            #5 clk = 0;
            if (freeze) begin
                pause = 1;
                repeat (2) begin
                    tick;
                    verify(!flush && !redirect && ex_valid && ex_pc == 100 &&
                           ex_pred == both && actual_pc == target && id_valid == !early &&
                           if_pc == (early ? both : 108), 3);
                end
                pause = 0;
            end
            #2;
            verify(ex_valid && ex_pred == both && actual_pc == target &&
                   flush == miss && id_valid == !early && if_pc == (early ? both : 108), 4);
            #3 clk = 1;
            #5 clk = 0;
            if (miss)
                verify(if_pc == target && !id_valid && !ex_valid, 5);
            else
                verify(id_valid && ex_valid == !early && if_pc == (early ? target+4 : 112)
                       && id_pc == (early ? target : 108), 6);
            tick;
            verify(!flush && id_valid && (!miss || (id_pc == target && if_pc == target+4)), 7);
        end
    endtask

    initial begin
        clk = 0; pause = 0; test_id = 0; errors = 0;
        ex_pc = 0; ex_inst = 0; ex_pred = 0; ex_src1 = 0; ex_src2 = 0;
        // 机器码、两个源值、仅回跳、仅直接跳转、双开、真实地址、暂停测试
        check(32'h02800000, 0, 0, 104,104,104,104,0); // 普通指令
        check(32'h5ffffd20, 3, 0,  96,104, 96, 96,0); // bne 回跳，猜对
        check(32'h5ffffd20, 0, 0,  96,104, 96,104,0); // 循环退出，猜错
        check(32'h58000844, 7, 7, 104,104,104,108,0); // beq 向前跳，猜错
        check(32'h58000844, 7, 8, 104,104,104,104,0);
        check(32'h47fffcff, 1, 0,  96,104, 96, 96,0); // bnez 负偏移
        check(32'h400008a0, 0, 0, 104,104,104,108,0); // beqz 正偏移
        check(32'h50000c00, 0, 0, 104,112,112,112,0); // b 无二次冲刷
        check(32'h53fffbff, 0, 0, 104, 92, 92, 92,0); // b 负偏移
        check(32'h54010000, 0, 0, 104,356,356,356,0); // bl
        check(32'h4c0000a0,212,0, 104,104,104,212,0); // jirl 等执行级纠正
        check(32'h5ffffd20, 0, 0,  96,104, 96,104,1); // 暂停后纠错
        check(32'h50000c00, 0, 0, 104,112,112,112,1); // 暂停后提前改向
        if (errors != 0 || test_id != 13)
            $fatal(1, "B_FRONT FAIL: %0d errors", errors);
        else
            $display("B_FRONT PASS: %0d/13", test_id);
        $finish;
    end
endmodule

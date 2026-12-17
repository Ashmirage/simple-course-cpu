`timescale 1ns / 1ps

// 每 10 ns 施加一组独立输入，5 ns 后核对计算结果和实际下一地址。
// src1、src2 是模拟的寄存器值。本测试不连接寄存器堆、存储器和乘除法单元。
module tb_b_execute;
    reg [31:0] pc, inst, src1, src2;
    wire [31:0] result, actual_pc;
    reg [31:0] expected_result, expected_pc;
    integer test_id, errors;

    b_execute dut (
        .pc(pc), .inst(inst), .src1(src1), .src2(src2),
        .result(result), .actual_pc(actual_pc)
    );

    task check;
        input [31:0] code, current_pc, a, b, want_result, want_pc;
        begin
            test_id = test_id + 1;
            inst = code;
            pc = current_pc;
            src1 = a;
            src2 = b;
            expected_result = want_result;
            expected_pc = want_pc;
            #5;
            if (result !== expected_result || actual_pc !== expected_pc) begin
                errors = errors + 1;
                $display("FAIL id=%0d inst=%h result=%h expected=%h pc_out=%h expected=%h",
                         test_id, inst, result, expected_result, actual_pc, expected_pc);
            end
            #5;
        end
    endtask

    initial begin
        test_id = 0;
        errors = 0;
        // 参数顺序：机器码、当前 PC、源值 1、源值 2、预期 result、预期 actual_pc。
        // 1～7：常量、逻辑运算、访存地址。
        check(32'h14000043, 16, 0, 0, 8192, 20);                     // lu12i.w
        check(32'h1c000024, 256, 0, 0, 4352, 260);                   // pcaddu12i
        check(32'h03600023, 8, 32'hffffffff, 0, 2048, 12);           // andi
        check(32'h03bb3c63, 12, 4096, 0, 7887, 16);                  // ori
        check(32'h03c3fc64, 16, 7887, 0, 7728, 20);                  // xori
        check(32'h28801025, 32, 32'h10000000, 0, 32'h10000004, 36);  // ld.w
        check(32'h29801023, 28, 32'h10000000, 7887, 32'h10000004, 32); // st.w

        // 8～23：每条条件分支各测一次跳转和顺序执行。
        check(32'h58000844, 216, 2026, 2026, 0, 224); // beq
        check(32'h58000844, 216, 2026, 7887, 0, 220);
        check(32'h5c000843, 204, 2026, 7887, 0, 212); // bne
        check(32'h5c000843, 204, 7887, 7887, 0, 208);
        check(32'h60000843, 100, 32'hffffffff, 7887, 0, 108); // blt
        check(32'h60000843, 100, 7887, 7887, 0, 104);
        check(32'h64000843, 100, 7887, 7887, 0, 108); // bge
        check(32'h64000843, 100, 32'hffffffff, 7887, 0, 104);
        check(32'h68000843, 100, 7887, 32'hffffffff, 0, 108); // bltu
        check(32'h68000843, 100, 32'hffffffff, 7887, 0, 104);
        check(32'h6c000843, 100, 32'hffffffff, 7887, 0, 108); // bgeu
        check(32'h6c000843, 100, 2026, 7887, 0, 104);
        check(32'h400008a0, 100, 0, 7887, 0, 108); // beqz 不使用第二源
        check(32'h400008a0, 100, 7887, 7887, 0, 104);
        check(32'h47fffcff, 100, 7887, 7887, 0, 96); // bnez 回跳
        check(32'h47fffcff, 100, 0, 7887, 0, 104);

        // 24～30：直接跳转、调用、间接跳转与返回。
        check(32'h50000c00, 236, 0, 0, 0, 248);    // b 向前 12 字节
        check(32'h53fffbff, 100, 0, 0, 0, 92);     // b 向后 8 字节
        check(32'h54010000, 256, 0, 0, 260, 512);  // bl
        check(32'h4c000025, 208, 104, 0, 212, 104); // jirl r5,r1,0
        check(32'h4c0000a0, 116, 212, 0, 120, 212); // jirl r0,r5,0，核心另行屏蔽写 r0
        check(32'h4c0004a5, 208, 100, 0, 212, 104); // jirl r5,r5,4
        check(32'h4ffff825, 208, 100, 0, 212, 92);  // jirl r5,r1,-8

        // 31～40：符号扩展、分段偏移、地址回绕、长运算及非 B 指令。
        check(32'h28bff025, 0, 100, 0, 96, 4);     // ld.w 偏移 -4
        check(32'h29bff023, 0, 100, 7887, 96, 4);  // st.w 偏移 -4
        check(32'h1dffffe4, 4096, 0, 0, 0, 4100);  // pcaddu12i 立即数 -1
        check(32'h400000a1, 0, 0, 0, 0, 32'h40000); // beqz 的偏移高段为 1
        check(32'h54000001, 0, 0, 0, 4, 32'h40000); // bl 的偏移高段为 1
        check(32'h53ffffff, 0, 0, 0, 0, 32'hfffffffc); // b 偏移 -4
        check(32'h001d0823, 100, 7887, 13, 0, 104); // 长运算只检查单拍默认输出
        check(32'h00210823, 100, 7887, 13, 0, 104);
        check(32'h00218823, 100, 7887, 13, 0, 104);
        check(32'h00100823, 32'hfffffffc, 1, 2, 0, 0); // A 的 add.w
        if (errors != 0 || test_id != 40)
            $fatal(1, "B_EXECUTE FAIL: %0d errors in %0d tests", errors, test_id);
        else
            $display("B_EXECUTE PASS: 40/40");
        $finish;
    end
endmodule

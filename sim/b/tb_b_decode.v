`timescale 1ns / 1ps

// 独立组合逻辑测试：每 10 ns 换一条机器码，无需时钟或整机工程。
module tb_b_decode;
    reg [31:0] inst;
    wire hit, use1, use2, we, load, store, long_op;
    wire [4:0] rs1, rs2, rd;
    integer test_id, errors;

    b_decode dut (
        .inst(inst), .hit(hit), .use1(use1), .use2(use2),
        .rs1(rs1), .rs2(rs2), .we(we), .rd(rd),
        .load(load), .store(store), .long_op(long_op)
    );

    // 期望值包含全部十个输出。即使读 r0，使用标志也必须有效。
    wire [21:0] actual = {hit, use1, use2, rs1, rs2, we, rd, load, store, long_op};
    reg [21:0] expected;
    task check;
        input [31:0] code;
        input [1:0] src_use;
        input [4:0] src1, src2;
        input write_en;
        input [4:0] dest;
        input [2:0] flags; // 依次为加载、存储、长运算
        begin
            test_id = test_id + 1;
            inst = code;
            expected = {1'b1, src_use, src1, src2, write_en, dest, flags};
            #5;
            compare_outputs;
            #5;
        end
    endtask

    task reject;
        input [31:0] code;
        begin
            test_id = test_id + 1;
            inst = code;
            expected = 22'd0;
            #5;
            compare_outputs;
            #5;
        end
    endtask

    task compare_outputs;
        begin
            if (actual !== expected) begin
                errors = errors + 1;
                $display("FAIL id=%0d inst=%h actual=%b expected=%b", test_id, inst, actual, expected);
            end
        end
    endtask

    initial begin
        test_id = 0;
        errors = 0;
        // 前 21 项对应手册 B01 至 B21。使用独立机器码，不引用译码器常量。
        //    机器码         读口  源1 源2 写 目的 特殊标志
        check(32'h14000043, 2'b00, 0, 0, 1, 3, 3'b000); // lu12i.w
        check(32'h1c000024, 2'b00, 0, 0, 1, 4, 3'b000); // pcaddu12i
        check(32'h03600023, 2'b10, 1, 0, 1, 3, 3'b000); // andi
        check(32'h03bb3c63, 2'b10, 3, 0, 1, 3, 3'b000); // ori
        check(32'h03c3fc64, 2'b10, 3, 0, 1, 4, 3'b000); // xori
        check(32'h28801025, 2'b10, 1, 0, 1, 5, 3'b100); // ld.w
        check(32'h29801023, 2'b11, 1, 3, 0, 0, 3'b010); // st.w
        check(32'h58000844, 2'b11, 2, 4, 0, 0, 3'b000); // beq
        check(32'h5c000843, 2'b11, 2, 3, 0, 0, 3'b000); // bne
        check(32'h60000843, 2'b11, 2, 3, 0, 0, 3'b000); // blt
        check(32'h64000843, 2'b11, 2, 3, 0, 0, 3'b000); // bge
        check(32'h68000843, 2'b11, 2, 3, 0, 0, 3'b000); // bltu
        check(32'h6c000843, 2'b11, 2, 3, 0, 0, 3'b000); // bgeu
        check(32'h400008a0, 2'b10, 5, 0, 0, 0, 3'b000); // beqz
        check(32'h47fffcff, 2'b10, 7, 0, 0, 0, 3'b000); // bnez 负偏移
        check(32'h50000c00, 2'b00, 0, 0, 0, 0, 3'b000); // b
        check(32'h54010000, 2'b00, 0, 0, 1, 1, 3'b000); // bl
        check(32'h4c000025, 2'b10, 1, 0, 1, 5, 3'b000); // jirl
        check(32'h001d0823, 2'b11, 1, 2, 1, 3, 3'b001); // mulh.wu
        check(32'h00210823, 2'b11, 1, 2, 1, 3, 3'b001); // div.wu
        check(32'h00218823, 2'b11, 1, 2, 1, 3, 3'b001); // mod.wu

        // 第 22 至 42 项：队友的指令不应命中 B 译码器。
        reject(32'h00100823); // add.w
        reject(32'h00110823); // sub.w
        reject(32'h00a00823); // addi.w
        reject(32'h00148823); // and
        reject(32'h00150823); // or
        reject(32'h00158823); // xor
        reject(32'h00140823); // nor
        reject(32'h00170823); // sll.w
        reject(32'h00178823); // srl.w
        reject(32'h00180823); // sra.w
        reject(32'h00408823); // slli.w
        reject(32'h00448823); // srli.w
        reject(32'h00488823); // srai.w
        reject(32'h00120823); // slt
        reject(32'h00128823); // sltu
        reject(32'h00800823); // slti
        reject(32'h00900823); // sltui
        reject(32'h001c0823); // mul.w
        reject(32'h001c8823); // mulh.w
        reject(32'h00200823); // div.w
        reject(32'h00208823); // mod.w
        // 边界用例：返回、源目的同号、读零寄存器、最高编号和未识别指令。
        check(32'h4c000020, 2'b10, 1, 0, 1, 0, 3'b000);
        check(32'h4c0004a5, 2'b10, 5, 0, 1, 5, 3'b000);
        check(32'h29800000, 2'b11, 0, 0, 0, 0, 3'b010);
        check(32'h00217c1f, 2'b11, 0, 31, 1, 31, 3'b001);
        reject(32'hffffffff);
        if (errors != 0 || test_id != 47)
            $fatal(1, "B_DECODE FAIL: %0d errors in %0d tests", errors, test_id);
        else
            $display("B_DECODE PASS: 47/47");
        $finish;
    end
endmodule

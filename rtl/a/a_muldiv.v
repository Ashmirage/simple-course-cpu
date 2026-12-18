`timescale 1ns / 1ps
`include "cpu_defs.vh"

// A18～A21 共用计数器和握手控制。普通除法迭代 32 轮，DIV_FAST 允许启动沿直接给出特例结果。
module a_muldiv #(parameter integer DIV_FAST = 1) (
    input  wire clk, reset, enable, cancel, start, accept,
    input  wire [31:0] inst, src1, src2,
    output reg busy, done,
    output reg [31:0] result,
    output reg last_div_fast
);
    reg [63:0] acc, shifted;
    reg [31:0] multiplier;
    reg [4:0] bit_index;
    reg high_word;

    // 补码乘数的第 31 位权重为负，其余位的权重为正。
    // shifted 已经是符号扩展后的被乘数乘以 2^bit_index。
    wire last = bit_index == 31;
    wire [63:0] next_acc = !multiplier[0] ? acc :
                           last ? acc - shifted : acc + shifted;
    wire is_mul = inst[31:15] == `OP_MUL_W || inst[31:15] == `OP_MULH_W;

    // 除法先处理无符号幅值，最后恢复符号。最小负数的幅值可用无符号 32 位表示。
    wire is_div = inst[31:15] == `OP_DIV_W || inst[31:15] == `OP_MOD_W;
    reg dividing, want_rem, neg_q, neg_r;
    reg [31:0] dividend_q, divisor, remainder;
    wire [31:0] abs_a = src1[31] ? (~src1 + 32'd1) : src1;
    wire [31:0] abs_b = src2[31] ? (~src2 + 32'd1) : src2;

    // 先排除除零，避免把 0/0 当作相等或把 0 误判为 2 的幂。
    wire smaller = abs_a < abs_b;
    wire by_one = src2 == 32'd1;
    wire by_neg_one = src2 == 32'hffff_ffff;
    wire equal_nonzero = src1 == src2 && src2 != 0;
    wire [31:0] low_mask = abs_b - 32'd1;
    wire power_two = abs_b != 0 && (abs_b & low_mask) == 0;
    wire fast_hit = DIV_FAST && is_div && src2 != 0 &&
                    (smaller || by_one || by_neg_one || equal_nonzero || power_two);

    // 2^k 的幅值仅第 k 位为 1。五个掩码并行提取 k 的各个二进制位。
    // 例如 8 的第 3 位为 1，命中最低两组掩码，得到 00011。
    // 仅在实际接收有符号除法请求时记录路径，取余和空闲期间保持。
    always @(posedge clk) begin
        if (reset || cancel)
            last_div_fast <= 1'b0;
        else if (enable && start && !busy && !done && inst[31:15] == `OP_DIV_W)
            last_div_fast <= fast_hit;
    end

    wire [4:0] shift_k;
    assign shift_k[0] = |(abs_b & 32'haaaa_aaaa);
    assign shift_k[1] = |(abs_b & 32'hcccc_cccc);
    assign shift_k[2] = |(abs_b & 32'hf0f0_f0f0);
    assign shift_k[3] = |(abs_b & 32'hff00_ff00);
    assign shift_k[4] = |(abs_b & 32'hffff_0000);

    // 先算幅值再恢复符号。负数直接算术右移会向下取整，不符合向零截断。
    wire [31:0] pow_q = abs_a >> shift_k;
    wire [31:0] pow_r = abs_a & low_mask;
    wire [31:0] signed_q = (src1[31] ^ src2[31]) ? (~pow_q + 32'd1) : pow_q;
    wire [31:0] signed_r = src1[31] ? (~pow_r + 32'd1) : pow_r;

    // 重叠条件优先处理 ±1，再看相等、幅值更小，最后走移位掩码。
    // 最小负数取反加一仍为 0x80000000，与项目约定一致。
    wire [31:0] fast_q = by_one ? src1 :
                         by_neg_one ? (~src1 + 32'd1) :
                         equal_nonzero ? 32'd1 : smaller ? 0 : signed_q;
    wire [31:0] fast_r = (by_one || by_neg_one || equal_nonzero) ? 0 :
                         smaller ? src1 : signed_r;

    // 从最高位起每次移入一位。若试减会借位，保留原试除数值，相当于恢复余数。
    // 正常除法每轮末 remainder < divisor，故下一轮上界为 2*divisor-1。
    wire [32:0] trial = {remainder, dividend_q[31]};
    wire [32:0] diff = trial - {1'b0, divisor};
    wire fits = !diff[32];
    wire [31:0] next_rem = fits ? diff[31:0] : trial[31:0];
    // 未处理的被除数逐位移出，新产生的商位从右边填入。
    wire [31:0] next_q = {dividend_q[30:0], fits};
    wire [31:0] magnitude = want_rem ? next_rem : next_q;
    wire negate = want_rem ? neg_r : neg_q;
    wire [31:0] div_result = negate ? (~magnitude + 32'd1) : magnitude;

    always @(posedge clk) begin
        if (reset || cancel) begin
            busy   <= 0;
            done   <= 0;
            result <= 0;
        end else if (enable) begin
            if (done) begin
                // 下游未接收时结果保持稳定，不能重复启动。
                if (accept) done <= 0;
            end else if (busy) begin
                if (dividing) begin
                    if (last) begin
                        // 取本轮新值，避免漏掉商的最低位。
                        result <= div_result;
                        busy <= 0;
                        done <= 1;
                    end else begin
                        dividend_q <= next_q;
                        remainder <= next_rem;
                        bit_index <= bit_index + 1'b1;
                    end
                end else if (last) begin
                    // 必须包含本拍符号位的贡献，不能直接取旧 acc。
                    result <= high_word ? next_acc[63:32] : next_acc[31:0];
                    busy <= 0;
                    done <= 1;
                end else begin
                    acc        <= next_acc;
                    shifted    <= shifted << 1;
                    multiplier <= multiplier >> 1;
                    bit_index  <= bit_index + 1'b1;
                end
            end else if (start && fast_hit) begin
                // 结果仍由寄存器保存，下一拍才能接收。暂停时与普通结果同样保持。
                result <= inst[31:15] == `OP_MOD_W ? fast_r : fast_q;
                busy   <= 0;
                done   <= 1;
            end else if (start && (is_mul || is_div)) begin
                // 启动后前递来源会变化，因此只在启动沿锁存运算参数。
                dividing  <= is_div;
                bit_index <= 0;
                busy      <= 1;
                if (is_div) begin
                    dividend_q <= abs_a;
                    divisor    <= abs_b;
                    remainder  <= 0;
                    want_rem   <= inst[31:15] == `OP_MOD_W;
                    // 除零时每轮减 0 都成功，商自然全 1，禁止改商符号。
                    // 最小负数除以 -1 的幅值为 0x80000000，保留低 32 位。
                    neg_q <= (src1[31] ^ src2[31]) && src2 != 0;
                    neg_r <= src1[31];
                end else begin
                    shifted    <= {{32{src1[31]}}, src1};
                    multiplier <= src2;
                    high_word  <= inst[31:15] == `OP_MULH_W;
                    acc        <= 0;
                end
            end
        end
    end
endmodule

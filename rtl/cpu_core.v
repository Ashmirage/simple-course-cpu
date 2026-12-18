`timescale 1ns / 1ps
`include "cpu_defs.vh"

// 五级流水线。取指看 imem_addr，实际提交看 debug_pc。
module cpu_core #(
    parameter integer FWD_EN = 1,
    parameter integer DIV_FAST = 1,
    // 条件分支预测和直接跳转提前改向可独立关闭。
    parameter integer PRED_BACK = 1,
    parameter integer EARLY_JUMP = 1
) (
    input  wire        clk, reset, enable,

    // 取指接口：PC 送往 ROM，机器码从 imem_rdata 返回。
    output wire [31:0] imem_addr,
    input  wire [31:0] imem_rdata,
    input  wire        imem_error,

    // 数据接口：写选通的每一位对应一个字节。
    output wire        dmem_en,
    output wire [ 3:0] dmem_wstrb,
    output wire [31:0] dmem_addr, dmem_wdata,
    input  wire [31:0] dmem_rdata,
    input  wire        dmem_error,

    // 故障与调试接口，可在仿真中按提交沿追踪指令。
    output reg         fault,
    output wire        debug_commit,
    output wire [31:0] debug_pc, debug_inst,
    output wire        debug_wen,
    output wire [ 4:0] debug_wnum,
    output wire [31:0] debug_wdata,
    output wire last_div_fast
);

    // 每条指令的 PC、机器码和有效位随数据同行。valid=0 表示气泡。
    wire run = enable && !reset && !fault;
    wire [31:0] if_pc;
    reg id_valid, ex_valid, mem_valid, wb_valid;
    reg [31:0] id_pc, ex_pc, mem_pc, wb_pc;
    reg [31:0] id_inst, ex_inst, mem_inst, wb_inst;
    reg id_fetch_err, ex_bad, mem_bad;

    // ID：两组并行译码。只允许一组命中，未命中或重复命中随指令报错。
    wire a_hit, a_long, a_use1, a_use2, a_we, use_imm;
    wire b_hit, b_long, b_use1, b_use2, b_we, load, store;
    wire [4:0] a_rs1, a_rs2, a_rd, b_rs1, b_rs2, b_rd;
    wire [3:0] alu_op;
    wire [31:0] imm, rdata1, rdata2, pred_pc;
    a_decode u_a_decode (
        .inst(id_inst), .hit(a_hit), .long_op(a_long), .use_imm(use_imm),
        .use1(a_use1), .use2(a_use2), .we(a_we), .rs1(a_rs1), .rs2(a_rs2),
        .rd(a_rd), .op(alu_op), .imm(imm)
    );
    b_decode u_b_decode (
        .inst(id_inst), .hit(b_hit), .long_op(b_long), .load(load), .store(store),
        .use1(b_use1), .use2(b_use2), .we(b_we), .rs1(b_rs1), .rs2(b_rs2), .rd(b_rd)
    );
    wire legal = a_hit ^ b_hit;
    wire used1 = b_hit ? b_use1 : a_use1;
    wire used2 = b_hit ? b_use2 : a_use2;
    wire [4:0] raddr1 = b_hit ? b_rs1 : a_rs1;
    wire [4:0] raddr2 = b_hit ? b_rs2 : a_rs2;
    wire [4:0] waddr = b_hit ? b_rd : a_rd;
    wire reg_we = b_hit ? b_we : a_we;
    b_next_pc #(.PRED_BACK(PRED_BACK), .EARLY_JUMP(EARLY_JUMP)) u_b_next_pc (
        .pc(id_pc), .inst(id_inst), .pred_pc(pred_pc)
    );

    reg [4:0] ex_src1, ex_src2, ex_rd, mem_rd, wb_rd;
    reg [31:0] ex_a, ex_b, ex_imm, ex_pred, mem_result, mem_store, wb_data;
    reg [3:0] ex_op;
    reg ex_is_b, ex_long;
    reg ex_use_imm, ex_we, mem_reg_we, wb_we;
    reg ex_access, ex_store, mem_access, mem_write;
    reg [1:0] ex_sel, mem_sel;

    // WB：写口和调试口使用同一条指令。即使当拍 MEM 出错，老 WB 仍然完成。
    assign debug_commit = run && wb_valid;
    assign debug_pc     = debug_commit ? wb_pc : 0;
    assign debug_inst   = debug_commit ? wb_inst : 0;
    assign debug_wen    = debug_commit && wb_we && wb_rd != 0;
    assign debug_wnum   = debug_wen ? wb_rd : 0;
    assign debug_wdata  = debug_wen ? wb_data : 0;
    regfile u_regfile (
        .clk(clk), .reset(reset), .raddr1(raddr1), .raddr2(raddr2),
        .rdata1(rdata1), .rdata2(rdata2), .we(debug_wen),
        .waddr(wb_rd), .wdata(wb_data)
    );

    // ID 与 WB 同沿读写时，寄存器堆在采样前仍为旧值，直接旁路写回数据。
    wire [31:0] snap1 = !used1 || raddr1 == 0 ? 0 :
                        debug_wen && wb_rd == raddr1 ? wb_data : rdata1;
    wire [31:0] snap2 = !used2 || raddr2 == 0 ? 0 :
                        debug_wen && wb_rd == raddr2 ? wb_data : rdata2;

    // 只有实际写非零寄存器的合法指令可以提供结果。
    wire ex_writer = ex_valid && !ex_bad && ex_we && ex_rd != 0;
    wire mem_writer = mem_valid && !mem_bad && mem_reg_we && mem_rd != 0;
    wire mem_fault;
    wire forward_active = run && ex_valid && !ex_bad && !mem_fault;
    wire [1:0] fwd_sel1, fwd_sel2;
    wire [31:0] src1, src2;
    a_forward #(.FWD_EN(FWD_EN)) u_forward1 (
        .active(forward_active), .rs(ex_src1), .snapshot(ex_a),
        .mem_writer(mem_writer), .mem_load(mem_sel == `WB_MEM),
        .mem_rd(mem_rd), .mem_value(mem_result),
        .wb_writer(debug_wen), .wb_rd(wb_rd), .wb_value(wb_data),
        .sel(fwd_sel1), .value(src1)
    );
    a_forward #(.FWD_EN(FWD_EN)) u_forward2 (
        .active(forward_active), .rs(ex_src2), .snapshot(ex_b),
        .mem_writer(mem_writer), .mem_load(mem_sel == `WB_MEM),
        .mem_rd(mem_rd), .mem_value(mem_result),
        .wb_writer(debug_wen), .wb_rd(wb_rd), .wb_value(wb_data),
        .sel(fwd_sel2), .value(src2)
    );
    wire [31:0] alu_result;
    a_execute u_alu (
        .a(src1), .b(ex_use_imm ? ex_imm : src2), .op(ex_op), .result(alu_result)
    );

    // 乘除法占用 EX。首次进入只启动一次，完成后随 EX/MEM 装入一起接收。
    wire [31:0] b_result, actual_pc;
    b_execute u_b_execute (
        .pc(ex_pc), .inst(ex_inst), .src1(src1), .src2(src2),
        .result(b_result), .actual_pc(actual_pc)
    );

    // 指令阻塞期间保持 EX 归属，只向选中的乘除法单元握手。
    wire a_busy, a_done, b_busy, b_done;
    wire [31:0] a_md_result, b_md_result;
    wire md_busy = ex_is_b ? b_busy : a_busy;
    wire md_done = ex_is_b ? b_done : a_done;
    wire [31:0] md_result = ex_is_b ? b_md_result : a_md_result;
    wire ex_md = ex_valid && !ex_bad && ex_long;
    wire md_start = run && !mem_fault && ex_md && !md_busy && !md_done;
    wire md_accept = run && !mem_fault && ex_md && md_done;
    wire md_wait = ex_md && !md_done;
    a_muldiv #(.DIV_FAST(DIV_FAST)) u_muldiv (
        .clk(clk), .reset(reset), .enable(run), .cancel(mem_fault || fault),
        .start(md_start && !ex_is_b), .accept(md_accept && !ex_is_b), .inst(ex_inst),
        .src1(src1), .src2(src2), .busy(a_busy), .done(a_done), .result(a_md_result),
        .last_div_fast(last_div_fast)
    );
    b_muldiv u_b_muldiv (
        .clk(clk), .reset(reset), .enable(run), .cancel(mem_fault || fault),
        .start(md_start && ex_is_b), .accept(md_accept && ex_is_b), .inst(ex_inst),
        .src1(src1), .src2(src2), .busy(b_busy), .done(b_done), .result(b_md_result)
    );

    wire stall_raw;
    a_hazard #(.FWD_EN(FWD_EN)) u_hazard (
        .id_active(id_valid && legal && !id_fetch_err),
        .use1(used1), .use2(used2), .rs1(raddr1), .rs2(raddr2),
        .ex_writer(ex_writer), .ex_load(ex_sel == `WB_MEM), .ex_rd(ex_rd),
        .mem_writer(mem_writer), .mem_rd(mem_rd), .stall_raw(stall_raw)
    );
    // MEM：只有合法、有效、未暂停的请求可以访问外设。老 WB 仍可提交。
    wire bus_fault;
    wire [31:0] load_data;
    b_memory u_b_memory (
        .valid(run && mem_valid && !mem_bad), .load(mem_access && !mem_write),
        .store(mem_write), .addr(mem_result), .store_data(mem_store),
        .rdata(dmem_rdata), .error(dmem_error), .dmem_en(dmem_en),
        .dmem_wstrb(dmem_wstrb), .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata),
        .wb_value(load_data), .mem_fault(bus_fault)
    );
    assign mem_fault = (run && mem_valid && mem_bad) || bus_fault;

    // EX 纠错清除两条年轻指令。ID 提前改向只丢弃顺序取到的那一条。
    wire redirect = run && !mem_fault && ex_valid && !ex_bad && ex_is_b &&
                    (actual_pc != ex_pred);
    wire predict_change = id_valid && legal && b_hit && !id_fetch_err &&
                          (pred_pc != id_pc + 32'd4);
    wire [3:0] ctrl_case = reset ? 1 : !run ? 2 : mem_fault ? 3 :
                           redirect ? 4 : md_wait ? 5 : stall_raw ? 6 :
                           predict_change ? 7 : 8;
    wire id_redirect = ctrl_case == 7;
    wire if_accept = ctrl_case == 8;
    assign imem_addr = if_pc;
    pc_reg u_pc (
        .clk(clk), .reset(reset), .enable(if_accept || redirect || id_redirect),
        .next_pc(redirect ? actual_pc : id_redirect ? pred_pc : if_pc + 32'd4), .pc(if_pc)
    );

    // 所有级在同一上升沿采样旧值。无效级的数据无需清零，副作用由 valid 屏蔽。
    always @(posedge clk) begin
        if (reset || (run && mem_fault)) begin
            fault     <= !reset;
            id_valid  <= 0;
            ex_valid  <= 0;
            mem_valid <= 0;
            wb_valid  <= 0;
        end else if (run) begin
            // MEM/WB：此时读内存数据才可替代地址，作为最后写回的值。
            wb_valid <= mem_valid;
            wb_pc    <= mem_pc;
            wb_inst  <= mem_inst;
            wb_we    <= mem_reg_we;
            wb_rd    <= mem_rd;
            wb_data  <= mem_sel == `WB_MEM ? load_data : mem_result;

            // 老 MEM 仍可进入 WB，下一拍必须清空 MEM，避免重复写内存。
            if (md_wait) begin
                mem_valid <= 0;
            end else begin
                // EX/MEM：存储地址来自 B 执行单元，待存数据来自前递后的第二源。
                mem_valid  <= ex_valid;
                mem_pc     <= ex_pc;
                mem_inst   <= ex_inst;
                mem_bad    <= ex_bad;
                mem_rd     <= ex_rd;
                mem_reg_we <= ex_we;
                mem_access <= ex_access;
                mem_write  <= ex_store;
                mem_sel    <= ex_sel;
                mem_result <= ex_md ? md_result : ex_is_b ? b_result : alu_result;
                mem_store  <= src2;

                // ID/EX：数据等待期间每拍插入一个气泡，老指令照常前进。
                ex_valid   <= id_valid && !redirect && !stall_raw;
                ex_pc      <= id_pc;
                ex_inst    <= id_inst;
                ex_bad     <= id_fetch_err || !legal;
                ex_src1    <= used1 ? raddr1 : 0;
                ex_src2    <= used2 ? raddr2 : 0;
                ex_a       <= snap1;
                ex_b       <= snap2;
                ex_op      <= alu_op;
                ex_imm     <= imm;
                ex_use_imm <= use_imm;
                ex_is_b    <= b_hit;
                ex_long    <= b_hit ? b_long : a_long;
                ex_pred    <= b_hit ? pred_pc : id_pc + 32'd4;
                ex_rd      <= waddr;
                ex_we      <= reg_we;
                ex_sel     <= load ? `WB_MEM : `WB_ALU;
                ex_access  <= load || store;
                ex_store   <= store;
            end

            // IF/ID：分支纠错优先于等待；等待时保持 PC 和整组 ID 数据。
            if (redirect || id_redirect) begin
                id_valid <= 0;
            end else if (if_accept) begin
                id_valid     <= 1;
                id_pc        <= if_pc;
                id_inst      <= imem_rdata;
                id_fetch_err <= imem_error;
            end
        end
    end
endmodule

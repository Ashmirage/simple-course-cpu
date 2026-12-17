`timescale 1ns / 1ps
`include "cpu_defs.vh"

// 五级流水线。取指看 imem_addr，实际提交看 debug_pc。
module cpu_core #(
    parameter integer FWD_EN = 1,
    parameter integer DIV_FAST = 1,
    // 以下两项留给 B 的分支模块。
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
    output wire [31:0] debug_wdata
);

    // 每条指令的 PC、机器码和有效位随数据同行。valid=0 表示气泡。
    wire run = enable && !reset && !fault;
    wire [31:0] if_pc;
    reg id_valid, ex_valid, mem_valid, wb_valid;
    reg [31:0] id_pc, ex_pc, mem_pc, wb_pc;
    reg [31:0] id_inst, ex_inst, mem_inst, wb_inst;
    reg id_fetch_err, ex_bad, mem_bad;

    // ID：A 组与原有 B 组指令共用译码入口，源使用标志避免把立即数字段当作寄存器。
    wire legal, reg_we, use_imm, mem_en, mem_we, used1, used2;
    wire [4:0] raddr1, raddr2, waddr;
    wire [3:0] alu_op;
    wire [1:0] wb_sel;
    wire [2:0] br_type;
    wire [31:0] imm, br_offset, rdata1, rdata2;
    decoder u_decoder (
        .inst(id_inst), .valid(legal), .reg_we(reg_we), .waddr(waddr),
        .raddr1(raddr1), .raddr2(raddr2), .src1_used(used1), .src2_used(used2),
        .alu_op(alu_op), .use_imm(use_imm), .imm(imm), .wb_sel(wb_sel),
        .mem_en(mem_en), .mem_we(mem_we), .br_type(br_type), .br_offset(br_offset)
    );

    reg [4:0] ex_src1, ex_src2, ex_rd, mem_rd, wb_rd;
    reg [31:0] ex_a, ex_b, ex_imm, ex_offset, mem_result, mem_store, wb_data;
    reg [3:0] ex_op;
    reg [2:0] ex_branch;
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
    wire md_busy, md_done;
    wire [31:0] md_result;
    wire ex_md = ex_valid && !ex_bad && (ex_op == `ALU_MUL || ex_op == `ALU_DIV);
    wire md_start = run && !mem_fault && ex_md && !md_busy && !md_done;
    wire md_accept = run && !mem_fault && ex_md && md_done;
    wire md_wait = ex_md && !md_done;
    a_muldiv #(.DIV_FAST(DIV_FAST)) u_muldiv (
        .clk(clk), .reset(reset), .enable(run), .cancel(mem_fault || fault),
        .start(md_start), .accept(md_accept), .inst(ex_inst),
        .src1(src1), .src2(src2), .busy(md_busy), .done(md_done), .result(md_result)
    );

    wire stall_raw;
    a_hazard #(.FWD_EN(FWD_EN)) u_hazard (
        .id_active(id_valid && legal && !id_fetch_err),
        .use1(used1), .use2(used2), .rs1(raddr1), .rs2(raddr2),
        .ex_writer(ex_writer), .ex_load(ex_sel == `WB_MEM), .ex_rd(ex_rd),
        .mem_writer(mem_writer), .mem_rd(mem_rd), .stall_raw(stall_raw)
    );
    wire taken = ex_branch == `BR_B ||
                 (ex_branch == `BR_BEQ && src1 == src2) ||
                 (ex_branch == `BR_BNE && src1 != src2);

    // MEM：只有有效且未出错的指令能发请求。暂停期间禁止重复写 RAM 或读清外设。
    assign dmem_en    = run && mem_valid && !mem_bad && mem_access;
    assign dmem_wstrb = dmem_en && mem_write ? 4'hf : 4'h0;
    assign dmem_addr  = mem_result;
    assign dmem_wdata = mem_store;
    assign mem_fault = mem_valid && (mem_bad || (dmem_en && dmem_error));

    // IF：默认顺序取指。EX 判定跳转成立后，取消 IF 和 ID 两条年轻指令。
    wire redirect = run && !mem_fault && ex_valid && !ex_bad && taken;
    // 按分工表 6.3 选定本拍动作；长运算占用优先于 ID 数据等待。
    wire [3:0] ctrl_case = reset ? 1 : !run ? 2 : mem_fault ? 3 :
                           redirect ? 4 : md_wait ? 5 : stall_raw ? 6 : 8;
    wire if_accept = ctrl_case == 8;
    assign imem_addr = if_pc;
    pc_reg u_pc (
        .clk(clk), .reset(reset), .enable(if_accept || redirect),
        .next_pc(redirect ? ex_pc + ex_offset : if_pc + 32'd4), .pc(if_pc)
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
            wb_data  <= mem_sel == `WB_MEM ? dmem_rdata : mem_result;

            // 老 MEM 仍可进入 WB，下一拍必须清空 MEM，避免重复写内存。
            if (md_wait) begin
                mem_valid <= 0;
            end else begin
                // EX/MEM：存储地址来自 ALU，待存数据来自前递后的第二源。
                mem_valid  <= ex_valid;
                mem_pc     <= ex_pc;
                mem_inst   <= ex_inst;
                mem_bad    <= ex_bad;
                mem_rd     <= ex_rd;
                mem_reg_we <= ex_we;
                mem_access <= ex_access;
                mem_write  <= ex_store;
                mem_sel    <= ex_sel;
                mem_result <= ex_md ? md_result : ex_sel == `WB_PC4 ? ex_pc + 32'd4 : alu_result;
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
                ex_branch  <= br_type;
                ex_offset  <= br_offset;
                ex_rd      <= waddr;
                ex_we      <= reg_we;
                ex_sel     <= wb_sel;
                ex_access  <= mem_en;
                ex_store   <= mem_we;
            end

            // IF/ID：分支纠错优先于等待；等待时保持 PC 和整组 ID 数据。
            if (redirect) begin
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

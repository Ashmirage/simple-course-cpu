`timescale 1ns / 1ps

// MEM 级访存接口。核心在暂停、取消或指令无效时将 valid 置零。
module b_memory (
    input  wire        valid,
    input  wire        load,
    input  wire        store,
    input  wire [31:0] addr,        // 执行级算出的字节地址
    input  wire [31:0] store_data,  // 前递后的第二源寄存器数据
    input  wire [31:0] rdata,       // 外部存储器返回的读数据
    input  wire        error,       // 外部存储器报告的访问错误

    output wire        dmem_en,
    output wire [3:0]  dmem_wstrb,
    output wire [31:0] dmem_addr,
    output wire [31:0] dmem_wdata,
    output wire [31:0] wb_value,
    output wire        mem_fault
);
    // 同一条有效指令只能读或写。错误响应不能反向控制请求，以免形成组合环。
    assign dmem_en    = valid && (load || store);
    assign dmem_wstrb = (valid && store) ? 4'b1111 : 4'b0000;
    assign dmem_addr  = addr;
    assign dmem_wdata = store_data;

    // 外部存储器负责阻止非法写入，核心根据故障信号取消错误指令。
    assign mem_fault = dmem_en && error;
    assign wb_value  = (valid && load && !error) ? rdata : 32'd0;
endmodule

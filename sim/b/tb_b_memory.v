`timescale 1ns / 1ps
// 只模拟核心送到 MEM 的控制信号。外设和 RAM 均使用工程中的实际模块。
module tb_b_memory;
    reg clk, reset, valid, load, store;
    reg [31:0] addr, store_data, expected;
    reg [4:0] key_pulse;
    reg inject_partial;
    wire dmem_en, error, mem_fault, mode;
    wire [3:0] dmem_wstrb;
    wire [31:0] dmem_addr, dmem_wdata, rdata, wb_value;
    wire [15:0] led_out;
    wire [31:0] display_left, display_right, status_out;
    integer test_id, errors;
    localparam [31:0] RAM = 32'h10000000, LED = 32'h1fff0000,
        LEFT_ADDR = 32'h1fff0004, STATUS = 32'h1fff0008,
        SW = 32'h1fff0010, KEY = 32'h1fff0018, TIMER = 32'h1fff001c,
        RIGHT_ADDR = 32'h1fff0020, MODE_ADDR = 32'h1fff0028;
    localparam [2:0] READ_OP=0, WRITE_OP=1, STOP_READ=2, STOP_WRITE=3,
                     OTHER=4, PARTIAL=5;

    b_memory dut(.valid(valid), .load(load), .store(store), .addr(addr),
        .store_data(store_data), .rdata(rdata), .error(error),
        .dmem_en(dmem_en), .dmem_wstrb(dmem_wstrb), .dmem_addr(dmem_addr),
        .dmem_wdata(dmem_wdata), .wb_value(wb_value), .mem_fault(mem_fault));

    // 仅测试非法部分写时，在总线侧注入错误掩码。正常模块只发 0 或 F。
    wire [3:0] bus_wstrb = inject_partial ? 4'b0011 : dmem_wstrb;
    // 仿真中将计时器加速到每 8 拍加一。
    demo_memory #(.TICK_CYCLES(8)) mem(
        .clk(clk), .reset(reset), .en(dmem_en), .wstrb(bus_wstrb),
        .addr(dmem_addr), .wdata(dmem_wdata), .switches(8'ha5),
        .key_pulse(key_pulse), .rdata(rdata), .error(error),
        .led_out(led_out), .status_out(status_out), .display_left(display_left),
        .display_right(display_right), .mode(mode));

    task verify;
        input ok;
        begin
            if (ok !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL id=%0d t=%0t addr=%h en=%b mask=%h fault=%b wb=%h expected=%h",
                    test_id,$time,addr,dmem_en,bus_wstrb,mem_fault,wb_value,expected);
            end
        end
    endtask

    // 每项占 10 ns。读值在上升沿前检查，避免按键读清除后丢失原值。
    task check;
        input [2:0] kind;
        input [31:0] address, data, answer;
        input fault;
        input [4:0] keys;
        reg want_write, want_en;
        begin
            test_id = test_id + 1;
            valid = (kind != STOP_READ && kind != STOP_WRITE);
            load = (kind == READ_OP || kind == STOP_READ);
            store = (kind == WRITE_OP || kind == STOP_WRITE || kind == PARTIAL);
            inject_partial = (kind == PARTIAL);
            addr = address; store_data = data; expected = answer; key_pulse = keys;
            want_write = (kind == WRITE_OP || kind == PARTIAL);
            want_en = want_write || kind == READ_OP;
            #4;
            verify(dmem_en == want_en && dmem_wstrb == (want_write ? 4'hf : 4'h0));
            verify(dmem_addr == address && dmem_wdata == data);
            verify(error == fault && mem_fault == fault && wb_value == answer);
            if (kind == READ_OP && !fault) verify(rdata == answer);
            #1 clk = 1;
            #5 clk = 0;
        end
    endtask

    initial begin
        clk=0; reset=1; valid=0; load=0; store=0; addr=0; store_data=0;
        key_pulse=0; inject_partial=0; test_id=0; errors=0; expected=0;
        #5 clk=1;
        #5 clk=0; reset=0;
        // 1～8：两个相邻字、连续暂停和取消、普通指令。
        check(WRITE_OP,RAM,2026,0,0,0);
        check(WRITE_OP,RAM+4,7887,0,0,0);
        check(READ_OP,RAM,0,2026,0,0);
        check(READ_OP,RAM+4,0,7887,0,0);
        repeat (2) check(STOP_WRITE,RAM+4,9999,0,0,0);
        check(OTHER,RAM+4,0,0,0,0);
        check(READ_OP,RAM+4,0,7887,0,0);
        // 9～16：最后一个字、越界、非对齐和部分写，复读确认原值。
        check(WRITE_OP,RAM+1020,9913,0,0,0);
        check(READ_OP,RAM+1020,0,9913,0,0);
        check(WRITE_OP,RAM+1024,1,0,1,0);
        check(READ_OP,RAM,0,2026,0,0);
        check(WRITE_OP,RAM+6,0,0,1,0);
        check(READ_OP,RAM+2,0,0,1,0);
        check(PARTIAL,RAM+4,0,0,1,0);
        check(READ_OP,RAM+4,0,7887,0,0);
        // 17～28：LED、左右显示、状态、模式和只读拨码。
        check(WRITE_OP,LED,32'habcd1234,0,0,0);
        verify(led_out == 16'h1234);
        repeat (2) check(STOP_WRITE,LED,0,0,0,0);
        check(READ_OP,LED,0,32'h1234,0,0);
        check(WRITE_OP,LEFT_ADDR,2026,0,0,0);
        check(WRITE_OP,RIGHT_ADDR,7887,0,0,0);
        check(WRITE_OP,STATUS,1,0,0,0);
        check(WRITE_OP,MODE_ADDR,3,0,0,0);
        verify(display_left == 2026 && display_right == 7887 && status_out == 1 && mode);
        check(WRITE_OP,SW,0,0,1,0);
        check(READ_OP,SW,0,165,0,0);
        check(READ_OP,LEFT_ADDR,0,2026,0,0);
        check(READ_OP,RIGHT_ADDR,0,7887,0,0);
        // 29～36：暂停时缓存按键，非法写不清除，读清除同拍的新事件保留。
        check(STOP_READ,KEY,0,0,0,1);
        check(STOP_READ,KEY,0,0,0,4);
        check(WRITE_OP,KEY,0,0,1,0);
        check(READ_OP,KEY,0,5,0,2);
        check(READ_OP,KEY,0,2,0,0);
        check(READ_OP,KEY,0,0,0,0);
        check(READ_OP,32'h1fff0014,0,0,1,0);
        check(WRITE_OP,TIMER,0,0,1,0);
        // 37～42：定时器、非法外设写、取消非法请求和读回。
        check(READ_OP,TIMER,0,4,0,0);
        check(PARTIAL,RIGHT_ADDR,0,0,1,0);
        check(READ_OP,RIGHT_ADDR,0,7887,0,0);
        check(STOP_READ,32'hffffffff,0,0,0,0);
        check(READ_OP,STATUS,0,1,0,0);
        check(READ_OP,MODE_ADDR,0,1,0,0);
        if (errors != 0 || test_id != 42)
            $fatal(1,"B_MEMORY FAIL: %0d errors",errors);
        else
            $display("B_MEMORY PASS: %0d/42",test_id);
        $finish;
    end
endmodule

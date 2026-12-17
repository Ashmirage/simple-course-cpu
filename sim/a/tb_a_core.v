`timescale 1ns / 1ps
// 独立参考向量见 program/test/a_vectors.csv。每轮复位后，固定在 PC=16 验证一条。
module tb_a_core;
    reg clk=0, reset=1;
    always #5 clk=~clk;
    wire [31:0] pc,retired,word,value;
    wire [4:0] rd;
    wire commit,wen,fault,en;
    reg [31:0] inst;
    reg [31:0] code[1:21], expected[1:21];
    integer i;
    always @* case(pc)
        0: inst=32'h02804402;  // r2 = 17
        4: inst=32'h0040a442;  // r2 = 8704
        8: inst=32'h00110802;  // r2 = -8704
        12: inst=32'h02803403; // r3 = 13
        16: inst=code[i];
        default: inst=32'h50000000;
    endcase
    cpu_core dut(.clk(clk),.reset(reset),.enable(!reset),.fault(fault),
        .imem_addr(pc),.imem_rdata(inst),.imem_error(1'b0),
        .dmem_en(en),.dmem_rdata(32'b0),.dmem_error(1'b0),
        .debug_commit(commit),.debug_pc(retired),.debug_inst(word),
        .debug_wen(wen),.debug_wnum(rd),.debug_wdata(value));
    initial begin
        code[1]=32'h00100c46; expected[1]=32'hFFFFDE0D; // add.w r6,r2,r3
        code[2]=32'h00110c46; expected[2]=32'hFFFFDDF3; // sub.w r6,r2,r3
        code[3]=32'h02bffc46; expected[3]=32'hFFFFDDFF; // addi.w r6,r2,-1
        code[4]=32'h00148c46; expected[4]=32'h00000000; // and r6,r2,r3
        code[5]=32'h00150c46; expected[5]=32'hFFFFDE0D; // or r6,r2,r3
        code[6]=32'h00158c46; expected[6]=32'hFFFFDE0D; // xor r6,r2,r3
        code[7]=32'h00140c46; expected[7]=32'h000021F2; // nor r6,r2,r3
        code[8]=32'h00170c46; expected[8]=32'hFBC00000; // sll.w r6,r2,r3
        code[9]=32'h00178c46; expected[9]=32'h0007FFFE; // srl.w r6,r2,r3
        code[10]=32'h00180c46; expected[10]=32'hFFFFFFFE; // sra.w r6,r2,r3
        code[11]=32'h0040fc46; expected[11]=32'h00000000; // slli.w r6,r2,31
        code[12]=32'h0044fc46; expected[12]=32'h00000001; // srli.w r6,r2,31
        code[13]=32'h0048fc46; expected[13]=32'hFFFFFFFF; // srai.w r6,r2,31
        code[14]=32'h00120c46; expected[14]=32'h00000001; // slt r6,r2,r3
        code[15]=32'h00128c46; expected[15]=32'h00000000; // sltu r6,r2,r3
        code[16]=32'h023ffc46; expected[16]=32'h00000001; // slti r6,r2,-1
        code[17]=32'h027ffc46; expected[17]=32'h00000001; // sltui r6,r2,-1
        code[18]=32'h001c0c46; expected[18]=32'hFFFE4600; // mul.w r6,r2,r3
        code[19]=32'h001c8c46; expected[19]=32'hFFFFFFFF; // mulh.w r6,r2,r3
        code[20]=32'h00200c46; expected[20]=32'hFFFFFD63; // div.w r6,r2,r3
        code[21]=32'h00208c46; expected[21]=32'hFFFFFFF9; // mod.w r6,r2,r3

        for(i=1;i<=21;i=i+1) begin
            reset=1;
            repeat(3) @(negedge clk);
            reset=0;
            begin : run
                repeat(100) begin
                    @(posedge clk);
                    if(fault || en) $fatal(1,"fault A%0d",i);
                    if(commit && retired==16) begin
                        if(word!==code[i] || wen!==1 || rd!==6 || value!==expected[i] ||
                            dut.u_regfile.regs[2]!==-8704 || dut.u_regfile.regs[3]!==13)
                            $fatal(1,"A%0d data=%h",i,value);
                        $display("A%0d pc=%h word=%h r6=%h",i,retired,word,value);
                        disable run;
                    end
                end
                $fatal(1,"timeout");
            end
            @(negedge clk);
        end
        $display("PASS 21 A vectors");
        $finish;
    end
endmodule

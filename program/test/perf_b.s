# r2 倒计时，r3 保存学号，r4 累加调用次数，r5 标记错误路径
    addi.w r2,r0,32
    lu12i.w r3,2
    addi.w r3,r3,-305
    addi.w r4,r0,0
p1_begin:
    addi.w r2,r2,-1
    bnez r2,p1_begin
loop_end:
    addi.w r0,r0,0
forward_begin:
    bnez r3,fwd0
    addi.w r5,r0,1
fwd0:
    bnez r3,fwd1
    addi.w r5,r0,1
fwd1:
    bnez r3,fwd2
    addi.w r5,r0,1
fwd2:
    bnez r3,fwd3
    addi.w r5,r0,1
fwd3:
    bnez r3,fwd4
    addi.w r5,r0,1
fwd4:
    bnez r3,fwd5
    addi.w r5,r0,1
fwd5:
    bnez r3,fwd6
    addi.w r5,r0,1
fwd6:
    bnez r3,fwd7
    addi.w r5,r0,1
fwd7:
forward_end:
    addi.w r0,r0,0
miss_begin:
    bnez r0,p1_begin
    bnez r0,p1_begin
    bnez r0,p1_begin
    bnez r0,p1_begin
    bnez r0,p1_begin
    bnez r0,p1_begin
    bnez r0,p1_begin
    bnez r0,p1_begin
p1_end:
    addi.w r0,r0,0
    addi.w r0,r0,0
    addi.w r0,r0,0
    addi.w r0,r0,0
    addi.w r0,r0,0
p2_begin:
    b call0
    addi.w r5,r0,2
call0:
    bl sub_b
ret0:
    addi.w r0,r0,0
    b call1
    addi.w r5,r0,2
call1:
    bl sub_b
ret1:
    addi.w r0,r0,0
    b call2
    addi.w r5,r0,2
call2:
    bl sub_b
ret2:
    addi.w r0,r0,0
    b call3
    addi.w r5,r0,2
call3:
    bl sub_b
ret3:
    addi.w r0,r0,0
    b call4
    addi.w r5,r0,2
call4:
    bl sub_b
ret4:
    addi.w r0,r0,0
    b call5
    addi.w r5,r0,2
call5:
    bl sub_b
ret5:
    addi.w r0,r0,0
    b call6
    addi.w r5,r0,2
call6:
    bl sub_b
ret6:
    addi.w r0,r0,0
    b call7
    addi.w r5,r0,2
call7:
    bl sub_b
ret7:
    addi.w r0,r0,0
p2_end:
    addi.w r0,r0,0
stop_b:
    b stop_b
sub_b:
    addi.w r4,r4,1
    jirl r0,r1,0
    addi.w r5,r0,3

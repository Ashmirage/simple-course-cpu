# B 组自检。r21 为全局失败号，保留 r20、r22、r23、r24。
b_start:
    # B01 高位装载，与启动段建立的基址比较
    addi.w r21,r0,22
b_check_01:
    lu12i.w r4,0x10000
    bne r4,r22,fail

    # B02 按当前指令的实际位置计算预期值
    addi.w r21,r0,23
    addi.w r5,r0,@b_check_02
    lu12i.w r6,1
    add.w r5,r5,r6
b_check_02:
    pcaddu12i r4,1
    bne r4,r5,fail
    addi.w r5,r0,@b_neg
    sub.w r5,r5,r6
b_neg:
    pcaddu12i r4,-1
    bne r4,r5,fail

    # B03 立即数最高位为 1，仍需零扩展
    addi.w r21,r0,24
    addi.w r2,r0,-1
    srli.w r5,r6,1
b_check_03:
    andi r4,r2,0x800
    bne r4,r5,fail

    # B04 4096 与 3791 按位或，得到 7887
    addi.w r21,r0,25
b_check_04:
    ori r4,r6,0xecf
    bne r4,r24,fail

    # B05 翻转低八位，预期 7728
    addi.w r21,r0,26
    addi.w r5,r24,-159
b_check_05:
    xori r4,r24,255
    bne r4,r5,fail

    # B06 先写槽 64，加载后紧接比较
    addi.w r21,r0,27
    st.w r24,r22,256
b_check_06:
    ld.w r4,r22,256
    bne r4,r24,fail

    # B07 从槽 66 向前偏移一个字，检查槽 65
    addi.w r21,r0,28
    addi.w r3,r22,264
    st.w r0,r22,260
b_check_07:
    st.w r24,r3,-4
    ld.w r4,r22,260
    bne r4,r24,fail

    # B08 相等时跳转，不相等时顺序执行
    addi.w r21,r0,29
    addi.w r5,r24,-1
b_check_08:
    beq r4,r24,b_equal
    b fail
b_equal:
    beq r4,r5,fail

    # B09 回跳两次，第三次退出
    addi.w r21,r0,30
    addi.w r3,r0,3
b_loop:
    addi.w r3,r3,-1
b_check_09:
    bne r3,r0,b_loop
    beqz r3,b_loop_ok
    b fail
b_loop_ok:
    # B10 blt 先测成立，再测不成立。r2 的位模式为全 1
    addi.w r21,r0,31
b_check_10:
    blt r2,r24,b_ok_10
    b fail
b_ok_10:
    blt r24,r2,fail
    # B11 bge 先测成立，再测不成立。r2 的位模式为全 1
    addi.w r21,r0,32
b_check_11:
    bge r24,r24,b_ok_11
    b fail
b_ok_11:
    bge r2,r24,fail
    # B12 bltu 先测成立，再测不成立。r2 的位模式为全 1
    addi.w r21,r0,33
b_check_12:
    bltu r24,r2,b_ok_12
    b fail
b_ok_12:
    bltu r2,r24,fail
    # B13 bgeu 先测成立，再测不成立。r2 的位模式为全 1
    addi.w r21,r0,34
b_check_13:
    bgeu r2,r24,b_ok_13
    b fail
b_ok_13:
    bgeu r24,r2,fail
    bgeu r24,r24,b_same
    b fail
b_same:
    # B14 beqz 先测成立，再测不成立。r2 的位模式为全 1
    addi.w r21,r0,35
b_check_14:
    beqz r0,b_ok_14
    b fail
b_ok_14:
    beqz r24,fail
    # B15 bnez 先测成立，再测不成立。r2 的位模式为全 1
    addi.w r21,r0,36
b_check_15:
    bnez r24,b_ok_15
    b fail
b_ok_15:
    bnez r0,fail
    addi.w r3,r0,2
b_back:
    addi.w r3,r3,-1
    bnez r3,b_back
    bne r3,r0,fail

    # B16 先向前，再向后
    addi.w r21,r0,37
b_check_16:
    b b_forward
    b fail
b_backward:
    b b_jump_ok
    b fail
b_forward:
    b b_backward
    b fail
b_jump_ok:
    # B17 核对链接地址，返回后检查子程序标记
    addi.w r21,r0,38
    addi.w r5,r0,@b_return
    addi.w r3,r0,0
b_check_17:
    bl b_call
b_return:
    beqz r3,fail
    b b_call_ok
b_call:
    bne r1,r5,fail
    addi.w r3,r0,1
    jirl r0,r1,0
    b fail
b_call_ok:
    # B18 源和目的相同，必须用旧 r4 跳转，再保存链接
    addi.w r21,r0,39
    addi.w r4,r0,@b_link
    addi.w r5,r4,0
b_check_18:
    jirl r4,r4,4
b_link:
    b fail
    bne r4,r5,fail

    # B19 无符号积的高半部分为 7886
    addi.w r21,r0,40
    addi.w r5,r24,-1
b_check_19:
    mulh.wu r4,r2,r24
    bne r4,r5,fail

    # B20 学号除以 13，再检查最大无符号数除以 2
    addi.w r21,r0,41
    addi.w r3,r0,13
    addi.w r5,r0,606
b_check_20:
    div.wu r4,r24,r3
    bne r4,r5,fail
    addi.w r6,r0,2
    srli.w r5,r2,1
    div.wu r4,r2,r6
    bne r4,r5,fail

    # B21 相同输入分别取余，预期为 9 和 1
    addi.w r21,r0,42
    addi.w r5,r0,9
b_check_21:
    mod.wu r4,r24,r3
    bne r4,r5,fail
    addi.w r5,r0,1
    mod.wu r4,r2,r6
    bne r4,r5,fail
    b b_done

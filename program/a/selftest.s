# 上板自检。入口由 boot 提供 r23=8704，保留 r1、r20、r22 到 r24。
# r21 保存失败编号，r4 是实测值，r5 是预期值。失配直接交公共出口处理。
a_start:
    addi.w r2,r0,2026
    addi.w r3,r0,13
    addi.w r6,r0,1
    addi.w r7,r0,-1
    lu12i.w r8,0xffffe
    addi.w r8,r8,-512   # -8704
    lu12i.w r9,0x80000
    addi.w r10,r0,32
    addi.w r11,r0,255
    addi.w r12,r0,15
    lu12i.w r13,16
    addi.w r13,r13,-256 # 0xff00
    addi.w r14,r0,-13
    addi.w r15,r0,2

    # A01 相加后立即比较，第二例抵消
    addi.w r21,r0,1
    lu12i.w r5,0x00003
    addi.w r5,r5,-1558
a_check_01:
    add.w r4,r23,r2  # 预期 10730
    bne r4,r5,fail
    addi.w r5,r0,0
    add.w r4,r23,r8  # 预期 0
    bne r4,r5,fail

    # A02 交换两源
    addi.w r21,r0,2
    lu12i.w r5,0xffffe
    addi.w r5,r5,1514
a_check_02:
    sub.w r4,r2,r23  # 预期 -6678
    bne r4,r5,fail
    lu12i.w r5,0x00002
    addi.w r5,r5,-1514
    sub.w r4,r23,r2  # 预期 6678
    bne r4,r5,fail

    # A03 负立即数和零寄存器保护
    addi.w r21,r0,3
    lu12i.w r5,0x00002
    addi.w r5,r5,511
a_check_03:
    addi.w r4,r23,-1  # 预期 8703
    bne r4,r5,fail
    addi.w r5,r0,0
    addi.w r4,r7,1  # 预期 0
    bne r4,r5,fail
    addi.w r0,r0,1
    bne r0,r4,fail

    # A04 分别保留高低字节
    addi.w r21,r0,4
    lu12i.w r5,0x00002
    addi.w r5,r5,512
a_check_04:
    and r4,r23,r13  # 预期 8704
    bne r4,r5,fail
    addi.w r5,r0,0
    and r4,r23,r11  # 预期 0
    bne r4,r5,fail

    # A05 合并位域和全一掩码
    addi.w r21,r0,5
    lu12i.w r5,0x00002
    addi.w r5,r5,527
a_check_05:
    or r4,r23,r12  # 预期 8719
    bne r4,r5,fail
    addi.w r5,r0,-1
    or r4,r23,r7  # 预期 -1
    bne r4,r5,fail

    # A06 连续翻转两次还原
    addi.w r21,r0,6
    lu12i.w r5,0x00002
    addi.w r5,r5,767
a_check_06:
    xor r4,r23,r11  # 预期 8959
    bne r4,r5,fail
    lu12i.w r5,0x00002
    addi.w r5,r5,512
    xor r4,r4,r11  # 预期 8704
    bne r4,r5,fail

    # A07 或后取反
    addi.w r21,r0,7
    lu12i.w r5,0xffffe
    addi.w r5,r5,-2027
a_check_07:
    nor r4,r23,r2  # 预期 -10219
    bne r4,r5,fail
    addi.w r5,r0,-1
    nor r4,r0,r0  # 预期 -1
    bne r4,r5,fail

    # A08 左移，移位量只取低五位
    addi.w r21,r0,8
    lu12i.w r5,0x00004
    addi.w r5,r5,1024
a_check_08:
    sll.w r4,r23,r6  # 预期 17408
    bne r4,r5,fail
    lu12i.w r5,0x00002
    addi.w r5,r5,512
    sll.w r4,r23,r10  # 预期 8704
    bne r4,r5,fail

    # A09 负数逻辑右移补零
    addi.w r21,r0,9
    lu12i.w r5,0x7ffff
    addi.w r5,r5,-256
a_check_09:
    srl.w r4,r8,r6  # 预期 2147479296
    bne r4,r5,fail
    lu12i.w r5,0x80000
    srl.w r4,r9,r10  # 预期 2147483648
    bne r4,r5,fail

    # A10 负数算术右移补一
    addi.w r21,r0,10
    lu12i.w r5,0xfffff
    addi.w r5,r5,-256
a_check_10:
    sra.w r4,r8,r6  # 预期 -4352
    bne r4,r5,fail
    addi.w r5,r0,-1
    sra.w r4,r7,r3  # 预期 -1
    bne r4,r5,fail

    # A11 立即数移位上下限
    addi.w r21,r0,11
    lu12i.w r5,0x80000
a_check_11:
    slli.w r4,r6,31  # 预期 2147483648
    bne r4,r5,fail
    lu12i.w r5,0x00002
    addi.w r5,r5,512
    slli.w r4,r23,0  # 预期 8704
    bne r4,r5,fail

    # A12 最高位移至最低位
    addi.w r21,r0,12
    addi.w r5,r0,1
a_check_12:
    srli.w r4,r9,31  # 预期 1
    bne r4,r5,fail
    lu12i.w r5,0x80000
    addi.w r5,r5,-1
    srli.w r4,r7,1  # 预期 2147483647
    bne r4,r5,fail

    # A13 符号扩展和正数右移
    addi.w r21,r0,13
    addi.w r5,r0,-1
a_check_13:
    srai.w r4,r9,31  # 预期 -1
    bne r4,r5,fail
    lu12i.w r5,0x00001
    addi.w r5,r5,256
    srai.w r4,r23,1  # 预期 4352
    bne r4,r5,fail

    # A14 有符号小于及相等
    addi.w r21,r0,14
    addi.w r5,r0,1
a_check_14:
    slt r4,r7,r23  # 预期 1
    bne r4,r5,fail
    addi.w r5,r0,0
    slt r4,r23,r23  # 预期 0
    bne r4,r5,fail

    # A15 全一按无符号解释
    addi.w r21,r0,15
    addi.w r5,r0,0
a_check_15:
    sltu r4,r7,r23  # 预期 0
    bne r4,r5,fail
    addi.w r5,r0,1
    sltu r4,r23,r7  # 预期 1
    bne r4,r5,fail

    # A16 有符号立即数比较
    addi.w r21,r0,16
    addi.w r5,r0,0
a_check_16:
    slti r4,r23,-1  # 预期 0
    bne r4,r5,fail
    addi.w r5,r0,1
    slti r4,r8,-1  # 预期 1
    bne r4,r5,fail

    # A17 立即数先符号扩展再无符号比较
    addi.w r21,r0,17
    addi.w r5,r0,1
a_check_17:
    sltui r4,r23,-1  # 预期 1
    bne r4,r5,fail
    addi.w r5,r0,0
    sltui r4,r7,-1  # 预期 0
    bne r4,r5,fail

    # A18 低字和溢出截断
    addi.w r21,r0,18
    lu12i.w r5,0x0001c
    addi.w r5,r5,-1536
a_check_18:
    mul.w r4,r23,r3  # 预期 113152
    bne r4,r5,fail
    addi.w r5,r0,0
    mul.w r4,r9,r15  # 预期 0
    bne r4,r5,fail

    # A19 负积和非零正积高字
    addi.w r21,r0,19
    addi.w r5,r0,-1
a_check_19:
    mulh.w r4,r8,r3  # 预期 -1
    bne r4,r5,fail
    lu12i.w r5,0x40000
    mulh.w r4,r9,r9  # 预期 1073741824
    bne r4,r5,fail

    # A20 商向零截断，交换负号位置
    addi.w r21,r0,20
    addi.w r5,r0,-669
a_check_20:
    div.w r4,r8,r3  # 预期 -669
    bne r4,r5,fail
    addi.w r5,r0,-669
    div.w r4,r23,r14  # 预期 -669
    bne r4,r5,fail

    # A21 余数符号跟随被除数
    addi.w r21,r0,21
    addi.w r5,r0,-7
a_check_21:
    mod.w r4,r8,r3  # 预期 -7
    bne r4,r5,fail
    addi.w r5,r0,7
    mod.w r4,r23,r14  # 预期 7
    bne r4,r5,fail

    b a_done

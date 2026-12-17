# 槽176：验证链接、跨组运算、返回和错误路径
j4:
    addi.w r21,r0,46
    st.w r24,r22,704
    addi.w r2,r0,-1
    addi.w r3,r0,@j4_return
    bl j4_func
j4_return:
    bne r1,r3,fail
    bne r5,r24,fail
    ld.w r6,r22,704
    bne r6,r24,fail
    b pass
j4_func:
    mulh.wu r4,r2,r24
    addi.w r5,r4,1
    jirl r0,r1,0
j4_wrong:
    st.w r0,r22,704
    b fail

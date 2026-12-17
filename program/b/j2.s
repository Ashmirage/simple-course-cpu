# 槽144：加载后立即判断，跳过一次错误写入
j2:
    addi.w r21,r0,44
    st.w r24,r22,576
    ld.w r4,r22,576
    beq r4,r24,j2_taken
j2_wrong:
    st.w r0,r22,576
j2_taken:
    ld.w r5,r22,576
    bne r5,r24,fail
    beq r5,r0,fail
    addi.w r6,r5,1
    st.w r6,r22,580
    ld.w r7,r22,580
    bne r7,r6,fail
    b j3

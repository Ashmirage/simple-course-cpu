# 自检完成后清除全部256个槽，模式切换时保留编辑值
demo_init:
    addi.w r8,r22,0
    addi.w r9,r22,1024
demo_clear:
    st.w r0,r8,0
    addi.w r8,r8,4
    bne r8,r9,demo_clear
    addi.w r10,r24,0
    lu12i.w r11,2
    addi.w r11,r11,1807
    ld.w r0,r20,24
demo_math:
    bl a_show
demo_display:
    st.w r4,r20,4
    st.w r5,r20,32
    addi.w r12,r0,1
    st.w r12,r20,40
demo_poll:
    ld.w r13,r20,24
    andi r14,r13,16
    # S4优先切换模式。运算模式按S0采样拨码，零输入保留上次结果。
    bnez r14,demo_enter_store
    andi r14,r13,1
    beqz r14,demo_poll
    ld.w r6,r20,16
    beqz r6,demo_poll
    bl a_show_dynamic
    b demo_display
demo_enter_store:

    # S4 切入存储模式，左侧槽号，右侧编辑值
    st.w r0,r20,40
demo_store:
    ld.w r8,r20,16
    st.w r8,r20,4
    st.w r10,r20,32
    slli.w r9,r8,2
    add.w r9,r9,r22
    ld.w r13,r20,24
    andi r14,r13,16
    bnez r14,demo_math
    andi r14,r13,1
    bnez r14,demo_read
    andi r14,r13,2
    bnez r14,demo_inc
    andi r14,r13,4
    bnez r14,demo_dec
    andi r14,r13,8
    beqz r14,demo_store
    st.w r10,r9,0
    b demo_store
demo_read:
    ld.w r10,r9,0
    b demo_store
demo_inc:
    bgeu r10,r11,demo_store
    addi.w r10,r10,1
    b demo_store
demo_dec:
    beqz r10,demo_store
    addi.w r10,r10,-1
    b demo_store

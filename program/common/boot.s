# 公共寄存器由启动段统一建立。先清状态，再进入个人自检。
boot:
    lu12i.w r20,0x1fff0
    lu12i.w r22,0x10000
    st.w r0,r20,8
    lu12i.w r23,2
    addi.w r23,r23,512
    lu12i.w r24,2
    addi.w r24,r24,-305
    b a_start

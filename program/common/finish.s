# 状态最后写入，避免外设先看到完成信号而读到旧编号。
fail:
    st.w r21,r20,0
    lu12i.w r2,0x80000
    or r2,r2,r21
    st.w r2,r20,8
fail_stop:
    b fail_stop
pass:
    st.w r23,r20,4      # 交接前显示 8704
    addi.w r2,r0,1
    st.w r2,r20,8
    b demo_init

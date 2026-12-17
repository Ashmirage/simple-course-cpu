# J1 连续写 r4，存储必须选最近一次的结果。槽 128 的字节偏移为 512。
j1:
    addi.w r21,r0,43
    lu12i.w r5,2
    addi.w r5,r5,1721   # 独立构造预期值 9913
    addi.w r4,r0,2026
    add.w r4,r4,r24     # 2026 + 7887
j1_store:
    st.w r4,r22,512
    ld.w r6,r22,512
j1_use:
    sub.w r7,r6,r5      # 紧跟加载，开启前递仍需等一拍
    bne r7,r0,fail
    b j2

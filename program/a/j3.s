# J3 除法开始时，前一条存储仍需完成且只能写一次。
j3:
    addi.w r21,r0,45
    addi.w r2,r0,13
    addi.w r5,r0,670
    st.w r23,r22,640    # 槽 160 存 8704
    div.w r3,r23,r2
    addi.w r4,r3,1      # 商 669 加一
    st.w r4,r22,644     # 槽 161 存 670
    ld.w r6,r22,640
    ld.w r7,r22,644
    bne r6,r23,fail
    bne r7,r5,fail
    b j4

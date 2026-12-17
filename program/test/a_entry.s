# 仅供独立仿真，模拟公共启动程序建立的现场。
boot:
    lu12i.w r20,0x1fff0
    lu12i.w r22,0x10000
    lu12i.w r23,2
    addi.w r23,r23,512
    lu12i.w r24,2
    addi.w r24,r24,-305
    b a_start

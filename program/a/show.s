# 调用者保留返回地址 r1 和被除数 r23。只改写 r4、r5、r6。
a_show:
    addi.w r6,r0,13
# 动态入口由调用方提供非零除数，默认入口仍使用13。
a_show_dynamic:
    div.w r4,r23,r6
    mod.w r5,r23,r6
a_show_return:
    jirl r0,r1,0

# A 组独立编码样例。仅用 A 指令构造 8704 和 13，各项依次写入不同寄存器。
a_begin: addi.w r2,r0,17    # A03
slli.w r2,r2,9              # A11
addi.w r3,r0,13             # A03
add.w r4,r2,r3              # A01
sub.w r5,r0,r2              # A02
and r6,r2,r3                 # A04
or r7,r2,r3                  # A05
xor r8,r2,r3                 # A06
nor r9,r2,r3                 # A07
sll.w r10,r3,r3              # A08
srl.w r11,r5,r3              # A09
sra.w r12,r5,r3              # A10
srli.w r13,r5,1              # A12
srai.w r14,r5,1              # A13
slt r15,r5,r2                # A14
sltu r16,r5,r2               # A15
slti r17,r2,-1               # A16
sltui r18,r2,-1              # A17
mul.w r19,r2,r3              # A18
mulh.w r20,r5,r3             # A19
div.w r21,r2,r3              # A20
a_end: mod.w r22,r2,r3       # A21

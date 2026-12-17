# 五级流水线与存储器接口

[板级顶层](../rtl/ego1_top.v) 将 100 MHz 输入经 Clocking Wizard 转为 25 MHz，连接程序 ROM、[流水线核心](../rtl/cpu_core.v)、数据存储器和外设。输入时钟周期由 IP 约束，板级 XDC 保留引脚和电平标准。

| 阶段 | 主要信号 | 主要工作 |
|---|---|---|
| IF 取指 | if_pc、if_accept | 组合读 ROM，默认按字节地址加 4 |
| ID 译码 | id_valid、pred_pc、id_redirect | A/B 并行识别，读取寄存器，计算预测地址 |
| EX 执行 | ex_valid、src1、src2、actual_pc | 选择前递值，算术运算、地址计算、分支检查及乘除握手 |
| MEM 访存 | mem_valid、dmem_en、dmem_wstrb | RAM 或 MMIO 访问，检测非法请求 |
| WB 写回 | wb_valid、debug_commit、debug_wen | 提交有效指令，屏蔽对 r0 的写入 |

观察波形时先看有效位。空泡中的 PC 可以保留旧值。只在 debug_commit 有效时用 debug_pc 和 debug_inst 统计提交，写寄存器还需 debug_wen 有效。

## 停顿和冲刷

- [前递](../rtl/a/a_forward.v) 对两个源分别选择最新数据。选择码 2 表示 MEM，1 表示 WB，0 表示原操作数。加载指令的地址不能当作加载数据转发。
- [冒险检测](../rtl/a/a_hazard.v) 检查有效源。加载后紧跟依赖指令时，保持 IF、ID，向 EX 插入空泡。关闭前递后仍可使用 WB 同拍旁路。
- [预测](../rtl/b/b_next_pc.v) 在 ID 提前改向。[执行级](../rtl/b/b_execute.v) 比较实际下一地址与随指令传递的 ex_pred。预测错误时 redirect 优先于 ID 改向，丢弃年轻指令。
- 乘除由 [A 单元](../rtl/a/a_muldiv.v) 和 [B 单元](../rtl/b/b_muldiv.v) 分担。md_start 发起，md_wait 保持前三级，后两级可排空。md_done 表示结果有效，md_accept 表示接收。故障可取消在途操作。

## 字节地址

指令 ROM 有 1024 个字，首地址为 0，最后一个对齐地址为 0xFFC。数据 RAM 有 256 个字，槽 n 的地址为 0x10000000 + 4 × n。仅支持整字对齐访问，写选通为 0xF，读为 0。详见 [访存接口](../rtl/b/b_memory.v)、[基础映射](../rtl/data_mem.v) 与 [扩展映射](../rtl/demo_memory.v)。

| MMIO 地址 | 读写 | 用途 |
|---|---|---|
| 0x1FFF0000 | 读写 | LED 数据寄存器，实物状态灯由顶层按状态与模式编码 |
| 0x1FFF0004 | 读写 | 左侧显示 |
| 0x1FFF0008 | 读写 | 0 初始化，1 成功，最高位置位表示失败 |
| 0x1FFF0010 | 只读 | 拨码开关低 8 位 |
| 0x1FFF0018 | 读清 | S0～S4 的待处理事件，同拍新事件保留 |
| 0x1FFF001C | 只读 | 计数器 |
| 0x1FFF0020 | 读写 | 右侧显示 |
| 0x1FFF0028 | 读写 | 位 0 为 1 时运算，0 时存储 |

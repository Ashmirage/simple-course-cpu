> 历史记录 · 合并前的模块验收，数据仅适用于当时的测试环境。当前入口见 [项目说明](../../README.md) 和 [验证记录](../verification.md)。

## A 离线验收记录（2026-12-17）

本地 feat/a-arith，基于 3580f22，含未提交修改。Vivado 2019.2。供合并前复查，板级位流由 B 在正式合并后生成。

- 在仓库根目录运行 node scripts/test_encode.cjs 和 node scripts/assemble_a_offline.cjs。个人参考向量在 program/test/a_vectors.csv。仿真顶层 tb_a_core 逐条复位后在 PC=16 对照 21 条机器码、源寄存器和写回值，21/21 通过。A17 易错，-8704 和 -1 同时按无符号解释，0xFFFFDE00 小于 0xFFFFFFFF，故写 1。首次误填期望 0，修正参考表和台架后重跑通过。
- 顶层 tb_a_offline_base 和 tb_a_offline 分别关闭和开启优化。每轮复位后 boot 清状态，执行 A 自测、J1、J3。通过先写显示 8704，再写状态 1。a_show 计算 r4=669、r5=7。A01 注错状态 0x80000001，J3 注错状态 0x8000002D。两种配置均通过。失败状态最高位标记失败，低六位给出编号；LED6、LED7 和数码管由 B 顶层驱动。
- 仿真工作目录输出 a_retired.hex。运行 node scripts/check_retired.cjs <实际路径> --a 核对 A 覆盖。两种配置成功轮提交序列相同，覆盖 21 种 A 和 5 种基础辅助指令。分类器单独用 42 个参考码校验通过。整机须从 debug_commit 有效时的 debug_inst 重新导出，每行八位十六进制，去掉 --a 才要求全部 42 种。
- 本地用 program/test/a_bridge.s 跳过 B 的自测、J2、J4 和 demo。仿真检查 jirl 机器码后以自循环代替返回。正式 show.s 保留 jirl r0,r1,0。需合入 B 的模块和汇编后执行 node scripts/generate_demo.cjs，再验真实调用返回、外设、整机覆盖和故障处理。保留当前上板 ROM。

### 独立核心综合

在独立输出目录用 Vivado 批处理运行 scripts/synth_a.tcl。器件 xc7a35tcsg324-1，cpu_core，40 ns，综合后估算。参数依次为前递、快速除法、预测、提前跳转。

| 配置 | LUT | FF | DSP | WNS(ns) |
|---|---:|---:|---:|---:|
| 0000 | 2030 | 1833 | 0 | 32.377 |
| 1000 | 1945 | 1844 | 0 | 30.113 |
| 0100 | 2427 | 1837 | 0 | 27.174 |

前递配置 LUT 减少 85、FF 增加 11，综合映射受逻辑简化影响。快速除法增加 397 个 LUT 和 4 个 FF，WNS 减少 5.203 ns。各组均无错误和严重警告。综合有未连接端口提示，独立核心未指定时钟缓冲位置，无法估计时钟偏斜。没有板级外设及布局布线，不能用此表推算实板最高频率。

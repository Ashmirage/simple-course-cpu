# EGO1 五级流水线 CPU

面向 EGO1 的 32 位课程设计，使用 LoongArch 的 42 条指令子集。处理器顺序执行，支持寄存器前递、加载等待、分支纠错和多周期乘除法。板上程序先自检，再通过按键、拨码开关和数码管演示运算及 RAM 读写。

**已验证版本** [7390b07](https://github.com/Ashmirage/simple-course-cpu/commit/7390b07) 保留上板时的源文件和工程。使用 `integration/pipeline` 分支获取整理后的工程。位流及 Vivado 缓存不入库。

## 打开与验证

1. 用 Vivado 2019.2 打开 [project/cpu_stage1.xpr](project/cpu_stage1.xpr)。目标器件为 `xc7a35tcsg324-1`，硬件顶层为 `ego1_top`。首次打开若提示缺少 IP 生成物，给 `clk_wiz_0` 执行 Generate Output Products。
2. 确认仿真顶层为 `tb_cpu_42`，运行 Run Behavioral Simulation。工程预设 2 ms，测试会提前结束。控制台应先后出现两次 `CPU42 SELFTEST PASS: 42/42, checks=46` 和一次 `CPU42 DEMO PASS: arithmetic, slots, mode, reset`。第二轮自检用于验证复位。
3. 运行综合和实现，检查时序与 DRC，再生成位流。GUI 工程的输出为 `project/cpu_stage1.runs/impl_1/ego1_top.bit`。通过 Hardware Manager 下载至 FPGA。
4. 开机确认 D16、D15 亮，数码管显示 `0669 0007`。按 S4 进入存储模式，按[上板指南](docs/board_guide.md)验证两个槽位。

## 设计与实验

| 内容 | 从这里开始 |
|---|---|
| 五级数据通路、冒险和存储器映射 | [硬件架构](docs/architecture.md) |
| 42 条指令分工、机器码和自检编号 | [指令集](docs/instruction_set.md) |
| 回归测试、四个优化开关、实测性能与时序 | [验证记录](docs/verification.md) |
| 早期设计及独立验收 | [历史文档](docs/history/) · [旧代码](legacy/) |

## 修改程序与批处理

仓库已包含 ROM 和清单，直接使用时无需重汇编。在仓库根目录运行以下命令。Node.js 需支持 GBK 解码。

```sh
node scripts/test_encode.cjs
node scripts/generate_demo.cjs
node scripts/generate_demo.cjs --test perf_a
node scripts/generate_demo.cjs --test perf_b
```

第一条检查编码器。第二条将 `program/common`、`program/a`、`program/b` 拼接为正式 ROM，更新 [地址清单](program/program.lst) 与仿真标签。最后两条只更新相应性能镜像、清单和共享标签。修改汇编后请一并提交对应生成物。

在 Vivado 命令行中任选一项执行。先关闭同一工程的 GUI 会话。

```sh
vivado -mode batch -source scripts/check_sim.tcl
vivado -mode batch -source scripts/build.tcl
```

前者使用现有工程运行整机仿真。后者在 `build/cpu_stage1/` 独立建工程、仿真并生成位流，已有目录时会停止。批处理后仍需核对控制台通过标记和时序报告。

**编码约定**　Verilog、汇编、XDC、Tcl 及含中文的工具源码保持 GBK，纯 ASCII 文件兼容 GBK。Markdown 使用 UTF-8。不要对整个工程批量转码。

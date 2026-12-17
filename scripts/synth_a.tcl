# 在独立目录运行。仅评估核心，不包含板级时钟、存储器和外设。
set root [file normalize [file join [file dirname [info script]] .. rtl]]
foreach cfg {0000 1000 0100} {
    create_project -in_memory -part xc7a35tcsg324-1
    set_property include_dirs [list $root] [current_fileset]
    read_verilog [glob $root/a/*.v]
    read_verilog [glob $root/b/*.v]
    foreach src {cpu_core regfile pc_reg decoder alu32} {read_verilog $root/$src.v}
    set f [string index $cfg 0]
    set d [string index $cfg 1]
    synth_design -top cpu_core -mode out_of_context -generic FWD_EN=$f -generic DIV_FAST=$d -generic PRED_BACK=0 -generic EARLY_JUMP=0
    create_clock -period 40 [get_ports clk]
    report_utilization -file util_$cfg.rpt
    report_timing_summary -file timing_$cfg.rpt
    close_project
}

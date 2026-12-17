# 批处理入口。选择正式整机测试，自动运行至测试结束。
set root [file normalize [file join [file dirname [info script]] ..]]
open_project [file join $root project cpu_stage1.xpr]
source [file join $root scripts select_cpu42.tcl]
set_property xsim.simulate.runtime 2ms [get_filesets sim_1]
launch_simulation
close_sim
close_project

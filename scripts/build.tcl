# 在独立目录重新构建，不覆盖 project 下的 GUI 工程和已有位流。
set root [file normalize [file join [file dirname [info script]] ..]]
set out [file join $root build cpu_stage1]
if {[file exists $out]} {error "Build directory already exists: $out. Archive it before rebuilding."}
create_project cpu_stage1 $out -part xc7a35tcsg324-1
foreach dir {rtl rtl/a rtl/b} {
    add_files -norecurse [glob [file join $root $dir *.v]]
}
add_files [file join $root rtl cpu_defs.vh]
import_ip [file join $root ip clk_wiz_0 clk_wiz_0.xci]
generate_target all [get_ips clk_wiz_0]
set_property include_dirs [list [file join $root rtl]] [get_filesets sources_1]
add_files -fileset constrs_1 [file join $root constraints ego1.xdc]
foreach dir {sim sim/a sim/b} {
    add_files -fileset sim_1 -norecurse [glob [file join $root $dir *.v]]
}
set_property include_dirs [list [file join $root rtl] [file join $root sim]] [get_filesets sim_1]
set_property top ego1_top [get_filesets sources_1]
set_property top tb_cpu_42 [get_filesets sim_1]
set_property xsim.simulate.runtime 2ms [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
launch_simulation
close_sim
launch_runs impl_1 -to_step write_bitstream -jobs 2
wait_on_run impl_1
set bit [file join $out cpu_stage1.runs impl_1 ego1_top.bit]
if {![file exists $bit]} {error "Bitstream missing: $bit"}
open_run impl_1
report_timing_summary -file [file join $out timing_summary.rpt]
report_cdc -file [file join $out cdc.rpt]
puts "BUILD_BITSTREAM $bit"

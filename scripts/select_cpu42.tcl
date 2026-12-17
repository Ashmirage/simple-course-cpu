set cpu42_root [file normalize [file join [get_property DIRECTORY [current_project]] ..]]
set cpu42_tb [file join $cpu42_root sim tb_cpu_42.v]
if {![file exists $cpu42_tb]} {error "Open pipeline-integration/simple-course-cpu/project/cpu_stage1.xpr first"}
if {![llength [get_files -quiet $cpu42_tb]]} {
    add_files -fileset sim_1 -norecurse $cpu42_tb
}
set_property top tb_cpu_42 [get_filesets sim_1]
update_compile_order -fileset sim_1
puts [get_property top [get_filesets sim_1]]

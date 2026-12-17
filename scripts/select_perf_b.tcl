set perf_root [file normalize [file join [get_property DIRECTORY [current_project]] ..]]
foreach rel {sim/rom_perf_b.v sim/b/tb_perf_b.v} {
    set f [file join $perf_root $rel]
    if {![file exists $f]} {error "File not found: $f"}
    if {![llength [get_files -quiet $f]]} {add_files -fileset sim_1 -norecurse $f}
}
set_property top tb_perf_b [get_filesets sim_1]
update_compile_order -fileset sim_1
puts [get_property top [get_filesets sim_1]]

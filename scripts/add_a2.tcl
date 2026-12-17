# 在已打开的工程中补齐 A 阶段文件，重复执行时跳过已添加的文件。
set a_root [file normalize [file join [file dirname [info script]] ..]]
if {[file normalize [get_property DIRECTORY [current_project]]] ne [file join $a_root project]} {
    error "Open cpu_stage1.xpr in $a_root/project first"
}
foreach {fileset paths} {
    sources_1 {rtl/a/a_decode.v rtl/a/a_execute.v rtl/a/a_forward.v rtl/a/a_hazard.v rtl/a/a_muldiv.v}
    sim_1 {sim/a/tb_a_pipeline.v sim/a/tb_a_arith.v sim/a/tb_a_forward.v sim/a/tb_a_mul.v sim/a/tb_a_div.v sim/program_rom_v1.v sim/rom_a.v sim/rom_perf_a.v sim/program_labels.vh sim/a/tb_a_encoder.v sim/a/tb_a_selftest.v sim/a/tb_perf_a.v sim/a/tb_a_joint.v sim/a/tb_a_offline.v sim/a/tb_a_core.v}
} {
    foreach rel $paths {
        set full [file join $a_root $rel]
        if {![llength [get_files -quiet $full]]} {
            add_files -fileset $fileset -norecurse $full
        }
    }
    update_compile_order -fileset $fileset
}
puts "A5 sources ready"

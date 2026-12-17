# 100 MHz 时钟
set_property PACKAGE_PIN P17 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
# 时钟 IP clk_wiz_0 已约束输入周期为 10 ns，此处只设置引脚和电平标准。

# 复位按键
set_property PACKAGE_PIN P15 [get_ports reset_n]
set_property IOSTANDARD LVCMOS33 [get_ports reset_n]

# LED0～LED7
set_property IOSTANDARD LVCMOS33 [get_ports {led[*]}]
set_property PACKAGE_PIN K3 [get_ports {led[0]}]
set_property PACKAGE_PIN M1 [get_ports {led[1]}]
set_property PACKAGE_PIN L1 [get_ports {led[2]}]
set_property PACKAGE_PIN K6 [get_ports {led[3]}]
set_property PACKAGE_PIN J5 [get_ports {led[4]}]
set_property PACKAGE_PIN H5 [get_ports {led[5]}]
set_property PACKAGE_PIN H6 [get_ports {led[6]}]
set_property PACKAGE_PIN K1 [get_ports {led[7]}]


set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]


# EGO1 active-high group 0 segments and all digit enables.
set_property IOSTANDARD LVCMOS33 [get_ports {seg[*] digit[*]}]
set_property PACKAGE_PIN B4 [get_ports {seg[0]}]
set_property PACKAGE_PIN A4 [get_ports {seg[1]}]
set_property PACKAGE_PIN A3 [get_ports {seg[2]}]
set_property PACKAGE_PIN B1 [get_ports {seg[3]}]
set_property PACKAGE_PIN A1 [get_ports {seg[4]}]
set_property PACKAGE_PIN B3 [get_ports {seg[5]}]
set_property PACKAGE_PIN B2 [get_ports {seg[6]}]
set_property PACKAGE_PIN D5 [get_ports {seg[7]}]
set_property PACKAGE_PIN G2 [get_ports {digit[0]}]
set_property PACKAGE_PIN C2 [get_ports {digit[1]}]
set_property PACKAGE_PIN C1 [get_ports {digit[2]}]
set_property PACKAGE_PIN H1 [get_ports {digit[3]}]
set_property PACKAGE_PIN G1 [get_ports {digit[4]}]
set_property PACKAGE_PIN F1 [get_ports {digit[5]}]
set_property PACKAGE_PIN E1 [get_ports {digit[6]}]
set_property PACKAGE_PIN G6 [get_ports {digit[7]}]

# S0..S4 are active high. S6/P15 reset is active low; never use S5/PROG.
set_property IOSTANDARD LVCMOS33 [get_ports {buttons[*] switches[*] seg_right[*]}]
set_property PACKAGE_PIN R11 [get_ports {buttons[0]}]
set_property PACKAGE_PIN R17 [get_ports {buttons[1]}]
set_property PACKAGE_PIN R15 [get_ports {buttons[2]}]
set_property PACKAGE_PIN V1 [get_ports {buttons[3]}]
set_property PACKAGE_PIN U4 [get_ports {buttons[4]}]
set_property PACKAGE_PIN R1 [get_ports {switches[0]}]
set_property PACKAGE_PIN N4 [get_ports {switches[1]}]
set_property PACKAGE_PIN M4 [get_ports {switches[2]}]
set_property PACKAGE_PIN R2 [get_ports {switches[3]}]
set_property PACKAGE_PIN P2 [get_ports {switches[4]}]
set_property PACKAGE_PIN P3 [get_ports {switches[5]}]
set_property PACKAGE_PIN P4 [get_ports {switches[6]}]
set_property PACKAGE_PIN P5 [get_ports {switches[7]}]
set_property PACKAGE_PIN D4 [get_ports {seg_right[0]}]
set_property PACKAGE_PIN E3 [get_ports {seg_right[1]}]
set_property PACKAGE_PIN D3 [get_ports {seg_right[2]}]
set_property PACKAGE_PIN F4 [get_ports {seg_right[3]}]
set_property PACKAGE_PIN F3 [get_ports {seg_right[4]}]
set_property PACKAGE_PIN E2 [get_ports {seg_right[5]}]
set_property PACKAGE_PIN D2 [get_ports {seg_right[6]}]
set_property PACKAGE_PIN H2 [get_ports {seg_right[7]}]

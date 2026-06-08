# ============================================================
# SDC for full matrix inversion top
# Target: 400 MHz
# Period = 2.500 ns
# ============================================================

create_clock -name {clk} -period 2.500 -waveform { 0.000 1.250 } [get_ports {clk}]

derive_clock_uncertainty

set_false_path -from [get_ports rst]

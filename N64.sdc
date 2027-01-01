derive_pll_clocks
derive_clock_uncertainty

set_false_path -from {emu|pll|pll_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk} -to [get_clocks {emu|pll2|pll2_inst|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}]
set_false_path -from {emu|pll|pll_inst|altera_pll_i|general[1].gpll~PLL_OUTPUT_COUNTER|divclk} -to [get_clocks {emu|pll2|pll2_inst|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}]
set_false_path -from {FPGA_CLK1_50} -to [get_clocks {emu|pll2|pll2_inst|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}]
set_false_path -from {FPGA_CLK2_50} -to [get_clocks {emu|pll2|pll2_inst|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}]
set_false_path -from {pll_hdmi|pll_hdmi_inst|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk} -to [get_clocks {emu|pll2|pll2_inst|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}]

set_false_path -from [get_clocks {emu|pll2|pll2_inst|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}] -to {pll_hdmi|pll_hdmi_inst|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}
set_false_path -from [get_clocks {emu|pll2|pll2_inst|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}] -to {sysmem|fpga_interfaces|clocks_resets|h2f_user0_clk}
set_false_path -from [get_clocks {emu|pll2|pll2_inst|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}] -to {FPGA_CLK1_50}

set_false_path -from [get_clocks {emu|pll2|pll2_inst|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}] -to [get_clocks {emu|pll|pll_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk}]
set_false_path -from [get_clocks {emu|pll|pll_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk}] -to [get_clocks {emu|pll2|pll2_inst|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}]

set_false_path -from [get_clocks {emu|pll2|pll2_inst|altera_pll_i|cyclonev_pll|counter[0].output_counter|divclk}] -to [get_clocks {pll_audio|pll_audio_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk}]

# RSP vector registers are written with clk2x, SU result in the first half of the clk1x cycle and VU result in the second half.
# The issue logic stalls for any instruction reading a register that is still to be written, so a new value is used at the earliest 
# one full clk1x cycle after the write -> ignore the half cycle relation. Must be revisited when the vector stall rules in RSP_core are changed.
# All registers in RSP_core are included, because the fitter moves the decode registers into the DSP blocks and through logic, which changes their names.
set_multicycle_path -setup -start 2 -from [get_registers {*|RSP_core:iRSP_core|RamMLAB_be:*gVectorRegs*}] -to [get_registers {*|RSP_core:iRSP_core|*}]
set_multicycle_path -hold  -start 1 -from [get_registers {*|RSP_core:iRSP_core|RamMLAB_be:*gVectorRegs*}] -to [get_registers {*|RSP_core:iRSP_core|*}]

# DDR3Mux takes over data from clk1x only in the middle of the clk1x cycle, never at the common clock edge:
# - fifos: write enable is masked with clk2xIndex
# - sel_*: only used with sel_valid, the request is at least one clk2x cycle old and its data is constant until it is granted or done
# -> no hold requirement at the common edge. Without this the fitter adds long delays, which use up the routing resources.
set clk1x_name {emu|pll|pll_inst|altera_pll_i|general[0].gpll~PLL_OUTPUT_COUNTER|divclk}
set_multicycle_path -hold -end 1 -from [get_clocks $clk1x_name] -to [get_registers {*|DDR3Mux:iDDR3Mux|sel_dataWrite[*] *|DDR3Mux:iDDR3Mux|sel_writeMask[*] *|DDR3Mux:iDDR3Mux|sel_address[*] *|DDR3Mux:iDDR3Mux|sel_burst[*] *|DDR3Mux:iDDR3Mux|sel_rnw*}]
set_multicycle_path -hold -end 1 -from [get_clocks $clk1x_name] -to [get_registers {*|DDR3Mux:iDDR3Mux|SyncFifoFallThrough:*}]

# Loading of CPU registers from a savestate:
# - address and data arrive one clock cycle before the write enable and stay constant for several clock cycles -> 2 clock cycles
# - ss_in is only used while the CPU is in reset, for at least 8 clk1x cycles after the last write -> 2 clock cycles
set_multicycle_path -setup -end 2 -from [get_registers {*|savestates:isavestates|SS_DataWrite_93[*] *|savestates:isavestates|SS_Adr_93[*]}]
set_multicycle_path -hold  -end 1 -from [get_registers {*|savestates:isavestates|SS_DataWrite_93[*] *|savestates:isavestates|SS_Adr_93[*]}]
set_multicycle_path -setup -end 2 -from [get_registers {*|cpu:icpu|ss_in[*][*] *|cpu:icpu|cpu_cop0:icop0|ss_in[*][*]}]
set_multicycle_path -hold  -end 1 -from [get_registers {*|cpu:icpu|ss_in[*][*] *|cpu:icpu|cpu_cop0:icop0|ss_in[*][*]}]

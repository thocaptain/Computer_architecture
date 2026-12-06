# 50 MHz CPU drives SDR SDRAM with an inverted forwarded clock.
# Nominal x16 SDR timing budget at 50 MHz; verify against the fitted device,
# actual SDRAM speed grade and PCB skew. These constraints are not timing closure.
create_generated_clock -name sdram_clk -source [get_ports {CLOCK_50}] -divide_by 1 -invert [get_ports {DRAM_CLK}]
set_output_delay -clock sdram_clk -max 2.5 [get_ports {DRAM_ADDR[*] DRAM_BA[*] DRAM_CAS_N DRAM_RAS_N DRAM_WE_N DRAM_CS_N DRAM_CKE DRAM_LDQM DRAM_UDQM DRAM_DQ[*]}]
set_output_delay -clock sdram_clk -min -1.5 [get_ports {DRAM_ADDR[*] DRAM_BA[*] DRAM_CAS_N DRAM_RAS_N DRAM_WE_N DRAM_CS_N DRAM_CKE DRAM_LDQM DRAM_UDQM DRAM_DQ[*]}]
set_input_delay -clock sdram_clk -max 6.5 [get_ports {DRAM_DQ[*]}]
set_input_delay -clock sdram_clk -min 2.0 [get_ports {DRAM_DQ[*]}]

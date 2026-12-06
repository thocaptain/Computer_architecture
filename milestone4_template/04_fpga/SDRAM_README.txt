DE10-STANDARD SDRAM BACKEND / MILESTONE 4

Status: lint-checked for CPU configurations 1..6. Controller, config-6 MCU and
complete DE10 wrapper behavioral tests PASS with GCC 10 / C++20. Physical SDRAM
operation is not verified. See milestone4_template/90_doc/sdram_validation.txt.

Architecture
- IMEM stays inside FPGA, using $readmemh. ROM register/mux separated for inference.
- DMEM uses external SDR SDRAM through mcu_sdram_ctrl (not mcu_sram_ctrl).
- Physical geometry: 4 banks, 8192 rows, 1024 x16 columns (64 MiB chip).
- MCU memory map remains 0x84000000..0x84003fff (16 KiB), not the entire chip.
- Each aligned 32-bit request uses two 16-bit BL1 commands, with byte masks.
- DQ sampled on the falling CPU edge into a reset-free input register, then
  transferred to o_rdata on the next rising edge in READ_CAPTURE. Each halfword
  read gains one cycle; ACK is issued only after both transfers and precharge.
- 50 MHz controller, inverted forwarded SDRAM clock, CAS2, 200 us startup,
  PRECHARGE ALL + eight AUTO REFRESH + mode register setup, periodic refresh <=6 us
  plus bounded transaction completion. Rows close after every request.
- CPU waits during initialization and memory transactions. All pipeline state,
  regfile commits, predictor training, instruction reads and retirement are held.
  Peripherals execute only when the CPU advances; timer still counts real cycles.
- The completed read is registered with MEM/WB metadata to preserve earlier WB
  data during back-to-back memory waits. No gated CPU clock is used.

Board selection
F:/master/CTMT/milestone4_de10/example_de10_wrapper.qsf now defines M4_USE_SDRAM=1,
adds the controller source and sdram_io.sdc. DRAM_* pins retain existing assignments.
Configuration 6, 50 MHz and calculator image remain selected.
Do NOT define M4_USE_SDRAM in server builds: the standard top ports and internal
one-cycle memory backend remain in place. External SDRAM has variable latency;
board cycle counts/IPC differ from the fixed-latency server implementation.

In Ubuntu:
cd ~/RISC-V-RV32i-master/milestone4_template/03_sim
make lint-sdram CONFIG=6
make test-sdram
make test-sdram-mcu CONFIG=6
make test-de10-sdram CONFIG=6
# Optional all six MCU configurations:
make test-sdram-all

These new simulation targets require Verilator 5 with --timing. Default:
/home/lqhau/tools/oss-cad-suite/bin/verilator
Override with SDRAM_VERILATOR=/path/to/verilator if needed.
Timing builds use SDRAM_CXX=g++-10 and -std=c++20. GCC 9 cannot build
Verilator coroutine timing support. Override SDRAM_CXX for another compatible compiler.
Expected lines: PASS SDRAM controller / PASS SDRAM MCU / PASS DE10 SDRAM wrapper.
The controller model covers initialization, command ordering, basic timing,
refresh, four banks, row/column boundaries, all byte masks and reset. It is a
custom BL1/CAS2 model, not a vendor model or electrical timing proof.
The MCU test compares retirement, output events and final state against the
existing independent sequential golden program. The DE10 test runs the complete
wrapper, default 200 us initialization and the on-board memory-test program.

Optional physical board test BEFORE the calculator
1. In milestone4_template/00_src/mcu_config.svh change only IMEM_FILE to:
   `define IMEM_FILE "F:/master/CTMT/milestone4_de10/sdram_selftest.mem"
2. Compile in Quartus, check fitting and TimeQuest setup/hold including SDRAM I/O,
   then program the new .sof and press/release KEY0.
3. LEDR[7:0]: 01 = running, 55 = passed, AA = failed. Other LEDs mirror switches.
   The program continuously writes/reads two address-dependent complementary
   patterns across 16 KiB and checks SB/SH/LB/LBU/LH/LHU. It does not use a stack.
4. Once verified, set IMEM_FILE back to:
   "F:/master/CTMT/milestone4_de10/full_calculator_50mhz.mem"
   Compile and program again for the calculator.

PowerShell Quartus command (if quartus_sh is on PATH):
Set-Location F:/master/CTMT/milestone4_de10
quartus_sh --flow compile example_de10_wrapper

Timing
sdram_io.sdc contains a generated inverted 50 MHz clock and nominal external I/O
budgets; confirm the fitted part, SDRAM speed grade and board skew. No timing
closure is claimed. Keep CLOCK_DIV_LOG2=0 with these constraints.
References: Terasic DE10-Standard hardware specifications (64MB x16 SDRAM):
https://www.terasic.com.tw/cgi-bin/page/archive.pl?CategoryNo=3&Language=English&No=1105&PartNo=2
The controller's CAS2/BL1 timings must be checked against the actual chip datasheet.

Backups in F: project: example_de10_wrapper.qsf.before_sdram and
example_de10_wrapper.v.before_sdram. The old mcu_sram_ctrl is copied for reference
but is not instantiated; asynchronous SRAM and synchronous SDRAM differ.

Read-capture update: recompile Quartus and check both input setup/hold and the
falling-to-rising dq_sample-to-o_rdata transfer. Earlier timing reports are stale.

End-to-end routing assertions (sdram_path_checker.sv):
- Every CPU load/store in the mapped DMEM range must request external SDRAM.
- MMIO accesses must not request SDRAM.
- Address, write data, byte mask and direction stay unchanged until ACK.
- CPU acceptance requires ACK; CPU cannot advance early.
- Each acknowledged 32-bit request must emit exactly two x16 pin commands.
- ACTIVE bank/row and READ/WRITE columns match the CPU address.
- Physical WRITE DQ and DQM match CPU store data and byte strobes.
- Final pin-command counts must equal twice completed CPU transactions.

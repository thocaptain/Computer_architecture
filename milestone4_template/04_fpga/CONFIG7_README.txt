Configuration 7: tournament pipeline + 2 KiB write-back D-cache + external SDRAM.

Not simulated, linted or compiled as part of this change (user runs checks).
The existing default MILESTONE4_CONFIG is unchanged. Select 7 manually in
00_src/mcu_config.svh. M4_USE_SDRAM is required for the MCU/board configuration.

CPU -> DMEM bus -> m4_dcache -> mcu_sdram_ctrl -> external SDRAM.
MMIO bypasses the cache. IMEM remains inside the FPGA.
The cache is adapted from ../00_src/cache.sv without the rv32i.svh macro dependency.
32 direct-mapped lines, 16 words/line, 64 bytes/line, write-back/write-allocate.
Hit completes at the cache; miss fills an entire line; dirty eviction writes an
entire line back first. Request/ACK holds the complete CPU pipeline on misses.
Do not assume a store is already present in physical SDRAM after cache completion.
No explicit flush operation or HPS coherence is implemented. Reset invalidates
cache metadata and discards dirty cached data. Keep HPS sharing out of this mode.
The reused cache has combinational reads; check its Quartus resource use and
critical path. No block-RAM inference or 50 MHz timing is claimed for config 7.
Full-line transfers currently use separate controller requests, not SDRAM bursts.
A 64-byte miss can be expensive; speedup depends on reuse and access pattern.

In Ubuntu, run yourself:
cd ~/RISC-V-RV32i-master/milestone4_template/03_sim
make lint-sdram CONFIG=7
make test-sdram-mcu CONFIG=7
make test-de10-sdram CONFIG=7

The MCU test uses the same sequential golden program as other configurations.
The board test runs the 16 KiB address-pattern/partial-store program, exercising
cache capacity/conflict eviction and dirty writeback. Cached tests count completed
CPU operations and full-line SDRAM transactions, rather than requiring every CPU
hit to emit two SDRAM pin commands. Expected result is PASS; not yet run.
Compare CONFIG=6 and CONFIG=7 with the same app and backend to measure speedup.
The old direct-SDRAM end-to-end checker remains active for configurations 1..6.

F:/master/CTMT/milestone4_de10/example_de10_wrapper.qsf includes the new sources.
After passing simulation, select config 7, recompile Quartus and verify setup/hold.

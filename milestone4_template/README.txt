MILESTONE 4 - CONFIGURATIONS 1 THROUGH 6 (6 IS EXTRA)

The original ../00_src/rv32i_pipeline_stall.sv is a wrapper around rv32i with
ENABLE_FORWARDING=0 and ENABLE_BRANCH_PREDICTION=0. Its RAW detection and
pipeline organization are adapted here to the Milestone 4 memory/bus protocol.
Original source files have not been changed.

00_src/rv32i_pipeline.sv        Core-test selector (CONFIG=1 through 6).
00_src/rv32i_pipeline_stall.sv  Five-stage CPU with external synchronous memories.
00_src/pipeline_stall_ctrl.sv   CONFIG=1 ID RAW detection against EX, MEM and WB.
00_src/rv32i_pipeline_forwarding.sv CONFIG=2 CPU with EX forwarding and WB-to-ID bypass.
00_src/forwarding_ctrl.sv      CONFIG=2 load-use, forwarding selection and flushes.
00_src/rv32i_always_jump.sv    CONFIG=3 forwarding + static-taken prediction.
00_src/static_branch_predictor.sv  64-entry full-tag direct-mapped BTB.
00_src/rv32i_bimodal.sv        CONFIG=4 forwarding + bimodal prediction.
00_src/bimodal_branch_predictor.sv  BTB plus 128 two-bit PC-indexed BHT counters.
00_src/rv32i_gshare.sv         CONFIG=5 forwarding + G-share prediction.
00_src/gshare_branch_predictor.sv  BTB, 7-bit GHR and 128 two-bit PHT counters.
00_src/rv32i_tournament.sv     CONFIG=6 adaptive bimodal/G-share pipeline (extra).
00_src/tournament_branch_predictor.sv  Both predictors plus a 3-bit PC chooser.
00_src/bru.sv                  Shared combinational branch/jump resolution in EX.
00_src/milestone4.sv            MCU top with direct configuration-specific instances.
00_src/mcu_config.svh          MILESTONE4_CONFIG define selects the default instance.
01_bench/                      Shared MCU regression, core scenarios, BRU and BHT checks.
02_test/local/                 Directed and deterministic random test program.
03_sim/                        Ordered filelist and Verilator makefile.
04_fpga/                       Reserved for board wrapper and Quartus project.
90_doc/                        Local validation report and graded-test CSV slots.
reference/milestone3_00_src/    Original Milestone 3 sources, excluded from build.
reference/pipeline_stall_original/  Original pipeline wrapper/core/hazard sources.
reference/pipeline_hazard_original/ Original forwarding wrapper/core/hazard sources.
reference/tournament_original/ Exact original root tournament/core copies.

CONFIG 1 BEHAVIOR
- No forwarding, including WB-to-ID bypass (regfile BYPASS=0).
- Stall while a used source matches a valid writer in EX/MEM/WB, except x0.
- Hold fetch PC, synchronous IMEM response and IF/ID; insert a bubble in ID/EX.
- Older EX/MEM/WB instructions continue. Stores require valid instructions.
- Always fetch PC+4; resolve ALL branches/jumps in EX (including jal).
- Taken branches/jumps redirect and synchronously flush the two younger stages.
- Redirect wins over a wrong-path ID dependency. Reset is not used for flush.
- RESET_PC is 0x80000000 rather than the original core's zero address.
- Load alignment/sign extension uses WB metadata and the synchronous bus response.
- Retirement/debug is reported in WB; next-PC prediction failures are counted.
- Decoder rejects encodings whose low two bits are not 11 (zero is not a load).

CONFIG 2 BEHAVIOR
- Based on ../00_src/rv32i_pipeline_hazard.sv (ENABLE_FORWARDING=1,
  ENABLE_BRANCH_PREDICTION=0), ../00_src/rv32i.sv and ../00_src/hazard_ctrl.sv.
- Same five-stage layout and synchronous memory/bus interface as CONFIG=1.
- MEM-to-EX and WB-to-EX forwarding for both source registers. MEM wins over WB.
- Forward the actual result, including PC+4 for jal/jalr; never a MEM load address.
- Forwarded values feed ALU operands, branch comparison, jalr base and store data.
- WB-to-ID bypass via regfile BYPASS=1 handles a writer leaving WB before EX.
- Stall exactly one cycle when a valid ID source depends on the load in EX.
- Ignore x0 and immediate fields which are not source registers.
- Branch behavior is unchanged: PC+4, resolve in EX, synchronous wrong-path flush.
- forwarding_ctrl is ADAPTED to fixed one-cycle memories and has a new interface.
  The original variable-latency LSU/hold-all and ID-jal controls are not needed.
  Original files are preserved in reference/pipeline_hazard_original/.

CONFIG 3 BEHAVIOR
- Adapted from ../00_src/rv32i_always_jump.sv and tournament.sv PRED_NONE.
- Same forwarding and one-cycle load-use stall as CONFIG=2.
- 64 BTB entries; each has a valid bit, 24-bit PC tag and 32-bit target.
- Predict taken on a BTB hit; PC+4 on a miss. No direction-history table.
- Learn conditional branches (taken or not) and jal when valid in EX.
- Do not record jalr, whose target may change between executions.
- Carry the predicted next PC with the instruction through IF/ID and ID/EX.
- Compare actual and predicted next PC in EX; redirect/flush only on mismatch.
- A predicted-taken branch that is actually not taken redirects to PC+4.
- Debug prediction failures are carried to WB for retirement counting.

CONFIG 4 BEHAVIOR
- rv32i_bimodal reuses the configuration 3 datapath, forwarding, stalls and BRU.
- BTB: 64 entries with full PC tags; same target storage as configuration 3.
- BHT: 128 untagged two-bit counters indexed by PC[8:2], initialized to 01.
- Predict taken only when the BTB hits AND the selected counter MSB is 1.
- IF records the actual hit, chosen next PC, counter and BHT index; ID/EX
  carries these to BRU. Stalls hold this metadata; flushes discard it.
- BRU saturates the fetched counter toward taken/not-taken and echoes its
  fetch index. The BHT writes using that index, not the current fetch PC.
- Conditional branches and jal update the BTB/BHT; jalr does not.
- BHT has no tags, so different branches may share and overwrite history.
  A full-tag BTB miss still suppresses taken prediction despite a strong BHT.
- No global history is used in bimodal; CONFIG=5 adds it.

CONFIG 5 BEHAVIOR
- rv32i_gshare reuses the configuration 4 datapath, forwarding, stalls and BRU.
- Same 64-entry full-tag BTB and 128 two-bit counters as configuration 4.
- PHT index is PC[8:2] XOR the 7-bit GHR; counters initialize to 01, GHR to 0.
- BTB hit AND counter MSB=1 predicts taken; otherwise fetch PC+4.
- IF counter and hashed index are held with the instruction through ID to EX.
- PHT writes use the saved IF hash, never a new hash made with the current GHR.
- GHR shifts in actual outcomes only for resolved valid conditional branches.
  Neither direct/indirect jumps nor bubbles/wrong-path instructions enter it.
- GHR updates at resolution, not speculatively, so flush needs no rollback.
- BRU ports remain exactly Table 7. Its saturated old/new counter transition
  determines the actual outcome for the GHR, including when target=PC+4.
  For old states 00/11 use new bit 0; for old states 01/10 use new bit 1.
  This handles saturated outcomes too; do not infer taken from redirect alone.
- Each branch may train multiple history contexts. G-share may learn more
  slowly or perform worse than bimodal on short or mostly one-direction code.

CONFIG 6 BEHAVIOR (EXTRA, BEYOND THE FIVE REQUIRED CONFIGURATIONS)
- Adapted from ../00_src/tournament.sv; original files remain unchanged.
- Both predictors run in parallel: PC-indexed bimodal and PC-XOR-GHR G-share.
- One shared 64-entry BTB. Local BHT and global PHT each have 128 two-bit
  counters initialized to 01; the GHR is 7 bits and initializes to zero.
- 64 three-bit chooser counters indexed by PC[7:2], initialized to 111.
  Values 000..011 choose local; 100..111 choose global.
- On a resolved conditional branch with a saved BTB hit, increase the chooser
  if only global was right; decrease it if only local was right. Agreement
  (both right or both wrong) holds it. Saturate at 000 and 111.
- The chooser scores BOTH predictions saved at IF, not recomputed predictions.
  Both component counters train on valid branches/jal regardless of selection.
- Both IF counts and table indices, both predictions, hit and chosen next PC
  travel through ID to EX. Stalls hold them; synchronous flush discards them.
- GHR learns only resolved valid conditional outcomes. Jumps do not change it.
- The BRU receives the global counter/index for training and the actually
  chosen next PC for recovery; its Table 7 interface is unchanged.
- The original root module recomputes a global write hash at update; the M4
  version uses the saved IF hash to address the originally predicted context.
- Default capacity matches M4 component modes 4/5 for comparison; it is smaller
  than the root rv32i.sv override (256 BTB/local entries, 128 global entries).
- o_chooser_count exposes the current chooser for inspection/unit tests;
  the CPU need not carry that count because chooser updates its current entry.

All six simulation configurations are implemented; the PDF requires 1-5 only.
FPGA build/timing and TA-supplied graded test integration remain separate work.

CONFIGURATION SELECTION
The numeric define MILESTONE4_CONFIG in 00_src/mcu_config.svh defaults to 1.
Compile with +define+MILESTONE4_CONFIG=1, 2, 3, 4, 5 or 6 to select the desired instance.
The CONFIG parameter defaults to that define and remains overridable for tools
that prefer parameters. milestone4.sv instantiates exactly one selected CPU;
rv32i_pipeline.sv provides the same selection for isolated core tests.

RUN IN WSL
  cd milestone4_template/03_sim
  make lint CONFIG=1
  make test CONFIG=1
  make lint CONFIG=2
  make test CONFIG=2
  make test CONFIG=3
  make test CONFIG=4
  make test CONFIG=5
  make test CONFIG=6
  make test-tournament
  make test-gshare
  make test-bimodal
  make test-all
  make test-readme-all
  # make smoke CONFIG=2 is an alias for make test CONFIG=2

Requires Verilator, g++, Python 3 and GNU RISC-V binutils
(riscv64-unknown-elf-as/ld/objcopy). Compatible with installed Verilator 4.028.
make test builds a local program and compares events, all final register values
(exported as events), LED state, retirement and branch statistics with an
independent sequential RV32I interpreter. Random seed is fixed at 4101.
All six configurations execute the SAME program and golden model. The config1
filenames identify this shared baseline program, not a restriction on CONFIG.
The base core tests also check zero stalls for ALU-use and one stall for load-use in
CONFIG=2, producer priority, WB-to-ID bypass, store sources and redirect priority.
Each configuration has separate build directories under 03_sim/obj_dir_*.
Generated object/binary/image files remain in 02_test/local; they are regenerable.

MEMORY AND SIMULATION
Synchronous reads sample address/enable at an edge and respond after that edge.
Read outputs hold when read enable is low. Device selection is delayed with data,
without adding a second response register. DMEM has byte enables and no array
reset; verify block RAM inference in Quartus. CPU never issues read and write
together. Only naturally aligned RV32I accesses are supported; no trap/CSR unit.
SIM_ONLY still uses tb_device_local's inherited event/print/halt offsets. This is
NOT the official TA tb_device. Replace the local device with the supplied TA
interface before running official tests; do not register its event/print outputs.
Default PROGRAMFILE is empty: provide an image for an application run.

LIMITS
Local tests are not official ISA_TEST/MCU_TEST. No full ISA certification,
FPGA compilation, RAM inference, timing or board validation is claimed.
The legacy decoder is not a complete illegal-instruction/trap decoder.
The old Verilator emits UNOPTFLAT diagnostics for inherited feed-forward
carry/shift arrays; the local regression converges and passes.

README REGRESSIONS
make test-readme-all runs all_suit plus all 84 reference-card cases against
EACH M4 top configuration. Original assembly/generator logic is preserved;
platform addresses are relocated to IMEM 0x80000000, DMEM 0x84000000 and
LEDs 0x40000000 (green register +4). Pass/fail status uses the low 8 LEDG bits
(0x0d PASS, 0xad FAIL), matching the M4 device mask. There are 87 unsupported
ISA entries, never counted as PASS. Results: 90_doc/readme_m4_configN.csv.
A case named cache_eviction_preserves_stores checks data preservation here;
the M4 design has no cache, so it is not a cache-eviction hardware test.
Runtime +M4_PROG image selection exists only under M4_RUNTIME_IMAGE simulation
define; FPGA builds retain PROGRAMFILE/$readmemh initialization.

01_bench/run_readme_regressions.py separately reruns the root README commands
on the ORIGINAL workspace cores/memory map, modes 0..5, and the documented
static-branch, redirect, cache and AXI/DDR protocol tests plus 10_sim.
Logs/results are kept in 90_doc/readme_regression/. These legacy results must
not be presented as validation of the new M4 cores.

Current validation: 90_doc/config6_validation.txt (older snapshots retained).

SHARED BRANCH RESOLUTION UNIT (TABLE 7 / TABLE 8 INTERFACE)
All six CPU variants instantiate bru as branch_unit in EX.
Parameter INDEX_WIDTH determines the N-bit predictor index width (default 6).

Inputs (9):
  i_bru_op[3:0], i_rs1_data[31:0], i_rs2_data[31:0], i_pc[31:0],
  i_alu_data[31:0], i_prd_hit, i_prd_pc[31:0], i_prd_count[1:0],
  i_prd_index[INDEX_WIDTH-1:0].
Outputs (7):
  o_mispredict, o_redirect_pc[31:0], o_upd_pc[31:0],
  o_upd_index[INDEX_WIDTH-1:0], o_upd_btb[31:0], o_upd_bht[1:0], o_upd_valid.

Table 8 codes: 0 none; 1 beq; 2 bne; 3 blt; 4 bge; 5 bltu; 6 bgeu;
7 jal; 8 jalr. BRUOp_e in rv32i_pkg.sv defines these exact values.
control.sv decodes o_bru_op and ID/EX carries it. Invalid/flushed pipeline
slots send BRU_NONE instead of requiring an extra i_valid port on BRU.
CONFIG=1 supplies register operands captured in ID; CONFIG=2/3/4/5/6 supply the
forwarded EX operands. BRU does not perform data-hazard forwarding.

BRU handles comparisons, jalr bit-zero clearing, actual next PC, prediction
comparison and BTB/BHT update metadata. i_prd_pc is the PC selected at IF;
on a BTB miss it is PC+4. Only a different actual next PC causes mispredict.
A taken branch/jump whose target equals PC+4 therefore needs no redirect.
This replaces the former special no-predictor taken-only reporting rule.

The CPU computes the jal/jalr link PC+4 separately because Table 7 does not
have an o_pc4 port. All other non-Table-7 BRU ports were removed.
Conditional branches and jal assert o_upd_valid; jalr does not. The 2-bit
saturating update o_upd_bht uses the counter supplied at fetch, with no
restricted datapath arithmetic operators. o_upd_index echoes that fetch index.

CONFIG=1/2 use hit=0, predicted PC=EX PC+4 and placeholder counter/index 01/0.
CONFIG=3 carries the actual IF hit, selected next PC and BTB index through
IF/ID and ID/EX. It supplies count=01 because static prediction has no BHT.
CONFIG=4 carries its real BHT counter/index and consumes o_upd_bht and
o_upd_index. Its BHT and BTB indices have different widths by default.
CONFIG=5 carries its real PHT counter and PC-XOR-history index. It passes the
saved old count, updated count and valid-conditional flag to its predictor
for GHR updates, without adding ports to the document BRU interface.

The BRU is combinational: no extra stage is added. Existing hazard controllers
still prioritize redirect and apply synchronous flushes. Debug retires at WB.

Rerun checks:
  cd milestone4_template/03_sim
  make filelist
  make test-bru
  make test-all
  make test-readme-all
  # Or: python3 ../01_bench/run_bru_regression.py

Current pre-change snapshots: 90_doc/bru_io_before/.
Current logs: 90_doc/bru_io_regression/.
Current interface/result report: 90_doc/bru_io_validation.txt.
Older bru_before/, bru_regression/ and bru_validation.txt document the earlier
shared-BRU interface, before its ports were changed to match Tables 7 and 8.

CONFIGURATION 4 VALIDATION
  make test-bimodal          # reset, learning, aliases and carried update index
  make test CONFIG=4        # local program and forwarding/control scenarios
  make test-readme CONFIG=4 # all_suit + 84 ISA cases
Full reproducible run: python3 ../01_bench/run_config4_regression.py.
Logs: 90_doc/config4_regression/. Report: 90_doc/config4_validation.txt.

CONFIGURATION 5 VALIDATION
  make test-gshare           # reference model for PC XOR GHR, counters and BTB
  make test CONFIG=5        # local program and pipeline/control scenarios
  make test-readme CONFIG=5 # all_suit + 84 ISA cases
Full run: python3 ../01_bench/run_config5_regression.py.
Logs: 90_doc/config5_regression/. Report: 90_doc/config5_validation.txt.
All earlier configuration CSVs are compared with config5_before/ snapshots.

CONFIGURATION 6 VALIDATION
  make test-tournament     # adaptive chooser and parallel predictor model
  make test CONFIG=6       # local program and core pipeline scenarios
  make test-readme CONFIG=6 # all_suit + 84 executable ISA cases
Full run: python3 ../01_bench/run_config6_regression.py.
Logs: 90_doc/config6_regression/. Report: 90_doc/config6_validation.txt.
Prior configurations are compared against 90_doc/config6_before/ snapshots.

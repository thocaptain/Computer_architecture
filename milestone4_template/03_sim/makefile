VERILATOR ?= verilator
CONFIG ?= 1
MCU_OBJ := obj_dir_config$(CONFIG)
CORE_OBJ := obj_dir_core_config$(CONFIG)
.PHONY: help filelist lint smoke test test-core test-all program clean
help:
	@echo "make lint CONFIG=1|2|3|4|5|6 | make test CONFIG=1|2|3|4|5|6 | make test-all | make test-bru"
	@echo "Configurations 1 through 6 implemented (6 is an extra tournament mode). Official TA tests are not included."
filelist:
	@printf '+incdir+../00_src\n../00_src/rv32i_pkg.sv\n' > filelist.f
	@find ../00_src -maxdepth 1 -name '*.sv' ! -name rv32i_pkg.sv ! -name tb_milestone3.sv | sort >> filelist.f
	@sed '/milestone4.sv/d' filelist.f > core_filelist.f
lint:
	$(VERILATOR) --lint-only -Wno-fatal --top-module milestone4 +define+MILESTONE4_CONFIG=$(CONFIG) -f filelist.f
program:
	python3 ../01_bench/build_config1.py
smoke: test
test: program test-core
	$(VERILATOR) --cc --exe -Wno-fatal +define+SIM_ONLY --top-module milestone4 +define+MILESTONE4_CONFIG=$(CONFIG) -GPROGRAMFILE='"../02_test/local/config1.mem"' -CFLAGS '-DTEST_CONFIG=$(CONFIG)' -f filelist.f ../01_bench/tb_template.cpp --Mdir $(MCU_OBJ)
	$(MAKE) -C $(MCU_OBJ) -f Vmilestone4.mk Vmilestone4
	./$(MCU_OBJ)/Vmilestone4
test-core:
	$(VERILATOR) --cc --exe -Wno-fatal --top-module rv32i_pipeline +define+MILESTONE4_CONFIG=$(CONFIG) -CFLAGS '-DTEST_CONFIG=$(CONFIG)' -f core_filelist.f ../01_bench/tb_forwarding.cpp --Mdir $(CORE_OBJ)
	$(MAKE) -C $(CORE_OBJ) -f Vrv32i_pipeline.mk Vrv32i_pipeline
	./$(CORE_OBJ)/Vrv32i_pipeline
test-all:
	$(MAKE) test CONFIG=1
	$(MAKE) test CONFIG=2
	$(MAKE) test CONFIG=3
	$(MAKE) test CONFIG=4
	$(MAKE) test CONFIG=5
	$(MAKE) test CONFIG=6
clean:
	rm -rf -- obj_dir obj_dir_config1 obj_dir_config2 obj_dir_core_config1 obj_dir_core_config2 obj_dir_config3 obj_dir_core_config3 obj_dir_readme_config1 obj_dir_readme_config2 obj_dir_readme_config3 obj_dir_bru0 obj_dir_bru1 obj_dir_bru_doc obj_dir_config4 obj_dir_core_config4 obj_dir_readme_config4 obj_dir_bimodal obj_dir_config5 obj_dir_core_config5 obj_dir_readme_config5 obj_dir_gshare obj_dir_config6 obj_dir_core_config6 obj_dir_readme_config6 obj_dir_tournament

README_VERILATOR ?= /home/lqhau/tools/oss-cad-suite/bin/verilator
README_OBJ := obj_dir_readme_config$(CONFIG)
.PHONY: readme-programs test-readme test-readme-all
readme-programs:
	python3 ../01_bench/build_readme_isa.py
	python3 ../01_bench/build_readme_algorithms.py
test-readme: readme-programs
	$(README_VERILATOR) --cc --exe -Wno-fatal +define+MILESTONE4_CONFIG=$(CONFIG) +define+M4_RUNTIME_IMAGE --top-module milestone4 -CFLAGS '-DTEST_CONFIG=$(CONFIG)' -f filelist.f ../01_bench/tb_readme.cpp --Mdir $(README_OBJ)
	$(MAKE) -C $(README_OBJ) -f Vmilestone4.mk Vmilestone4 -j2
	./$(README_OBJ)/Vmilestone4
test-readme-all:
	$(MAKE) test-readme CONFIG=1
	$(MAKE) test-readme CONFIG=2
	$(MAKE) test-readme CONFIG=3
	$(MAKE) test-readme CONFIG=4
	$(MAKE) test-readme CONFIG=5
	$(MAKE) test-readme CONFIG=6

BRU_OBJ := obj_dir_bru_doc
.PHONY: test-bru
test-bru:
	$(VERILATOR) --cc --exe -Wno-fatal --top-module bru ../00_src/rv32i_pkg.sv ../00_src/bit_adder.sv ../00_src/branch_comp.sv ../00_src/bru.sv ../01_bench/tb_bru.cpp --Mdir $(BRU_OBJ)
	$(MAKE) -C $(BRU_OBJ) -f Vbru.mk Vbru
	./$(BRU_OBJ)/Vbru

.PHONY: test-bimodal
test-bimodal:
	$(VERILATOR) --cc --exe -Wno-fatal --top-module bimodal_branch_predictor ../00_src/static_branch_predictor.sv ../00_src/bimodal_branch_predictor.sv ../01_bench/tb_bimodal.cpp --Mdir obj_dir_bimodal
	$(MAKE) -C obj_dir_bimodal -f Vbimodal_branch_predictor.mk Vbimodal_branch_predictor
	./obj_dir_bimodal/Vbimodal_branch_predictor

.PHONY: test-gshare
test-gshare:
	$(VERILATOR) --cc --exe -Wno-fatal --top-module gshare_branch_predictor ../00_src/static_branch_predictor.sv ../00_src/gshare_branch_predictor.sv ../01_bench/tb_gshare.cpp --Mdir obj_dir_gshare
	$(MAKE) -C obj_dir_gshare -f Vgshare_branch_predictor.mk Vgshare_branch_predictor
	./obj_dir_gshare/Vgshare_branch_predictor

.PHONY: test-tournament
test-tournament:
	$(VERILATOR) --cc --exe -Wno-fatal --top-module tournament_branch_predictor ../00_src/static_branch_predictor.sv ../00_src/gshare_branch_predictor.sv ../00_src/tournament_branch_predictor.sv ../01_bench/tb_tournament.cpp --Mdir obj_dir_tournament
	$(MAKE) -C obj_dir_tournament -f Vtournament_branch_predictor.mk Vtournament_branch_predictor
	./obj_dir_tournament/Vtournament_branch_predictor

# SDRAM board backend (Verilator 5 with --timing). Not enabled in server builds.
SDRAM_VERILATOR ?= /home/lqhau/tools/oss-cad-suite/bin/verilator
SDRAM_CXX ?= g++-10
SDRAM_BUILD_FLAGS = -CFLAGS "-std=c++20" -MAKEFLAGS "CXX=$(SDRAM_CXX) LINK=$(SDRAM_CXX)"
.PHONY: lint-sdram test-sdram test-sdram-mcu test-sdram-all
lint-sdram: filelist
	$(SDRAM_VERILATOR) --lint-only -Wno-fatal +define+M4_USE_SDRAM +define+MILESTONE4_CONFIG=$(CONFIG) --top-module example_de10_wrapper -f filelist.f ../04_fpga/milestone4_board_wrapper.sv ../04_fpga/example_de10_wrapper.sv
test-sdram:
	$(SDRAM_VERILATOR) --binary --timing $(SDRAM_BUILD_FLAGS) -Wno-fatal --top-module tb_sdram_ctrl ../00_src/mcu_sdram_ctrl.sv ../01_bench/sdram_model.sv ../01_bench/tb_sdram_ctrl.sv --Mdir obj_dir_sdram -j 2
	./obj_dir_sdram/Vtb_sdram_ctrl
test-sdram-mcu: filelist program
	$(SDRAM_VERILATOR) --binary --timing $(SDRAM_BUILD_FLAGS) -Wno-fatal +define+M4_USE_SDRAM +define+SIM_ONLY +define+MILESTONE4_CONFIG=$(CONFIG) --top-module tb_sdram_mcu -f filelist.f ../01_bench/sdram_model.sv ../01_bench/sdram_path_checker.sv ../01_bench/tb_sdram_mcu.sv --Mdir obj_dir_sdram_mcu$(CONFIG) -j 2
	./obj_dir_sdram_mcu$(CONFIG)/Vtb_sdram_mcu
test-sdram-all: test-sdram
	$(MAKE) test-sdram-mcu CONFIG=1
	$(MAKE) test-sdram-mcu CONFIG=2
	$(MAKE) test-sdram-mcu CONFIG=3
	$(MAKE) test-sdram-mcu CONFIG=4
	$(MAKE) test-sdram-mcu CONFIG=5
	$(MAKE) test-sdram-mcu CONFIG=6

.PHONY: sdram-selftest-program test-de10-sdram
sdram-selftest-program:
	python3 ../apps/sdram_selftest/build.py
test-de10-sdram: filelist sdram-selftest-program
	$(SDRAM_VERILATOR) --binary --timing $(SDRAM_BUILD_FLAGS) -Wno-fatal +define+M4_USE_SDRAM +define+MILESTONE4_CONFIG=$(CONFIG) --top-module tb_de10_sdram -f filelist.f ../04_fpga/milestone4_board_wrapper.sv ../04_fpga/example_de10_wrapper.sv ../01_bench/sdram_model.sv ../01_bench/sdram_path_checker.sv ../01_bench/tb_de10_sdram.sv --Mdir obj_dir_de10_sdram$(CONFIG) -j 2
	./obj_dir_de10_sdram$(CONFIG)/Vtb_de10_sdram

.PHONY: build-sdram-readme test-sdram-readme
build-sdram-readme: filelist readme-programs
	$(SDRAM_VERILATOR) --binary --timing $(SDRAM_BUILD_FLAGS) -Wno-fatal +define+M4_USE_SDRAM +define+M4_RUNTIME_IMAGE +define+MILESTONE4_CONFIG=$(CONFIG) --top-module tb_sdram_readme -f filelist.f ../01_bench/sdram_model.sv ../01_bench/sdram_path_checker.sv ../01_bench/tb_sdram_readme.sv --Mdir obj_dir_sdram_readme$(CONFIG) -j 2
test-sdram-readme: build-sdram-readme
	python3 ../01_bench/run_sdram_readme.py --config $(CONFIG)

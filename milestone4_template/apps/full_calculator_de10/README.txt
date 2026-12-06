Milestone 4 / DE10 / configuration 6 (tournament)
CPU clock: 50 MHz; CLOCK_DIV_LOG2 = 0.
Program: full_calculator_50mhz.mem (signed RV32I add/subtract/multiply/divide).
Program sample interval: 1,000,000 timer cycles = 20 ms at 50 MHz.

The project uses the shared milestone4_template/00_src/mcu_config.svh:
MILESTONE4_CONFIG = 6
IMEM_FILE = F:/master/CTMT/milestone4_de10/full_calculator_50mhz.mem
IMEM = 64 KiB; DMEM = 16 KiB.
Recompile in Quartus, then program the new .sof. No Quartus build or simulation was run for this setup.

Controls:
KEY0: hardware reset.
SW[3:0]: decimal digit 0..9; SW4: sign.
KEY1: append selected digit; KEY2: confirm A, then B.
KEY3: erase while entering / change result view.
SW[6:5]: 00 add, 01 subtract, 10 multiply, 11 divide.
SW9: RUN; turn OFF before entering, turn ON after confirming both numbers.
SW8: input decimal page; SW7: physical HEX window (OFF: HEX0..5, ON: HEX2..7).
Press and release keys for at least 60 ms each.

Example 12 + 5 = 17:
Set all switches OFF, press/release KEY0.
SW[3:0]=1, press/release KEY1; SW[3:0]=2, press/release KEY1; press/release KEY2.
SW[3:0]=5, press/release KEY1; press/release KEY2.
Keep SW[6:5]=00, turn SW9 ON; HEX shows 17.
Turn SW9 OFF to enter a new calculation.

Source and reproducible build:
/home/lqhau/RISC-V-RV32i-master/milestone4_template/apps/full_calculator_de10/
python3 build.py (requires riscv64-unknown-elf binutils).
The original Milestone 3 application was preserved.
Backups: mcu_config.before_program.svh.txt and example_de10_wrapper.qsf.before_config6.

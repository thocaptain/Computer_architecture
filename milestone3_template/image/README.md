# Running the scientific calculator on the DE10-Standard

1. Boot Linux from the SD card. In PuTTY, connect to the USB-UART port at 115200 baud with 8 data bits, no parity, 1 stop bit, and flow control set to **None**. Log in as `root`.
2. In Quartus Programmer, load [example_de10_wrapper_lcd_full_cacl_2.sof](./example_de10_wrapper_lcd_full_cacl_2.sof) onto the FPGA over JTAG. The application communicates with the RV32I scientific firmware (SCI2) through the mailbox at `0xff206000`.
3. If the application is already installed on the board, continue to step 4. For the first installation, place `install_scientific.sh`, `hps_scientific`, and `hps_scientific_lcd` in the `hps_test` directory on the SD card's boot partition. Run these commands in PuTTY after logging in to the board.

   ```bash
   mkdir -p /mnt/sdboot
   grep -qs ' /mnt/sdboot ' /proc/mounts || mount /dev/mmcblk0p1 /mnt/sdboot
   sh /mnt/sdboot/hps_test/install_scientific.sh
   ```

4. Start the calculator to display results on both the terminal and the LCD.

   ```bash
   cd /home/root/hps_test
   ./hps_scientific_lcd 0xff206000
   ```

5. At the `math>` prompt, type `12+34` and press **Enter**. The terminal should print `12 + 34 = 46`, and the LCD should show `=46`. You can also try `sin 30`, `cos 60`, or `exp 5.5`. The trigonometric functions take angles in degrees. Type `q` to quit.

For terminal-only output, run `./hps_scientific 0xff206000` from the same directory.

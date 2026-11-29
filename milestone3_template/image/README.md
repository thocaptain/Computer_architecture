# Chạy ứng dụng scientific trên DE10-Standard

1. Boot Linux từ thẻ SD và đăng nhập `root` qua PuTTY (USB-UART, 115200 baud, 8N1, flow control None).
2. Trong Quartus Programmer, nạp [example_de10_wrapper_lcd_full_cacl_2.sof](./example_de10_wrapper_lcd_full_cacl_2.sof) qua JTAG. Ứng dụng dùng firmware RV32I scientific (SCI2) và mailbox tại `0xff206000`.
3. Nếu đã cài ứng dụng trên board, chuyển đến bước 4. Khi cài lần đầu, đặt ba file `install_scientific.sh`, `hps_scientific` và `hps_scientific_lcd` trong thư mục `hps_test` trên phân vùng boot của thẻ SD. Chạy trên Linux của board:

   ```bash
   mkdir -p /mnt/sdboot
   grep -qs ' /mnt/sdboot ' /proc/mounts || mount /dev/mmcblk0p1 /mnt/sdboot
   sh /mnt/sdboot/hps_test/install_scientific.sh
   ```

4. Chạy bản hiển thị trên cả terminal và LCD:

   ```bash
   cd /home/root/hps_test
   ./hps_scientific_lcd 0xff206000
   ```

5. Khi thấy `math>`, nhập `12+34` rồi nhấn **Enter**. Terminal sẽ in `12 + 34 = 46` và LCD hiển thị `=46`. Có thể thử `sin 30`, `cos 60` (góc tính bằng độ) hoặc `exp 5.5`. Nhập `q` để thoát.

Để chỉ dùng terminal, chạy `./hps_scientific 0xff206000` từ cùng thư mục.

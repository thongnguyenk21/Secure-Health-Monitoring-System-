# Thiết kế phần cứng

Chương này trình bày phần cứng theo thứ tự thiết bị đeo, gateway tại nhà và Cloud. Thiết bị đeo là phần nhóm tự lắp ráp, nên chiếm phần lớn nội dung. Gateway và Cloud dùng phần cứng sẵn có.

Chương bám theo nhật ký quyết định D22 đến D34 (tháng 10 năm 2026): firmware viết bằng C trên ESP-IDF (D22), gateway là Raspberry Pi 4 Model B 4 GB và huấn luyện cục bộ chạy ngay trên Pi (D31), điện thoại Android làm gateway khi bệnh nhân ở ngoài nhà (D32, D34), phạm vi xây dựng gồm một thiết bị đeo, một Pi và một máy chủ (D33).

## Tổng quan

Hệ thống có ba nhóm phần cứng:

1. **Thiết bị đeo (IoT Node).** ESP32-C3 Super Mini, cảm biến MAX30102 (nhịp tim, SpO~2~), cảm biến MPU6050 (chuyển động), pin LiPo 3,7 V 400 mAh và mạch sạc TP4056. Thiết bị đo, lọc, suy luận SNN và gửi dữ liệu qua BLE.
2. **Gateway (Edge).** Raspberry Pi 4 Model B 4 GB trong nhà bệnh nhân.
3. **Cloud.** Một VPS 2 vCPU, 4 GB RAM, 40 GB SSD chạy Docker Compose.

Hiện trạng tại thời điểm viết báo cáo:

- Thiết bị đeo mới ở dạng breadboard. Schematic KiCad, PCB hai lớp và vỏ in 3D chưa có.
- Firmware chưa có chương trình chính. Đã có hai thư viện tham chiếu (bản ghi 16 byte với CRC-8, ring buffer) cùng 11 bài kiểm thử trên máy chủ.
- Gateway mới có thiết kế. Bộ giả lập `device-sim` thay thế thiết bị và gateway khi kiểm thử luồng đầu cuối.
- Backend Cloud đã có (REST, gRPC ingest, cảnh báo, TimescaleDB) nhưng chưa chạy trên VPS thật.

## Yêu cầu phần cứng

| Nhóm | Yêu cầu | Chỉ tiêu |
|---|---|---|
| Thiết bị đeo | ESP32-C3 với cảm biến PPG và IMU | MAX30102, MPU6050 |
| Thiết bị đeo | Suy luận trên thiết bị | SNN trên TensorFlow Lite Micro, dưới 5 ms |
| Thiết bị đeo | Không mất số đo khi mất liên kết | Giữ 15 phút (900 bản ghi) |
| Thiết bị đeo | Giá thấp | Khoảng 300.000 đồng |
| Gateway | Chạy container, có BLE, huấn luyện cục bộ | Raspberry Pi 64 bit |
| Gateway | RAM cho thành phần thời gian thực | Giới hạn tổng 240 MB |
| Toàn hệ | Độ trễ từ lúc đo đến ứng dụng | Dưới 300 ms |

Đề cương nhắc cảm biến ECG (AD8232). Thiết kế chưa chọn cảm biến ECG và đo nhịp tim hoàn toàn bằng PPG.

## Thiết bị đeo

### Sơ đồ khối

![Sơ đồ khối phần cứng của thiết bị đeo](../figures/hw-block.png)

Pin LiPo đi qua công tắc vào bộ ổn áp 3,3 V trên bo ESP32-C3, bộ này cấp điện cho cả hai cảm biến. Hai cảm biến dùng chung một bus I²C, mỗi cảm biến có một chân ngắt riêng. Một cầu phân áp đưa điện áp pin vào chân ADC. Liên kết không dây duy nhất là BLE.

### Vi điều khiển ESP32-C3

![Board phát triển ESP32-C3-DevKitM-1, cùng dòng chip ESP32-C3 với board dùng trong đề tài. Nguồn: Espressif Systems](../figures/hw/esp32-c3.jpg){width=45%}

| Thông số | Giá trị |
|---|---|
| Lõi | RISC-V 32 bit (RV32IMC), một nhân, tối đa 160 MHz |
| Bộ nhớ | Khoảng 400 KB SRAM |
| Không dây | BLE 5 (Wi-Fi có nhưng không dùng) |
| Bảo mật | Secure Boot v2, mã hoá flash (D24) |
| Giá | Khoảng 70.000 đồng |

- Lõi không có đơn vị dấu phẩy động, nên mô hình được lượng tử hoá int8 và công thức ưu tiên số nguyên.
- RAM là ràng buộc chính. Ring buffer 900 bản ghi chiếm khoảng 14 KB, mô hình SNN khoảng 1,3 KB.
- Chọn vì nhỏ, rẻ, có BLE 5 và đề cương chỉ định chip này.

### Cảm biến quang MAX30102


| Thông số | Giá trị |
|---|---|
| Đo | PPG với LED đỏ (khoảng 660 nm) và hồng ngoại (khoảng 880 nm) |
| Giao tiếp | I²C, địa chỉ 0x57, `PART_ID` (0xFF) đọc ra 0x15 |
| Bộ đệm | FIFO nội bộ, chân `INT` mức thấp khi có dữ liệu |

- Nhịp tim lấy từ khoảng cách giữa các đỉnh xung của kênh hồng ngoại. SpO~2~ tính từ tỉ số AC/DC của hai kênh.
- Đọc theo ngắt giúp CPU ngủ giữa các lần đọc FIFO.
- Lỗi hay gặp: nhiều module kéo SDA và SCL lên 1,8 V thay vì 3,3 V. Khi lắp ráp phải đo SDA so với GND và hàn lại jumper nếu chỉ thấy 1,8 V.

### Cảm biến chuyển động MPU6050

![Module MPU6050 (GY-521). Ảnh: Nevit Dilmen, CC BY-SA 3.0, Wikimedia Commons](../figures/hw/mpu6050.jpg){width=45%}

| Thông số | Giá trị |
|---|---|
| Đo | Gia tốc kế 3 trục và con quay 3 trục |
| Giao tiếp | I²C, địa chỉ 0x68, `WHO_AM_I` (0x75) đọc ra 0x68 |
| Ngắt | Chân `INT` báo chuyển động |

- Hệ thống chỉ dùng gia tốc. Firmware tính |a| = √(aₓ² + a_y² + a_z²), phát hiện bước khi |a| đã lọc vượt ngưỡng và cách bước trước ít nhất 0,25 giây, rồi trích 12 đặc trưng cho SNN.
- Địa chỉ không trùng MAX30102 nên hai cảm biến dùng chung một bus.

### Đấu dây và phân bổ chân

| Tín hiệu | ESP32-C3 | MAX30102 | MPU6050 | Ghi chú |
|---|---|---|---|---|
| Nguồn 3,3 V | `3V3` | `VIN` | `VCC` | Từ LDO trên bo |
| Đất | `GND` | `GND` | `GND` | Nối chung |
| SDA | `GPIO5` | `SDA` | `SDA` | Điện trở kéo lên có sẵn trên module |
| SCL | `GPIO6` | `SCL` | `SCL` | Như trên |
| Ngắt PPG | `GPIO7` | `INT` | không nối | Mức thấp khi FIFO có dữ liệu |
| Ngắt IMU | `GPIO10` | không nối | `INT` | Phát hiện chuyển động |
| Đo pin | `GPIO0` (ADC) | không nối | không nối | Giữa cầu phân áp 100 kΩ / 100 kΩ |

Thiết kế tránh các chân strapping (`GPIO2`, `GPIO8`, `GPIO9`), UART0 (`GPIO20`, `GPIO21`) và USB (`GPIO18`, `GPIO19`). Lưu ý: theo tài liệu ESP-IDF, đánh thức deep sleep bằng GPIO trên ESP32-C3 chỉ dùng được `GPIO0` đến `GPIO5`, nên nếu dùng deep sleep thì phải chuyển chân ngắt IMU khỏi `GPIO10`.

### Nguồn điện và đo pin

- Pin LiPo 3,7 V 400 mAh (khoảng 50.000 đồng).
- Mạch sạc TP4056 có bảo vệ DW01 và công tắc nguồn (khoảng 15.000 đồng).
- Ổn áp 3,3 V sẵn trên bo ESP32-C3.
- Cầu phân áp hai điện trở 100 kΩ vào `GPIO0`. Pin đầy 4,2 V cho 2,1 V tại ADC; firmware nhân đôi giá trị đo để ra điện áp pin và báo `battery_pct` trong `LinkReport`.

Hai điểm cần lưu ý. Thứ nhất, chân `5V` của bo nối thẳng với USB-C, nên phải gạt công tắc về OFF trước khi cắm cáp nạp firmware; bản PCB nên có diode Schottky. Thứ hai, cầu phân áp rò khoảng 21 µA ở pin đầy; bản PCB có thể thêm MOSFET để ngắt cầu phân áp ngoài lúc đo.

### Ngân sách điện năng

Thiết bị chưa được đo trên phần cứng thật, nên chương này chỉ nêu phương pháp. Dòng trung bình là tổng của bốn thành phần:

I_tb ≈ I_MCU + I_BLE + I_PPG + I_IMU

Thời lượng pin gần đúng là t ≈ η · C / I_tb, với C = 400 mAh và η là hệ số dung lượng dùng được (thường 0,7 đến 0,8). Hai đòn bẩy chính là giảm chu kỳ làm việc của LED MAX30102 và cho lõi ngủ giữa các lần đọc FIFO.

Phương pháp đo: mắc INA219 nối tiếp với nguồn, ghi dòng theo thời gian trong các kịch bản chuẩn (đứng yên có liên kết, đi bộ, ngoài tầm với bộ đệm đầy), rồi tích phân để ra năng lượng cho mỗi bản ghi và Energy-Delay Product (EDP) của suy luận trên chip. Kết quả đo chưa có.

### Chi phí linh kiện

| Linh kiện | Vai trò | Giá (VNĐ) |
|---|---|---|
| ESP32-C3 Super Mini | Vi điều khiển, BLE 5 | 70.000 |
| MAX30102 | PPG: nhịp tim, SpO~2~ | 55.000 |
| MPU6050 | Gia tốc: bước chân | 40.000 |
| Pin LiPo 3,7 V 400 mAh | Nguồn | 50.000 |
| TP4056 và công tắc | Mạch sạc | 15.000 |
| Vỏ in 3D và dây đeo | Cơ khí | 50.000 |
| Dây nối, PCB, linh kiện phụ | Lắp ráp | 20.000 |
| **Tổng một thiết bị** | | **300.000** |

Giá là ước lượng theo giá bán lẻ lúc lập kế hoạch, chưa gồm công lắp ráp, hiệu chuẩn và gateway.

## Phần mềm nhúng và dữ liệu trên thiết bị

Firmware viết bằng C trên ESP-IDF, dùng FreeRTOS và NimBLE. Một tệp C++ bọc TensorFlow Lite Micro (D22).

![Luồng xử lý dữ liệu trong firmware](../figures/hw-firmware-pipeline.png)

Mỗi giây thiết bị đọc cảm biến, lọc, tính nhịp tim, SpO~2~ và bước chân, chạy SNN (khoảng 1.260 tham số int8, mục tiêu dưới 5 ms, chưa đo), đóng gói một bản ghi, ghi vào ring buffer rồi gửi qua BLE. Đầu ra của mô hình chỉ để sàng lọc cảnh báo sớm, không phải chẩn đoán.

### Bản ghi 16 byte

Bản ghi nhị phân cố định, little endian, mỗi giây một bản ghi.

| Offset | Kích thước | Trường | Ý nghĩa |
|---|---|---|---|
| 0 | 4 byte | `seq` | Số thứ tự, bắt đầu từ 1 sau mỗi lần khởi động |
| 4 | 4 byte | `mono_ms` | Đồng hồ đơn điệu từ lúc khởi động (ms) |
| 8 | 2 byte | `hr_bpm` | Nhịp tim, 0 nghĩa là không có |
| 10 | 1 byte | `spo2_pct` | SpO~2~, 0 nghĩa là không có |
| 11 | 2 byte | `steps` | Số bước trong giây này |
| 13 | 1 byte | `activity` | 0 nghỉ, 1 đi, 2 chạy, 3 không rõ |
| 14 | 1 byte | `quality` | Chất lượng tín hiệu từ 0 đến 100 |
| 15 | 1 byte | `crc8` | CRC-8/SMBUS (đa thức 0x07) trên 15 byte đầu |

Quyết định D27 sẽ chia byte `activity` thành hai trường 4 bit; thay đổi này cần nâng phiên bản `firmware.v1` và chưa có trong mã tham chiếu.

### Ring buffer

Mỗi mẫu được ghi vào ring buffer trong RAM trước khi truyền (D21). Dung lượng 900 bản ghi, bằng 15 phút ở 1 Hz. Khi đầy, bản ghi cũ nhất bị ghi đè và bộ đếm `dropped` tăng. Bản ghi chỉ bị xoá sau khi gateway gửi `LinkAck` cộng dồn có `through_seq` bao trùm nó, nên mất liên kết không làm mất số đo. Gateway loại bản ghi trùng theo (mã thiết bị, `boot_id`, `seq`). Bộ đệm nằm trong RAM nên mất khi khởi động lại hoặc hết pin, tối đa 15 phút số đo.

### Phiên liên kết BLE và đồng bộ thời gian

Thiết bị chỉ có đồng hồ đơn điệu. Thời gian thật được gắn ở gateway qua bắt tay trên đặc tính GATT `link_control` (hợp đồng `iomt.firmware.v1`):

1. Gateway gửi `LinkHello` có `session_id` và `t0_unix_ms`.
2. Thiết bị trả `LinkReport` gồm `mono0_us`, phiên bản firmware, dải giao thức, phần trăm pin và `boot_id`.
3. Gateway tính độ lệch đồng hồ, chọn phiên bản giao thức chung và gửi `LinkSelect`. Nếu không có phiên bản chung hoặc `boot_id` bằng 0 thì từ chối.
4. Gateway lặp lại bắt tay ít nhất 10 phút một lần để giới hạn trôi đồng hồ (sai số dưới 100 ms trong 10 phút).

![Máy trạng thái của phiên liên kết BLE](../figures/ble-link-state.png)

Thiết bị không gửi bản ghi trước khi nhận `LinkSelect` hợp lệ. Khi bị từ chối, nó chờ ít nhất 30 giây rồi thử lại, mẫu vẫn tích luỹ trong ring buffer.

Máy trạng thái của thiết bị đeo đi từ khởi động và ghép đôi, qua tìm gateway, bắt tay và gửi số đo, đến các nhánh ngoài tầm phủ sóng và cập nhật OTA.

![Máy trạng thái của thiết bị đeo theo thiết kế](../figures/slide-wearable-fsm.png){width=100%}

Thiết bị không huấn luyện mô hình (D29). Bảo mật firmware gồm Secure Boot v2, mã hoá flash và cập nhật A/B qua BLE với ảnh ký Ed25519 (D24); các tính năng này chưa được bật.

## Gateway tại nhà: Raspberry Pi 4

![Raspberry Pi 4 Model B. Ảnh: Laserlicht, CC BY-SA 4.0, Wikimedia Commons](../figures/hw/raspberry-pi-4.jpg){width=45%}

| Thông số | Giá trị |
|---|---|
| Vi xử lý | Broadcom BCM2711, 4 nhân Cortex-A72 64 bit, 1,5 GHz |
| RAM | 4 GB LPDDR4 |
| Không dây | Bluetooth 5.0 BLE, Wi-Fi hai băng tần |
| Mạng có dây | Gigabit Ethernet |
| Lưu trữ | microSD chịu ghi cao (D19) |

- Pi 4 thay Pi 3B+ (D31) để chạy huấn luyện cục bộ `local-trainer` (Flower, PyTorch) ngay trên Pi. Một thiết bị cho mỗi nhà rẻ hơn hai thiết bị. Chi phí Pi chưa tính vào bảng chi phí.
- Hệ điều hành Raspberry Pi OS Lite 64 bit, dịch vụ chạy trong Docker Compose.
- Pi không có đồng hồ chạy pin nên đồng bộ NTP (chrony); gateway từ chối gửi lên Cloud khi độ lệch còn quá 120 giây.
- Bộ thu BLE tích hợp giữ được khoảng 7 đến 10 kết nối đồng thời. Phạm vi xây dựng chỉ có một thiết bị đeo nên giới hạn này chỉ được mô phỏng.

| Dịch vụ | RAM giới hạn | CPU giới hạn | Vai trò |
|---|---|---|---|
| `edge-ingest` | 112 MB | 600 m | Nhận BLE, tạo cửa sổ 30 đến 120 giây, suy luận ONNX int8 |
| `edge-sync` | 64 MB | 300 m | Hàng đợi SQLite bền, gửi gRPC mTLS lên Cloud |
| `model-agent` | 64 MB | 250 m | Kiểm tra sha256 và chữ ký Ed25519, hoán đổi và hoàn tác mô hình |
| **Tổng thời gian thực** | **240 MB** | 1150 m | |
| `local-trainer` | tối đa 1,5 GB | 2 trong 4 nhân | Ưu tiên thấp, tạm dừng khi độ trễ cảnh báo tăng |

Khi bệnh nhân ra khỏi tầm của Pi, điện thoại Android làm gateway thứ hai (D32, D34). Ứng dụng chạy cùng phiên liên kết như Pi, giữ hàng đợi bền và tải dữ liệu lên Cloud qua REST/HTTPS bằng JWT của bệnh nhân. Thiết bị đeo giữ tối đa hai liên kết bonding.

## Liên kết mạng

| Liên kết | Giao thức | Bảo mật |
|---|---|---|
| Thiết bị đeo đến Pi hoặc điện thoại | BLE 5 GATT | LE Secure Connections, bonding |
| Pi đến Cloud | gRPC, cổng 9443 | TLS 1.3, mTLS |
| Điện thoại đến Cloud | REST/HTTPS, cổng 443 | TLS, JWT |
| Ứng dụng web và di động đến Cloud | REST/HTTPS và WebSocket | TLS, JWT |

Băng thông BLE không phải điểm nghẽn: 16 byte mỗi giây là 128 bit/s cho một nút. Hạn chế thực tế là số kết nối đồng thời. Khi trở lại tầm phủ sóng, gateway nhận tối đa 900 bản ghi tồn đọng (khoảng 14,4 KB).

## Cloud

Cloud là một VPS 2 vCPU, 4 GB RAM, 40 GB SSD chạy Docker Compose: Caddy (TLS trên cổng 443), backend `iomt-backend`, PostgreSQL với TimescaleDB, `step-ca`, Model Registry và FL server. Chỉ cổng 443 mở ra ngoài; gRPC 9443 yêu cầu chứng chỉ máy khách. Với 30 thiết bị trong 180 ngày, dữ liệu khoảng 467 triệu hàng, tương đương khoảng 14 GB sau khi nén (ước lượng chưa đo).

## Quy trình lắp ráp và kiểm tra ban đầu

1. Gạt công tắc về OFF, kiểm tra không ngắn mạch giữa 3V3 và GND.
2. Cấp nguồn từ pin, đo 3,3 V tại `VIN` của MAX30102 và `VCC` của GY-521.
3. Đo SDA so với GND; nếu chỉ khoảng 1,8 V thì sửa jumper của MAX30102.
4. Quét I²C: phải thấy 0x57 và 0x68, `PART_ID` ra 0x15, `WHO_AM_I` ra 0x68.
5. Đọc ADC ở `GPIO0`, so với điện áp pin đo bằng đồng hồ (nhớ nhân đôi).
6. Nạp firmware qua USB với công tắc OFF.

## Hạn chế và hướng phát triển

- Cần PCB hai lớp, BOM chính thức và vỏ 3D; PCB nên có diode Schottky, jumper 3,3 V cho MAX30102, ngắt cầu phân áp và điểm đo dòng.
- Thời lượng pin, dòng tiêu thụ, EDP và thời gian suy luận chưa được đo.
- Cảm biến ECG chưa được chọn.
- Chân đánh thức cần kiểm tra khi triển khai chế độ ngủ.
- Chi phí Pi 4 chưa được tính; `iot-node/README.md` và `edge-gateway/edge-lite/README.md` còn ghi Rust và Pi 3B+, chương này theo nhật ký quyết định.

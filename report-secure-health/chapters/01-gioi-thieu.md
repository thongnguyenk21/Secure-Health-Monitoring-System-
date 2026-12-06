# Giới thiệu

## Tổng quan đề tài

Đề tài "Hệ thống giám sát sức khỏe an toàn" (Secure Health Monitoring System) xây dựng hệ thống giám sát sức khỏe từ xa theo mô hình Internet of Medical Things (IoMT). Hệ thống có ba tầng: thiết bị đeo (IoT Node), cổng biên (Edge Gateway) và đám mây (Cloud). Thiết bị đeo đo nhịp tim, SpO~2~ và chuyển động. Cổng biên tính đặc trưng theo cửa sổ thời gian và chuyển tiếp về đám mây. Đám mây lưu chuỗi thời gian, sinh cảnh báo và phục vụ bệnh nhân, bác sĩ, quản trị viên.

Tài liệu đặc tả `docs/specs/JD.md` nêu ba mục tiêu nghiên cứu:

1. Thiết kế đường ống dữ liệu đầy đủ qua ba tầng, mạch lạc và mở rộng được.
2. Đưa mô hình học sâu lên phần cứng hạn chế: mạng nơ-ron xung (SNN) trên vi điều khiển và mô hình chuỗi thời gian ở tầng biên.
3. Bảo vệ dữ liệu cá nhân bằng học liên kết (Federated Learning, FL): chỉ trọng số mô hình được chia sẻ.

Phần cứng gồm ESP32-C3 với cảm biến PPG MAX30102 và IMU MPU6050, cổng biên Raspberry Pi 4 Model B (4 GB) và một máy chủ ảo (VPS) cho Cloud. Bệnh nhân dùng ứng dụng Android, bác sĩ và quản trị viên dùng ứng dụng web. Hình 1.1 trình bày kiến trúc tổng quan.

![Kiến trúc tổng quan ba tầng và hai ứng dụng khách](../figures/kien-truc-tong-quan.png)

Phạm vi triển khai theo quyết định D33 là một thiết bị đeo thật, một Pi 4 và một VPS. Quy mô và tải được kiểm thử bằng thiết bị mô phỏng `device-sim`. Thiết kế vẫn giữ năng lực 5 đến 30 thiết bị và 7 đến 10 liên kết BLE trên một Pi.

## Đặt vấn đề

Bệnh tim mạch là nguyên nhân tử vong hàng đầu thế giới: ước tính 17,9 triệu ca năm 2019, khoảng 32% tổng số ca tử vong [1]. Rối loạn nhịp, tụt SpO~2~ hay ngã diễn ra thoáng qua và ngoài bệnh viện. Một lần đo tại phòng khám khó bắt được chúng. Thiết bị đeo đo liên tục và cảnh báo ngay [3, 2].

Kiến trúc phổ biến đẩy toàn bộ dữ liệu thô lên đám mây. Cách này có ba hạn chế:

- **Độ trễ.** Cảnh báo phải đi qua mạng diện rộng, đến muộn hoặc không đến khi mạng chậm hoặc mất.
- **Băng thông và năng lượng.** Truyền liên tục sóng PPG và IMU tốn băng thông và pin.
- **Quyền riêng tư.** Dữ liệu sinh lý nhạy cảm. Gom dữ liệu thô vào một nơi tạo mục tiêu tấn công lớn.

Đề tài chuyển một phần tính toán về gần nguồn dữ liệu:

- Thiết bị đeo phân loại hoạt động và sàng lọc sức khỏe bằng SNN lượng tử hóa int8 trên TensorFlow Lite Micro, mục tiêu dưới 5 ms mỗi lần suy luận (D23, D27).
- Sóng thô PPG và IMU không rời Pi. Cloud chỉ nhận bản tóm tắt và đặc trưng theo cửa sổ (`shared/protocols/proto/iomt/telemetry/v1/telemetry.proto`).
- Mô hình được cải thiện bằng học liên kết: cổng biên huấn luyện cục bộ, Cloud tổng hợp bằng Federated Averaging và là nơi duy nhất phát hành mô hình đã ký (D29).

Kết quả sàng lọc chỉ phục vụ cảnh báo sớm, không phải chẩn đoán y khoa (D27).

Ba thách thức kỹ thuật chính:

1. **Tài nguyên hạn chế.** ESP32-C3 chỉ có một lõi RISC-V. Trên Pi 4, dịch vụ thời gian thực có ngân sách 240 MB RAM, bộ huấn luyện cục bộ bị giới hạn 1,5 GB RAM và 2 nhân CPU (D31).
2. **Mất kết nối.** Không được mất bản ghi nào. Thiết bị giữ vòng đệm 900 bản ghi, cổng giữ hàng đợi bền, Cloud khử trùng lặp theo `RecordKey` (D21, D32).
3. **An toàn thông tin.** Mỗi liên kết có ngăn xếp bảo mật riêng: BLE LESC, gRPC mTLS TLS 1.3, REST qua HTTPS, phân quyền theo vai trò (D30).

## Các công trình liên quan

Mỗi công trình được so sánh với đề tài ở nơi xử lý dữ liệu, cách bảo vệ quyền riêng tư và khả năng chịu mất kết nối.

**CodeBlue** là hạ tầng mạng cảm biến không dây cho chăm sóc khẩn cấp của nhóm Harvard [4]. Nút cảm biến gắn trên bệnh nhân phát dữ liệu theo cơ chế publish/subscribe đến thiết bị cầm tay của nhân viên y tế. Công trình tập trung vào truyền thông ad hoc, không xét lưu trữ dài hạn, phân quyền hay học máy phân tán.

**Apple Heart Study** đánh giá khả năng của Apple Watch trong việc phát hiện rung nhĩ bằng PPG trên hàng trăm nghìn người [5]. Thiết bị và thuật toán nằm trong hệ sinh thái đóng. Đề tài chọn kiến trúc mở, dữ liệu thô giữ tại nhà.

**FedHealth** là khung học chuyển giao liên kết cho thiết bị đeo [6]. Dữ liệu giữ cục bộ, mô hình được cá nhân hóa bằng học chuyển giao. Công trình xác nhận học liên kết khả thi với dữ liệu thiết bị đeo. Đề tài xét thêm cả vòng đời hệ thống: BLE, xử lý ngoại tuyến, cảnh báo, ký và phát hành mô hình.

**Học liên kết cho y tế số** là tổng quan của Rieke và cộng sự [7]. Bài viết nhấn mạnh học liên kết giảm di chuyển dữ liệu nhưng không tự bảo đảm riêng tư. Vì vậy đề tài đặt nó cạnh bảo mật truyền tải, ký mô hình và nhật ký kiểm toán.

| Tiêu chí | CodeBlue [4] | Apple Heart Study [5] | FedHealth [6] | Đề tài |
|---|---|---|---|---|
| Nơi xử lý chính | Nút cảm biến và thiết bị cầm tay | Đồng hồ và máy chủ nhà sản xuất | Thiết bị người dùng và máy chủ | Thiết bị đeo, cổng biên, cloud |
| Dữ liệu thô rời khỏi người dùng | Không nêu | Không nêu | Không | Không (chỉ tóm tắt và đặc trưng) |
| Học liên kết | Không | Không | Có | Có, FedAvg qua Flower |
| Chịu mất kết nối | Không nêu | Không nêu | Không nêu | Vòng đệm, hàng đợi bền, ack theo `seq` |
| Phân quyền và kiểm toán | Không nêu | Không nêu | Không nêu | RBAC ba vai trò, audit log móc xích băm |

"Không nêu" nghĩa là công bố không bàn đến nội dung đó. Khoảng trống đề tài nhắm đến là một hệ thống tích hợp đầu cuối, phần cứng rẻ (khoảng 300.000 VND một thiết bị đeo theo ước tính trong bộ slide thiết kế), kiến trúc mở và có đo lường định lượng.

## Mục tiêu và phạm vi

### Mục tiêu

Mục tiêu tổng quát là thiết kế và hiện thực hệ thống giám sát sức khỏe ba tầng có Edge AI và học liên kết, đo được độ trễ, năng lượng và chi phí truyền thông. Mục tiêu cụ thể:

1. Thiết kế kiến trúc, giao diện giữa ba tầng và hợp đồng dữ liệu chung (`shared/protocols`).
2. Xây dựng Cloud: API REST, cổng gRPC nhận dữ liệu, bộ máy cảnh báo, kho chuỗi thời gian.
3. Xây dựng ứng dụng web (bác sĩ, quản trị viên) và ứng dụng Android (bệnh nhân).
4. Thiết kế đường truyền tin cậy với ack, khử trùng lặp và không mất bản ghi.
5. Thiết kế bảo mật theo từng liên kết: LESC, mTLS, JWT, phân quyền, kiểm toán.
6. Thiết kế đường học liên kết và cập nhật mô hình có ký Ed25519.

### Phạm vi

Trong phạm vi (D24, D32, D33):

- Firmware ESP32-C3, SNN đa tác vụ, vòng đệm ngoại tuyến, cập nhật firmware qua BLE.
- Cổng biên Pi 4 với `edge-ingest`, `edge-sync`, `model-agent`, `local-trainer`. Điện thoại làm cổng khi bệnh nhân ở ngoài nhà (D32).
- Cloud: backend, TimescaleDB, máy chủ học liên kết, đăng ký và phát hành mô hình.

Ngoài phạm vi: thử nghiệm lâm sàng và chứng nhận (D24), iOS (D34), vai trò nhà nghiên cứu (D26). Các ngưỡng cảnh báo trong mã (nhịp tim trên 140 bpm kéo dài 10 giây, dưới 40 bpm, SpO~2~ dưới 90%) là giá trị tạm, cần bác sĩ xác nhận.

### Hiện trạng hiện thực

Bảng 1.1 tách phần đã có mã và phần mới dừng ở thiết kế, đối chiếu với cây mã nguồn tại thời điểm viết.

| Thành phần | Trạng thái | Vị trí |
|---|---|---|
| Backend cloud (axum, sqlx, tonic), bộ máy cảnh báo | Đã hiện thực, có kiểm thử | `cloud/backend` |
| Lược đồ TimescaleDB | Đã hiện thực | `cloud/backend/migrations/0001_init.sql` |
| Ứng dụng web (React, TypeScript, Vite) | Đã hiện thực lát cắt đầu | `web-app/` |
| Ứng dụng di động (Expo, React Native) | Đã hiện thực lát cắt đầu M1 | `mobile-app/` |
| Thiết bị và gateway mô phỏng | Đã hiện thực | `tools/device-sim` |
| Hợp đồng Protobuf và OpenAPI | Đã hiện thực | `shared/protocols` |
| Thư viện tham chiếu Rust cho bản ghi 16 byte và vòng đệm | Đã hiện thực (tham chiếu, D22) | `iot-node/firmware/crates` |
| Firmware C trên ESP-IDF, SNN trên TFLM, lõi LIF | Thiết kế, chưa có mã | `iot-node` |
| Dịch vụ cổng biên, bộ huấn luyện cục bộ | Thiết kế, mới có khung thư mục | `edge-gateway` |
| Máy chủ học liên kết | Thiết kế, mới có khung thư mục | `cloud/fl-server` |
| mTLS trên cổng gRPC, FCM | Thiết kế, chưa làm | `cloud/backend/README.md` |

: Hiện trạng hiện thực.

## Cấu trúc báo cáo

- **Chương 1 – Giới thiệu.** Tổng quan, vấn đề, công trình liên quan, mục tiêu và phạm vi.
- **Chương 2 – Cơ sở lý thuyết.** Nền tảng các công nghệ hệ thống dùng.
- **Chương 3 – Phần cứng.** Nút đeo, cổng biên, cảm biến, nguồn và liên kết không dây.
- **Chương 4 – Phân tích và thiết kế hệ thống.** Yêu cầu, use case, kiến trúc, dữ liệu, bảo mật, độ tin cậy.
- **Chương 5 – Hiện thực.** Backend, web, di động, thiết bị mô phỏng, firmware và phần chưa xong.
- **Chương 6 – Kiểm thử và đánh giá.** Kết quả đã có, chỉ tiêu chưa đo, đối chiếu yêu cầu.
- **Chương 7 – Kết luận và hướng phát triển.**

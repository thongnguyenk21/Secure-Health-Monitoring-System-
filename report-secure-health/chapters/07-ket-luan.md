# Kết luận và hướng phát triển

Chương này tổng kết kết quả, đối chiếu với kế hoạch, nêu hạn chế và hướng phát triển. Trạng thái hiện thực lấy theo cây mã nguồn, phạm vi lấy theo `docs/design/DECISIONS.md`.

## Tổng kết

### Kết quả đã đạt

Đề tài chọn kiến trúc ba tầng: suy luận gần nguồn dữ liệu, sóng thô không rời thiết bị và cổng biên, học liên kết với mô hình ký số do Cloud phát hành (D29). Phần đã có mã và kiểm thử tự động:

- **Hợp đồng dữ liệu** (`shared/protocols`, `shared/rust`): Protobuf, OpenAPI, JSON Schema, kiểm tra bằng `buf` và Spectral trong CI. 27 bài kiểm thử đạt.
- **Cloud backend** (`iomt-backend`): REST, cổng gRPC, bộ máy cảnh báo có độ trễ ngưỡng, JWT EdDSA, Argon2id, phân quyền, nhật ký kiểm toán chuỗi băm, TimescaleDB. 30 bài đơn vị đạt.
- **Thiết bị và gateway mô phỏng** (`device-sim`): 30 bài đạt. Đây là phương tiện chính để thử Cloud.
- **Thư viện tham chiếu firmware** (`iomt-frames`, `offline-buffer`): khung 16 byte CRC-8 và bộ đệm vòng at-least-once (D21), 19 bài đạt.
- **Ứng dụng web** cho bác sĩ và quản trị viên: 16 bài đạt.
- **Ứng dụng di động** lát cắt M1 cho bệnh nhân: 36 bài đạt.

Chi tiết xem Chương 5 và Chương 6.

### Đối chiếu kế hoạch

Bảng 7.1 đối chiếu mười gói công việc trong `docs/plans/IMPLEMENTATION_PLAN.md` với kết quả.

| Gói công việc | Nội dung kế hoạch | Kết quả | Trạng thái |
|---|---|---|---|
| WP1 | Thiết kế phần cứng thiết bị đeo | Chưa có tệp thiết kế phần cứng; có dự toán chi phí | chưa |
| WP2 | Firmware, SNN cơ bản, BLE | Chỉ có thư viện tham chiếu Rust; firmware C, SNN, BLE chưa có | một phần |
| WP3 | Cổng biên, vi dịch vụ | Chỉ có khung thư mục; `device-sim` thay thế | chưa |
| WP4 | Cloud và ứng dụng di động | Cloud, web, di động ở lát cắt đầu, bằng Rust | một phần |
| WP5 | Tích hợp đầu cuối, báo cáo, demo | Có báo cáo và trình chiếu; chưa có demo phần cứng | một phần |
| WP6 | Time-Series Transformer ở biên | Chưa có mã | chưa |
| WP7 | Học liên kết, học tự giám sát, OTA | Chưa có mã | chưa |
| WP8 | Nâng cấp SNN | Chưa có mã (thiết kế ở D23, D27) | chưa |
| WP9 | Đo các chỉ số SOTA | Chưa có số liệu; `benchmarks/` rỗng | chưa |
| WP10 | Thử nghiệm lâm sàng | Loại khỏi phạm vi (D24) | ngoài phạm vi |

: Đối chiếu gói công việc và kết quả.

Phần Cloud và ứng dụng đã làm tốt. Phần cốt lõi của đề bài là phần cứng thật, AI ở thiết bị và biên, học liên kết và đánh giá định lượng. Phần này mới dừng ở thiết kế.

### Đối chiếu mục tiêu nghiên cứu

| Mục tiêu | Mức đạt | Căn cứ |
|---|---|---|
| Thiết kế đường ống dữ liệu ba tầng | một phần | Thiết kế đầy đủ; chạy được ở mức mô phỏng (thiết bị mô phỏng, Cloud, ứng dụng); tầng biên chưa có |
| Edge AI: SNN và Transformer | chưa | Có thiết kế; chưa có mô hình, chưa có số đo suy luận |
| Bảo mật dữ liệu bằng học liên kết | một phần | Bản ghi không chứa tín hiệu gốc; bảo mật tầng ứng dụng đã có; học liên kết và mã hóa truyền tải chưa làm |

: Đối chiếu mục tiêu nghiên cứu.

### Đóng góp

Đề tài chưa có nguyên mẫu phần cứng và chưa có dữ liệu thực nghiệm. Đóng góp rõ nhất là bộ thiết kế nhất quán và lõi mã có kiểm thử, gồm hai điểm kỹ thuật:

1. Định danh bản ghi theo (thiết bị, `boot_id`, số thứ tự), giải quyết trùng lặp khi thiết bị khởi động lại.
2. Ngữ nghĩa gửi tin cậy thống nhất qua ba lớp lưu giữ, chỉ ack sau khi lưu bền (D21, D32).

## Hạn chế

### Phạm vi hiện thực

- **Không có phần cứng.** Chưa có sơ đồ, PCB, BOM, vỏ. Mọi chỉ tiêu cần đo vật lý (suy luận dưới 5 ms, năng lượng, pin) chưa đo được.
- **Không có firmware chạy được.** Chỉ hai crate tham chiếu có mã; cảm biến, SNN, BLE, OTA mới có tệp mô tả. Crate `snn-lif` chỉ có `README.md`.
- **Không có cổng biên.** `edge-ingest`, `edge-sync`, `model-agent`, `local-trainer` chưa có mã. Đường truyền BLE, hàng đợi bền và mTLS chưa tồn tại ngoài mô phỏng.
- **Không có học máy.** Chưa có bộ dữ liệu, huấn luyện SNN, Transformer, máy chủ học liên kết hay lượng tử hóa.
- **Ứng dụng khách chưa đủ.** Di động thiếu FCM, BLE, vai trò cổng ngoài trời. Web có bảng học liên kết và OTA rỗng.

### Kiểm thử và đo lường

- **Không có số đo hiệu năng.** `benchmarks/` và `experiments/` rỗng. Các con số p95 118 ms và 212 ms trong hình minh họa của bài trình bày không phải số đo thật.
- **Ba bài tích hợp Cloud chưa chạy với cơ sở dữ liệu thật** (bị bỏ qua khi thiếu `IOMT_TEST_DATABASE_URL`). Idempotent của ingest, chuỗi kiểm toán, phân quyền HTTP và xoay vòng refresh token chưa có bằng chứng.
- **Thiếu kiểm thử bổ sung.** Chưa đo độ bao phủ, chưa có kiểm thử đầu cuối cho giao diện, chưa chạy `cargo audit`, `gitleaks`, `trivy`.
- **Không có người dùng thật.** Không có độ nhạy, độ đặc hiệu (D24). Dữ liệu `device-sim` là dữ liệu tổng hợp, không phản ánh nhiễu của PPG thật.

### Thiết kế và vận hành

- Ngưỡng cảnh báo và tham số hiệu chỉnh cá nhân là giá trị tạm, cần bác sĩ xác nhận.
- Điểm mở của Cloud: `idempotency_conflict` (REQ-REL-008), cửa sổ cách ly (REQ-REL-007), mốc neo kiểm toán, `tenant_id`, kích hoạt thiết bị ở lần tải lên đầu, mTLS trên gRPC.
- Rủi ro kỹ thuật chưa xác nhận: bước xung LIF trên TFLM (dự phòng bằng lõi LIF viết tay bằng C, D23), bộ nhớ ESP32-C3, nhãn huấn luyện cho sàng lọc, giới hạn 1,5 GB RAM của `local-trainer`.

## Hướng phát triển

Thứ tự ưu tiên: biến phần đã viết thành bằng chứng, rồi mở khóa phần cứng, rồi học máy.

### Ngắn hạn

1. Chạy ba bài tích hợp với TimescaleDB trong CI, không cho bỏ qua lặng lẽ.
2. Đo độ trễ API p95 với 5, 10, 30 thiết bị giả lập (D33), ghi vào `benchmarks/results`.
3. Chạy quét bảo mật (`cargo audit`, `npm audit`, `gitleaks`, `trivy`, `semgrep`).
4. Hoàn tất các điểm mở của Cloud.

### Trung hạn

1. Nâng phiên bản hợp đồng `firmware.v1` theo D27, D29, D32.
2. Chuyển `iomt-frames` và `offline-buffer` sang C, so khớp từng bit, rồi viết firmware cảm biến và BLE.
3. Chạy spike SNN trên TFLM trong ba ngày (D23).
4. Lắp thiết bị đeo thật: PCB, BOM, vỏ in 3D.
5. Hiện thực cổng biên trên Pi 4, sau đó `local-trainer` (D31).
6. Đo trên phần cứng: suy luận SNN, dòng tiêu thụ, ngắt kết nối, chạy 24 giờ.

### Dài hạn

1. Huấn luyện SNN bằng snnTorch, lượng tử hóa int8, đánh giá ma trận nhầm lẫn.
2. Triển khai Time-Series Transformer ở cổng biên và so với đường cơ sở.
3. Hiện thực học liên kết với Flower và FedAvg, học tự giám sát, OTA ký Ed25519.
4. Đo bộ chỉ số SOTA của đề bài: chi phí giao tiếp, độ trễ, EDP, model drift, độ bền vững.
5. Muốn dùng cho người thật cần thử nghiệm lâm sàng có phê duyệt đạo đức và xem xét quy định thiết bị y tế (hiện ngoài phạm vi, D24).

## Kết luận

Đề tài đã xây dựng nền tảng phần mềm tốt cho hệ thống ba tầng: hợp đồng dữ liệu kiểm tra được bằng máy, Cloud có đường nhận dữ liệu idempotent, cảnh báo và bảo mật tầng ứng dụng, hai ứng dụng khách, thiết bị mô phỏng và 158 bài kiểm thử tự động đạt.

Kết quả chưa đạt điểm nghiên cứu trung tâm. Chưa có phần cứng, firmware, cổng biên, mô hình SNN và Transformer, học liên kết, và chưa có số đo hiệu năng nào. Các mục tiêu về độ trễ, năng lượng và chi phí giao tiếp vẫn là giả thuyết thiết kế. Báo cáo nêu điều này một cách minh bạch.

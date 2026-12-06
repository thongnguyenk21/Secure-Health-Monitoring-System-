# Kiểm thử và đánh giá

Chương này ghi kết quả kiểm thử tự động đã chạy và đối chiếu với yêu cầu của đề tài. Chỉ những con số đã đo thật được nêu. Chỉ tiêu chưa có dữ liệu được ghi là "chưa đo", kèm phương pháp đo đã định. Số liệu lấy từ lần chạy cục bộ trên máy phát triển ngày 06/12/2026.

## Phạm vi kiểm thử

Các thành phần đã có mã chạy được:

- `shared/rust` (crate `iomt-protocol`): hợp đồng dữ liệu dùng chung, sinh mã từ Protobuf, OpenAPI và JSON Schema;
- `cloud/backend` (crate `iomt-backend`): REST API, gRPC ingest, bộ máy cảnh báo, lưu trữ TimescaleDB;
- `tools/device-sim`: giả lập thiết bị đeo và gateway;
- `iot-node/firmware`: hai thư viện tham chiếu `iomt-frames` (khung 16 byte có CRC-8) và `offline-buffer` (bộ đệm vòng và gửi bù);
- `web-app`: ứng dụng web cho bác sĩ và quản trị viên (React, Vitest);
- `mobile-app`: ứng dụng di động cho bệnh nhân (Expo, Jest), mới ở lát cắt đầu tiên.

Firmware C, các dịch vụ trên Raspberry Pi, `cloud/fl-server`, huấn luyện Python, `benchmarks/` và `experiments/` chưa có mã. Phạm vi kiểm thử thực tế vì vậy chỉ gồm các thành phần ở trên.

Bốn mức kiểm thử được áp dụng: đơn vị, tích hợp Cloud trên TimescaleDB thật, hợp đồng (`tools/scripts/gen-contracts.sh --check`, `buf lint`), và hệ thống hoặc hiệu năng. Mức cuối cần phần cứng hoặc máy chủ Cloud nên chưa chạy. Theo D33, các chỉ tiêu quy mô được thử bằng thiết bị giả lập.

![Bản đồ các bộ kiểm thử theo lớp của hệ thống](../figures/test-map.png){width=95%}

## Kết quả kiểm thử tự động

Môi trường: macOS (Darwin 25.1.0), Rust theo `rust-toolchain.toml`, npm 11.12.1. Máy không có Docker, PostgreSQL hay TimescaleDB. CI trên máy chủ không được chạy. Đây là kết quả chạy cục bộ các lệnh mà CI thực thi.

### Workspace Rust gốc

Lệnh `cargo test --workspace`: tất cả đạt, tổng 90 bài, chia theo Bảng 6.1.

| Crate (đường dẫn) | Loại | Số bài | Kết quả | Thời gian chạy |
|---|---|---|---|---|
| `device-sim` (`tools/device-sim`) | đơn vị | 30 | đạt | 6,01 giây |
| `iomt-backend`, thư viện (`cloud/backend`) | đơn vị | 30 | đạt | 0,88 giây |
| `iomt-backend`, `tests/api_ingest.rs` | tích hợp | 3 | báo đạt nhưng không chạm cơ sở dữ liệu | 0,00 giây |
| `iomt-protocol` (`shared/rust`) | đơn vị | 27 | đạt | 0,00 giây |
| `iomt-codegen`, `iomt-backend` (nhị phân), doc-test | không có bài | 0 | không áp dụng | 0,00 giây |

: Kết quả `cargo test --workspace` tại thư mục gốc kho mã.

Các lệnh kiểm tra tĩnh đều thành công (mã thoát 0):

```
cargo clippy --workspace --all-targets -- -D warnings
cargo fmt --all -- --check
tools/scripts/gen-contracts.sh --check      # in ra: generated.rs is up to date
```

Clippy và fmt sạch. Mã sinh `generated.rs` khớp với hợp đồng hiện tại.

### Firmware, web và di động

| Thành phần | Lệnh | Kết quả |
|---|---|---|
| Firmware tham chiếu | `cargo test --workspace` (trong `iot-node/firmware`) | 19 đạt, 0 thất bại: `iomt-frames` 5, `offline-buffer` 14 |
| Web | `npm test` (trong `web-app`, chạy `vitest run`) | 4 tệp, 16 bài đạt, 1,45 giây |
| Di động | `npm test` (trong `mobile-app`, chạy `jest`) | 5 bộ, 36 bài đạt, 6,26 giây, không có snapshot |

: Kết quả kiểm thử firmware, web và di động.

### Tổng hợp

| Thành phần | Số bài đạt | Số bài thất bại | Ghi chú |
|---|---|---|---|
| Workspace Rust gốc (không tính tích hợp) | 87 | 0 | `device-sim` 30, `iomt-backend` 30, `iomt-protocol` 27 |
| Tích hợp Cloud (`api_ingest`) | 3 báo đạt | 0 | không tính, chưa chạy với TimescaleDB |
| Firmware tham chiếu | 19 | 0 | `iomt-frames` 5, `offline-buffer` 14 |
| Web | 16 | 0 | Vitest |
| Di động | 36 | 0 | Jest |
| Tổng số bài đã thực thi thật | 158 | 0 | |

: Tổng hợp kết quả kiểm thử tự động (06/12/2026).

![Phân loại kết quả đã đo và chỉ tiêu chưa đo](../figures/eval-status.png){width=80%}

### Giới hạn: ba bài tích hợp Cloud

Ba bài trong `cloud/backend/tests/api_ingest.rs` cần một TimescaleDB thật. Khi biến môi trường `IOMT_TEST_DATABASE_URL` không được đặt, chúng kết thúc thành công mà không chạy. Biến này trống trên máy đo, nên ba bài không được tính là kết quả. Chúng kiểm tra ba hành vi cốt lõi: ingest idempotent và chỉ mở một cảnh báo, từ chối theo từng bản ghi, và phân quyền theo vai trò cùng chuỗi băm nhật ký kiểm toán. Cách chạy: dựng TimescaleDB từ `deploy/compose/compose.dev.yml`, đặt `IOMT_TEST_DATABASE_URL`, rồi chạy `cargo test -p iomt-backend --test api_ingest`.

Các bài đạt chứng minh logic chuyển trạng thái đúng. Chúng không chứng minh ngưỡng cảnh báo đúng về lâm sàng, vì ngưỡng mặc định là giá trị tạm thời.

## Đối chiếu yêu cầu

Bảng 6.2 đối chiếu `docs/specs/JD.md` với cây mã nguồn và nhật ký quyết định. "Đạt": có hiện thực và bằng chứng kiểm thử. "Một phần": có một phần hiện thực. "Chưa": chưa có mã hoặc phần cứng.

| Mục JD | Yêu cầu | Trạng thái | Bằng chứng và ghi chú |
|---|---|---|---|
| Giai đoạn 1.1 | Phần cứng nút IoT: ESP32-C3, MAX30102, MPU6050, PCB, vỏ 3D | chưa | `iot-node/hardware` chỉ có `README.md` |
| Giai đoạn 1.2 | Firmware: cảm biến, lọc nhiễu, SNN, BLE | một phần | khung 16 byte và bộ đệm ngoại tuyến có mã, 19 bài đạt; phần còn lại chưa có |
| Giai đoạn 1.3 | Gateway biên trên Raspberry Pi hoặc Jetson | chưa | `edge-ingest`, `edge-sync`, `model-agent` chỉ có `README.md`; `device-sim` mô phỏng phía gateway |
| Giai đoạn 1.4 | Cloud và ứng dụng di động, trực quan hoá, cảnh báo thời gian thực | một phần | Cloud bằng Rust (D1) có REST, gRPC ingest, cảnh báo; web và di động có kiểm thử đạt; chưa có FCM, BLE di động, bài tích hợp chưa chạy với cơ sở dữ liệu |
| Giai đoạn 1.5 | Báo cáo và demo đầu cuối | một phần | báo cáo đang hoàn thiện; chưa có demo trên phần cứng |
| Giai đoạn 2.1 | Time-Series Transformer ở biên | chưa | `edge-train/ml` chỉ có `README.md` |
| Giai đoạn 2.2 | FedAvg, học tự giám sát, CI/CD cho OTA | chưa | `fl-server`, `local-trainer` chưa có mã; không có đường OTA |
| Giai đoạn 2.3 | Nâng cấp SNN (LIF hoặc hồi quy) | chưa | `snn-lif` chỉ có `README.md` |
| Giai đoạn 2.4 | Đo chỉ số SOTA: giao tiếp, độ trễ, EDP, drift, mở rộng | chưa | `benchmarks/` và `experiments/` rỗng |
| Giai đoạn 2.5 | Thử nghiệm lâm sàng 10 đến 30 người | chưa | loại khỏi phạm vi theo D24 |
| Mục 3.1 | Suy luận trên thiết bị dưới 5 ms | chưa | chưa có firmware |
| Mục 3.3 | TimescaleDB, FedAvg, OTA | một phần | `0001_init.sql` có hypertable, nén sau 7 ngày, lưu giữ 180 ngày; chưa có FedAvg và OTA |
| Mục 4 | Quyền riêng tư theo thiết kế, không gửi dữ liệu thô | một phần | bản ghi chỉ chứa số đo tính sẵn; chưa kiểm chứng trên thiết bị thật |

: Đối chiếu yêu cầu của đề tài với trạng thái thực tế.

Giai đoạn 1 mới đạt ở mức một phần có bằng chứng (firmware tham chiếu, Cloud, ứng dụng). Phần cứng, gateway và demo thật chưa hoàn tất. Giai đoạn 2 chưa thực hiện.

## Chỉ tiêu chưa đo

Bảng 6.3 liệt kê các chỉ tiêu chưa có số đo và phương pháp đo đã định.

| Chỉ tiêu | Mục tiêu | Phương pháp đo đã định | Trạng thái |
|---|---|---|---|
| Độ trễ đầu cuối, từ lấy mẫu đến hiện trên ứng dụng | dưới 300 ms | gắn dấu thời gian đơn điệu ở thiết bị, so với thời điểm hiển thị, đo riêng đường qua Pi và đường qua điện thoại | chưa đo |
| Thời gian suy luận SNN trên ESP32-C3 | dưới 5 ms | bộ đếm chu kỳ phần cứng, 1.000 lần chạy, báo cáo trung vị, p99 và lớn nhất | chưa đo |
| Độ trễ API p95 | dưới 200 ms | `device-sim` 5, 10, 30 thiết bị, mỗi mức ít nhất 10 phút, kèm tải REST | chưa đo |
| RAM thành phần thời gian thực trên Pi | không quá 400 MB | giám sát trong 24 giờ | chưa đo |
| Không mất số đo khi ngắt kết nối | 0 bản ghi mất trong 15 phút | ngắt BLE 5, 10, 15, 20 phút, mỗi mức ít nhất 10 lần, đếm theo số thứ tự | chưa đo trên phần cứng; logic bộ đệm đã có kiểm thử đơn vị |
| Chạy liên tục | 24 giờ với một thiết bị thật | theo dõi tài nguyên và số bản ghi mất | chưa đo |
| Mọi kênh truyền được mã hoá | BLE LESC, mTLS, TLS | rà soát cấu hình `deploy/security`, `deploy/ingress` rồi kiểm thử kết nối | chưa đo, chưa có cấu hình |
| Chi phí giao tiếp khi học liên kết | theo đề bài | tổng byte trao đổi đến khi hội tụ | chưa đo |
| Tích EDP | theo đề bài | dòng đo bằng thiết bị đo công suất nhân thời gian suy luận | chưa đo |
| Model drift, độ bền vững, khả năng mở rộng | theo đề bài | thí nghiệm trong `experiments/` | chưa đo |
| Độ bao phủ mã | chưa đặt | `cargo llvm-cov`, `vitest --coverage`, `jest --coverage` | chưa đo |
| Quét bảo mật phụ thuộc và bí mật | chưa đặt | `cargo audit`, `npm audit`, `gitleaks`, `trivy`, `semgrep` trong CI | chưa đo |

: Chỉ tiêu chưa đo và phương pháp đo.

Các số trên bảng Grafana trong bản trình chiếu thiết kế (như "p95 118 ms") là hình minh hoạ, không phải kết quả đo, và không được dùng ở đây.

## Đánh giá chung

Từ các kết quả đã đo, có ba nhận định có cơ sở:

- logic thuần (hợp đồng dữ liệu, bộ máy cảnh báo, khung bản ghi, bộ đệm ngoại tuyến, phiên token ở máy khách, quy tắc hiển thị) đạt 158 trên 158 bài thực thi, clippy và fmt sạch;
- CI đã kiểm tra định dạng, lint, kiểm thử, tài liệu và đồng bộ hợp đồng;
- các hành vi cấp hệ thống (ingest idempotent, phân quyền, chuỗi kiểm toán, độ trễ, độ tin cậy trên phần cứng) chưa được chạy với dịch vụ thật hoặc chưa có để chạy.

Chương này không kết luận về độ trễ, độ chính xác SNN, mức tiêu thụ năng lượng hay độ an toàn trước tấn công thực tế, vì chưa có dữ liệu đo. Kiểm thử cũng do cùng người viết mã thực hiện, chưa có rà soát độc lập hay đánh giá trải nghiệm người dùng.

Việc cần làm trước tiên là chạy ba bài tích hợp Cloud với TimescaleDB. Sau đó là đo tải Cloud, bổ sung kiểm thử phân quyền và refresh token, rồi các phép đo trên phần cứng.

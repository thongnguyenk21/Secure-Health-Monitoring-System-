# Phân tích và thiết kế hệ thống

Chương này phân tích yêu cầu và trình bày thiết kế tổng thể của hệ thống giám sát sức khoẻ IoMT ba tầng: thiết bị đeo, gateway và Cloud, kèm ứng dụng di động cho bệnh nhân và ứng dụng web cho bác sĩ và quản trị viên. Phần phần cứng đã nằm ở chương trước.

Nội dung tóm tắt các tài liệu thiết kế (`docs/design`, nhật ký quyết định D1 đến D34) và đối chiếu với mã nguồn hiện có. Điều mà thiết kế nêu nhưng mã chưa làm được ghi là "thiết kế" và gom lại ở mục cuối chương.

## Phạm vi và bối cảnh

Hệ thống theo dõi liên tục nhịp tim, SpO~2~ và vận động bằng một thiết bị đeo giá thấp. Thiết bị phát hiện sớm bất thường và báo cho bệnh nhân lẫn bác sĩ trong vòng 5 giây. Dữ liệu thô của cảm biến không rời thiết bị đeo; Cloud chỉ nhận số liệu tóm tắt. Mô hình học máy được cải thiện bằng học liên kết nên dữ liệu huấn luyện ở lại Raspberry Pi tại nhà.

Theo D33, phạm vi xây dựng gồm một thiết bị đeo thật, một Raspberry Pi 4 và một máy chủ Cloud. Quy mô 5 đến 30 thiết bị được kiểm chứng bằng thiết bị giả lập. Thử nghiệm lâm sàng và chứng nhận y tế nằm ngoài phạm vi. Ứng dụng di động chỉ dành cho Android (D34).

## Yêu cầu hệ thống

### Tác nhân

| Tác nhân | Mô tả | Giao diện |
|---|---|---|
| Bệnh nhân | Xem tình trạng của mình, nhận và xác nhận cảnh báo, quản lý đồng ý dữ liệu | Ứng dụng di động Android |
| Bác sĩ | Theo dõi nhiều bệnh nhân; xác nhận cảnh báo, ghi chú lâm sàng | Ứng dụng web |
| Quản trị viên | Quản lý thiết bị và người dùng, phát hành mô hình, xem nhật ký truy cập; không xem dữ liệu sức khoẻ | Ứng dụng web |
| Thiết bị đeo và gateway | Tác nhân kỹ thuật: đo, lưu đệm, truyền số liệu lên Cloud | BLE, gRPC, REST |

### Yêu cầu chức năng

Các yêu cầu suy ra từ đề cương (`docs/specs/JD.md`) và các quyết định thiết kế. Cột trạng thái phản ánh mã nguồn tại thời điểm viết.

| Mã | Yêu cầu | Trạng thái |
|---|---|---|
| FR-01 | Thiết bị đo nhịp tim, SpO~2~, bước chân, phân loại vận động mỗi giây | Thiết kế; có bộ giả lập |
| FR-02 | Phân loại vận động và sàng lọc bằng SNN trên chip | Thiết kế |
| FR-03 | Lưu đệm khi mất liên kết, gửi lại không mất, không trùng | Thư viện Rust và bộ giả lập có; firmware C chưa |
| FR-04 | Gateway nhận qua BLE, tạo cửa sổ, suy luận, đưa vào hàng đợi bền | Thiết kế |
| FR-05 | Gateway gửi lô lên Cloud qua gRPC, an toàn khi gửi lại | Backend nhận đã có; phía gửi chỉ trong `device-sim` |
| FR-06 | Điện thoại làm gateway khi ngoài nhà | Thiết kế (D32) |
| FR-07 | Cloud lưu chuỗi thời gian và truy vấn đo lường | Đã có |
| FR-08 | Đánh giá luật cảnh báo, loại trùng, leo thang | Đã có |
| FR-09 | Đẩy cảnh báo tới web (WebSocket) và điện thoại (FCM) | WebSocket có; FCM chưa |
| FR-10 | Bệnh nhân xem trạng thái, lịch sử; bác sĩ xem danh sách và chi tiết | Đã có |
| FR-11 | Bác sĩ xác nhận cảnh báo và ghi chú lâm sàng | Đã có |
| FR-12 | Quản lý thiết bị và người dùng | Một phần: tạo, gán, thu hồi |
| FR-13 | Ghi và xem đồng ý của bệnh nhân | Ghi và xem có; ingest chưa kiểm tra |
| FR-14 | Nhật ký truy cập chống sửa | Đã có (chuỗi băm) |
| FR-15 | Học liên kết, gộp FedAvg hoặc FedProx ở Cloud | Thiết kế |
| FR-16 | Cập nhật mô hình và firmware từ xa có chữ ký | Thiết kế; Cloud chỉ lưu danh sách phiên bản |

### Yêu cầu phi chức năng

| Nhóm | Yêu cầu | Chỉ tiêu | Trạng thái |
|---|---|---|---|
| Hiệu năng | Từ lúc đo đến khi hiện trên ứng dụng | dưới 300 ms | Chưa đo |
| Hiệu năng | SNN suy luận một lần trên ESP32-C3 | dưới 5 ms | Chưa đo |
| Hiệu năng | Cloud trả lời 95 % yêu cầu ứng dụng, 30 thiết bị giả lập | dưới 200 ms | Chưa đo |
| Hiệu năng | Cảnh báo tới người nhận | dưới 5 giây | Chưa đo |
| Tài nguyên | RAM thành phần thời gian thực trên Pi | tối đa 240 MB | Thiết kế |
| Quy mô | Thiết bị thật; thiết bị giả lập | 1; 30 | Phạm vi D33 |
| Độ tin cậy | Thời gian thiết bị giữ số đo khi mất liên kết | 15 phút | Có test |
| Độ tin cậy | Mất và trùng số đo khi gửi lại | 0 mất, 0 trùng | Backend có test |
| Bảo mật | Mọi kênh truyền được mã hoá | BLE LESC, mTLS, TLS | Một phần |
| Riêng tư | Tín hiệu thô rời thiết bị đeo | Không | Theo thiết kế |
| Khả dụng | Gateway tại nhà | từ 99 % | Chưa đo |
| Chi phí | Một thiết bị đeo | khoảng 300.000 đồng | Theo bảng linh kiện |

## Ca sử dụng

![Sơ đồ ca sử dụng của hệ thống](../figures/slide-usecase.png)

| Mã | Ca sử dụng | Tác nhân chính | Mô tả tóm tắt | Trạng thái |
|---|---|---|---|---|
| UC1 | Xem tình trạng và lịch sử | Bệnh nhân | Thẻ trạng thái, nhịp tim 60 giây gần nhất; lịch sử theo phút, giờ, ngày | Có (mobile) |
| UC2 | Nhận và xác nhận cảnh báo khẩn | Bệnh nhân, bác sĩ | Cảnh báo toàn màn hình, đếm ngược 25 giây; bác sĩ nhận qua WebSocket | Một phần: chưa FCM, chưa té ngã |
| UC3 | Ghép đôi thiết bị, quản lý đồng ý | Bệnh nhân | Bật tắt đồng ý; xem thiết bị được gán | Một phần; chưa ghép đôi BLE |
| UC4 | Theo dõi danh sách bệnh nhân | Bác sĩ | Danh sách, chi tiết, biểu đồ 24 giờ | Có (web) |
| UC5 | Xác nhận cảnh báo, ghi chú | Bác sĩ | Xác nhận dừng leo thang; ghi chú chỉ thêm | Có |
| UC6 | Quản lý thiết bị và người dùng | Quản trị viên | Đăng ký, gán, thu hồi; tạo tài khoản | Có |
| UC7 | Phát hành mô hình, học liên kết, OTA | Quản trị viên | Danh sách phiên bản, chọn bản đích, hoàn tác | Một phần; bảng FL và OTA để trống |
| UC8 | Xem nhật ký truy cập và trạng thái hệ thống | Quản trị viên | Nhật ký chuỗi băm; sức khoẻ dịch vụ | Có |
| UC9 | Đo, lưu đệm, gửi số đo | Thiết bị đeo, gateway | Đo, đệm, bắt tay, gửi, ack | Một phần: bộ giả lập |

Quản trị viên cố ý không xem số đo hay cảnh báo của bệnh nhân. Backend trả 403 và ghi lần từ chối vào nhật ký. Với đối tượng của người khác, hệ thống trả 404 để không lộ sự tồn tại.

## Kiến trúc tổng thể

### Các lớp và thành phần

![Kiến trúc tổng quan](../figures/slide-layered.png)

Hệ thống có năm lớp: thiết bị đeo, xử lý biên (Pi hoặc điện thoại), mạng, Cloud và ứng dụng.

- **Thiết bị đeo.** Firmware C trên ESP-IDF, SNN trên TensorFlow Lite Micro, ring buffer 900 bản ghi.
- **Gateway tại nhà (Pi 4).** Ba dịch vụ (D14): `edge-ingest` (BLE, cửa sổ, ONNX int8), `edge-sync` (hàng đợi SQLite bền, gửi lên Cloud), `model-agent` (kiểm tra chữ ký, hoán đổi, hoàn tác mô hình). Thêm `local-trainer` (Flower) chạy ưu tiên thấp.
- **Gateway ngoài nhà.** Điện thoại Android, cùng phiên liên kết, hàng đợi cục bộ, tải lên qua REST.
- **Cloud.** Caddy làm cổng TLS; `iomt-backend` (Rust, axum, tonic) phục vụ REST, WebSocket (cổng 8080) và gRPC ingest (cổng 9443); PostgreSQL với TimescaleDB; `step-ca`; Model Registry; máy chủ FL.
- **Ứng dụng.** Di động (React Native, Expo) và web (React, Vite). Cả hai dùng kiểu sinh từ OpenAPI.

### Hợp đồng dùng chung

Thư mục `shared/protocols` là nguồn sự thật chung: Protobuf cho `telemetry.v1` và `firmware.v1`, OpenAPI 0.2.0 cho REST, JSON Schema cho đăng ký push. Thư viện `iomt-protocol` kiểm tra miền giá trị (nhịp tim 20 đến 250, SpO~2~ 50 đến 100, chất lượng 0 đến 100). Bản ghi mẫu 16 byte không dùng Protobuf vì băng thông và CPU của vi điều khiển.

### Triển khai

![Sơ đồ triển khai](../figures/deployment.png)

Có ba nút: Raspberry Pi 4 tại nhà (Docker Compose), điện thoại Android và một VPS (Docker Compose).

| Liên kết | Giao thức | Ghi chú |
|---|---|---|
| Thiết bị đeo đến Pi hoặc điện thoại | BLE 5 GATT, LE Secure Connections | Không có IP |
| Pi đến Cloud | gRPC, TLS 1.3 mTLS, cổng 9443 | `telemetry.v1` |
| Điện thoại đến Cloud | REST/HTTPS, JWT | Cổng 443 qua Caddy |
| Web đến Cloud | REST/HTTPS, WebSocket `/api/v1/live` | Cùng nguồn gốc |
| Cloud đến điện thoại | FCM HTTP v1 | Chỉ mã và mức cảnh báo |
| Pi đến máy chủ FL | Flower gRPC, mTLS | Trọng số mô hình |

Không dùng MQTT hay Redis. Trên Cloud chỉ mở cổng 443 ra ngoài.

### Các quyết định chính

- **Ngôn ngữ.** Rust cho backend và Pi (D1), C cho firmware (D22), Python chỉ cho học máy (D2).
- **Tóm tắt thay vì tín hiệu thô (D18).** Cloud nhận một bản tóm tắt mỗi giây và một hàng đặc trưng mỗi cửa sổ.
- **Phân vai học theo tầng (D29).** Thiết bị hiệu chỉnh tham số cá nhân; Pi huấn luyện; Cloud gộp và ký.
- **Không có bộ đệm riêng.** Đánh giá cache cho thấy TimescaleDB đủ nhanh ở quy mô 30 nút; chi tiết ở chương đánh giá.
- **Một tenant cho mỗi triển khai.** Mã tenant nằm trong token; bảng chưa có cột `tenant_id`.

## Luồng nhập số đo

![Luồng nhập số đo từ thiết bị đến Cloud](../figures/seq-ingest.png)

Thiết bị ghi mỗi mẫu vào ring buffer rồi gửi bản ghi qua GATT. Gateway kiểm CRC-8, loại bản ghi trùng theo (mã thiết bị, `boot_id`, `seq`), gom thành cửa sổ, lưu vào hàng đợi SQLite, và chỉ sau đó mới gửi `LinkAck`. Hàng đợi gửi theo lô lên Cloud bằng `UploadBatch`.

Cloud xử lý theo thứ tự sau.

1. Từ chối cả lô nếu `schema_version` khác "1" hoặc quá 400 bản ghi.
2. Kiểm trạng thái thiết bị; thiết bị bị thu hồi bị từ chối.
3. Kiểm giá trị và dấu thời gian.
4. Chèn với `ON CONFLICT DO NOTHING` trên khoá `RecordKey`.
5. Chỉ đưa mẫu mới được chèn vào bộ máy cảnh báo, nên lô phát lại không mở cảnh báo hai lần.

Phản hồi liệt kê từng bản ghi được chấp nhận hoặc bị từ chối. Gateway xoá bản ghi đã chấp nhận và chuyển bản ghi bị từ chối vào bảng dead-letter. Chỉ lỗi gRPC mới có nghĩa là phải gửi lại cả lô.

Dấu thời gian lệch quá 5 phút về tương lai hoặc quá 30 ngày về quá khứ bị chuyển vào bảng cách ly. Mọi dấu thời gian là UTC tính bằng mili giây. Gateway gắn thời gian thật theo mốc nhận ở bắt tay, và Pi từ chối gửi khi chưa đồng bộ NTP trong ± 120 giây.

## Thiết kế dữ liệu

![Mô hình thực thể quan hệ của Cloud](../figures/er-model.png)

Lược đồ nằm trong `cloud/backend/migrations/0001_init.sql`.

- **Tài khoản.** `users` (argon2id, vai trò `patient`, `clinician`, `admin`, mã đối tượng giả danh) và `refresh_tokens` (lưu SHA-256).
- **Thiết bị.** `devices` với trạng thái `pending`, `active`, `revoked`. Một thiết bị gán cho tối đa một bệnh nhân.
- **Chuỗi thời gian.** `vitals` (một hàng mỗi giây) và `windows` (một hàng mỗi cửa sổ), là hypertable của TimescaleDB. Khoá duy nhất `(device_id, window_start, seq, boot_id)` là `RecordKey`, bảo đảm idempotency. Dữ liệu nén sau 7 ngày và giữ 180 ngày.
- **Cách ly.** `quarantine` giữ bản ghi có dấu thời gian bất thường, không bao giờ hiện thành chỉ số sống.
- **Lâm sàng.** `alerts`, `clinical_notes` và `consents` (hai bảng sau chỉ thêm).
- **Mô hình.** `models` (phiên bản, sha256, cờ bản đích; đúng một bản đích).
- **Kiểm toán.** `audit_log` với `hash = SHA-256(prev_hash || bản ghi)`; trigger chặn `UPDATE` và `DELETE`.

Mỗi thiết bị chỉ có một cảnh báo chưa đóng cho mỗi loại (chỉ mục duy nhất một phần). Với 30 thiết bị gửi 1 Hz, Cloud nhận khoảng 2,6 triệu hàng mỗi ngày, ước lượng 14 GB sau 180 ngày nén (chưa đo).

Dữ liệu cá nhân chỉ gồm email, tên hiển thị và mã đối tượng giả danh. Mã thiết bị là hàm băm một chiều; địa chỉ BLE không rời gateway.

## Cảnh báo

Bộ máy cảnh báo (`cloud/backend/src/alerts`) chạy luật ngưỡng có hysteresis như hàm thuần, kèm bộ kiểm tra định kỳ cho thiết bị mất kết nối và leo thang. Giá trị mặc định chỉ là giá trị giữ chỗ, bác sĩ phải xác nhận.

| Luật | Mở khi | Xoá khi | Mức |
|---|---|---|---|
| `hr_high` | nhịp tim trên 140 liên tục 10 giây | dưới 130 liên tục 30 giây | critical từ 170 |
| `hr_low` | dưới 40 | trên 45 | critical dưới 35 |
| `spo2_low` | SpO~2~ dưới 90 % | trên 92 % | critical dưới 85 % |
| `anomaly` | cờ bất thường từ mô hình trên Pi | cửa sổ sau không còn cờ | warning |
| `device_offline` | không có dữ liệu quá 5 phút | khi có dữ liệu | warning |

Mẫu có chất lượng tín hiệu dưới 50 bị bỏ qua. Khoảng cách giữa ngưỡng mở và ngưỡng xoá tránh cảnh báo bật tắt liên tục.

![Vòng đời của một cảnh báo](../figures/alert-lifecycle.png)

Cảnh báo chưa xác nhận bị leo thang: critical sau 2 phút, warning sau 10 phút. Mỗi cảnh báo mới và mỗi lần leo thang được phát tới web qua WebSocket. Đẩy tới điện thoại qua FCM vẫn là thiết kế. Loại `battery_low` đã khai báo nhưng chưa sinh vì telemetry chưa có trường pin.

## Bảo mật và độ tin cậy

### Bảo mật

Nguyên tắc chung: không có dữ liệu sức khoẻ ở dạng rõ trên bất kỳ chặng nào, mọi tác nhân có định danh riêng thu hồi được, mọi lần đọc dữ liệu bệnh nhân đều truy vết được.

| Ranh giới | Rủi ro chính | Biện pháp |
|---|---|---|
| Thiết bị đeo | Nạp lại firmware, giả mạo | Secure Boot v2, mã hoá flash, firmware ký Ed25519 (thiết kế) |
| Liên kết BLE | Nghe lén, tấn công xen giữa | LE Secure Connections, bonding, danh sách cho phép |
| Pi đến Cloud | Giả mạo gateway, phát lại | mTLS TLS 1.3, chứng chỉ ngắn hạn |
| Cloud | SQL injection, truy cập chéo | Truy vấn tham số, kiểm tra vai trò và quyền sở hữu, kiểm toán chuỗi băm |
| Ứng dụng di động | Mất điện thoại, lộ token | JWT 15 phút, Android Keystore, push không chứa dữ liệu sức khoẻ |

**Xác thực.** JWT tự cấp, ký EdDSA, sống 15 phút. Mật khẩu băm argon2id; đăng nhập có giới hạn tốc độ. Refresh token ngẫu nhiên 256 bit, lưu băm, sống 30 ngày, xoay mỗi lần dùng. Dùng lại token đã xoay thì cả họ phiên bị thu hồi.

**Phân quyền.** Quyền là tổ hợp vai trò, quyền sở hữu và tenant. Bệnh nhân chỉ thấy dữ liệu của mình. Bác sĩ thấy mọi bệnh nhân trong tenant. Quản trị viên quản lý thiết bị, mô hình và nhật ký, nhưng nhận 403 với số đo, cảnh báo và đồng ý. Mọi từ chối đều ghi vào nhật ký truy cập.

**Kiểm toán và riêng tư.** Nhật ký chuỗi băm ghi người thực hiện, hành động, đối tượng và kết quả. Bệnh nhân có ba phạm vi đồng ý: `monitoring`, `research_export`, `model_training`. Thiết kế yêu cầu Cloud từ chối telemetry khi không có đồng ý còn hiệu lực; phần này chưa cài đặt trong ingest.

**Toàn vẹn mô hình.** Mô hình và firmware ký Ed25519. `model-agent` kiểm tra chữ ký và SHA-256 trước khi áp dụng, và từ chối bản thấp hơn trừ khi quản trị viên hoàn tác có ghi nhật ký.

### Độ tin cậy

Ba lớp giữ dữ liệu (D21, D32) để mất kết nối ở bất kỳ chặng nào cũng không làm mất bản ghi.

| Lớp | Vị trí | Dung lượng | Giải phóng khi |
|---|---|---|---|
| 1 | Ring buffer trên thiết bị đeo | 900 bản ghi, khoảng 15 phút | Gateway gửi `LinkAck` |
| 2 | Hàng đợi bền của gateway | Pi: 500.000 hàng, 128 MB; điện thoại: tối thiểu 24 giờ | Cloud xác nhận lô |
| 3 | Cloud (TimescaleDB) | 180 ngày | Chính sách lưu giữ |

Gateway chỉ ack sau khi đã lưu bền. Khi cả Pi và điện thoại cùng giao một bản ghi, Cloud loại trùng theo `RecordKey`. Hàng đợi gửi tối thiểu một lần, theo thứ tự, thử lại theo cấp số nhân từ 1 đến 60 giây. Khi đầy, hàng đợi bỏ tóm tắt cũ nhất trước và không bao giờ bỏ cảnh báo.

Thiết kế dùng pgBackRest với mục tiêu RPO không quá 10 phút và RTO không quá 60 phút. Pi được coi là không giữ trạng thái và phải khôi phục trong 45 phút.

## Khác biệt giữa tài liệu thiết kế và mã nguồn

| Chủ đề | Thiết kế | Mã hiện có |
|---|---|---|
| Cửa sổ cách ly thời gian | `[enrolled - 5 phút, now + 60 giây]` | `[now - 30 ngày, now + 5 phút]` |
| Gửi lại nội dung khác | Cách ly `idempotency_conflict` | Bỏ qua im lặng |
| Continuous aggregate | Ba aggregate luôn bật | Chưa dựng; dùng `time_bucket` lúc truy vấn |
| Đồng ý và ingest | Từ chối khi thiếu đồng ý | Ingest không kiểm đồng ý |
| mTLS và đăng ký gateway | Bắt buộc, kích hoạt bằng token một lần | gRPC 9443 không mã hoá; `pending` tự thành `active` |
| Điểm cuối OpenAPI | `/devices/enrol`, `/edge/nodes/activate`, `/push/registrations` | Chưa có trong router |
| Cột `tenant_id` | Mọi bảng có cột này | Chỉ có trong token |
| Giới hạn đăng nhập | Đếm theo IP thật | Đếm theo địa chỉ TCP; sau Caddy là địa chỉ proxy |
| Kiểm toán | Neo băm hằng ngày, bộ kiểm tra chuỗi | Chuỗi băm và trigger có; neo và bộ kiểm tra chưa |
| Xoay khoá JWT | Hai `kid` chồng nhau | Chưa có |
| Bác sĩ và bệnh nhân | Wireframe: bệnh nhân được giao | Mã: mọi bệnh nhân của tenant |
| Chữ ký mô hình | Cloud lưu mô hình đã ký | `models` chỉ có sha256 và cờ đích |
| Loại cảnh báo | `battery_low`, té ngã | Chưa sinh; chưa có té ngã |
| Mã thiết bị | HMAC-SHA256 có muối hoặc 16 byte SHA-256 (hai tài liệu khác nhau) | Cloud chỉ nhận 32 hex; gateway chưa có mã |
| Firmware OTA | Trong phạm vi theo D24 | `firmware.proto` vẫn ghi `[LATER]` |
| Byte `activity` | Chia 4 + 4 bit (D27) | Một byte, bốn giá trị |
| Tài liệu cũ | Đặc tả D22 đến D31 | Mục 01, 03, 04, 06, 07, 08 còn ghi Pi 3B+, Prometheus; `SYSTEM_ARCHITECTURE.md` còn ghi Spring Boot, MQTT, Redis |

Về ứng dụng: mobile mới ở lát M1 (chưa có té ngã, pin, trạng thái firmware; ghi chú bác sĩ chưa hiện cho bệnh nhân). Web chưa có giới tính, tuổi, pin, chẩn đoán; bảng FL và OTA để trống.

## Tóm tắt chương

Kiến trúc ba tầng được chốt với hợp đồng dữ liệu chung, và luồng từ thiết bị giả lập qua gRPC tới màn hình bác sĩ đã chạy được. Backend thể hiện đúng idempotency, cách ly dữ liệu, cảnh báo có hysteresis và leo thang, xoay refresh token và nhật ký chuỗi băm. Phần còn mở thuộc ba nhóm: mTLS và kích hoạt thiết bị, push tới điện thoại, và các thành phần phía thiết bị và Pi chưa có mã. Các mục tiêu hiệu năng chưa đo; chúng thuộc chương đánh giá.

# Hiện thực hệ thống

Chương này trình bày phần đã có mã trong kho `Secure-Health-Monitoring-System-`, đối chiếu trực tiếp với cây thư mục và mã nguồn tại nhánh `feature/cloud-backend-web`. Mỗi thành phần nêu mục đích, cấu trúc, luồng dữ liệu chính, một đoạn mã tiêu biểu và cách chạy. Phần chưa hiện thực được gom vào một bảng ở cuối chương.

Phạm vi hiện thực là lát cắt từ bộ mô phỏng thiết bị đeo, qua gateway giả lập, tới backend đám mây, cơ sở dữ liệu chuỗi thời gian, công cụ cảnh báo, ứng dụng web cho bác sĩ và quản trị viên, và ứng dụng di động cho bệnh nhân.

## Tổng quan kho mã

Kho gồm một Cargo workspace ở gốc với bốn thành viên (`shared/rust`, `shared/rust/codegen`, `tools/device-sim`, `cloud/backend`), hai dự án Node độc lập (`web-app`, `mobile-app`) và một workspace firmware lồng nhau (`iot-node/firmware`) nhắm tới RISC-V nên được loại khỏi workspace gốc. Mọi crate dùng Rust edition 2024, phiên bản tối thiểu 1.88, bật `unsafe_code = "forbid"`.

| Thư mục | Vai trò | Công nghệ | Trạng thái |
|:--------|:--------|:----------|:-----------|
| `cloud/backend` | REST API, gRPC ingest, cảnh báo, lưu trữ | Rust, axum, tonic, sqlx | Đã hiện thực (khoảng 5 500 dòng) |
| `shared/protocols`, `shared/rust` | Hợp đồng và mã dùng chung | Protobuf, OpenAPI, prost | Đã hiện thực (v0.2.0; khoảng 1 500 dòng Rust) |
| `tools/device-sim` | Thiết bị và gateway giả lập | Rust | Đã hiện thực (khoảng 2 200 dòng) |
| `web-app` | Web cho bác sĩ và quản trị viên | Vite, React 18, TypeScript | Đã hiện thực |
| `mobile-app` | Ứng dụng bệnh nhân | Expo, React Native | Đã hiện thực lát cắt M1 |
| `iot-node/firmware` | Phần mềm thiết bị đeo | Rust `no_std` | Một phần: hai crate chạy trên máy dev |
| Các thư mục còn lại | Edge, học liên kết, triển khai | | Xem bảng cuối chương |

Table: Các thành phần chính của kho mã và mức độ hiện thực

Hình dưới đây cho thấy thành phần đã có mã (nét liền) và dự kiến (nét đứt). Thiết bị giả lập gửi bản ghi 16 byte và `LinkControl` qua TCP tới gateway giả lập. Gateway kiểm tra, chuyển thành bản ghi miền rồi gửi lên backend bằng gRPC. Backend lưu vào TimescaleDB, chạy công cụ cảnh báo và phát sự kiện qua WebSocket. Ứng dụng web nhận sự kiện, ứng dụng di động hỏi lại định kỳ.

![Các thành phần của hệ thống và trạng thái hiện thực. Nét liền là phần đã có mã; nét đứt là phần dự kiến chưa hiện thực.](../figures/impl-overview.png){width=100%}

Vì tầng Edge thật chưa có, `tools/device-sim` đóng hai vai: thiết bị đeo (dùng lại hai crate firmware) và gateway tối giản. Dữ liệu vào backend nhờ vậy có cùng hình dạng và hợp đồng với dữ liệu thật.

## Hợp đồng giao tiếp dùng chung (`shared/`)

`shared/protocols` là nguồn sự thật duy nhất cho giao diện xuyên ngôn ngữ. Phiên bản 0.2.0, chỉ cho phép thay đổi cộng thêm trong cùng phiên bản chính.

**Telemetry.** Dịch vụ `TelemetryIngestService` có một phương thức `UploadBatch`. Gateway gửi `SummaryVitals` (khoảng mỗi giây mỗi thiết bị) và `WindowFeatures` (mỗi cửa sổ 30 đến 120 giây, có thể kèm `Inference`). Tín hiệu thô không rời Raspberry Pi. Giao hàng ít nhất một lần, nên mỗi bản ghi có `RecordKey` gồm mã thiết bị, thời điểm cửa sổ, `seq` và `boot_id`. Trường `boot_id` cần thiết vì thiết bị đánh số lại từ 1 sau mỗi lần khởi động. Phản hồi liệt kê `accepted` và `rejected` theo từng bản ghi.

**Liên kết điều khiển.** `iomt.firmware.v1` gồm `LinkHello`, `LinkReport`, `LinkSelect` (kèm `LinkRefusal`) và `LinkAck` (xác nhận tích lũy `through_seq`). Các thông điệp OTA đã khai báo nhưng chưa có mã dùng.

**Crate `iomt-protocol`.** Lớp sinh tự động (`generated.rs`) mô tả dữ liệu trên dây. Lớp tự viết (`domain.rs`) mô tả giá trị đã kiểm tra. Mô-đun `convert.rs` là đường duy nhất biến dữ liệu không tin cậy thành giá trị miền. Mô-đun `link.rs` giữ quy tắc thương lượng phiên bản cho cả gateway thật và bộ mô phỏng:

Mã sinh được commit vào kho để các crate phụ thuộc không cần cài `protoc`.

```bash
tools/scripts/gen-contracts.sh            # sinh lại generated.rs
tools/scripts/gen-contracts.sh --check    # thất bại nếu tệp lỗi thời (CI)
tools/scripts/lint-contracts.sh --against main   # buf, Spectral, ajv
```

## Phần mềm thiết bị đeo (`iot-node/firmware`)

Đây là một Cargo workspace riêng. Mục tiêu thiết kế là ESP32-C3 với nhiều crate, nhưng hiện chỉ hai crate có mã. Cả hai là `no_std`, không cấp phát động, nên chạy được trên vi điều khiển và trong kiểm thử trên máy dev.

`Record` dài đúng 16 byte, byte cuối là CRC-8/SMBUS của 15 byte đầu. Giá trị 0 ở nhịp tim hoặc SpO2 nghĩa là không có số liệu.

Theo quyết định D21, thiết bị luôn ghi mọi mẫu vào bộ đệm vòng `RingBuffer<const N>` trước, dù liên kết BLE còn hay mất. Khi đầy, mẫu cũ nhất bị ghi đè và được đếm trong `dropped`. `Courier<N>` bọc bộ đệm và đánh số (mẫu đầu có `seq = 1`). Firmware gọi `record` mỗi giây, gửi bản ghi chưa gửi bằng `peek_after` và chỉ xóa khi nhận `LinkAck` qua `on_ack`. Xác nhận là tích lũy và lũy đẳng: `ack_through(seq)` xóa mọi bản ghi có `seq <= through_seq`.

## Công cụ mô phỏng thiết bị (`tools/device-sim`)

`device-sim` là crate nhị phân mô phỏng toàn bộ phía dưới cloud: thiết bị đeo giả lập, gateway giả lập và tiện ích in mã thiết bị. Theo D33, nó cũng là bộ sinh tải với nhiều thiết bị giả lập.

| Tệp | Nội dung |
|:----|:---------|
| `main.rs` | Dòng lệnh (clap): `gateway`, `device`, `ids`, `demo` |
| `wire.rs` | Khung TCP thay cho BLE: kiểu, độ dài, tải |
| `device.rs` | Vòng đời thiết bị: bắt tay, lấy mẫu mỗi giây, bộ đệm, gửi lại |
| `physio.rs` | Sinh nhịp tim, SpO2, hoạt động, chất lượng tín hiệu có hạt giống |
| `gateway.rs` | Bắt tay, neo thời gian, kiểm tra CRC, loại trùng, xác nhận |
| `uplink.rs` | Tùy chọn `--cloud`: gom lô, sinh `WindowFeatures`, gửi gRPC |

**Khung TCP.** TCP không có ranh giới thông điệp, nên mỗi sự kiện BLE thành một khung: 1 byte loại, 2 byte độ dài little endian, rồi tải. Tải bị chặn ở 512 byte (`MAX_PAYLOAD`).

**Thiết bị.** Mỗi thiết bị chạy một luồng, dùng đúng `Courier` của firmware. Luồng bắt tay: `LinkHello` đến, `LinkReport` đi (có `boot_id` khác 0), `LinkSelect` về. Mô hình sinh lý dùng xorshift64\* có hạt giống. Chất lượng tín hiệu giảm khi vận động và dưới ngưỡng 40 thì không ước lượng được nhịp tim. Ba kịch bản:

- `normal`: nghỉ, đi, chạy với chỉ số bình thường;
- `out-of-range`: rời vùng phủ sóng 120 giây sau giây thứ 60, rồi gửi bù từ bộ đệm (trên 900 giây thì bộ đệm tràn);
- `high-hr`: nhịp tim vượt 140 bpm (mục tiêu 155 bpm) trong 120 giây sau giây thứ 30.

**Gateway.** Mỗi kết nối một luồng, tối đa 64 kết nối. Gateway thương lượng giao thức qua `link::negotiate`, từ chối thiết bị không có `boot_id`, kiểm tra CRC và miền giá trị, loại trùng, rồi xác nhận mỗi 10 bản ghi hoặc mỗi 5 giây. Gateway bắt tay lại mỗi 10 phút để giới hạn trôi đồng hồ. Giờ thiết bị là số 32 bit mili giây, quay vòng sau 49,7 ngày, nên `TimeAnchor` tính UTC bằng số học quay vòng có dấu. Bản ghi cũ hơn điểm neo vẫn ra đúng thời điểm quá khứ.

```rust
// tools/device-sim/src/gateway.rs
pub fn to_unix_ms(self, mono_ms: u32) -> i64 {
    let distance = mono_ms.wrapping_sub(self.mono_ms);
    // Reinterpret the wrapped distance as signed: negative means "before the anchor".
    self.unix_ms + i64::from(i32::from_ne_bytes(distance.to_ne_bytes()))
}
```

Mã thiết bị là 16 byte đầu của HMAC-SHA-256 trên địa chỉ thiết bị với khóa 32 byte (`--id-key-hex`), nên địa chỉ gốc không rời gateway.

**Tải lên cloud.** Với `--cloud`, `uplink` đóng vai `edge-sync`: mẫu hợp lệ vào kênh giới hạn 20 000 phần tử, gom lô tối đa 200 bản ghi (backend nhận tới 400) và gửi bằng `UploadBatch`. Mỗi thiết bị cứ 60 giây tạo một `WindowFeatures`. Khi cloud ngừng, lô được giữ trong bộ nhớ và thử lại. Hạn chế: dữ liệu chờ gửi không bền, và HRV là giá trị mô hình hóa từ nhịp tim trung bình.

Cách chạy:

```bash
KEY=$(printf '5a%.0s' {1..32})                       # khóa chỉ dùng để dev
cargo run -p device-sim -- ids --id-key-hex $KEY --count 3
cargo run -p device-sim -- gateway --id-key-hex $KEY --cloud http://127.0.0.1:9443
cargo run -p device-sim -- device --count 3 --scenario high-hr
```

Lệnh `ids` in mã thiết bị mà gateway sẽ suy ra, để đăng ký trước vào backend.

## Backend đám mây (`cloud/backend`)

Backend là một tiến trình Rust phục vụ ba việc: REST API và WebSocket `/api/v1/live` (cổng 8080), dịch vụ gRPC nhận telemetry (cổng 9443) và công cụ cảnh báo chạy cùng tiến trình. Lưu trữ là PostgreSQL với TimescaleDB. Công nghệ: axum 0.8, tonic 0.14, sqlx 0.8, argon2, jsonwebtoken, tracing JSON.

```text
cloud/backend/
  migrations/0001_init.sql        lược đồ: người dùng, thiết bị, hypertable, cảnh báo...
  src/
    main.rs                       dòng lệnh: serve | migrate | seed-dev
    config.rs, state.rs, error.rs cấu hình môi trường, trạng thái, lỗi chung
    ingest.rs                     dịch vụ gRPC TelemetryIngestService
    alerts/  rules.rs engine.rs model.rs
    api/     auth, users, devices, measurements, alerts, patients,
             consents, models, audit, system, live, health
    infra/   jwt, password, tokens, audit, limiter
  tests/api_ingest.rs             kiểm thử tích hợp với cơ sở dữ liệu thật
```

`main.rs` đọc cấu hình từ biến môi trường, kết nối cơ sở dữ liệu (tối đa 10 kết nối), chạy di trú nhúng, rồi chạy `serve`, `migrate` hoặc `seed-dev`. Ở chế độ phục vụ, một tác vụ nền gọi `AlertEngine::run_periodic` mỗi 30 giây, hai máy chủ chạy bằng `tokio::join!` và tắt êm khi nhận Ctrl+C.

| Biến môi trường | Mặc định | Ý nghĩa |
|:----------------|:---------|:--------|
| `DATABASE_URL` | bắt buộc | PostgreSQL có TimescaleDB |
| `JWT_ED25519_PKCS8_B64` | tự sinh | Khóa ký token; nếu thiếu, phiên mất khi khởi động lại |

### Lược đồ cơ sở dữ liệu

`0001_init.sql` tạo 11 bảng. Hai bảng chính `vitals` và `windows` là hypertable của TimescaleDB, nén sau 7 ngày và giữ 180 ngày. Khóa duy nhất `(device_id, window_start, seq, boot_id)` chính là `RecordKey`, nên gửi lại một bản ghi không tạo dòng mới. Bảng `audit_log` có trigger chặn `UPDATE` và `DELETE`. Các bảng còn lại: `users` (vai trò `patient`, `clinician`, `admin`), `refresh_tokens`, `devices`, `quarantine`, `alerts`, `clinical_notes`, `consents` và `models`.

```sql
-- cloud/backend/migrations/0001_init.sql
SELECT create_hypertable('vitals', by_range('window_start', INTERVAL '1 day'));
SELECT add_compression_policy('vitals', INTERVAL '7 days');
SELECT add_retention_policy('vitals', INTERVAL '180 days');

CREATE UNIQUE INDEX alerts_one_unresolved ON alerts (device_id, alert_type) WHERE status <> 'resolved';
```

Chỉ mục một phần `alerts_one_unresolved` bảo đảm mỗi thiết bị có tối đa một cảnh báo chưa giải quyết cho mỗi loại, nên công cụ cảnh báo chỉ cần `ON CONFLICT DO NOTHING`.

### Dịch vụ gRPC ingest

`src/ingest.rs` hiện thực `UploadBatch`. Backend kiểm tra giới hạn (400 bản ghi, 256 KiB, `schema_version = "1"`), tra trạng thái thiết bị một lần cho cả lô, rồi với từng bản ghi thì kiểm tra miền, từ chối thiết bị chưa đăng ký hoặc đã thu hồi, cách ly bản ghi lệch thời gian (quá 5 phút ở tương lai hoặc 30 ngày ở quá khứ) và chèn.

![Xử lý một lô UploadBatch ở backend, từ gRPC đến cảnh báo trực tiếp.](../figures/impl-ingest-seq.png){width=100%}

Chỉ bản ghi mới chèn mới đi tiếp vào công cụ cảnh báo:

```rust
// cloud/backend/src/ingest.rs
let inserted = sqlx::query(
    "INSERT INTO vitals (device_id, window_start, seq, boot_id, ts, hr_bpm, spo2_pct, activity, signal_quality)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
     ON CONFLICT (device_id, window_start, seq, boot_id) DO NOTHING",
)
/* ... bind ... */
.execute(&state.db)
.await
.map_err(|e| internal(&e))?
.rows_affected()
    == 1;
if inserted {
    new_samples.entry(device.clone()).or_default().push(Sample { /* ... */ });
}
accepted.push(raw_key);
```

Bản ghi gửi lại vẫn nằm trong `accepted` để gateway xóa khỏi hàng đợi, nhưng không đi vào `new_samples`, nên phát lại một lô không mở cảnh báo hai lần. Lỗi cơ sở dữ liệu trả `Status::unavailable` để gateway thử lại cả lô. Thiết bị chuyển từ `pending` sang `active` ở lần tải lên hợp lệ đầu tiên. Dịch vụ gRPC chưa xác thực gateway: định danh sẽ lấy từ chứng chỉ mTLS ở lát cắt S4.

### Công cụ cảnh báo

Lớp thuần túy `alerts/rules.rs` là máy trạng thái ngưỡng có trễ, không chạm cơ sở dữ liệu. Lớp `alerts/engine.rs` áp chuyển trạng thái vào bảng `alerts` và phát sự kiện. Mỗi quy tắc có ngưỡng mở, ngưỡng xóa (tạo biên trễ chống nhấp nháy) và ngưỡng nguy kịch. Giá trị mặc định là tạm, cần bác sĩ xác nhận:

| Quy tắc | Mở khi | Xóa khi | Nguy kịch khi |
|:--------|:-------|:--------|:--------------|
| `hr_high` | trên 140 bpm | dưới 130 bpm | từ 170 bpm |
| `hr_low` | dưới 40 bpm | trên 45 bpm | từ 35 bpm trở xuống |
| `spo2_low` | dưới 90 % | trên 92 % | từ 85 % trở xuống |

Giá trị phải vượt ngưỡng liên tục `on_ms = 10 s` mới mở và ở phía bình thường liên tục `off_ms = 30 s` mới xóa. Mẫu có chất lượng tín hiệu dưới 50 bị bỏ qua.

![Máy trạng thái của một quy tắc cảnh báo có trễ và các bước leo thang.](../figures/impl-alert-fsm.png){width=85%}

Ngoài ba quy tắc trên, công cụ xử lý cảnh báo `anomaly` từ kết quả mô hình và `device_offline`. Tác vụ định kỳ mỗi 30 giây mở `device_offline` cho thiết bị `active` im lặng quá 5 phút, và leo thang cảnh báo chưa xác nhận: `warning` thành `critical` sau 10 phút, `critical` được đánh dấu `escalated_at` sau 2 phút. Trạng thái quy tắc giữ trong bộ nhớ theo thiết bị và được khôi phục từ cảnh báo chưa giải quyết ở lần đầu thấy thiết bị, nên khởi động lại không tạo cảnh báo trùng. Mỗi thay đổi được phát lên kênh `broadcast` (sức chứa 256) cho WebSocket. Thông báo đẩy FCM chưa có, cảnh báo leo thang chỉ ghi nhật ký.

### REST API

Bộ định tuyến khai báo các nhóm tuyến dưới `/api/v1` cùng `/healthz` và `/readyz`. Body JSON giới hạn 64 KiB. Lớp theo dõi chỉ ghi đường dẫn, không ghi chuỗi truy vấn vì `/live` mang token.

Các nhóm tuyến: xác thực, thiết bị, đo lường, cảnh báo, bệnh nhân, đồng ý, mô hình, kiểm toán, trạng thái hệ thống và `/live`. Quản trị ghi thiết bị và quản lý mô hình; bệnh nhân chỉ xem dữ liệu của mình; bác sĩ xem bệnh nhân được gán; quản trị bị từ chối đọc đo lường.

### Bảo mật

Mật khẩu băm bằng argon2id trong `spawn_blocking`, dài 12 đến 256 ký tự. Khi email không tồn tại, backend vẫn kiểm tra với một mã băm tính sẵn để thời gian phản hồi không lộ tài khoản. Đăng nhập giới hạn 5 lần trong 5 phút cho mỗi IP.

Token truy cập là JWT ký Ed25519, sống 15 phút, claim chỉ chứa mã, vai trò, tenant và mã phiên. Token làm mới là chuỗi ngẫu nhiên 256 bit, chỉ lưu băm SHA-256, sống 30 ngày và xoay vòng theo họ (family). Nếu token đã dùng bị trình lại, cả họ bị thu hồi.

![Xoay vòng token làm mới và phát hiện dùng lại.](../figures/impl-token-rotation.png){width=85%}

Quyền riêng tư theo thiết kế: quản trị viên chỉ thấy siêu dữ liệu. Mọi truy cập dữ liệu sức khỏe của quản trị bị từ chối `403` và ghi vào nhật ký kiểm toán. Vai trò khác phải qua `visible`, nếu không nhận `404`.

Nhật ký kiểm toán là chuỗi băm: `hash = SHA-256(prev_hash || thời gian || người thực hiện || hành động || đối tượng || kết quả)`, mỗi trường có tiền tố độ dài. Sửa hoặc xóa một dòng làm hỏng mọi băm sau đó. Việc ghi tuần tự bằng một `Mutex` để chuỗi không phân nhánh.

### Kênh thời gian thực và phân loại bệnh nhân

`GET /api/v1/live` nâng cấp lên WebSocket và chuyển tiếp mọi thay đổi cảnh báo cho bác sĩ và quản trị viên. Trình duyệt không đặt được tiêu đề trên WebSocket nên token truyền qua `access_token`. Bệnh nhân bị từ chối `403` vì họ nhận thông báo đẩy. Socket tự đóng khi token hết hạn và khách kết nối lại với token mới.

Danh sách bệnh nhân của bác sĩ được sắp theo hàm `classify`: `critical`, `warning`, `offline` (im lặng quá 5 phút), `normal`, `no_device`.

### Cách chạy

```bash
docker compose -f deploy/compose/compose.dev.yml up -d timescaledb
export DATABASE_URL=postgres://iomt:iomt@127.0.0.1:5432/iomt
cargo run -p iomt-backend -- seed-dev --device-id <id1> --device-id <id2>
CORS_ORIGIN=http://localhost:5173,http://localhost:19006 cargo run -p iomt-backend
cargo test -p iomt-backend
```

## Ứng dụng web (`web-app`)

Ứng dụng phục vụ bác sĩ (theo dõi bệnh nhân và cảnh báo) và quản trị viên (thiết bị, người dùng, mô hình, nhật ký). Bệnh nhân đăng nhập chỉ thấy thông báo ngắn kèm nút đăng xuất. Công nghệ: Vite 7, React 18, TypeScript nghiêm ngặt, React Router 6, TanStack Query 5. Biểu đồ vẽ bằng SVG thuần. Mọi chuỗi hiển thị nằm ở `src/i18n/vi.ts`.

**Bác sĩ.** Danh sách bệnh nhân theo mức ưu tiên do backend sắp, kèm khung chi tiết: số liệu mới nhất, biểu đồ nhịp tim 24 giờ (bucket 1 phút), cảnh báo đang mở và ghi chú lâm sàng. Trang cảnh báo cho phép xác nhận. `ClinicianLayout` mở WebSocket một lần; mỗi sự kiện làm mất hiệu lực truy vấn, và `alert_opened` hiện thông báo nổi. Kết nối lại lùi theo cấp số nhân từ 1 đến 30 giây.

**Quản trị.** Trang tổng quan gồm các ô thiết bị, mô hình, người dùng, học liên kết, nhật ký, trạng thái hệ thống. Các trang đầy đủ cho phép thêm, gán và thu hồi thiết bị, mời người dùng, xem phiên bản mô hình và xem nhật ký kiểm toán (50 dòng mỗi trang). Trang "federated learning" chỉ hiển thị trạng thái rỗng.

Cách chạy (dev server cổng 5173, Vite chuyển tiếp `/api` kể cả WebSocket tới `http://localhost:8080`, đổi bằng `BACKEND_URL`):

```bash
cd web-app && npm install
npm run gen:api     # sinh schema.d.ts từ OpenAPI
npm run dev         # http://localhost:5173
npm run lint && npm test
```

Hai hình dưới đây là wireframe thiết kế lấy từ bộ slide báo cáo, cho thấy bố cục mục tiêu, không phải ảnh chụp ứng dụng đang chạy.

![Wireframe thiết kế của web app cho bác sĩ](../figures/slide-web-clinician.png){width=100%}

![Wireframe thiết kế của web app cho quản trị viên](../figures/slide-web-admin.png){width=100%}

## Ứng dụng di động cho bệnh nhân (`mobile-app`)

Ứng dụng nhắm Android (D34 bỏ iOS), xây bằng Expo (React Native 0.88, React 19, Expo Router 58, TypeScript nghiêm ngặt). Cùng mã chạy được trên trình duyệt để xem trước. Lát cắt M1 có bốn màn hình cộng đăng nhập, gọi backend thật và dùng polling thay cho thông báo đẩy.

Hình dưới là wireframe thiết kế của bốn màn hình: Trang chủ, Cảnh báo khẩn, Lịch sử và Thiết bị. Đây là thiết kế mục tiêu từ bộ slide, không phải ảnh chụp ứng dụng đang chạy.

![Wireframe thiết kế của ứng dụng di động cho bệnh nhân](../figures/slide-mobile-wireframe.png){width=100%}

Hàm `healthStatus` ưu tiên cảnh báo đang mở (đỏ nếu nguy kịch, vàng nếu khác). Nếu không có, nó đọc nhịp tim theo hoạt động hiện tại, nên nhịp 92 khi đi bộ vẫn là "bình thường". Nếu số đo cũ hơn 2 phút thì báo đồng hồ mất kết nối.

Màn hình khẩn cấp tự mở khi truy vấn cảnh báo (poll 10 giây) thấy cảnh báo `critical` đang mở chưa từng hiển thị trong phiên, với 25 giây đếm ngược để bệnh nhân hủy trước khi bác sĩ được báo.

Ba công tắc quyền riêng tư ánh xạ vào phạm vi đồng ý: "chia sẻ với bác sĩ" là `monitoring`, "cải thiện độ chính xác" là `model_training`. Công tắc "báo người thân khi khẩn cấp" chưa có phạm vi ở backend nên chỉ giữ trên điện thoại. Mỗi lần đổi thêm một bản ghi đồng ý mới; bản mới nhất theo phạm vi có hiệu lực.

```bash
cd mobile-app && npm install
npm run web          # http://localhost:19006
EXPO_PUBLIC_API_URL=http://10.0.2.2:8080 npm run android
npm run lint && npm run typecheck && npm test
```

Chưa hiện thực: FCM (lát cắt M2), BLE với điện thoại làm gateway ngoài trời theo D32, và thư mục `android/` (sinh bằng `expo prebuild`, không commit).

## Triển khai và công cụ phát triển

Cây `deploy` đã dựng đủ thư mục nhưng chỉ có `deploy/compose/compose.dev.yml`, khởi động TimescaleDB ghim phiên bản `timescale/timescaledb:2.17.2-pg16` ở `127.0.0.1:5432`. Không có MQTT (D14) và không có bộ nhớ đệm (ADR-0008); backend chạy bằng `cargo run`. Hai tập lệnh `gen-contracts.sh` và `lint-contracts.sh` đúng và được CI dùng; `build-all.sh`, `setup-dev.sh` và `Makefile` gốc đã lỗi thời. Rust kiểm tra bằng `cargo fmt`, `cargo clippy -D warnings`, `cargo test`; web và di động dùng ESLint, `tsc --noEmit` và Vitest hoặc Jest. Kết quả kiểm thử được trình bày ở chương 6.

## Chạy đầu cuối

Chạy theo thứ tự, mỗi bước trong một cửa sổ riêng: cơ sở dữ liệu, `ids`, `seed-dev`, backend, gateway giả lập (`--cloud http://127.0.0.1:9443`), thiết bị giả lập (`--scenario high-hr`), rồi `npm run dev` (web) và `npm run web` (di động). Sau khoảng 30 giây thiết bị vào giai đoạn nhịp tim cao; sau thêm 10 giây vượt ngưỡng, backend mở cảnh báo `hr_high` và web hiện thông báo nổi qua WebSocket. Kịch bản mặc định nhắm 155 bpm nên cảnh báo ở mức `warning`; chỉ khi nhịp tim từ 170 bpm hoặc sau 10 phút chưa xác nhận thì thành `critical` và di động mở màn hình khẩn cấp. Web và di động chưa có kiểm thử đầu cuối tự động.

## Phần chưa hiện thực và hạn chế

| Thành phần | Trạng thái | Còn thiếu |
|:-----------|:-----------|:----------|
| `edge-gateway/edge-lite` | Chỉ có README và thư mục rỗng | `edge-ingest`, `edge-sync`, `model-agent`; BLE thật, suy luận trên Pi, hàng đợi SQLite. Gateway giả lập thay thế cho mục đích phát triển |
| `edge-gateway/edge-train` | Chỉ có README và thư mục rỗng | Huấn luyện cục bộ trên Raspberry Pi 4 (D31) |
| `iot-node/firmware` | Một phần | Mã khởi động ESP32, cảm biến, GATT, SNN, OTA, quản lý năng lượng |
| `iot-node/hardware` | Chỉ có README | Sơ đồ nối dây, BOM, PCB |
| `cloud/fl-server` | Chỉ có README và `.gitkeep` | Máy chủ Flower, hợp đồng `federation/v1`; trang web chỉ hiển thị trạng thái rỗng |
| Bảo mật truyền tải | Chưa có | TLS và mTLS cho cổng 9443, xác thực gateway, `tools/x509-ca`; tuyến `devices/enrol` và `edge/nodes/activate` có trong OpenAPI nhưng chưa có trong backend |
| Thông báo đẩy | Chưa có | FCM; tuyến `push/registrations` có trong OpenAPI nhưng chưa có trong backend; di động dùng polling 10 giây |
| Quản lý mô hình | Một phần | Tuyến tải mô hình lên và dịch vụ tải về trên gateway; `install` và `rollback` chỉ đổi cờ `is_target` |
| Pin trong telemetry | Chưa có | Trường pin chưa có trong hợp đồng, nên `battery_low` chưa có nguồn tạo |
| `deploy` | Một phần | Dockerfile, Helm, Kubernetes, chứng chỉ, bí mật, sao lưu; chỉ có Compose cho cơ sở dữ liệu dev |
| `shared/python`, `shared/typescript` | Chỉ có README | Thư viện sinh từ hợp đồng; web và di động sinh kiểu riêng bằng `openapi-typescript` |
| Tập lệnh và Makefile | Lỗi thời | Viết lại hoặc xóa `build-all.sh`, `setup-dev.sh`, `Makefile` |
| Ảnh chụp giao diện | Chưa có | Thay wireframe bằng ảnh chụp 1280 px (web) và 390 × 844 (di động) |

Table: Thành phần chưa hiện thực hoặc còn thiếu

Hạn chế chính: ngưỡng cảnh báo là giá trị tạm chưa được bác sĩ xác nhận; thiếu khóa JWT chỉ gây cảnh báo và backend dùng khóa tạm; trạng thái cảnh báo và bộ giới hạn đăng nhập nằm trong bộ nhớ; kiểm thử tích hợp tự bỏ qua khi thiếu `IOMT_TEST_DATABASE_URL`.

Mâu thuẫn giữa tài liệu và mã cần xử lý:

- D22 ghi firmware viết bằng C trên ESP-IDF, còn mã và README firmware theo Rust `no_std`.
- D31 chuyển gateway sang Raspberry Pi 4 (4 GB) và đưa `local-trainer` lên Pi, nhưng README `edge-lite` còn ghi Pi 3B+ và README `edge-train` còn ghi máy x86_64 riêng.
- D25 bỏ Prometheus và Alertmanager, trong khi `deploy/observability` vẫn dựng các thư mục này.
- README `deploy` liệt kê `compose.pi3` không tồn tại.

## Tóm tắt chương

Phần đã hiện thực là một lát cắt thẳng đứng chạy được: hợp đồng dùng chung có sinh mã và kiểm tra, thư viện bản ghi và bộ đệm ngoại tuyến cho firmware, bộ mô phỏng thiết bị và gateway, backend với ingest lũy đẳng, cảnh báo có trễ và leo thang, xác thực xoay vòng token, nhật ký kiểm toán chuỗi băm, kênh WebSocket, ứng dụng web và ứng dụng di động. Phần còn thiếu nằm ở hai đầu chuỗi: phần cứng và dịch vụ Pi phía thiết bị, cùng học liên kết, mTLS, thông báo đẩy và triển khai phía đám mây. Chương tiếp theo đánh giá hệ thống trên đúng phần đã hiện thực này.

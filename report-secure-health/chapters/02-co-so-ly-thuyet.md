# Cơ sở lý thuyết

Chương này trình bày các công nghệ mà hệ thống dùng. Mỗi mục kết thúc bằng một đoạn "Áp dụng trong đề tài". Những công nghệ không có trong thiết kế hiện hành, ví dụ MQTT hay Prometheus, không được trình bày (D14, D25).

## Internet of Medical Things và giám sát bệnh nhân từ xa

Internet of Medical Things (IoMT) là tập hợp các thiết bị y tế và cảm biến sức khỏe có kết nối mạng, trao đổi dữ liệu với phần mềm ứng dụng và dịch vụ đám mây [2]. Trong giám sát bệnh nhân từ xa, thiết bị đeo thu tín hiệu sinh lý, cổng truyền dữ liệu về hệ thống trung tâm, và nhân viên y tế nhận cảnh báo mà không cần gặp bệnh nhân [3].

Ba đặc điểm của IoMT: dữ liệu là dữ liệu sức khỏe nên mọi truy cập phải được kiểm soát và ghi nhận (Privacy-by-Design); độ tin cậy quan trọng hơn thông lượng nên hệ thống phải chịu được mất kết nối; thiết bị bị ràng buộc về pin và bộ nhớ.

Các phương án triển khai được so sánh bằng độ trễ đầu cuối và tích năng lượng-độ trễ (Energy-Delay Product):

$$\mathrm{EDP} = E \cdot t$$

Trong đó $E$ là năng lượng tiêu thụ cho một tác vụ (joule) và $t$ là thời gian hoàn thành (giây). EDP phạt cả phương án nhanh mà tốn năng lượng lẫn phương án tiết kiệm mà chậm.

**Áp dụng trong đề tài.** Yêu cầu `docs/specs/JD.md` đặt EDP và chi phí truyền thông làm chỉ số đánh giá chính. Kiến trúc ba tầng (IoT Node, Edge Gateway, Cloud) và việc chịu mất kết nối là hệ quả của các đặc điểm trên.

## Bluetooth Low Energy

Bluetooth Low Energy (BLE) là chế độ công suất thấp của Bluetooth, dành cho thiết bị pin nhỏ gửi ít dữ liệu [16]. Thiết bị đeo là peripheral (quảng bá, chờ kết nối), Pi hoặc điện thoại là central (quét, khởi tạo kết nối). Dữ liệu được tổ chức theo Generic Attribute Profile (GATT): server có các service, mỗi service gồm các characteristic. Với dữ liệu phát đều, server dùng notification: central đăng ký một lần, server đẩy giá trị mới. Payload bị giới hạn bởi MTU (mặc định 23 byte, còn 20 byte dữ liệu).

LE Secure Connections (LESC) dùng trao đổi khóa ECDH trên đường cong P-256 để sinh khóa mã hóa. Bonding lưu khóa ở cả hai bên để các lần sau mã hóa ngay. Thiết bị đeo không có màn hình nên chỉ dùng được ghép cặp Just Works, vốn không chống được kẻ tấn công chủ động (MITM) lúc ghép cặp. Tài liệu `docs/design/07-security-identity.md` chấp nhận rủi ro này và giảm thiểu bằng danh sách bond: thiết bị giữ tối đa hai bond (Pi và một điện thoại).

Notification của GATT không có ack ở tầng ứng dụng và liên kết có thể đứt bất kỳ lúc nào, nên hệ thống tự dựng giao hàng ít nhất một lần (at-least-once) bằng bốn phần:

1. **Số thứ tự.** Mỗi bản ghi mang `seq` tăng dần.
2. **Kiểm lỗi.** CRC-8 SMBUS, đa thức $x^8+x^2+x+1$.
3. **Vòng đệm.** Mọi mẫu được ghi vào bộ đệm vòng trước khi gửi. Khi đầy, bản ghi cũ nhất bị ghi đè và bộ đếm mất mát tăng.
4. **Ack và xóa sau xác nhận.** Gateway trả `LinkAck(seq)` chỉ sau khi đã lưu bền. Thiết bị chỉ xóa bản ghi đến `seq` đó.

Bản ghi dài 16 byte, định nghĩa trong `iot-node/firmware/crates/iomt-frames`. Do `seq` bắt đầu lại từ 1 sau mỗi lần khởi động, khóa duy nhất của bản ghi phải kèm `boot_id`. Hình 2.1 minh họa vòng truyền, ack và tải lên.

![Truyền tin cậy từ thiết bị đeo qua gateway lên cloud](../figures/lien-ket-ble-ack.png)

**Áp dụng trong đề tài.** BLE 5 GATT với LESC và bonding là liên kết số 1 (D30). Vòng đệm ngoại tuyến chứa 900 bản ghi, khoảng 15 phút (D21). Firmware chính thức viết bằng C và giữ nguyên định dạng bản ghi từng bit; thư viện Rust là bản tham chiếu (D22).

## Tín hiệu sinh lý và trích chọn đặc trưng

Photoplethysmography (PPG) đo thể tích máu thay đổi theo nhịp tim bằng ánh sáng. Nhịp tim suy ra từ khoảng cách giữa các đỉnh sóng. SpO~2~ được ước lượng từ tỷ lệ hấp thụ ánh sáng đỏ và hồng ngoại. PPG nhạy với chuyển động nên mỗi mẫu có chỉ số chất lượng `quality` từ 0 đến 100. Cảm biến quán tính MPU6050 cung cấp gia tốc để đếm bước và phân loại mức hoạt động. Ngữ cảnh hoạt động quan trọng với cảnh báo: 140 bpm là bình thường khi chạy nhưng bất thường khi nghỉ (D27).

Heart Rate Variability (HRV) đo dao động của các khoảng giữa hai nhịp. Chỉ số RMSSD [17] là:

$$\mathrm{RMSSD} = \sqrt{\frac{1}{N-1}\sum_{i=1}^{N-1}\left(RR_{i+1}-RR_i\right)^2}$$

Trong đó $RR_i$ là khoảng giữa nhịp $i$ và $i+1$ (mili giây), $N$ là số khoảng RR trong cửa sổ.

**Áp dụng trong đề tài.** Pi gom dữ liệu theo cửa sổ 30 đến 120 giây và tính nhịp tim trung bình, nhỏ nhất, lớn nhất, SpO~2~ nhỏ nhất, RMSSD, số bước và hoạt động chiếm ưu thế. Các trường này khớp thông điệp `WindowFeatures` trong `telemetry.proto` và là đầu vào của mô hình bất thường ở Pi.

## Học máy trên thiết bị và mạng nơ-ron xung

TinyML là chạy suy luận học máy trên vi điều khiển. TensorFlow Lite for Microcontrollers (TFLM) nạp mô hình dạng đồ thị tĩnh, không cấp phát động [13]. Để vừa bộ nhớ, mô hình được lượng tử hóa int8 theo phép ánh xạ affine [14]:

$$r = S\,(q - Z)$$

Trong đó $r$ là số thực, $q\in[-128,127]$ là số nguyên lượng tử hóa, $S>0$ là hệ số tỉ lệ và $Z$ là điểm không. Huấn luyện nhận biết lượng tử hóa (QAT) mô phỏng làm tròn ngay lúc huấn luyện để giảm mất chính xác.

Mạng nơ-ron xung (SNN) mã hóa thông tin bằng các xung rời rạc: nơ-ron chỉ phát xung khi điện thế màng vượt ngưỡng. Mô hình phổ biến là Leaky Integrate-and-Fire (LIF) [10]. Ở dạng rời rạc:

$$U_i[t] = \beta\,U_i[t-1] + \sum_j W_{ij}\,x_j[t] - S_i[t-1]\,\theta,\qquad S_i[t] = \mathbb{1}\left(U_i[t] > \theta\right)$$

Trong đó $U_i[t]$ là điện thế màng, $\beta\in(0,1)$ là hệ số rò, $W_{ij}$ là trọng số, $x_j[t]$ là đầu vào, $\theta$ là ngưỡng (số hạng $S_i[t-1]\theta$ là đặt lại bằng cách trừ ngưỡng), $S_i[t]\in\{0,1\}$ là xung đầu ra.

Hàm bước có đạo hàm bằng 0 hầu khắp nơi. Kỹ thuật surrogate gradient thay đạo hàm đó bằng một hàm trơn chỉ trong bước ngược, nhờ đó huấn luyện được bằng gradient descent [11]. Thư viện snnTorch triển khai LIF và surrogate gradient trên PyTorch [12]. Ưu điểm kỳ vọng của SNN là thưa thớt, nhưng trên vi điều khiển thông thường lợi ích này không tự có và phải được đo lại.

**Áp dụng trong đề tài.** Theo D23 và D27, bộ phân loại trên thiết bị đeo là SNN đa tác vụ: một lớp ẩn LIF chung khoảng 48 nơ-ron nuôi hai đầu, một đầu phân loại hoạt động (rest, walk, run, unknown), một đầu sàng lọc sức khỏe (bình thường, nhịp nhanh khi nghỉ, nhịp chậm, SpO~2~ giảm, nghi ngờ té ngã). Mạng được huấn luyện bằng snnTorch, lượng tử hóa int8 và chạy bằng TFLM, mục tiêu dưới 5 ms; phương án dự phòng là lõi LIF viết tay bằng C. Ở Pi, mô hình bất thường ONNX int8 chạy trên từng cửa sổ và trả `anomaly_score`, `anomaly_flag` (thiết kế). Mô hình Transformer cho chuỗi thời gian như PatchTST [15] là hướng dự kiến, chưa hiện thực.

## Học liên kết

Học liên kết (Federated Learning, FL) huấn luyện một mô hình chung trên nhiều máy khách mà không gom dữ liệu thô. Mỗi vòng, máy khách huấn luyện cục bộ rồi gửi cập nhật, máy chủ tổng hợp [8]. Federated Averaging (FedAvg) lấy trung bình có trọng số theo số mẫu:

$$w_{t+1} = \sum_{k=1}^{K} \frac{n_k}{n}\, w_{t+1}^{k}$$

Trong đó $K$ là số máy khách, $n_k$ là số mẫu của máy khách $k$, $n=\sum_k n_k$, và $w_{t+1}^{k}$ là trọng số máy khách $k$ sau huấn luyện cục bộ. Hạn chế là dữ liệu non-IID làm hội tụ chậm và cập nhật vẫn có thể làm lộ thông tin [7]. Flower là khung FL mã nguồn mở, giao tiếp bằng gRPC [9].

**Áp dụng trong đề tài.** Theo D2, D29, D31, `local-trainer` là Flower client chạy trong container thứ tư trên Pi 4, chỉ khi tải thấp. `cloud/fl-server` là Flower server với FedAvg và là nguồn duy nhất phát hành mô hình có chữ ký Ed25519. Nhãn lấy từ phản hồi của bệnh nhân và xác nhận của bác sĩ; dữ liệu thô và nhãn không rời khỏi nhà. Phần này mới ở mức thiết kế, chưa có mã chạy.

## gRPC và Protocol Buffers

Protocol Buffers (Protobuf) là định dạng tuần tự hóa nhị phân có lược đồ `.proto`, sinh mã cho nhiều ngôn ngữ [22]. Mỗi trường có số thứ tự cố định nên thêm trường không phá tương thích ngược. gRPC là khung gọi thủ tục từ xa trên HTTP/2 [21, 20], mô tả dịch vụ bằng Protobuf. Trong Rust, `tonic` cung cấp máy chủ và máy khách gRPC.

Gateway gửi lại mọi thứ chưa được ack nên cloud có thể nhận một bản ghi nhiều lần. Giải pháp là ghi lũy đẳng (idempotent): mỗi bản ghi mang khóa `RecordKey` gồm `device_id`, `window_start_unix_ms`, `seq`, `boot_id`, và cloud chèn bằng `INSERT ... ON CONFLICT DO NOTHING`. Chỉ các dòng thực sự được chèn mới đi vào bộ máy cảnh báo, nên lô phát lại không mở cảnh báo hai lần. Mỗi lô giới hạn 400 bản ghi và 256 KiB; bản ghi quá xa tương lai (5 phút) hoặc quá cũ (30 ngày) vào bảng cách ly (quarantine).

Để dữ liệu đo không chứa định danh, `device_id` là 16 byte đầu của HMAC-SHA-256 trên địa chỉ thiết bị bằng một khóa bí mật [29]. Người ngoài không dò ngược được vì thiếu khóa (giả danh, pseudonymisation).

**Áp dụng trong đề tài.** gRPC là liên kết Pi đến cloud trên cổng 9443 (D30), hợp đồng ở `shared/protocols/proto/iomt/telemetry/v1/telemetry.proto`. Backend và `tools/device-sim` đều đã dùng hợp đồng này.

## TLS, X.509 và xác thực hai chiều

Transport Layer Security (TLS) 1.3 bảo vệ tính bí mật, toàn vẹn và xác thực máy chủ [18]. TLS 1.3 chỉ giữ mật mã có bảo mật chuyển tiếp nhờ ECDHE và rút gọn bắt tay còn một vòng khứ hồi, phù hợp thiết bị biên yếu. Chứng chỉ X.509 gắn khóa công khai với một danh tính và được CA ký [19]; bên kiểm tra xác minh theo chuỗi từ CA gốc đến chứng chỉ lá. Trong mutual TLS (mTLS), máy khách cũng xuất trình chứng chỉ, nên máy chủ biết chính xác máy khách nào đang gọi mà không cần mật khẩu, và kết nối thiếu chứng chỉ bị từ chối ngay trong bắt tay.

**Áp dụng trong đề tài.** Theo `docs/design/07-security-identity.md`: Pi mang chứng chỉ `CN=gateway:<gateway_id>`, khóa ECDSA P-256, thời hạn tối đa 90 ngày, tự gia hạn ở ngày 60. CA riêng là `step-ca` trên VPS. Cổng 9443 chỉ nhận TLS 1.3 và bắt buộc chứng chỉ máy khách. Khóa ký JWT và mô hình (Ed25519) tách khỏi khóa chứng chỉ. Lưu ý: cổng gRPC trong mã hiện tại chưa bật mTLS (bước S4 trong `cloud/backend/README.md`); thiết kế này là đích hướng tới.

## REST, WebSocket và xác thực người dùng

REST là phong cách kiến trúc dùng URL định danh tài nguyên và các phương thức HTTP chuẩn, không giữ trạng thái phiên [23]. OpenAPI mô tả giao diện REST để sinh tài liệu và mã khách [24]. WebSocket là giao thức hai chiều trên một kết nối TCP, cho phép máy chủ đẩy sự kiện ngay khi có [25].

JSON Web Token (JWT) gồm tiêu đề, nội dung và chữ ký, mang claim về người dùng và thời hạn [26]. Chữ ký EdDSA trên Ed25519 cho khóa ngắn, ký nhanh và không có lỗi nonce của ECDSA [27]. Mật khẩu lưu băm bằng Argon2id, hàm băm chậm và tốn bộ nhớ để chống dò bằng GPU [28]. Refresh token được xoay mỗi lần dùng; token đã dùng mà bị trình lại coi như bị lộ và cả họ phiên bị thu hồi. Phân quyền theo vai trò (RBAC) có ba vai trò: bệnh nhân, bác sĩ, quản trị viên (D26); quản trị viên không đọc được số đo sức khỏe (`403`).

Nhật ký kiểm toán chỉ thêm ghi ai làm gì, lúc nào. Để phát hiện chỉnh sửa, mỗi dòng lưu băm gắn với dòng trước:

$$h_i = \mathrm{SHA\text{-}256}\left(h_{i-1} \,\Vert\, t_i \,\Vert\, a_i \,\Vert\, \mathit{act}_i \,\Vert\, \mathit{tg}_i \,\Vert\, o_i\right)$$

Trong đó $h_i$ là băm dòng $i$, $t_i$ là thời điểm, $a_i$ là tác nhân, $\mathit{act}_i$, $\mathit{tg}_i$, $o_i$ là hành động, đối tượng và kết quả. Sửa hay xóa một dòng làm sai mọi băm sau nó; trigger cơ sở dữ liệu còn từ chối `UPDATE` và `DELETE`.

**Áp dụng trong đề tài.** Backend (`cloud/backend/src/infra`) dùng JWT EdDSA sống 15 phút, refresh token 256 bit lưu dạng SHA-256 (30 ngày), mật khẩu Argon2id tối thiểu 12 ký tự. Mọi lần đọc dữ liệu sức khỏe được ghi vào nhật ký móc xích băm. WebSocket ở `/api/v1/live`. Ứng dụng web và di động sinh kiểu TypeScript từ `shared/protocols/openapi/cloud-api.openapi.yaml`.

## Cơ sở dữ liệu chuỗi thời gian

Dữ liệu đo là bản ghi chỉ thêm, gắn nhãn thời gian, truy vấn theo khoảng thời gian và theo thiết bị. TimescaleDB là phần mở rộng của PostgreSQL cho chuỗi thời gian, giữ nguyên SQL đầy đủ [30]. Hypertable tự chia bảng thành các khối (chunk) theo thời gian nên chỉ mục nhỏ. Khối cũ được nén theo cột, khối quá hạn bị xóa nguyên khối (retention), và `time_bucket` gom dữ liệu theo khoảng cố định.

**Áp dụng trong đề tài.** `cloud/backend/migrations/0001_init.sql` tạo hai hypertable `vitals` (khối theo ngày) và `windows` (khối 7 ngày), nén sau 7 ngày, lưu giữ 180 ngày. Chỉ mục `(device_id, ts DESC)` phục vụ truy vấn mới nhất. Continuous aggregate chưa dựng; tổng hợp dùng `time_bucket` trực tiếp.

## Luật cảnh báo có độ trễ ngưỡng

Một ngưỡng đơn sẽ bật tắt liên tục khi giá trị dao động quanh ngưỡng. Hysteresis dùng hai ngưỡng khác nhau cho mở và đóng cảnh báo, cộng điều kiện thời gian: mở khi vượt ngưỡng mở liên tục trong $t_{on}$, đóng khi qua ngưỡng đóng liên tục trong $t_{off}$.

**Áp dụng trong đề tài.** `cloud/backend/src/alerts/rules.rs` hiện thực luật như hàm thuần: `hr_high` mở khi trên 140 bpm trong 10 giây, đóng khi dưới 130 bpm trong 30 giây; `spo2_low` mở dưới 90% và đóng trên 92%. Mẫu có `quality` dưới 50 bị bỏ qua và mỗi thiết bị chỉ có một cảnh báo chưa xử lý cho mỗi loại. Các giá trị là tạm thời, cần bác sĩ xác nhận.

## Nền tảng phần mềm

Rust bảo đảm an toàn bộ nhớ lúc biên dịch bằng sở hữu và mượn, không cần bộ gom rác [31], phù hợp dịch vụ chạy lâu trên Pi. Backend dùng `tokio`, `axum`, `tonic`, `sqlx`; workspace cấm `unsafe`. Firmware chính thức dùng C trên ESP-IDF với FreeRTOS và NimBLE vì TFLM không có C API (D22).

Ứng dụng web dùng React 18, TypeScript, Vite và TanStack Query. Ứng dụng di động dùng React Native trên Expo, lưu token bằng `expo-secure-store`, chỉ nhắm đến Android (D34). Thông báo đẩy qua Firebase Cloud Messaging chỉ mang mã cảnh báo và mức độ, không mang dữ liệu sức khỏe (D30); phần này mới ở mức thiết kế.

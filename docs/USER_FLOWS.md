# User flows theo role

> Đây là **đầu vào cho bước thiết kế giao diện**. Mỗi flow ghi rõ: màn hình, thao tác, dữ liệu hiển thị, trạng thái lỗi/rỗng và API (✅ thật / 🟡 mock / ⚪ chưa có).
> Mã màn hình (`A-01`, `M-10`, `C-20`...) dùng để tham chiếu khi vẽ wireframe và khi đặt tên file.

## 0. Bản đồ tổng thể

```mermaid
flowchart TD
    Open([Mở app]) --> Splash["A-01 Splash<br/>đọc token đã lưu"]
    Splash -->|token còn hạn| Role{Role?}
    Splash -->|không có / hết hạn| Welcome["A-00 Giới thiệu"]
    Welcome -->|Đăng nhập| Login["A-02 Đăng nhập chung"]
    Welcome -->|Đăng ký khách hàng| Register["A-05 Đăng ký khách"]
    Welcome -->|Dùng thử miễn phí| Web["Web smartomni.ap.vn/auth/register<br/>(trình duyệt ngoài)"]
    Login -->|đúng| Role
    Login -->|Quên mật khẩu| Forgot["A-03 Quên mật khẩu"]
    Role -->|CUSTOMER| CHome["Khu Customer<br/>tab: Sản phẩm · Điểm & hạng · Claim đơn · Tài khoản"]
    Welcome -->|Được mời làm Quản lý? Tạo tài khoản| WebMgr["Web smartomni.ap.vn/auth/register/manager<br/>(trình duyệt ngoài)"]
    Role -->|MANAGER chưa có cửa hàng| Invites["A-06 Lời mời của bạn"]
    Invites -->|Chấp nhận| MHome
    Role -->|MANAGER| MHome["Khu Merchant<br/>tab: Tổng quan · Đơn hàng · Sản phẩm · Tồn kho · Thêm"]
    Role -->|ADMIN = Tenant Admin| MHome
    Role -->|SUPER_ADMIN| Deny["Báo lỗi: dùng Super Admin Console trên web"]
    Deny --> Login
    MHome -->|chỉ Tenant Admin| Admin["Mục quản trị: Kết nối sàn, Nhân viên, Mốc hạng theo sàn, Gói SaaS"]
```

### Danh sách màn hình

| Mã | Màn hình | Role | Trạng thái code |
|---|---|---|---|
| A-00 | Giới thiệu (màn đầu khi chưa đăng nhập, theo trang chủ web) | Chưa đăng nhập | ✅ |
| A-01 | Splash | Tất cả | ✅ |
| A-02 | Đăng nhập chung | Tất cả | ✅ |
| A-03 | Quên mật khẩu (gửi email) | Tất cả | ✅ |
| A-04 | Đặt lại mật khẩu (mã + mật khẩu mới) | Tất cả | ✅ |
| A-05 | Đăng ký tài khoản khách (+ OTP email) | Customer | ✅ (mock) |
| A-06 | Lời mời của bạn: Manager chưa thuộc cửa hàng chấp nhận / từ chối lời mời; kéo để tải lại; "Tôi đã nhận lời mời trên web" | Staff (chưa có cửa hàng) | ✅ |
| A-40 | Hồ sơ cá nhân (họ tên, SĐT, link ảnh đại diện, đổi mật khẩu) | Tất cả | ✅ |
| C-00 | Chọn cửa hàng / thêm cửa hàng (1 khách nhiều cửa hàng) | Customer | ✅ (mock) |
| C-10 | Storefront - danh sách sản phẩm | Customer | ✅ |
| C-11 | Chi tiết sản phẩm + nút mua trên sàn | Customer | ✅ |
| C-12 | Chatbot tư vấn (Gemini, theo cửa hàng; hỏi về sản phẩm từ C-11) | Customer | ✅ |
| C-20 | Điểm & hạng: mốc theo sàn, nhận voucher, lịch sử | Customer | ✅ |
| C-30 | Claim đơn | Customer | ✅ |
| C-40 | Tài khoản | Customer | ✅ (khung) |
| M-10 | Tổng quan ưu tiên việc cần làm (PR 9): chào + cửa hàng, Cần xử lý ngay, Sắp tới, Doanh thu (Admin) / Bán chạy theo số lượng (Manager), Sức khỏe gian hàng | Staff, Admin | ✅ |
| M-20 | Đơn hàng (Trung tâm đơn hàng như web): segmented Đơn hàng / Trả hàng & hoàn tiền, đơn Shopee + TikTok Shop đọc thẳng từ sàn | Staff, Admin | ✅ |
| M-21 | Chi tiết đơn sàn: Chuẩn bị hàng, Bàn giao, In vận đơn, xử lý yêu cầu hủy, Hủy đơn, Tiền về (Shopee); chỉ xem + Đồng bộ (TikTok). Mở từ M-20, M-10 (qua M-20 đã lọc) và thẻ đơn ở Hộp thư. Bản cũ (đơn hợp nhất `/api/v1/orders`) đã bỏ ở PR 9 | Staff, Admin | ✅ |
| M-23 | Chi tiết yêu cầu trả hàng / hoàn tiền Shopee: chấp nhận, đề xuất hoàn một phần, khiếu nại kèm ảnh, kiểm hàng tại kho | Staff, Admin | ✅ |
| M-22 | In vận đơn: PDF thật của Shopee (`shipping-document`); đơn hợp nhất cũ vẫn tem mẫu | Staff, Admin | ✅ (Shopee) / 🟡 (đơn cũ) |
| M-30 | Danh sách sản phẩm (catalog hợp nhất, như web) + sheet Đồng bộ từ sàn | Staff, Admin | ✅ |
| M-31 | Chi tiết sản phẩm + SKU (liên kết sàn, giá vốn) | Staff, Admin | ✅ |
| ~~M-32~~ | ~~Tạo sản phẩm tay~~: bỏ 12/2026, sản phẩm vào từ sàn qua "Đồng bộ từ sàn" (như web) | | ⛔ |
| M-40 | Tồn kho + đặt lại số lượng | Staff, Admin | ✅ (mock list) |
| M-50 | Thêm (menu chia nhóm như web portal) | Staff, Admin | ✅ |
| M-51 | AI: thẻ "Chất lượng mô hình dự báo" (Huấn luyện lại), chọn SKU → dự báo nhu cầu, nguồn dự báo | Staff, Admin | ✅ |
| M-60 | Hộp thư CSKH | Staff, Admin | ✅ (mock) |
| M-70 | Sức khỏe gian hàng: điểm Sao Quả Tạ, LSR, NFR (Shopee), LDR, SFCR, trễ mốc nhận hàng (TikTok, ước tính), đơn sắp hạn | Staff, Admin | ✅ |
| M-71 | Lịch bán hàng & sự kiện: lưới tháng, mốc sàn (Tham gia / Không tham gia), sự kiện shop (thêm / sửa / xóa), dự báo, hiệu quả thực tế | Staff, Admin | ✅ |
| M-80 | Voucher sàn: Shopee (danh sách, tạo, kết thúc) và TikTok Shop (danh sách, đồng bộ) | Staff, Admin | ✅ |
| M-81 | Yêu cầu voucher: khách đã nhận voucher theo mốc hạng | Staff, Admin | ✅ |
| M-82 | Khách hàng: 3 chỉ số (Thành viên, Đã tích điểm, Đồng ý chia sẻ), tìm theo tên / mã thành viên / email / SĐT, cuộn vô hạn | Staff, Admin | ✅ |
| M-83 | Chi tiết khách: hồ sơ (Email đã xác minh, Đồng ý chia sẻ), chi tiêu theo sàn, đơn đã tích điểm, voucher | Staff, Admin | ✅ |
| M-61 | Chi tiết hội thoại | Staff, Admin | ✅ (mock) |
| T-10 | Kết nối sàn | Admin | ✅ |
| T-20 | Quản lý nhân viên: Nhân viên (khóa / mở khóa) và Lời mời (gửi, trạng thái, thu hồi) | Admin | ✅ |
| T-70 | Đối soát TikTok Shop: khoảng ngày, ước tính từ đơn, phân trang, đồng bộ, doanh thu đối soát của đơn | Admin | ✅ |
| T-30 | Mốc hạng theo sàn | Admin | ✅ |
| T-40 | Gói dịch vụ SaaS | Admin | ✅ (hạn mức mock) |
| T-50 | Yêu cầu hỗ trợ (danh sách, lọc, chi tiết, tạo) | Admin, Staff | ✅ |
| T-60 | Hồ sơ cửa hàng (gói, mã cửa hàng, link gian hàng, sửa gian hàng) | Admin | ✅ |

---

## 1. Flow chung (mọi role)

### F-A1. Mở app và khôi phục phiên
1. **A-01 Splash** hiển thị logo + vòng tải.
2. App đọc JWT trong bộ nhớ an toàn.
3. Token còn hạn và role hợp lệ → vào trang chủ của role (bỏ qua đăng nhập).
4. Không có token / hết hạn / role không hỗ trợ → xóa token → **A-00**.

### F-A0. Giới thiệu (A-00)
Màn đầu tiên khi **chưa đăng nhập** (`/welcome`), nội dung theo trang chủ web https://smartomni.ap.vn. Đã đăng nhập thì không bao giờ thấy màn này. `/login`, `/register`, `/forgot-password`, `/reset-password` vẫn vào thẳng được khi chưa đăng nhập. Ngoại lệ: bị đăng xuất giữa chừng **có lý do** (phiên hết hạn, bị thu hồi, vừa đổi mật khẩu) thì về thẳng A-02 để thấy lý do; tự bấm Đăng xuất thì về A-00.

Nội dung (cuộn dọc, nền ambient, thẻ trắng):
1. Header: logo + nút **Đăng nhập** → A-02.
2. Hero: nhãn nhỏ, tiêu đề, mô tả, dòng "Dành cho nhà bán hàng trên [Shopee] và [TikTok Shop]" (logo sàn bo góc); nút **Đăng nhập** (chính) và **Dùng thử miễn phí** (viền) → mở `https://smartomni.ap.vn/auth/register` bằng trình duyệt ngoài.
3. "Bạn muốn mua sắm?" + nút **Đăng ký khách hàng** → A-05.
4. Tính năng cốt lõi: 4 thẻ (Danh mục & SKU, Đơn hàng, Tồn kho, Quản lý & Phân quyền).
5. Cách hoạt động: 5 bước đánh số.
6. Cuối trang: nút **Đăng nhập** lớn, link nhỏ "Bạn được mời làm Quản lý? **Tạo tài khoản**" (mở `https://smartomni.ap.vn/auth/register/manager` bằng trình duyệt ngoài, xem F-T3b), nút đổi ngôn ngữ VI/EN.

Không gọi API.

### F-A2. Đăng nhập
| Bước | Người dùng | Hệ thống |
|---|---|---|
| 1 | Nhập email, mật khẩu, bấm **Đăng nhập** | Validate: email đúng định dạng, mật khẩu không trống |
| 2 | | `POST /api/auth/login` ✅ - nút chuyển trạng thái loading, khóa bấm lặp |
| 3a | | Thành công → lưu token → điều hướng theo role |
| 3b | | Sai → hiện lỗi dưới form: "Email hoặc mật khẩu không đúng" |
| 3c | | Sai 5 lần → BE khóa 15 phút: "Tài khoản tạm khóa…" |
| 3d | | Tài khoản bị vô hiệu / tenant bị khóa → thông báo tương ứng |
| 3e | | Super Admin → "Tài khoản này không dùng được trên app mobile…" |

| 3f | | Manager chưa thuộc cửa hàng (`tenant_id` null) → vào A-06 "Lời mời của bạn" (F-T3b), không vào khu Merchant |

Cần thiết kế: logo, ô nhập có icon hiện/ẩn mật khẩu, link "Quên mật khẩu?", vùng thông báo lỗi, link "Đăng ký tài khoản khách", link nhỏ "Bạn được mời làm Quản lý? **Tạo tài khoản**" (như A-00).

**Nút Google** (bản 3, giống web): dưới nút Đăng nhập là đường chia có chữ "hoặc tiếp tục với", rồi nút viền **Tiếp tục với Google** (logo Google 4 màu). BE chưa có đăng nhập Google ⚪: bấm nút **không gọi API**, chỉ hiện thông báo "Đăng nhập bằng Google chưa được kết nối. Bạn chưa được đăng nhập."

### F-A3. Quên / đặt lại mật khẩu
1. **A-03**: nhập email → `POST /api/auth/forgot-password` ✅ → luôn báo "Nếu email tồn tại, hướng dẫn đã được gửi" (không tiết lộ email có tồn tại).
2. **A-04**: nhập **mã xác nhận** (token trong email) + mật khẩu mới 6–100 ký tự + nhập lại → `POST /api/v1/auth/reset-password` ✅.
3. Thành công → về A-02 với thông báo "Đã đặt lại mật khẩu".
4. Lỗi: mã sai / đã dùng / hết hạn (30 phút).

> Gợi ý thiết kế sau: nhận link trong email mở thẳng app (deep link) thay vì gõ mã.

### F-A4. Phiên hết hạn / đăng xuất
- Bất kỳ API nào trả **401** → app xóa token → về A-02 kèm dòng "Phiên đăng nhập đã hết hạn".
- Đăng xuất: tab Tài khoản / Thêm → **Đăng xuất** → hộp thoại xác nhận → `POST /api/auth/logout` → A-02.

---

## 2. Customer

```mermaid
flowchart LR
    Shop["C-10 Sản phẩm"] --> Detail["C-11 Chi tiết"]
    Detail -->|Mua trên Shopee/TikTok| Ext(["Mở app/web sàn"])
    Shop -.-> Chat["C-12 Chatbot"]
    Ext -. "đơn hoàn tất + 15 ngày" .-> Claim["C-30 Claim đơn"]
    Claim -->|thành công| Points["C-20 Điểm & hạng"]
    Points -->|đạt mốc của sàn| Voucher["Bấm Nhận voucher → mã dùng trên sàn"]
```

### F-C1. Khám phá sản phẩm và mua trên sàn
| Bước | Màn hình | Nội dung / thao tác | API |
|---|---|---|---|
| 1 | C-10 | Lưới sản phẩm: ảnh, tên, giá "Từ …₫", "Hết hàng", sàn đang bán; "Xem thêm" khi còn trang. Kéo để làm mới. (Sau: tìm kiếm) | ✅ `GET /api/v1/products/public/by-subdomain/{subdomain}` |
| 2 | C-11 | Ảnh lớn, tên, giá, mô tả, chọn biến thể; giá và còn / hết hàng của từng sàn | ✅ `…/{subdomain}/{productId}` |
| 3 | C-11 | Nút **Mua trên Shopee** / **Mua trên TikTok Shop** của biến thể đang chọn, mở app / trang sàn (`offer.url`); tắt khi hết hàng hoặc không có link | - |
| 4 | | Mở app sàn (nếu cài) hoặc trình duyệt. **Không có giỏ hàng/thanh toán trong SmartOmni** | - |

Trạng thái: đang tải (skeleton), rỗng ("Cửa hàng chưa có sản phẩm"), lỗi + thử lại, sản phẩm chưa mở bán trên sàn nào.

### F-C2. Hỏi chatbot
Nút "Hỏi AI" trên thanh của C-10 → **C-12** khung chat với trợ lý AI của cửa hàng (chỉ trả lời về cửa hàng, không đặt hàng). Nút "Hỏi AI về sản phẩm" ở C-11 → C-12 hỏi về sản phẩm và phân loại đang chọn; câu trả lời có thẻ sản phẩm → C-11. Câu ngoài phạm vi: vẫn hiện câu trả lời kèm chú thích. Hỏi quá nhanh (429) hoặc mất mạng: tin lỗi trong khung chat + Thử lại. Lịch sử chỉ giữ trong màn.

### F-C3. Claim đơn tích điểm
| Bước | Người dùng | Hệ thống |
|---|---|---|
| 1 | Mở tab **Claim đơn** (C-30) | Hiển thị điều kiện: đơn hoàn tất ≥ 15 ngày, mỗi đơn 1 lần |
| 2 | Chọn sàn (Shopee / TikTok Shop), nhập **mã đơn** | Validate không trống |
| 3 | Bấm **Claim điểm** | ✅ `POST /api/v1/loyalty/claims` `{ platformOrderId, platform }` - khóa nút khi đang gửi |
| 4a | | Thành công: "+**520** điểm", điểm cũ → mới (+ hạng mới nếu lên hạng); C-20 tải lại |
| 4b | | Không tìm thấy đơn trong shop đã chọn (`ORDER_NOT_FOUND`) |
| 4c | | Đơn chưa được sàn xác nhận hoàn tất (`ORDER_NOT_COMPLETED`) |
| 4d | | Chưa đủ 15 ngày, hiện ngày được claim nếu BE báo (`ORDER_NOT_ELIGIBLE_YET`) |
| 4e | | Đơn đã được claim (`ORDER_ALREADY_CLAIMED`) |
| 4g | | Mã đơn có ở nhiều sàn → yêu cầu chọn đúng sàn (`PLATFORM_REQUIRED`) |
| 4h | | Đơn đang được lấy từ sàn → thử lại sau ít phút (`ORDER_SYNCING`) |
| 4f | | Thử sai quá nhiều lần → tạm khóa (`TOO_MANY_CLAIM_ATTEMPTS`; BE: 10 mã không tồn tại / giờ) |

Quy tắc hiển thị: điểm = `floor(tiền hàng thực trả / 1.000₫)`, không tính ship/thuế.

> Gợi ý thiết kế: thêm hướng dẫn "Tìm mã đơn ở đâu trên Shopee/TikTok" (ảnh minh họa), nút dán (paste) mã.

### F-C4. Xem điểm, mốc hạng, nhận voucher
**C-20** (BE `ae83b09`, `GET /api/v1/loyalty/me` có `platforms[]`). Đã chốt: **một ví điểm chung** cho mọi sàn; **mốc và % voucher riêng theo từng sàn** do shop đặt ở T-30; khách đạt mốc thì bấm nhận, **mỗi mốc một lần, không trừ điểm**.
1. Thẻ hạng: tổng điểm, nhãn hạng, chọn sàn (Shopee / TikTok Shop).
2. Thanh tiến độ ngang từ 0 tới mốc cao nhất của sàn đang chọn, có vạch từng mốc và nhãn (tên · điểm · % giảm); "Còn X điểm để lên Y ở <sàn>". Sàn chưa đặt mốc: "Cửa hàng chưa đặt mốc cho sàn này".
3. Danh sách mốc của sàn:
   - chưa đủ điểm: "Còn N điểm";
   - đủ điểm, còn voucher: **Nhận voucher** → `POST /api/v1/loyalty/me/reward-requests { campaignId, idempotencyKey }` → "Đang tạo mã" (BE phát bất đồng bộ, app đọc lại `/me` tối đa 10 lần) → **mã + Sao chép**; khách dùng mã trên app sàn. Đọc đủ 10 lần mà vẫn đang tạo: dừng, ghi "Đang tạo mã, vui lòng quay lại sau ít phút" + nút **Tải lại** (không báo lỗi);
   - tạo mã lỗi (`reward.status = failed`): lý do + **Thử lại**;
   - hết voucher (`availableQuantity = 0`): "Đã hết voucher".
4. **Voucher đã nhận** (`GET /api/v1/loyalty/me/vouchers`, dưới phần mốc): mỗi dòng mã (mono, Sao chép), tên mốc / chiến dịch, % giảm, trạng thái. Giữ cả mã của mốc shop đã đóng. Hơn 3 mã thì mặc định thu gọn ("Xem tất cả (N)"); chưa có mã nào thì ẩn cả nhóm.
5. Quy tắc tích điểm (ngắn gọn).
6. **Lịch sử tích điểm**: mã đơn, sàn, ngày claim, +điểm.

### F-C5. Tài khoản
C-40: thẻ hồ sơ (ảnh đại diện, họ tên, email), cửa hàng đã tham gia, đổi mật khẩu ✅, **Sửa thông tin cá nhân** → A-40 ✅ (chạm thẻ hồ sơ cũng mở A-40), ngôn ngữ, đăng xuất ✅.

### F-A5. Hồ sơ cá nhân (A-40, mọi role)
Mở từ C-40 (khách) hoặc chạm thẻ hồ sơ đầu M-50 (Manager, Tenant Admin).
1. Email (chỉ đọc), họ tên (≤ 100 ký tự), SĐT (≤ 50), link ảnh đại diện (http/https, ≤ 500). BE không có API tải ảnh lên nên ảnh là link; ô xem trước đổi theo link đang gõ, link sai / ảnh lỗi thì hiện chữ cái đầu.
2. **Lưu** → `PUT /api/v1/users/me` → báo "Đã lưu hồ sơ", thẻ hồ sơ M-50 / C-40 cập nhật tên, ảnh. Ô để trống gửi chuỗi rỗng (xóa giá trị cũ).
3. Mục **Bảo mật → Đổi mật khẩu**: dùng sheet có sẵn (đổi xong đăng xuất, đăng nhập lại).

### F-C6. Đăng ký tài khoản khách ⚪
A-02 → "Chưa có tài khoản? Đăng ký" → A-05: họ tên, email, SĐT, mật khẩu, mã cửa hàng (nhập hoặc quét QR; **đã chốt: 1 khách dùng nhiều cửa hàng**, thêm cửa hàng khác sau ở C-00) → xác minh OTP qua email (6 số, gửi lại sau 45 giây) → vào C-10 của cửa hàng vừa tham gia.

---

## 3. Staff

Thanh điều hướng dưới: **Tổng quan · Đơn hàng · Sản phẩm · Tồn kho · Thêm**.

### F-S1. Bắt đầu ngày làm việc (M-10 Tổng quan, ưu tiên việc cần làm - PR 9)
Cùng bố cục cho Manager (Staff) và Tenant Admin, từ trên xuống. Mỗi khối dùng lại provider của màn gốc (PR 4–8, mở màn đó không gọi lại API), tải và báo lỗi **riêng** (lỗi khối nào chỉ khối đó báo lỗi + Thử lại); **kéo để tải lại** mọi khối.

| # | Khối | Nội dung | Nguồn |
|---|---|---|---|
| 1 | Lời chào | "Chào buổi sáng/trưa/chiều/tối, <tên>" + tên cửa hàng, logo storefront nếu có | `GET /tenants/me`, `GET /users/me` |
| 2 | **Cần xử lý ngay** | 4 ô: **Đơn chờ chuẩn bị (Shopee)**, **Yêu cầu hủy của người mua**, **Trả hàng chờ phản hồi**, **SKU sắp hết**. Chạm ô → mở đúng màn đã lọc sẵn: M-20 Shopee · Chờ chuẩn bị / Yêu cầu hủy; tab "Trả hàng & hoàn tiền" · Cần xử lý; Tồn kho · Cần chú ý. Cả 4 bằng 0 → một dòng "Mọi thứ đã xong". Ô lỗi ghi "Không tải được · chạm để thử lại", chạm thì tải lại (không mở màn) | Danh sách đơn Shopee của M-20 (`statusCounts`), danh sách trả hàng (trang đầu; còn trang sau thì "N+"), tồn kho |
| 3 | **Sắp tới** | Sự kiện gần nhất chưa kết thúc từ Lịch bán hàng (tháng này, không có thì tháng sau; bỏ sự kiện đã qua và mốc sàn đã chọn "Không tham gia"): tên, ngày, "Còn N ngày" / "Bắt đầu hôm nay" / "Đang diễn ra" → mở chi tiết sự kiện; "Xem lịch" → M-71 | `GET /ai/calendar?year&month` |
| 4 | Admin: **Doanh thu** | Hôm nay + kỳ 7 / 30 / 90 ngày (doanh thu, số đơn), biểu đồ 2 sàn, top 5 bán chạy (gộp 2 sàn, theo doanh thu) | `GET /ai/insights/sales` |
| 4 | Manager: **Bán chạy theo số lượng** | Top 5 theo số lượng (gộp 2 sàn), chọn 7 / 30 / 90 ngày. **Không có số tiền**, không gọi doanh thu hôm nay | `GET /ai/insights/sales?periodDays=` (BE cho MANAGER, chỉ dùng `units`) |
| 5 | **Sức khỏe gian hàng** | "N chỉ số cần chú ý" + tối đa 3 chỉ số nặng nhất (logic M-70; web không có điểm tổng) → M-70 | `GET /ai/insights/health` |

Đã bỏ ở PR 9: ô "Đơn hôm nay / Chờ xử lý / Chờ giao" và danh sách "Đơn cần xử lý" đếm từ `/api/v1/orders` (mở M-21 cũ), nhóm "Cảnh báo AI" (BE chưa có API), thẻ theo sàn, Giá trị TB đơn, Hoàn tiền (gọn lại).

### F-S2. Xử lý đơn hàng (Trung tâm đơn hàng, như web `OrderHubDemo`)

Tab Đơn hàng đọc đơn **thẳng từ sàn** (integration-service), mỗi lúc một sàn (Shopee / TikTok Shop). Web không còn dùng `GET /api/v1/orders` cho danh sách nên màn danh sách cũ đã bỏ.

```mermaid
stateDiagram-v2
    [*] --> UNPAID: Shopee
    UNPAID --> READY_TO_SHIP: người mua trả tiền
    READY_TO_SHIP --> PROCESSED: "Chuẩn bị hàng" (ship)
    PROCESSED --> PROCESSED: "Bàn giao" (handover, logisticsStatus = LOGISTICS_HANDED_OVER)
    PROCESSED --> SHIPPED: shipper lấy hàng (từ sàn)
    SHIPPED --> TO_CONFIRM_RECEIVE: từ sàn
    TO_CONFIRM_RECEIVE --> COMPLETED: từ sàn
    READY_TO_SHIP --> IN_CANCEL: người mua yêu cầu hủy
    IN_CANCEL --> CANCELLED: "Chấp nhận hủy"
    IN_CANCEL --> READY_TO_SHIP: "Từ chối"
    UNPAID --> CANCELLED: "Hủy đơn" (shop)
    READY_TO_SHIP --> CANCELLED: "Hủy đơn" (shop)
    PROCESSED --> CANCELLED: "Hủy đơn" (chưa bàn giao)
    COMPLETED --> TO_RETURN: từ sàn
```

| Bước | Màn hình | Nội dung / thao tác | API |
|---|---|---|---|
| 1 | M-20 | Segmented **Đơn hàng** \| **Trả hàng & hoàn tiền** (phần 2: xem mục "Trả hàng & hoàn tiền" bên dưới). Chọn sàn (Shopee / TikTok Shop). Chip nhóm như web: Tất cả, Chờ chuẩn bị, Chờ lấy hàng, Tồn đọng / Nghi thất lạc, Yêu cầu hủy, Đang giao, Hoàn thành, Đã hủy, Trả hàng / Hoàn tiền; số đếm lấy `statusCounts` của Shopee (cả cửa hàng), TikTok đếm trên đơn đã tải. Tìm theo mã đơn, người mua, mã vận đơn, SKU, tên sản phẩm (trên đơn đã tải). Sắp hạn giao gần nhất trước. Kéo làm mới, cuộn / "Tải thêm" theo cursor | ✅ `GET …/shopee/orders/page`, `GET /tiktok/orders` |
| 2 | M-20 | **Đồng bộ đơn** của sàn đang xem: Shopee "Đã gửi yêu cầu đồng bộ N đơn Shopee.", TikTok "Đã đưa X/Y đơn TikTok vào hàng đợi đồng bộ. Lỗi: n đơn". 502/504/hết giờ chờ (Nginx cắt 60s): "Máy chủ vẫn đang đồng bộ", tự tải lại sau 10s, khóa nút 2 phút | ✅ `POST …/shopee/orders/batch-sync`, `POST /tiktok/orders/sync` |
| 3 | M-21 | Chi tiết: sàn, mã đơn, trạng thái, hạn giao / hạn trả lời hủy (Quá hạn / Còn …), tổng tiền, sản phẩm (TikTok gộp dòng cùng SKU + giá), người nhận (SĐT và địa chỉ che như web), vận chuyển, mã vận đơn, thanh toán. Banner yêu cầu hủy (kèm lý do), banner tồn đọng | ✅ (TikTok đọc lại `GET /tiktok/orders/{id}`) |
| 4 | M-21 | **Chuẩn bị hàng** (READY_TO_SHIP): sheet tải `shipping-parameter`, chọn **Gửi tại bưu cục** (mặc định; chọn bưu cục nếu Shopee có danh sách) hoặc **Đến lấy hàng** (địa chỉ + khung giờ) → "Xác nhận giao hàng" → báo mã vận đơn | ✅ `GET …/shipping-parameter`, `POST …/ship` |
| 5 | M-21 | **Bàn giao** (PROCESSED chưa bàn giao): hỏi lại → báo "Đơn … đã được bàn giao…". App nhớ đơn đã bàn giao trong phiên (web lưu localStorage) | ✅ `POST …/handover` |
| 6 | M-22 | **In vận đơn** (khi sàn đã có tem hoặc có mã vận đơn): tải PDF, xem trước, Chia sẻ PDF (lưu tạm rồi mở bảng chia sẻ / trình xem PDF của máy), In | ✅ `GET …/shipping-document` |
| 7 | M-21 | Yêu cầu hủy của người mua: **Chấp nhận hủy** / **Từ chối** (hỏi lại) | ✅ `POST …/handle-cancellation` |
| 8 | M-21 | **Hủy đơn** (UNPAID, READY_TO_SHIP, PROCESSED chưa bàn giao): chọn lý do Hết hàng / Khu vực không giao được / Người mua yêu cầu | ✅ `POST …/cancel` |
| 9 | M-21 | **Tiền về**: bảng tổng tiền hàng gốc, người mua thanh toán, trợ giá vận chuyển, phí hoa hồng / giao dịch / dịch vụ, phí vận chuyển trả hàng, hoàn tiền trả hàng, doanh thu dự kiến | ✅ `GET …/escrow` |
| 10 | M-21 | Đơn TikTok: chỉ xem + **Đồng bộ đơn** (như web, chưa có thao tác giao hàng / hủy / tiền về TikTok trên app) | ✅ |

Quy tắc:
- Mỗi lúc một thao tác: nút khóa khi sheet đang mở hoặc đang gọi sàn; xong thì báo kết quả và tải lại danh sách.
- Sàn trả "không thành công" trong body (`handedOver`, `canceled`, `success` = `false`) → báo lỗi, đơn giữ nguyên.
- Trạng thái chỉ đổi qua thao tác của sàn ở trên; Hoàn tất / Trả hàng do sàn cập nhật.
- Tồn đọng: chờ lấy hàng ≥ 24 giờ sau bàn giao, hoặc đang giao không cập nhật ≥ 72 giờ.

**Đã bỏ (PR 9): M-21 cũ (đơn hợp nhất `/api/v1/orders`)**. Hai nơi còn mở nó đã chuyển sang chi tiết đơn sàn của M-20: M-10 (ô Cần xử lý mở M-20 đã lọc) và thẻ đơn ở Hộp thư. Không còn ai dùng nên đã xóa route `/m/order-detail` (+ `/label`), màn, model / quy tắc / repository đơn cũ (gồm quy tắc PENDING → TO_SHIP, `PATCH /api/v1/orders/{id}/status`), đơn mẫu, tem mẫu và chuỗi thừa. M-22 In vận đơn vẫn giữ, chỉ mở từ đơn Shopee của M-20 (PDF thật `shipping-document`). Web cũng chỉ còn gọi `PATCH …/status` trong `InternalOrderActions` của `ShopeeOrders.jsx`, file không gắn route nào.

**Đã bỏ (PR 6): nút "Hoàn/trả" + sheet "Ghi nhận hoàn/trả" ở M-21 cũ** (`POST /api/v1/returns { orderId, reason }`). Lý do: trùng mục đích với tab Trả hàng & hoàn tiền mới (yêu cầu trả hàng đến từ sàn, kho kiểm và nhập lại tồn từ bản ghi sàn tạo ra); ghi tay một bản `REQUESTED` không gắn yêu cầu sàn nào và không kiểm được ở tab mới; web không còn màn nào gọi `returnsApi.create` (chỉ khai báo trong `operations.js`). M-22 **không** bỏ: in vận đơn không trùng tính năng trả hàng.

### Trả hàng & hoàn tiền (M-20 phần 2, M-23) — PR 6

Như web `ReturnHubDemo` (phần Shopee) + `ShopeeWarehouseReturns`. TikTok Shop: chỉ ghi chú "xem trên web".

| # | Màn | Bước | API |
|---|---|---|---|
| 1 | M-20 | Segmented **Trả hàng & hoàn tiền**: chip giai đoạn Cần xử lý / Đang hoàn về / Tranh chấp / Hoàn tất / Tất cả (đếm trên yêu cầu đã tải); nút **Trạng thái** lọc ở máy chủ (REQUESTED, JUDGING, PROCESSING, ACCEPTED, SELLER_DISPUTE, CLOSED, CANCELLED). Thẻ: mã hoàn, sản phẩm, số tiền hoàn, lý do, hạn phản hồi / khiếu nại (đỏ khi quá hạn hoặc còn ≤ 48 giờ), nhãn kiểm hàng kho nếu có. Hạn gần nhất trước. Tìm theo mã hoàn, mã đơn, người mua, SKU, tên sản phẩm. 20 yêu cầu / trang, "Tải thêm" | ✅ `GET …/shopee/returns/enriched?pageNo&pageSize=20&status=` |
| 2 | M-23 | Chi tiết: trạng thái, hạn, số tiền hoàn, đề xuất đang chờ người mua, lý do, sản phẩm, ảnh người mua / người bán, mốc thời gian. Mở ra thì đọc lại bản mới nhất | ✅ `GET …/returns/{returnSn}` |
| 3 | M-23 | **Chấp nhận hoàn tiền** (hỏi lại). Sàn trả `confirmed = false` → "Shopee không chấp nhận…" | ✅ `POST …/confirm` |
| 4 | M-23 | **Đề xuất hoàn một phần** (yêu cầu chỉ hoàn tiền / đổi ý): số tiền > 0 và ≤ số tiền hoàn, gợi ý sẵn một nửa, kèm lý do | ✅ `POST …/offer` `{ offerAmount, offerReason }` |
| 5 | M-23 | **Khiếu nại**: lý do từ sàn (lỗi thì dùng danh sách mặc định của web), mô tả, email, 1–5 ảnh bằng chứng chụp bằng camera hoặc chọn từ thư viện. Ảnh nén khi chọn (cạnh dài ≤ 1600px, JPEG 80%, ≤ 5 MB), tải lên ngay → URL; gửi khiếu nại kèm URL (như web), rồi lưu bằng chứng (`upload-proof`, web không gọi; lỗi bước này chỉ báo, không hủy khiếu nại) | ✅ `GET …/dispute-reasons`, `POST …/returns/convert-image`, `POST …/dispute`, `POST …/upload-proof`, `GET …/proof` |
| 6 | M-23, M-20 | **Kiểm hàng tại kho** (yêu cầu trả hàng thật): bản ghi kho khớp theo `external_return_id`. Chờ kiểm → **Kiểm hàng**: Khớp hàng / Hư hỏng / Bị tráo hàng / Thiếu hàng + URL video (HTTPS, không bắt buộc). "Khớp hàng" chỉ chọn được khi mọi dòng có SKU và số lượng rõ, nút thành "Xác nhận và nhập lại kho". Đã kiểm → **Xem biên bản kiểm**. Kiện chờ kiểm không có yêu cầu trong danh sách: mục "Kiện hoàn chưa khớp yêu cầu" cuối tab | ✅ `GET /api/v1/returns` (mọi trang, 100/trang), `GET /api/v1/returns/{id}`, `POST /api/v1/returns/{id}/inspection` |

Quyền ảnh: Android chụp bằng app camera (intent, không cần quyền `CAMERA`) và chọn ảnh bằng Photo Picker (không cần quyền bộ nhớ); iOS hỏi quyền lần đầu theo `NSCameraUsageDescription` / `NSPhotoLibraryUsageDescription`, bị từ chối thì báo + nút "Mở Cài đặt".

Trạng thái lỗi: mất mạng, chưa kết nối sàn (BE trả lỗi, hiện nguyên câu), sàn từ chối thao tác, không có quyền.

### F-S3. Quản lý sản phẩm
| Bước | Màn hình | Nội dung / thao tác | API |
|---|---|---|---|
| 1 | M-30 | Danh sách như web: ảnh, tên, khoảng giá, tổng tồn khả dụng, nhãn Shopee / TikTok Shop đã liên kết. Tìm (gửi BE), cuộn vô hạn, kéo để tải lại. Không có sản phẩm ẩn (BE lọc) | ✅ `GET /products/unified` |
| 2 | M-30 sheet | **Đồng bộ** (nút icon + nhãn ở hàng dưới tiêu đề, dính lại khi cuộn; cạnh nút **Lịch sử đồng bộ** mở danh sách các lần đồng bộ; trong sheet vẫn có link Lịch sử): Shopee, TikTok Shop; sàn chưa kết nối thì mờ (Tenant Admin có lối sang T-10). Xong: số mới/cập nhật/lỗi hoặc nhập/liên kết/bỏ qua, cảnh báo giới hạn SKU, tải lại danh sách | ✅ `POST …/shopee/products/import`, `POST /tiktok/catalog/auto-import` |
| 3 | M-31 | Chi tiết: ảnh lớn, mô tả, danh mục, nút mở trên sàn. Mỗi SKU: mã, phân loại, giá bán, giá vốn, tồn khả dụng, liên kết từng sàn (giá sàn, trạng thái, lần đồng bộ). Nút **Dự báo** → M-51 | ✅ |
| 4 | M-31 sheet | Chạm SKU → **Giá vốn SKU** (số ≥ 0, để trống = xóa) | ✅ `PATCH /products/skus/{id}/cost-price` |
| 5 | — | Ghép nối SKU với sàn (bind / reconcile), ẩn/hiện, sửa giá theo kênh: **làm trên web** (M-31 có dòng "Ghép nối SKU trên web") | ⛔ mobile |

### F-S4. Tồn kho
| Bước | Màn hình | Nội dung / thao tác | API |
|---|---|---|---|
| 1 | M-40 | Danh sách SKU: tên sản phẩm, biến thể, mã SKU, **có thể bán** (= tồn - giữ chỗ), tồn thực tế, giữ chỗ. Màu: hết hàng (đỏ), sắp hết ≤ 5 (cam). Lọc "Sắp hết" | 🟡 list |
| 2 | M-40 | Bấm SKU → hộp thoại **Đặt lại số lượng tồn** (số tồn **mới**, ≥ 0) | ✅ `POST /api/inventory/{skuId}/adjust` |
| 3 | | Thành công: "Đã cập nhật… Hệ thống sẽ đồng bộ lên sàn" | outbox BE |

> Gợi ý: sau này thêm quét mã vạch SKU bằng camera, lịch sử điều chỉnh tồn.

### F-S5. Xem dự báo AI
M-50 → **AI dự báo & gợi ý** → M-51 chọn SKU → dự báo 7 ngày: tổng dự kiến bán, gợi ý số lượng nhập thêm, danh sách theo ngày. ✅ `GET /api/ai/forecast/{skuId}`. (Sau: biểu đồ, gợi ý sản phẩm liên quan `GET /api/ai/recommendations/{skuId}`.)

### F-S6. Hộp thư CSKH ⚪ (thiết kế trước, chờ API)
```mermaid
flowchart LR
    List["M-60 Hộp thư<br/>lọc: Tất cả / Khiếu nại / Chưa trả lời / theo sàn"] --> Conv["M-61 Hội thoại"]
    Conv --> Reply["Soạn & gửi"]
    Reply -->|đang gửi| Pending["trạng thái: đang gửi"]
    Pending -->|sàn xác nhận| Sent["đã gửi"]
    Pending -->|lỗi / quá 15s| Unknown["lỗi / chưa rõ → đối soát trước khi gửi lại"]
    Conv --> Resolve["Đánh dấu Đã giải quyết → đóng phiên"]
```
- Mỗi hội thoại gắn nhãn AI: **Bình thường** / **Khiếu nại (khóa)** / **Cần kiểm tra**. AI **không** soạn hay gửi thay.
- Hiển thị đơn liên quan của khách (cùng sàn + shop) nếu xác minh được ID. Đơn liên quan là đơn sàn của M-20 (mã `orderSn` / TikTok `order_id`), lấy từ cùng danh sách đơn đã tải của sàn đó; chạm thẻ → chi tiết đơn sàn (M-21). Sheet "Gắn đơn" lọc theo mã trong các đơn đã tải của sàn đó (PR 9).
- Nội dung: văn bản, ảnh, video, tệp, sticker, thẻ sản phẩm, thẻ đơn - loại nào sàn không hỗ trợ thì hiện "Không xem được nội dung này".
- Nhiều Staff cùng mở được; mỗi tin ghi người gửi + thời gian.

### F-S7. Tài khoản (tab Thêm - M-50)
Thẻ hồ sơ ở đầu (ảnh, họ tên, email, "vai trò · cửa hàng", mã cửa hàng có nút sao chép), chạm → A-40. Các nhóm theo menu web portal (quy tắc ở `lib/features/merchant_more/domain/more_menu.dart`):

| Nhóm | Mục | Manager | Tenant Admin |
|---|---|---|---|
| Phân tích | Doanh thu (→ M-10 bản Admin), Sức khỏe gian hàng (M-70), Dự báo AI (M-51), Lịch bán hàng & sự kiện (M-71) | Tất cả trừ Doanh thu (không thấy số tiền) | Đủ |
| Chăm sóc khách | Hộp thư CSKH (M-60), Khách hàng (M-82), Mốc hạng theo sàn (T-30), Voucher sàn (M-80), Yêu cầu voucher (M-81) | Tất cả trừ Mốc hạng | Đủ |
| Cửa hàng | Hồ sơ cửa hàng (T-60), Kết nối sàn (T-10), Nhân viên (T-20), Gói dịch vụ (T-40), Đối soát TikTok (T-70) | Không thấy nhóm | Đủ |
| Khác | Hỗ trợ (T-50), Ngôn ngữ, Đăng xuất | Đủ | Đủ |

Cờ `MoreMenuFlags` (tắt thì mục **không hiện**, không để "Sắp có") đã bật hết: PR 7 bật Sức khỏe gian hàng, Lịch bán hàng & sự kiện; PR 8 bật Voucher sàn, Yêu cầu voucher, Đối soát TikTok. Đã bỏ "Danh sách hoàn/trả · Sắp có" (PR 6 đưa vào tab Đơn hàng).

### Sức khỏe gian hàng (M-70) — PR 7

Như web `ApiShopHealth.jsx`. BE cho `TENANT_ADMIN` và `MANAGER`; màn không có số tiền nên Manager xem đủ.

| # | Bước | API |
|---|---|---|
| 1 | Đầu màn: "N chỉ số cần chú ý" và từng mục, **nặng trước** (Nguy cơ cao → Cần chú ý), hoặc "Các chỉ số đang ổn"; dòng Đơn gần đến hạn xử lý (Shopee · TikTok). Kéo để tải lại | ✅ `GET /api/v1/ai/insights/health` |
| 2 | Thẻ Shopee (tuần đánh giá): điểm Sao Quả Tạ trong quý, số hạn chế đang áp dụng, tối đa 4 lần bị phạt, LSR và NFR (thanh, mục tiêu, số đơn, kỳ trước), đơn sắp hạn. Không có dữ liệu thì báo lý do của BE | |
| 3 | Thẻ TikTok Shop (7 ngày, "SmartOmni ước tính"): LDR, SFCR, trễ mốc hãng vận chuyển nhận hàng; chỉ số chưa đủ dữ liệu hiện "—" + lý do; đơn gần hạn SLA; chú thích cách tính | |
| 4 | Thẻ sàn có mục nặng hơn lên trước. Chạm (i) cạnh mỗi chỉ số (hoặc một mục "Cần chú ý") → sheet Là gì / Cách tính / Kỳ đánh giá (chép chữ của web) | |

Mức (như web): điểm phạt 0 = Tốt, 1–2 = Cần chú ý, ≥ 3 = Nguy cơ cao (bị hạn chế đặc quyền). Tỷ lệ ≥ mục tiêu = Nguy cơ cao, ≥ 60% mục tiêu = Cần chú ý. Mục tiêu: Shopee LSR/NFR theo BE (mặc định < 10%), TikTok LDR < 4%, SFCR < 2,5%, trễ nhận hàng 5%. Quy tắc ở `lib/features/shop_health/domain/shop_health.dart`. Phần "Hủy & Hoàn" (`/ai/insights/outcomes`) của web chưa đưa lên app.

### Lịch bán hàng & sự kiện (M-71) — PR 7

Như web `ApiSalesCalendar.jsx`. BE cho `TENANT_ADMIN` và `MANAGER`, gói FREE và PRO.

| # | Bước | API |
|---|---|---|
| 1 | Tháng trước / sau; lưới tháng tuần bắt đầu thứ Hai, mỗi ngày tối đa 3 chấm (Shopee, TikTok Shop, cả hai sàn, sự kiện shop), hôm nay có viền. Dưới lưới: sự kiện của tháng (sớm trước), chạm một ngày thì chỉ sự kiện ngày đó ("Xem cả tháng" để quay lại). Mốc theo mùa ở cuối | ✅ `GET /api/v1/ai/calendar/month?year&month` |
| 2 | Chạm sự kiện → sheet: sàn, thời gian, loại, giảm giá, phạm vi, ghi chú. Sự kiện chưa qua: dự báo nhu cầu (+%, độ tin cậy, cơ sở dự báo, nhu cầu ngày thường → dự kiến) + **Xem dự báo** (mở M-51). Khuyến mãi đang chạy trên sàn: chỉ đọc | |
| 3 | Mốc sàn: **Tham gia** / **Không tham gia** / **Bỏ chọn**; "Tùy chỉnh thủ công (nâng cao)": ghi đè mức tăng nhu cầu 0–500%, Lưu mức tùy chỉnh, Dùng lại dự báo tự động. Chọn Tham gia / Không tham gia giữ mức ghi đè đang có (như web) | ✅ `PUT …/decisions/{templateKey}` `{ decision, expectedUpliftPct, notes }`, `DELETE …/decisions/{templateKey}` |
| 4 | **Thêm sự kiện** (nút + trên thanh tiêu đề; đang chọn ngày thì điền sẵn ngày đó): tên (≤ 100), sàn, loại (Livestream, Khuyến mãi riêng, Chiến dịch sàn, Ra mắt sản phẩm, Khác), ngày bắt đầu / kết thúc, giảm giá 0–100%, phạm vi (mọi sản phẩm / chọn SKU từ tồn kho), ghi chú (≤ 300), ghi đè mức tăng. Lưu xong lịch nhảy tới tháng của ngày bắt đầu | ✅ `POST …/events` |
| 5 | Sự kiện shop: **Chỉnh sửa** (form điền sẵn), **Xóa sự kiện** (hỏi lại) | ✅ `PUT …/events/{id}`, `DELETE …/events/{id}` |
| 6 | Sự kiện đã qua / đang diễn ra: **Hiệu quả thực tế so với ngày thường**: doanh số sự kiện, đơn hợp lệ (đơn, sản phẩm), % so với ngày thường, doanh thu TB ngày so với nền, SKU bán chạy. **Manager không thấy số tiền**: chỉ đơn, sản phẩm, % số đơn so với ngày thường và SKU bán chạy | ✅ `GET …/events/{eventKey}/impact` |

Ghi chú: `impact` của BE là hiệu quả **thực tế** (doanh số, đơn, SKU bán chạy), không có danh sách SKU thiếu hàng; tác động **dự kiến** là phần dự báo nhu cầu (`prediction`) ở bước 2. Mô phỏng tồn kho / lợi nhuận và "Hỏi OmniKat" của web chưa có trên app (thay bằng "Xem dự báo"). Bảng "Thống kê sự kiện" theo tuần/tháng của web gộp vào danh sách sự kiện của tháng.

---

## 4. Tenant Admin

Có **toàn bộ flow của Staff**, thêm:

### F-T1. Tổng quan cửa hàng (M-10 bản Admin)
- Bố cục như F-S1; khối 4 là **Doanh thu**: ô Doanh thu hôm nay (nổi bật) + Doanh thu theo kỳ **7 / 30 / 90 ngày** (kèm số đơn), biểu đồ 2 đường Shopee / TikTok Shop, top 5 sản phẩm.
- (Sau) **AI tư vấn chiến lược kinh doanh**.
- API ✅ `GET /api/v1/ai/insights/sales?periodDays=` và `?from=&to=` (BE `ae83b09`).

### F-T2. Kết nối sàn (T-10)
| Bước | Nội dung | API |
|---|---|---|
| 1 | Hai thẻ: Shopee, TikTok Shop - trạng thái: Chưa kết nối / Đã kết nối (shop ID) / Lỗi - cần kết nối lại / Đã ngắt | 🟡 list |
| 2 | Bấm **Kết nối** (hoặc **Kết nối lại**) → sheet "Kết nối <sàn>": 3 bước, quyền sẽ đọc, công tắc tự nhập (TikTok: "Sắp có") → **Mở <sàn>** mở trang ủy quyền ngoài app | ✅ `POST …/{shopee,tiktok-shop}/authorization` |
| 3 | Người bán đồng ý → sàn chuyển về `smartomni://oauth/<sàn>` → app gửi kết quả, (Shopee) lưu lựa chọn tự nhập, tải lại trạng thái, hiện thẻ "Đã kết nối …" (tên shop, Shop ID, nút Xong) / báo lỗi (vd: "Bạn đã từ chối cấp quyền"). Quay lại app không qua sàn = hủy, không báo | ✅ `POST …/callback`, `PATCH …/shopee/settings` |
| 4 | Thẻ đã kết nối: công tắc "Tự nhập sản phẩm & đơn" (Shopee gọi BE, TikTok còn mẫu), **Ngắt kết nối** | ✅ `PATCH …/shopee/settings`, `POST …/disconnect` |

> BE `9558375` bỏ kết nối bằng App Key; chỉ OAuth. Staff không thấy nút Kết nối / Ngắt kết nối.

### F-T3. Quản lý nhân viên (T-20) ✅
Chỉ Tenant Admin. Hai phần (segmented):

1. **Nhân viên**: chủ cửa hàng ("Bạn") đầu danh sách; chạm một nhân viên → sheet xác nhận **Khóa** / **Mở khóa** (`PATCH /users/{id}/status`).
2. **Lời mời** (PR 8, như web `ApiInvitations`): ô "Email tài khoản quản lý" + **Gửi lời mời** (`POST /users/invitations { email chữ thường, role: MANAGER }`). Email phải là tài khoản Quản lý đã đăng ký, chưa thuộc cửa hàng nào; lỗi BE (không tìm thấy tài khoản, đã thuộc cửa hàng khác, đã có lời mời đang chờ) hiện nguyên văn. Danh sách lời mời đã gửi: email, hạn, trạng thái (Chờ phản hồi, Đã tham gia, Đã thu hồi, Đã từ chối, Đã hết hạn = PENDING quá hạn); lời mời còn chờ lên đầu, chạm → **Thu hồi lời mời** (hỏi lại, `DELETE /users/invitations/{id}`).
3. **Đã bỏ "Thêm nhân viên" bằng mật khẩu tạm** (PR 8): web không còn cho chủ cửa hàng tạo tài khoản (`ApiUsers` chỉ dành cho admin nền tảng), người mới tự đăng ký tài khoản Quản lý rồi nhận lời mời. `StaffRepository.add` (`POST /api/v1/users`) vẫn giữ trong code và test repository, nhưng không còn nút gọi.
4. Phía Manager nhận lời mời: xem F-T3b.

Chưa chốt Manager có quyền con.

### F-T3b. Mời Manager: luồng đầy đủ (PR 8, như web)
App không tạo tài khoản Quản lý (đã bỏ mật khẩu tạm), nên người được mời đi trọn luồng của web:

| # | Ai | Bước | API |
|---|---|---|---|
| 1 | Người được mời | A-00 hoặc A-02 → link "Bạn được mời làm Quản lý? **Tạo tài khoản**" → trang đăng ký Quản lý trên web (trình duyệt ngoài), xác minh email | Web `/auth/register/manager` |
| 2 | Tenant Admin | T-20 → Lời mời → nhập email tài khoản vừa đăng ký → **Gửi lời mời** (hạn 7 ngày) | `POST /api/v1/users/invitations` |
| 3 | Người được mời | Đăng nhập app (A-02). Tài khoản `MANAGER` chưa có `tenant_id` → vào **A-06 Lời mời của bạn** (như web: `AuthForm` đưa Manager không cửa hàng về `/merchant/invitations`). Router (`resolveRedirect`, `awaitsInvitation`) chỉ cho ở A-06: mọi đường khác (kể cả link thẳng vào `/m/...`) đưa về A-06, không gọi API của cửa hàng (BE trả 403 `MANAGER_NO_TENANT`). Mở lại app: phiên vẫn được khôi phục và về A-06 | `GET /api/v1/users/me/invitations` |
| 4 | | A-06: mỗi lời mời một thẻ: tên cửa hàng (không có thì mã), "Chủ cửa hàng mời bạn làm Quản lý" (BE chỉ trả id người mời, người mời luôn là chủ cửa hàng), mã cửa hàng, hạn, trạng thái (PENDING quá hạn = Đã hết hạn). Lời mời còn chờ lên đầu, có **Từ chối** / **Chấp nhận** | |
| 5 | | **Chấp nhận** → BE trả `AuthResponse` (token mới mang cửa hàng) → `sessionFromAuthResponse` → kiểm phiên mới cùng tài khoản (như web; khác thì báo "Phiên đăng nhập đã thay đổi…") → `signIn` → router rời A-06 vào Tổng quan, báo "Đã tham gia <cửa hàng>" | `POST /api/v1/users/me/invitations/{id}/accept` |
| 6 | | **Từ chối** → hỏi lại → BE chuyển DECLINED, danh sách tải lại | `POST /api/v1/users/me/invitations/{id}/decline` |
| 7 | | Không có lời mời: "Chưa có lời mời nào" + "Nhờ chủ cửa hàng gửi lời mời tới <email đang đăng nhập>." + **Tải lại**. Nút **Đăng xuất** luôn ở cuối màn (về A-00). Lỗi tải → **Thử lại** | |

Mock: đăng nhập `quanly.moi@demo.vn` (mật khẩu chung) có một lời mời của Shop Demo còn hạn và một lời mời đã hết hạn. Mock auth không nhớ việc đã tham gia: đăng nhập lại vẫn vào A-06.

### F-T9. Voucher sàn (M-80) — PR 8
Tenant Admin và Manager (BE cho cả hai, web cũng vậy). M-50 → nhóm Chăm sóc khách → **Voucher sàn**. Segmented Shopee | TikTok Shop, 3 chỉ số, ô tìm theo tên / mã.

| # | Bước | API |
|---|---|---|
| 1 | Shopee: chip Tất cả / Đang diễn ra / Sắp diễn ra / Đã hết hạn (BE lọc). Thẻ: tên, mã, loại (Công khai, Mã riêng tư, Khách hàng thân thiết), mức giảm (% kèm tối đa, hoặc số tiền), đơn tối thiểu, lượt dùng, hết hạn, trạng thái | ✅ `GET …/marketplace-connections/shopee/vouchers?status=` |
| 2 | Nút **+** trên thanh tiêu đề → **Tạo voucher Shopee** (form như web): tên ≤ 100, mã 1–5 chữ/số (tự viết hoa), loại giảm % (1–100, giảm tối đa tùy chọn) hoặc số tiền (≥ 1.000 ₫), đơn tối thiểu tùy chọn, số lượng ≥ 1, Công khai / Riêng tư, bắt đầu (mặc định bây giờ) và kết thúc (mặc định +30 ngày, phải sau bắt đầu) | ✅ `POST …/shopee/vouchers` |
| 3 | Chạm voucher → chi tiết (tải lại). Voucher **đang diễn ra** có **Kết thúc voucher** (hỏi lại, không hoàn tác) | ✅ `GET …/vouchers/{id}`, `POST …/vouchers/{id}/end` |
| 4 | TikTok Shop: chip trạng thái lấy từ dữ liệu, thẻ: tên, mã, mức giảm, đã dùng / giới hạn, hết hạn. Nút **Đồng bộ voucher** trên thanh tiêu đề | ✅ `GET /api/v1/tiktok/vouchers`, `POST …/vouchers/sync` |

TikTok không có form tạo (web cũng không): `POST /api/v1/tiktok/vouchers` của BE cấp một mã cho một khách trong luồng mốc hạng, không phải tạo voucher của shop. Lô mã (`/batches`) đã dùng ở T-30.

### F-T10. Yêu cầu voucher (M-81) — PR 8
Tenant Admin và Manager. M-50 → **Yêu cầu voucher** → các lần khách nhận voucher theo mốc hạng (`GET /api/v1/loyalty/reward-requests`), như web `MerchantVoucherRequests`: thẻ gồm mốc / chiến dịch, sàn · gian hàng, mã khách ("Khách #id", BE không trả tên), % giảm, mã voucher đã cấp, trạng thái (Đang chờ, Đang xử lý, Đã cấp = ISSUED / SUCCESS / FULFILLED, Thất bại, Đã từ chối), giờ yêu cầu / giờ cấp, lý do lỗi. 3 chỉ số (trong danh sách, đang chờ / xử lý, đã cấp), tìm, lọc trạng thái và sàn. Chỉ xem. Danh sách chiến dịch (`/loyalty/campaigns`) web không hiện kèm nên app cũng không.

### F-T11. Đối soát TikTok Shop (T-70) — PR 8
**Chỉ Tenant Admin** như web (BE cho cả Manager; app chặn ở `resolveRedirect`, `Routes.tenantAdminOnly`). M-50 → nhóm Cửa hàng → **Đối soát TikTok**.

| # | Bước | API |
|---|---|---|
| 1 | Từ ngày / Đến ngày (mặc định 30 ngày gần nhất) → **Áp dụng**; bắt đầu sau kết thúc thì báo lỗi. Gửi giây epoch 00:00:00 ngày đầu đến 23:59:59 ngày cuối (giờ máy) | ✅ `GET /api/v1/tiktok/finance/settlements?fromDate&toDate&pageSize=20&pageToken` |
| 2 | BE ước tính từ đơn (`estimated`, TikTok không cho đọc sao kê): nhãn **Ước tính** + ghi chú, ô Đơn hàng / Tổng tiền từ `totals`. Mỗi dòng: mã (mã đơn khi ước tính), thời gian, số tiền, trạng thái, giờ thanh toán. **Trang trước / Trang sau** theo `pageToken` | |
| 3 | Dòng ước tính (mã = mã đơn) chạm được → **Chi tiết doanh thu đối soát** của đơn (như hộp thoại tiền về đơn TikTok của web); TikTok không trả phí thì ghi chú | ✅ `GET /api/v1/tiktok/finance/escrow/{orderId}` |
| 4 | Nút **Đồng bộ đối soát** trên thanh tiêu đề (web chưa có ở trang này) → báo số khoản đã / chưa đối soát, số lỗi | ✅ `POST /api/v1/tiktok/finance/sync?fromDate&toDate` |
| 5 | BE `409 TIKTOK_NOT_CONNECTED` → "TikTok Shop chưa được kết nối" + **Kết nối TikTok Shop** (T-10) | |

### F-T4. Mốc hạng theo sàn (T-30) ✅
Thay luồng "Tenant Admin chủ động phát voucher theo đợt" (đã bỏ). Chỉ Tenant Admin.
1. Mở T-30 từ M-50 → mỗi shop Shopee / TikTok Shop đang kết nối một thẻ (`GET /api/v1/loyalty/tiers`). Chưa kết nối sàn nào: nút "Kết nối sàn" → T-10.
2. Sửa danh sách mốc: tên, điểm, % giảm; **Dùng gợi ý** điền Gold 500 / 10%, Platinum 1.000 / 20%, Diamond 1.500 / 30%; Thêm / Bỏ mốc.
3. TikTok Shop: không tạo mã qua API được; mỗi mốc chọn **một lô mã đã tạo trên Seller Center** (`GET /api/v1/tiktok/vouchers/batches`, gửi `tiktokBatchTitle`), % của mốc phải bằng % của lô, mốc mới cần lô còn mã. Shopee: SmartOmni tạo voucher dùng một lần.
4. **Lưu** → kiểm tra trước theo quy tắc BE (1–10 mốc, tên và điểm không trùng, % trong (0, 100] và là số nguyên) → `PUT /api/v1/loyalty/tiers { connectionId, tiers[] }`. Mốc bỏ khỏi danh sách bị đóng (khách đã nhận vẫn giữ mã).

### F-T5. Gói dịch vụ SaaS (T-40) ✅
Gói hiện tại, giới hạn (số SKU, số kết nối, dung lượng) và mức đã dùng, nâng/hạ cấp, lịch sử hóa đơn, thanh toán.
1. Mở T-40 từ M-50 (chỉ Tenant Admin): thẻ gói (tên, trạng thái, hạn, số ngày còn lại), mức đã dùng (còn mẫu), hóa đơn.
2. Gói FREE, đã hết hạn, hoặc PRO còn ≤ 5 ngày: bấm **Nâng cấp PRO** / **Thanh toán** → sheet VietQR (quét QR hoặc chuyển khoản tay, có Sao chép STK và nội dung), mã hết hạn sau 15 phút.
3. Sheet mở thì app tự hỏi trạng thái mỗi 5 giây. Đã thanh toán → đóng sheet, báo thành công, tải lại gói, hóa đơn và hồ sơ cửa hàng (M-51 mở khóa). Hết hạn / thất bại → báo, **Tạo mã mới**. Đóng sheet thì ngừng hỏi.
4. Hạ cấp / đổi gói: BE chưa có, không có nút.

### F-T6. Yêu cầu hỗ trợ (T-50) ✅
M-50 → **Yêu cầu hỗ trợ** (Tenant Admin và Manager) → danh sách ticket của cửa hàng, lọc Tất cả / Mở / Đang xử lý / Đã xong, cuộn vô hạn, kéo để tải lại → chạm ticket → chi tiết (mô tả, độ ưu tiên, hạn xử lý, ghi chú xử lý; chỉ xem). **Tạo yêu cầu** → tiêu đề, mô tả, độ ưu tiên (Thấp / Trung bình / Cao / Khẩn cấp), công tắc "Liên quan bảo mật" → gửi → về "Tất cả", báo "Đã gửi yêu cầu hỗ trợ". Super Admin nhận và xử lý trên web.

### F-T8. Hồ sơ cửa hàng (T-60) ✅
M-50 → nhóm **Cửa hàng → Hồ sơ cửa hàng** (chỉ Tenant Admin; Manager mở link thẳng thì về M-50).
1. Đầu màn: logo (xem trước theo link đang gõ), tên cửa hàng, tên công ty, nhãn gói.
2. **Thông tin chung**: Gói dịch vụ (`features.planName`, không có thì `planType`), Mã cửa hàng (subdomain, nút sao chép), **Mở gian hàng** `https://<subdomain>.smartomni.ap.vn` (mở trình duyệt).
3. Form **Gian hàng**: tên cửa hàng (bắt buộc, ≤ 100), SĐT hỗ trợ (≤ 40), địa chỉ (≤ 1.000). **Thương hiệu**: link logo, link ảnh bìa (http/https, có xem trước; lỗi ảnh thì ô xám), màu chính (5 màu gợi ý + ô mã `#RRGGBB`).
4. **Lưu** → `PUT /api/v1/tenants/storefront` → "Đã cập nhật hồ sơ cửa hàng"; tên mới hiện ở thẻ hồ sơ M-50.

### F-T7. Đăng ký cửa hàng mới
Chỉ làm trên web portal, không làm trên mobile (chốt 22/10/2026). A-02 không có nút "Mở cửa hàng".

---

## 5. Yêu cầu chung cho thiết kế

| Hạng mục | Yêu cầu |
|---|---|
| Trạng thái màn hình | Mỗi màn có 4 trạng thái: đang tải (skeleton), có dữ liệu, rỗng, lỗi + Thử lại |
| Thao tác ghi | Nút khóa khi đang gửi; thông báo thành công/thất bại (SnackBar); hỏi xác nhận với thao tác quan trọng |
| Phân biệt sàn | Màu/logo riêng cho Shopee và TikTok Shop xuyên suốt (đơn, sản phẩm, voucher, hội thoại) |
| Trạng thái đơn | Bộ màu badge cho 8 trạng thái |
| Hạng khách | Bộ màu/biểu tượng cho 4 hạng |
| Tiền tệ, ngày | `1.250.000 ₫`, `dd/MM/yyyy HH:mm` |
| Dark mode | Nên hỗ trợ (theme đã có sẵn chế độ tối) |
| Ngôn ngữ | Tiếng Việt mặc định, chữ có dấu dài hơn - thiết kế chừa chỗ |
| Kích thước | Ưu tiên điện thoại (iPhone 14 Plus 428×926 pt, Android 360-412 dp); chưa cần tablet |
| Dữ liệu mẫu | Màn dùng mock có dải "Dữ liệu mẫu" - sẽ bỏ khi có API thật |

# Changelog

Ghi theo [Keep a Changelog](https://keepachangelog.com/vi/1.1.0/), phiên bản theo [SemVer](https://semver.org/lang/vi/).

## [Unreleased]

## [1.1.1] - 2026-12-19

### Sửa
- **M-51 Chất lượng mô hình dự báo:** ô đầu đổi thành "Giảm sai số so với cơ sở" = (WAPE cơ sở − WAPE) / WAPE cơ sở × 100, làm tròn 1 số lẻ; WAPE cơ sở bằng 0 hoặc thiếu số liệu thì hiện "—". Bỏ ô "Độ chính xác" (BE tính 100 − WAPE nên dữ liệu thưa dễ ra 0%).
- WAPE trên 100% thì thẻ có thêm chú thích: dữ liệu bán còn thưa nên sai số tính theo % cao, mô hình vẫn được so với mô hình cơ sở trước khi bật.
- Dự báo SKU rỗng: báo SKU chưa đủ 14 ngày có bán và gợi ý chọn SKU bán thường xuyên hơn.

### Phát hành
- Phiên bản `1.1.1+5`.

## [1.1.0] - 2026-12-20

Theo BE `develop` "customer identity" (migration V39, `specs/customer-list-and-identity.md`) và web tới 19/12.

### Thêm
- **Xác minh email khách:** sheet "Xác minh email" (gửi mã 6 số, nhập mã, "Gửi lại mã" khóa 60 giây, hiện câu lỗi của BE). C-20 có thẻ cảnh báo "Xác minh email để tích điểm và đổi voucher" khi chưa xác minh.
- Claim đơn (C-30) và nhận voucher (C-20) gặp 403 `EMAIL_NOT_VERIFIED` thì mở sheet xác minh thay vì báo lỗi chung.
- **C-40 Tài khoản khách:** "Mã thành viên" (có nút sao chép) và công tắc "Cho cửa hàng xem email và SĐT" (`PUT /loyalty/me/consent`).
- **Tham gia cửa hàng bằng QR:** mở app từ link `https://<mã cửa hàng>.smartomni.ap.vn/...` (thẻ trong gói hàng, trang cửa hàng trên web) hoặc màn "Quét mã cửa hàng" (A-00, C-00; có đèn flash, nhập mã tay, hướng dẫn khi bị từ chối quyền camera). Chưa đăng nhập: A-05 Đăng ký với mã cửa hàng điền sẵn và khóa, tên shop ở đầu, ô "Cho cửa hàng xem email và SĐT". Khách: vào shop rồi tới Claim đơn (chưa xác minh email thì xác minh trước). Tenant Admin / Manager: hỏi trước khi đăng xuất.
- Icon app mới (chữ S như web), splash nền trắng.
- **M-82 / M-83 Khách hàng** (Tenant Admin, Manager; Thêm → Chăm sóc khách): 3 chỉ số cả cửa hàng, tìm theo tên / mã thành viên / email / SĐT, cuộn vô hạn; chi tiết có huy hiệu "Email đã xác minh" / "Đồng ý chia sẻ", chi tiêu theo sàn, đơn đã tích điểm, voucher (sao chép mã). Liên hệ hiện đúng như BE che, kèm ghi chú khi khách chưa đồng ý.
- **M-51 Chất lượng mô hình dự báo:** độ chính xác, WAPE so với mô hình cơ sở, % cải thiện RMSE, ngày huấn luyện / số SKU / số ngày lịch sử, tag "Cũ", lý do rollback lần gần nhất, biểu đồ backtest thực tế và dự báo; nút "Huấn luyện lại" (hỏi trước, chờ 70 giây, 504 thì báo máy chủ vẫn đang huấn luyện). Dự báo SKU ghi nguồn: mô hình ML hoặc tốc độ bán.
- **A-06:** nút "Tôi đã nhận lời mời trên web" (refresh token; phiên mới có cửa hàng thì vào thẳng trang chủ Manager, như web 15/12).

### Đổi
- Bỏ nút "Tiếp tục với Google" và đường kẻ "hoặc tiếp tục với" ở màn đăng nhập (như web từ 08/12).
- Quên mật khẩu: báo "Đã gửi email đặt lại mật khẩu", đặt lại qua link web; bỏ nút "Tôi đã có mã".
- Sheet mở trên navigator gốc: thanh tab dưới không còn đè lên sheet.

### Phát hành
- Phiên bản `1.1.0+4`.

## [1.0.0] - 2026-12-06

Bản phát hành đầu tiên. Flavor prod gọi BE thật ở `https://smartomni.ap.vn` (không còn địa chỉ mẫu `api.smartomni.example`); bản prod và staging không có nút "Giả lập đã thanh toán" và không có gallery dev. Chức năng BE chưa có API vẫn dùng dữ liệu mẫu và hiện dải "Dữ liệu mẫu" (danh sách ở `docs/API_CONTRACT.md` mục 0). Đã test tự động với mock và BE giả trong test; chưa chạy trọn trên máy thật với BE thật.

### Các PR từ #19 đến #28
- **#19 Tài khoản khách toàn cục:** khách dùng một tài khoản cho nhiều cửa hàng, đổi cửa hàng ở C-00 gọi API thật (`switch-shop`).
- **#20 Giao diện đồng bộ web (DESIGN bản 3, Mono + Glass):** đen trắng như web smartomni.ap.vn, giữ kính cho khung; màn Giới thiệu A-00 có "Dùng thử miễn phí" mở web.
- **#21 Sản phẩm:** danh mục hợp nhất như web, đồng bộ sản phẩm từ Shopee / TikTok Shop (báo trung tính khi gateway cắt mà BE vẫn chạy).
- **#22 Hỗ trợ và chatbot:** yêu cầu hỗ trợ T-50 gọi API thật; chatbot tư vấn trên Storefront C-12.
- **#23 Hồ sơ và tab Thêm:** hồ sơ cá nhân, hồ sơ cửa hàng (storefront), tab Thêm chia nhóm Phân tích / Chăm sóc khách / Cửa hàng / Khác, có cờ bật từng mục.
- **#24 Trung tâm đơn hàng (M-20) như web:** đơn Shopee / TikTok lấy từ API sàn, lọc theo trạng thái, chuẩn bị hàng, in vận đơn (M-22, Shopee `shipping-document`), bàn giao, hủy và yêu cầu hủy của người mua, tiền về (escrow), đồng bộ đơn.
- **#25 Trả hàng & hoàn tiền:** tab trong M-20, chấp nhận / đề xuất hoàn một phần, khiếu nại kèm ảnh chụp hoặc chọn từ thư viện (nén trước khi gửi), kiểm hàng hoàn về kho. Bỏ "Ghi nhận hoàn/trả" nhập tay cũ.
- **#26 Sức khỏe gian hàng (M-70) và Lịch bán hàng (M-71):** chỉ số Shopee / TikTok kèm giải thích, mục cần chú ý lên đầu; lịch tháng, sự kiện sàn gợi ý (Tham gia / Bỏ qua), thêm / sửa / xóa sự kiện của shop, hiệu quả thực tế, mở Dự báo AI.
- **#27 Quản trị cửa hàng:** mời Quản lý qua email (ẩn tạo nhân viên bằng mật khẩu tạm), Voucher sàn Shopee / TikTok, Yêu cầu voucher của khách, Đối soát TikTok (chỉ Tenant Admin); người được mời nhận lời mời ở màn A-06 và có link đăng ký tài khoản Quản lý trên web.
- **#28 Tổng quan mới:** xếp theo việc cần làm ("Cần xử lý ngay" mở đúng màn đã lọc, "Sắp tới", doanh thu, sức khỏe), bản Manager không có số tiền, mỗi khối tải và báo lỗi riêng. Bỏ màn chi tiết đơn cũ M-21 và API `/api/v1/orders`; Hộp thư CSKH mở chi tiết đơn sàn.

### Phát hành
- Phiên bản `1.0.0+3`. APK prod do workflow Release build khi đẩy tag `v1.0.0` và đính kèm vào GitHub Release (xem README "Tải APK").

### Trước đó, sau 0.2.0 (PR #14 đến #18)

Đối chiếu BE `develop` commit `f9495df` (gói dịch vụ) và `361e8b5` (loyalty); đọc code, chưa chạy với BE thật. Một số mục dưới đây (M-10, M-21) đã được thay ở các PR #19–#28.

#### Thêm
- Chọn ngôn ngữ **Tiếng Việt / English** ở M-50 (chủ shop, nhân viên) và C-40 (khách). Mặc định tiếng Việt; lựa chọn lưu trên máy, áp dụng ngay không cần mở lại app. Ngày, số định dạng theo ngôn ngữ, tiền vẫn là VND.
- Toàn bộ chuỗi giao diện chuyển vào `lib/l10n/app_vi.arb` / `app_en.arb` (kể cả lỗi mạng / máy chủ, validator, nhãn trạng thái đơn, tồn kho, gói, yêu cầu hỗ trợ). Test chặn chuỗi tiếng Việt viết thẳng trong `presentation/`.
- C-10 / C-11 Storefront gọi catalog công khai thật (BE `ae83b09`, `GET /api/v1/products/public/by-subdomain/{subdomain}` và `/{productId}`, đọc code, chưa chạy với BE thật), không gắn token. C-10: ảnh, tên, giá "Từ", "Hết hàng", sàn đang bán, "Xem thêm" khi còn trang. C-11: chọn biến thể, giá và còn / hết hàng từng sàn, nút "Mua trên Shopee / TikTok Shop" mở app sàn, tắt khi hết hàng hoặc không có link. Cửa hàng lấy theo `subdomain` trong phiên đăng nhập của khách. Chế độ mock giữ dữ liệu mẫu và dải "Dữ liệu mẫu".
- C-20 mốc hạng theo sàn (BE `ae83b09`, đọc code, chưa chạy với BE thật): một ví điểm chung, chọn Shopee / TikTok Shop, thanh tiến độ có vạch từng mốc (tên, điểm, % giảm; có mô tả cho trình đọc màn hình). Mốc đã đạt có nút **Nhận voucher** (mỗi mốc một lần, không trừ điểm): "Đang tạo mã" → mã + Sao chép; tạo mã lỗi thì hiện lý do + Thử lại; hết voucher ghi "Đã hết voucher". Sàn tạo mã lâu (đọc lại 10 lần vẫn chưa xong): ghi "Đang tạo mã, vui lòng quay lại sau ít phút" + nút Tải lại, không báo lỗi. Sàn chưa đặt mốc ghi "Cửa hàng chưa đặt mốc cho sàn này".
- C-20 nhóm **Voucher đã nhận** dưới phần mốc (`GET /api/v1/loyalty/me/vouchers`): mã (Sao chép), tên mốc / chiến dịch, % giảm, trạng thái; giữ cả mã của mốc shop đã đóng; hơn 3 mã thì thu gọn, chưa có mã nào thì ẩn.
- T-30 **Mốc hạng theo sàn** (chỉ Tenant Admin, `GET`/`PUT /api/v1/loyalty/tiers`): mỗi shop đang kết nối một danh sách mốc (tên, điểm, %), nút "Dùng gợi ý" (Gold 500 / 10%, Platinum 1000 / 20%, Diamond 1500 / 30%), kiểm tra trước khi lưu theo quy tắc BE. TikTok Shop chọn lô mã đã tạo trên Seller Center cho từng mốc (`GET /api/v1/tiktok/vouchers/batches`).
- M-10 Tổng quan nối API thật (BE `ae83b09`, đọc code, chưa chạy với BE thật). Bản Admin: ô kính "Doanh thu hôm nay" (từ 00:00 giờ Việt Nam tới bây giờ, lỗi chỉ ảnh hưởng ô đó); chọn kỳ 7 / 30 / 90 ngày, ô Doanh thu, Số đơn, Giá trị TB đơn, Hoàn tiền; biểu đồ doanh thu hai đường Shopee / TikTok Shop; thẻ theo sàn (doanh thu, số đơn, tỷ lệ hủy, so với kỳ trước, số tiền dự kiến nhận, ghi "ước tính" khi BE chưa có đủ phí); sàn chưa kết nối hiện "Chưa kết nối"; top 5 sản phẩm bán chạy gộp hai sàn, ghi "chưa liên kết SKU" khi chưa đối chiếu được. Số tiền BE trả `null` hiện "—".
- Ô "Đơn hôm nay", "Chờ xử lý", "Chờ giao" (Staff), "SKU sắp hết" đếm từ API đơn hàng / tồn kho đã nối; chưa chắc đã đếm hết thì ghi "n+".
- T-40 Gói dịch vụ gọi API thật (`/api/v1/tenants/subscription/*`): thẻ gói hiện tên gói, trạng thái (Miễn phí / Đang dùng / Sắp hết hạn / Đã hết hạn), hạn và số ngày còn lại; nhóm Hóa đơn hiện mã, số tiền, kỳ, Đã / Chưa thanh toán.
- Thanh toán gói PRO trong app bằng VietQR: nút **Nâng cấp PRO** / **Thanh toán** (chỉ khi FREE, hết hạn hoặc còn ≤ 5 ngày) mở sheet có ảnh QR, số tài khoản, ngân hàng, chủ tài khoản, nội dung chuyển khoản (nút Sao chép), số tiền và đếm ngược. App tự kiểm tra mỗi 5 giây; thanh toán xong thì báo thành công và mở khóa Dự báo AI. Mã hết hạn thì app kiểm tra thêm một lần (tiền về đúng lúc vẫn tính là thành công), sau đó dặn không chuyển lại và cho tạo mã mới; thất bại thì cho tạo mã mới. Gia hạn khi PRO còn hơn 5 ngày báo câu tiếng Việt rõ ràng.
- Bản dev có nút "Giả lập đã thanh toán" trong sheet (bản staging / prod không có).
- C-20 Điểm & hạng của khách gọi API thật (`/api/v1/loyalty/me`, `/me/claims`, `/me/vouchers`), không còn dải "Dữ liệu mẫu" khi dùng BE thật. Thẻ hạng dùng hạng và số điểm còn thiếu của BE (khớp quy tắc 500 / 1.000 / 1.500, 1 điểm / 1.000 ₫). Lịch sử hiện "Đơn #<id>" kèm số tiền, chưa có nhãn sàn (L3). Voucher chưa có sàn và hạn dùng (L4); nút "Sao chép" chỉ hiện khi đã có mã, voucher chưa phát xong có nhãn "Đang phát" / "Chưa phát được".

#### Thay đổi
- Bỏ luồng "Tenant Admin phát voucher thủ công theo đợt" (màn "Phát voucher" cũ). Nhóm "Voucher của bạn" ở C-20 đổi thành "Voucher đã nhận", nằm dưới phần mốc.
- `SoMockBanner` chỉ hiện khi cả màn là dữ liệu mẫu. Màn đã nối BE mà còn phần chưa có API thì gắn "Sắp có" tại chỗ: T-10 công tắc tự nhập TikTok, T-40 hạn mức, M-10 cảnh báo AI. Bảng rà soát ở `docs/API_CONTRACT.md` mục 0.1.
- M-10 Admin: bỏ thẻ "Doanh thu theo kênh" và "Doanh thu 7 ngày" (thay bằng phần doanh thu theo kỳ). Staff vẫn không thấy doanh thu và không gọi API doanh thu.
- T-40: bỏ nút "Đổi gói" (BE chưa có API đổi / hạ gói). Hạn mức và mức đã dùng vẫn là dữ liệu mẫu; khi dùng BE thật dải "Dữ liệu mẫu" chỉ còn ở phần đó. Ghi 7 điểm lệch của BE (P1–P7) ở `docs/API_CONTRACT.md`: API giả lập thanh toán mở cho mọi user (P1), nhóm API gói không kiểm role (P2), `/status` thiếu hạn mức, mức đã dùng và giá (P3), `isProTenant` cố định `planId` 2 (P4), `/tenants/me` PRO nhưng `/status` FREE (P5), hóa đơn chỉ có loại đã trả và kỳ là chuỗi (P6), mã QR hết hạn 15 phút nhưng BE báo hết hạn sau 24 giờ (P7).
- C-30 Claim đơn và T-30 Phát voucher vẫn chạy dữ liệu mẫu: BE đòi id đơn nội bộ (L2), mô hình voucher chưa chốt (L1). Chưa có tính năng đổi điểm lấy voucher.
- Ghi rõ BE lấy cửa hàng từ JWT, app không gửi header `X-Tenant-Id`; đổi cửa hàng ở C-00 (còn mock) không đổi dữ liệu C-20 khi dùng BE thật (L6). Đã rõ hạng thấp nhất BE luôn trả "Standard" (L5). Chi tiết ở `docs/API_CONTRACT.md` mục 0, L1–L6.

## [0.2.0] - 2026-11-18

Bản demo (pre-release), không đưa lên Google Play. Nối app với BE [Smart-Omni/SmartOmni_BE](https://github.com/Smart-Omni/SmartOmni_BE) nhánh `develop`; **đã test với BE `develop` commit `9558375`**. Khi `USE_MOCK=false`, chức năng đã nối gọi API thật, chức năng chưa nối tự dùng dữ liệu mẫu và hiện dải "Dữ liệu mẫu" (bật/tắt ở `lib/app/config/api_availability.dart`; danh sách ở `docs/API_CONTRACT.md` mục 0).

### Nối API BE
- Mọi API chuyển sang `/api/v1/...`, đường dẫn gom về `lib/core/network/api_paths.dart`; đọc phản hồi snake_case và phân trang `PageResponse`.
- Phiên đăng nhập: tự gia hạn bằng refresh token (trước khi hết hạn và khi gặp 401, chỉ gia hạn một lần; mất mạng thì giữ phiên). Phiên bị thu hồi (401 `TOKEN_REVOKED`) thì đăng xuất và báo rõ lý do. Nhân viên chưa thuộc cửa hàng nào (`STAFF_NO_TENANT`) không vào được app.
- Tài khoản: A-05 đăng ký gọi API thật (bỏ OTP khi dùng BE thật, báo "Không tìm thấy cửa hàng" khi sai mã); M-50/C-40 hiện hồ sơ và cửa hàng thật; C-40 đổi mật khẩu; mật khẩu mới 6–100 ký tự.
- Đơn hàng M-20/M-21 và hoàn/trả gọi API thật; M-21 hiện sản phẩm của đơn; thêm trạng thái "Tạm giữ" (`ON_HOLD`). App chỉ cho chuyển `PENDING → TO_SHIP`.
- Sản phẩm M-30/31/32 (lấy SKU cả danh sách trong 1 request), tồn kho M-40 (`InventoryItemDto`, SKU tồn 0 vẫn đặt tồn được) gọi API thật.
- M-51 Dự báo AI gọi API thật (`from=<hôm nay>&days=14`, hiện tối đa 7 ngày); chỉ có ở gói Pro.
- T-20 Nhân viên gọi API thật: danh sách, thêm (ô Họ tên bắt buộc, role `STAFF` thay `MANAGER`), khóa / mở khóa.

### Kết nối sàn OAuth
- T-10 kết nối Shopee / TikTok Shop qua OAuth: sheet "Kết nối <sàn>" 3 bước, mở trang ủy quyền của sàn, quay về app qua `smartomni://oauth/<sàn>` (`app_links`), gửi kết quả cho BE và hiện thẻ "Đã kết nối …". Chạy được cả khi app bị tắt lúc đang ở trình duyệt; lỗi báo tiếng Việt; Staff không thấy nút Kết nối / Ngắt kết nối.
- Trạng thái, ngắt kết nối và công tắc tự nhập Shopee gọi API thật (TikTok tự nhập còn mẫu).
- Bỏ form "Kết nối bằng App Key" vì BE chỉ cho OAuth; chế độ mock chạy OAuth giả.

### Sửa lỗi
- Đơn `ON_HOLD` bị hiện là "Chờ xử lý" và có nút "Chuẩn bị hàng".
- "Thử lại" ở M-40 và M-51 không còn kẹt lỗi khi danh sách sản phẩm lỗi thoáng qua.
- M-32: lỗi vượt giới hạn SKU của gói hiện ở banner form thay vì dưới ô Mã SKU.
- Hộp thư (còn mock) không gửi id đơn mẫu lên BE khi đơn hàng đã nối BE.
- Test claim điểm tự hỏng theo ngày do dữ liệu mẫu lấy giờ thật.
- CI ghim Flutter 3.44.3 cho mọi workflow (Flutter 3.47+ làm `flutter analyze` đỏ; xem `docs/CICD.md`).

### Tài liệu
- `docs/API_CONTRACT.md` mục 0: đối chiếu với BE `9558375` (trước đó `3eb89ec`, `4cae7a2`, `fda1ab2`), danh sách đã nối / chưa nối kèm nguyên nhân.
- Mô tả OAuth T-10 và cách test (`docs/API_CONTRACT.md`, `docs/USER_FLOWS.md`); `docs/DESIGN.md` bỏ sheet App Key.
- Link repo trỏ về Smart-Omni/SmartOmni_Mobile và Smart-Omni/SmartOmni_BE.

## [0.1.0] - 2026-10-22

Bản đầu tiên: đủ giao diện 29 màn (bản 2 Glass, `docs/DESIGN.md`). Chức năng backend chưa có API chạy bằng dữ liệu mẫu và hiện dải "Dữ liệu mẫu"; danh sách API đang chờ ở `docs/API_CONTRACT.md` mục 4.

Bản demo: chạy dữ liệu mẫu, đăng nhập bằng tài khoản demo (xem docs/CICD.md).

### Chung
- A-01 Splash, A-02 Đăng nhập (4 trạng thái lỗi), A-03 Quên mật khẩu, A-04 Đặt lại mật khẩu: API thật.
- Điều hướng theo role (Customer / Staff / Tenant Admin), chặn route ở `resolveRedirect()`.
- Design system `lib/core/design/` (widget `So…`, token màu, chữ Inter + JetBrains Mono, kính, nền loang) và màn gallery cho bản dev.

### Customer
- A-05 Đăng ký tài khoản khách + OTP email (mock).
- C-00 Chọn / thêm cửa hàng: một tài khoản dùng nhiều cửa hàng (mock).
- C-10 Sản phẩm, C-11 Chi tiết sản phẩm + nút mua trên sàn (mock).
- C-12 Trợ lý tư vấn sản phẩm (mock).
- C-20 Điểm & hạng, voucher, lịch sử điểm (mock).
- C-30 Claim đơn + màn kết quả và các ca lỗi (mock).
- C-40 Tài khoản.

### Merchant (Staff + Tenant Admin)
- M-10 Tổng quan: bản Staff "Việc hôm nay" và bản Admin có doanh thu (mock; đơn cần xử lý lấy API thật).
- M-20 Danh sách đơn, M-21 Chi tiết đơn (Chuẩn bị hàng, ghi nhận hoàn/trả): API thật.
- M-22 In vận đơn: xem trước, chia sẻ PDF, in (tem mẫu).
- M-30 Sản phẩm (danh sách mock), M-31 Chi tiết sản phẩm, M-32 Tạo sản phẩm: API thật.
- M-40 Tồn kho (danh sách mock) + đặt lại số tồn: API thật.
- M-50 Thêm, M-51 Dự báo nhu cầu (AI): API thật.
- M-60 Hộp thư CSKH, M-61 Hội thoại (mock).

### Chỉ Tenant Admin
- T-10 Kết nối sàn: kết nối bằng App Key gọi API thật; danh sách, ngắt kết nối, tự nhập chạy mock. OAuth để sau.
- T-20 Quản lý nhân viên (mock).
- T-30 Phát voucher (mock).
- T-40 Gói dịch vụ (mock, không thanh toán trong app).
- T-50 Yêu cầu hỗ trợ (mock).

### Sửa lỗi
- Màn tải lỗi hiện lỗi + "Thử lại" ngay, không còn skeleton ~38 giây do Riverpod tự thử lại.

[Unreleased]: https://github.com/Smart-Omni/SmartOmni_Mobile/compare/v1.0.0...develop
[1.0.0]: https://github.com/Smart-Omni/SmartOmni_Mobile/compare/v0.2.0...v1.0.0
[0.2.0]: https://github.com/Smart-Omni/SmartOmni_Mobile/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/Smart-Omni/SmartOmni_Mobile/releases/tag/v0.1.0

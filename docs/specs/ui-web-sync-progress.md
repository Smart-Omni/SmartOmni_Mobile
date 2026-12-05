# Tiến độ PR 1 – đồng bộ giao diện với web (bản 3 Mono + Glass)

Nhánh: `feature/ui-web-sync` (từ `develop` tại `a60e582`). Yêu cầu gốc: [ui-web-sync-prompt.md](ui-web-sync-prompt.md).

Cập nhật: 06/12/2026 — **đủ 5 phase**, mở PR vào `develop`.

## Các phase

| Phase | Commit | Trạng thái |
|---|---|---|
| 0 – docs | `docs(design): v3 mono + glass synced with web` | ✅ |
| (ảnh) | `chore(assets): add brand images for web sync` | ✅ |
| 1 – design system | `feat(ui): mono + glass tokens synced with web` | ✅ |
| 2 – A-02 đăng nhập | `feat(auth): login screen like web with Google placeholder` | ✅ |
| 3 – A-00 giới thiệu | `feat(onboarding): welcome screen from web landing` | ✅ |
| 4 – rà toàn app | `fix(ui): polish screens for v3` | ✅ |

Mỗi commit code đều đã chạy `dart format lib test`, `flutter analyze` (No issues), `flutter test` (xanh; cuối cùng 599 test).

## Chỗ làm khác / thêm so với yêu cầu

- **Token**: giữ tên token bản 2 (`brand`, `fill`, `brandTint`…) và chỉ đổi giá trị để màn hình không phải sửa; thêm `border`, `borderStrong`, `focus`; ba mảng màu nền gộp thành `ambientGlow`. Bảng ánh xạ ở `docs/DESIGN.md` mục bản 3.
- **Ô nhập nhiều dòng** bo 20 (capsule bị méo khi nhiều dòng); ô một dòng bo tròn hẳn.
- **Thẻ dữ liệu từng là kính** đổi sang thẻ trắng đặc: ô Doanh thu hôm nay (M-10, vẫn "nổi bật" bằng viền đậm hơn), thẻ hạng C-20, thẻ cửa hàng ở OTP, thẻ dự báo AI M-51, thẻ claim thành công, thẻ kết nối sàn xong T-10, thẻ gói T-40. Nút back kính ở C-11 giữ (là khung).
- **Phiên hết hạn / bị thu hồi / vừa đổi mật khẩu** (đăng xuất có lý do) vẫn về thẳng `/login` để thấy lý do; tự bấm Đăng xuất hoặc mở app chưa đăng nhập thì về `/welcome`.
- **"Đăng ký khách hàng" tiếng Anh**: prompt không có, dùng "Register as a shopper".
- `google-g.svg` làm sạch, chỉ còn thẻ `<svg>` + 4 path màu Google.
- Icon app (`smartomni-app-icon.svg`, launcher icon) giữ nguyên file (chưa có logo mới) — vẫn nền teal.
- **Chưa chụp được ảnh trước/sau**: máy không có emulator Android và dự án không có target web. Phần rà Phase 4 dựa trên code (grep teal/kính) và test widget.

## Việc còn lại

- Chạy tay trên máy thật/emulator theo checklist trong mô tả PR, chụp ảnh trước/sau bổ sung vào PR.
- Logo app mới (nếu có) để thay icon nền teal.

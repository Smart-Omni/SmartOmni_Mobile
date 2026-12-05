# Tiến độ PR 1 – đồng bộ giao diện với web (bản 3 Mono + Glass)

Nhánh: `feature/ui-web-sync` (từ `develop` tại `a60e582`). Yêu cầu gốc: [ui-web-sync-prompt.md](ui-web-sync-prompt.md). Chưa mở PR.

Cập nhật: 06/12/2026 (tạm dừng theo yêu cầu).

## Đã xong

- **Phase 0 – docs** ✅ commit `docs(design): v3 mono + glass synced with web`
  - `docs/DESIGN.md`: thêm mục "Bản 3 – Mono + Glass" ở đầu (bảng token, dáng nút/ô nhập/thẻ, quy tắc kính, danh sách "Không làm" mới); đánh dấu mục màu và "Không làm" của bản 2 là cũ.
  - `docs/USER_FLOWS.md`: thêm A-00 Giới thiệu (sơ đồ, bảng màn, flow F-A0), nút Google ở A-02; Splash khi không có token → A-00.
- Ảnh thương hiệu (`google-g.svg`, `logo-shopee.png`, `tiktok-shop-logo.png`, `smartomni-wordmark.png`) đã commit vào `assets/brand/` (thư mục đã khai báo sẵn trong `pubspec.yaml`, không cần sửa).

## Đang dở

- **Phase 1 – design system**: mới đọc và lên phương án, **chưa sửa file code nào**. Phương án đã chốt (khớp bảng token bản 3 trong DESIGN.md):
  - `so_colors.dart`: giữ tên token, đổi giá trị (`brand`=`#171717`, `brandPress`=`#333333`, `ink`=`#171717`, `ink2`=`#404040`, `muted`=`#737373`, `ground`=`#FAFAFA`, `fill`=`#F0F0F0`, `fillStrong`=`#E5E5E5`, `brandTint`=`#F5F5F5`, `danger`=`#C42A2A`, `dangerTint`=`#FFF1F2`, kính trắng α 60/66/72%, `glassStroke` α 80%, `scrim`/`shadowTint` từ `#171717`, hạng theo thang xám). Thêm `border` `#E5E5E5`, `borderStrong` `#D4D4D4`, `focus` `#B5B5B5`. Thay `ambientTeal/Sky/Sand` bằng một `ambientGlow` `#E8E8E8` (chỉ `so_ambient_background.dart` dùng; tham số `accent` không màn nào truyền).
  - `so_tokens.dart`: `SoRadius.lg` 22 → 20; `SoShape.card` thêm viền 1px `border`, bóng nhẹ hơn.
  - `so_glass.dart`: σ thin 20 / regular 22 / thick 24; thêm viền ngoài mảnh `border`.
  - `so_theme.dart`: ô nhập capsule, focus viền 1px `focus`; card có viền; `OutlinedButton` = nút viền.
  - `so_button.dart`: thêm biến thể `outline` (`SoButton.outline`, nền trắng viền `borderStrong`); ghost chữ ink.
  - `so_text_field.dart`: một dòng → capsule; nhiều dòng → bo 20.
  - `so_text.dart`: tiêu đề 700–800, letter-spacing ≈ −0,02 em.
  - `so_bottom_nav.dart`: viên chọn `brandTint`, icon/chữ ink.
  - `so_logo.dart`: dùng `smartomni-wordmark.png` cho logo chữ; `smartomni-mark.svg` (+ `smartomni-app-icon.svg` nếu có teal) đổi nét `#0E5A6B` → `#171717`.
  - Sau đó rà gallery bản dev; chạy format/analyze/test rồi commit `feat(ui): mono + glass tokens synced with web`.

## Việc còn lại

- Phase 1 (như trên).
- Phase 2 – A-02: bỏ link gallery; đường chia "hoặc tiếp tục với" + nút viền Google (snackbar, không gọi API); logo wordmark; cùng phong cách cho A-03/A-04/đăng ký khách. Lưu ý: `google-g.svg` có khối metadata C2PA lớn — kiểm tra `flutter_svg` render được trong widget test.
- Phase 3 – A-00 `/welcome`: route + `resolveRedirect` (chưa đăng nhập → `/welcome`), sửa `routes_test.dart`, `login_flow_test.dart`; màn welcome + chuỗi arb vi/en; mở `https://smartomni.ap.vn/auth/register` bằng `url_launcher`; widget test.
- Phase 4 – rà toàn app (USE_MOCK=true), kiểm chuỗi tiếng Việt hardcode, sửa test lệch.
- Mở PR vào `develop`: liệt kê phase, ảnh trước/sau, cách test tay.

## Ghi chú

- Commit Phase 0 chỉ đổi docs nên không chạy lại format/analyze/test trước commit đó. `flutter test` trên nhánh (chưa đổi code) : 590 test đều pass — mốc để so khi làm Phase 1.

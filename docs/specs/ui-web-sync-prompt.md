Làm PR 1: đồng bộ giao diện app với web SmartOmni (https://smartomni.ap.vn, repo Smart-Omni/SmartOmni_FE nhánh develop). Leader đã đồng ý. KHÔNG sửa BE. Chỉ làm giao diện, không đổi logic nghiệp vụ hay API.

Quy tắc
Nhánh feature/ui-web-sync từ develop (git pull develop trước).
Mỗi phase = 1 commit (Conventional Commits). Trước mỗi commit chạy: dart format lib test, flutter analyze (No issues), flutter test (xanh).
Giữ các test hiện có; đổi giao diện thì sửa finder/key, không xóa test.
Cuối cùng mở PR vào develop: liệt kê phase, ảnh chụp trước/sau (nếu chụp được), cách test tay.
Chuẩn giao diện mới: "Bản 3 – Mono + Glass"

Màu theo web (đen trắng), GIỮ vật liệu kính kiểu Apple liquid glass cho khung.

Token màu (đặt trong SoColors, mọi widget đọc qua đây):

primary / ink: #171717 ; onPrimary: #FFFFFF ; primary pressed: #333333
background: #FFFFFF ; nền màn (ambient): trắng ngà rất nhạt #FAFAFA, có thể 1 vệt sáng xám rất nhẹ; BỎ gradient teal
surface (thẻ dữ liệu): #FFFFFF, viền #E5E5E5
secondary (nút phụ, chip): #F0F0F0, hover/pressed #E5E5E5, chữ #171717
muted: #F5F5F5 ; textMuted: #737373 ; border/input: #E5E5E5 ; focus border: #B5B5B5
danger: #C42A2A ; danger soft: #FFF1F2
Màu trạng thái đơn/tồn kho (success/warning/info…): GIỮ như hiện tại để dễ phân biệt, chỉ chỉnh lại cho hợp nền trắng.
Không còn màu teal ở bất kỳ đâu (kể cả logo mark, icon app giữ nguyên file nếu không có logo mới).

Hình dáng:

Nút (SoButton mọi loại) và ô nhập (SoTextField): bo tròn hẳn (StadiumBorder / radius 999).
Nút chính: nền #171717 chữ trắng. Nút phụ: nền #F0F0F0 chữ đen. Nút viền: nền trắng viền #D4D4D4.
Focus ô nhập: viền #B5B5B5, không có vòng màu.
Thẻ dữ liệu bo 20, viền 1px #E5E5E5, bóng rất nhẹ.

Kính (SoGlass): chỉ cho khung — thanh tab dưới (SoBottomNav), thanh tiêu đề khi cuộn, bottom sheet, shop switcher. Kính trắng trong (white 60–72%, blur 20–24), viền trắng 1px + viền ngoài #E5E5E5 mảnh. Dữ liệu (thẻ, danh sách, bảng) luôn trên nền trắng đặc. Font: Inter (đã có qua google_fonts). Tiêu đề đậm hơn, letter-spacing hơi âm như web.

Phase 0 – docs
docs/DESIGN.md: thêm "Bản 3 – Mono + Glass (đồng bộ web, 12/2026)" ở đầu: token trên, quy tắc kính, dáng nút; đánh dấu bản 2 Glass là cũ cho phần màu. Cập nhật danh sách "Không làm" (vẫn: không FAB, không emoji, kính chỉ cho khung; bỏ quy tắc gradient teal).
docs/USER_FLOWS.md: thêm màn A-00 "Giới thiệu" (màn đầu khi chưa đăng nhập) và nút Google ở A-02.
Commit: docs(design): v3 mono + glass synced with web
Phase 1 – design system
Sửa so_colors.dart, so_theme.dart, so_text.dart, so_tokens.dart, so_glass.dart, so_ambient_background.dart, so_button.dart, so_text_field.dart, so_bottom_nav.dart… theo chuẩn trên. Không gõ mã màu trong widget màn hình.
Rà gallery (bản dev) xem mọi widget hiển thị đúng.
Commit: feat(ui): mono + glass tokens synced with web
Phase 2 – màn đăng nhập (A-02)
Bỏ link "Xem design system (bản dev)" khỏi màn đăng nhập (route gallery vẫn giữ cho dev, chỉ bỏ link).
Dưới nút Đăng nhập: đường chia có chữ "hoặc tiếp tục với" / "or continue with", rồi nút viền "Tiếp tục với Google" / "Continue with Google" có logo Google 4 màu (assets/brand/google-g.svg, dùng flutter_svg).
Bấm nút Google: KHÔNG gọi API (BE chưa có), hiện SoFeedback/snackbar: "Đăng nhập bằng Google chưa được kết nối. Bạn chưa được đăng nhập." / "Google sign-in is not connected yet. You have not been signed in." (giống web).
Logo trên đầu: nếu có assets/brand/smartomni-wordmark.png thì dùng; chưa có thì SoLogo hiện chữ "SmartOmni" Inter đậm màu #171717 (KHÔNG nhúng font Brolink: bản DEMO, chỉ miễn phí cá nhân).
Áp dụng cùng phong cách cho A-03/A-04 (quên/đặt lại mật khẩu) và màn đăng ký khách.
Commit: feat(auth): login screen like web with Google placeholder
Phase 3 – trang giới thiệu (A-00)
Route mới Routes.welcome = '/welcome'. resolveRedirect: chưa đăng nhập → /welcome (thay vì /login); /login, /register, /forgot-password… vẫn vào được khi chưa đăng nhập. Đã đăng nhập thì không bao giờ thấy /welcome. Cập nhật test routes_test.dart và login_flow_test.dart (app mở → welcome → bấm Đăng nhập → login).
Nội dung (cuộn dọc, nền ambient, thẻ trắng), chữ đưa vào app_vi.arb + app_en.arb:
Header: logo + nút "Đăng nhập".
Hero: nhãn nhỏ "BÁN HÀNG ĐA KÊNH, RÕ RÀNG HƠN" / "MULTI-CHANNEL, MADE CLEAR"; tiêu đề "Một không gian làm việc cho mọi kênh bán hàng." / "One workspace for every sales channel."; mô tả "Kết nối Shopee và TikTok Shop, đồng bộ sản phẩm, quản lý đơn hàng và tồn kho, vận hành cửa hàng từ một nơi duy nhất." / "Connect Shopee and TikTok Shop, sync your products, manage orders and inventory, and run your store from one unified workspace."; dòng "Dành cho nhà bán hàng trên [logo Shopee] và [logo TikTok Shop]." (assets/brand/logo-shopee.png, assets/brand/tiktok-shop-logo.png, bo góc); 2 nút: "Đăng nhập" (chính) và "Dùng thử miễn phí" / "Try Free Trial" (viền) → mở https://smartomni.ap.vn/auth/register bằng url_launcher (trình duyệt ngoài).
"Bạn muốn mua sắm?" / "Here to shop?" + nút "Đăng ký khách hàng" → /register.
Nhãn "TÍNH NĂNG CỐT LÕI" / "CORE FEATURES", tiêu đề "Mọi công cụ thiết yếu, tại một nơi." / "The essentials, in one place."; 4 thẻ (icon lucide):
Danh mục & SKU — Quản lý tập trung sản phẩm, phân loại và tin đăng trên các sàn TMĐT. / Catalog & SKU — Keep your products, variants and marketplace listings together.
Đơn hàng — Tra cứu đơn hàng từ tất cả gian hàng đã kết nối trên một giao diện vận hành. / Orders — Find orders across connected shops in one operational view.
Tồn kho — Theo dõi số lượng tồn kho kèm trạng thái đồng bộ với từng sàn. / Inventory — See product quantities with their marketplace sync status.
Quản lý & Phân quyền — Mời thành viên vào không gian làm việc với quyền hạn được phân công rõ ràng. / Manager & Permissions — Invite your team into the workspace with assigned access.
Nhãn "CÁCH HOẠT ĐỘNG" / "HOW IT WORKS", tiêu đề "Từ lần kết nối đầu tiên đến ngày làm việc nhẹ nhàng hơn." / "From first connection to a clearer day."; 5 bước đánh số: 1 Tạo không gian làm việc và chọn gói dịch vụ — Bắt đầu với không gian riêng cho cửa hàng của bạn. / Create your workspace and select a plan — Start with a space for your store. 2 Kết nối và xác nhận gian hàng sàn TMĐT — Chọn gian hàng bạn muốn đưa vào hệ thống. / Connect and confirm your marketplace shop — Choose the shop you want to bring in. 3 Hoàn tất đồng bộ sản phẩm ban đầu — Hoàn thành lượt đồng bộ danh mục đầu tiên. / Complete the initial product sync — Finish the first catalog sync. 4 Vào bảng điều khiển — Làm việc ngay với dữ liệu gian hàng đã kết nối. / Enter your dashboard — Work with your connected store information. 5 Mời đội ngũ của bạn — Thêm quản lý vào cùng vận hành trên hệ thống. / Invite your team — Bring managers into the workspace.
Cuối trang: nút "Đăng nhập" lớn + nút đổi ngôn ngữ VI/EN nhỏ (dùng lại provider ngôn ngữ đã có).
Widget test cho màn welcome (hiện đủ các phần, bấm Đăng nhập → /login, bấm Đăng ký khách hàng → /register).
Commit: feat(onboarding): welcome screen from web landing
Phase 4 – rà toàn app
Chạy app (USE_MOCK=true) đi qua mọi màn Customer, Manager, Tenant Admin: không còn màu teal, chữ đủ tương phản, nút bo tròn, kính chỉ ở khung.
Chạy tool kiểm tra chuỗi tiếng Việt hardcode; sửa test bị lệch.
Commit: fix(ui): polish screens for v3
File đính kèm (tôi đã chép vào assets/brand/ trước khi chạy)
assets/brand/logo-shopee.png, assets/brand/tiktok-shop-logo.png (lấy từ web), assets/brand/google-g.svg.
Khai báo trong pubspec.yaml nếu thư mục chưa được khai báo.

Xong báo tôi: link PR, danh sách commit, những chỗ làm khác yêu cầu, và các bước test tay với flutter run --flavor dev -t lib/main_dev.dart --dart-define=USE_MOCK=false --dart-define=API_BASE_URL=https://smartomni.ap.vn

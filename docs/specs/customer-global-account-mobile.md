# Mobile: nối tính năng "khách dùng chung mọi shop"

> Trạng thái: **Chờ làm** (không nằm trong PR của `SmartOmni_Platform`) · Ngày: 2026-12-03
> Repo thực hiện: `SmartOmni_Mobile`
> Phụ thuộc: PR 1 BE trong [customer-global-account.md](customer-global-account.md) đã merge và deploy (V37, switch-shop, `GET /api/v1/loyalty/me/shops`).

## 1. Bối cảnh

Mobile **đã có sẵn UI nhiều shop** (C-00 "Cửa hàng của bạn"), nhưng toàn bộ đang chạy mock vì BE chưa có API:
- `lib/features/customer_shop/domain/customer_shop.dart`: `CustomerShop`, `ShopPreview`, `CustomerShopRepository` (ghi chú "⚠️ Backend CHƯA có các API này").
- `lib/features/customer_shop/data/customer_shop_mock_repository.dart`: mock dữ liệu shop.
- `lib/features/customer_shop/presentation/customer_shop_providers.dart`: `customerShopRepositoryProvider` **luôn dùng mock**, kể cả khi `USE_MOCK=false`. Ngoài ra có `myShopsProvider`, `selectedShopIdProvider`, `currentShopProvider`.
- `customer_shops_screen.dart`: danh sách shop, `_AddShopSheet` để tham gia shop theo mã.
- `docs/API_CONTRACT.md` mục 3: C-00 đang ⚪ (mock), ghi chú L6 "JWT của khách mang một tenantId cố định".

Sau PR 1 BE, mô hình phía server là:
- Một tài khoản khách cho mọi shop. **Access token mang tenant của shop đang dùng**.
- Mọi API `/api/v1/loyalty/*` (điểm, claim, voucher, đổi thưởng) đọc tenant **từ JWT**, không đọc từ tham số. Mobile **không** được và **không cần** gửi `X-Tenant-Id` (nginx xóa header này).
- Muốn xem hoặc thao tác ở shop khác thì phải **đổi token** bằng switch-shop.

## 2. API BE dùng

| Mục đích | API | Ghi chú |
|---|---|---|
| Danh sách shop của khách | `GET /api/v1/loyalty/me/shops` → `[{ tenantId, subdomain, name, logoUrl, tier, points }]` | Gọi được cả khi token **không có tenant** |
| Xem trước shop theo mã | `GET /api/v1/tenants/public/by-subdomain/{subdomain}` → `{ subdomain, storeName, logoUrl, status, ... }` | API public đã có sẵn |
| Tham gia hoặc chuyển shop | `POST /api/v1/auth/switch-shop` `{ subdomain }` → `AuthResponse` (access, refresh, `user_info`) | Tạo membership nếu chưa có. Lỗi: `STORE_NOT_FOUND` (404), `TENANT_LOCKED` (403) |
| Đăng nhập | `POST /api/v1/auth/login` `{ email, password, subdomain? }` | `subdomain` **tùy chọn**: gửi shop dùng gần nhất |
| Đăng ký | `POST /api/v1/auth/register` `{ ..., subdomain? }` | `subdomain` **không còn bắt buộc** |
| Gia hạn | `POST /api/v1/auth/refresh` | Token mới giữ nguyên shop của phiên |

Các API loyalty hiện có (`/loyalty/me`, `/loyalty/claims`, `/loyalty/me/vouchers`, `/loyalty/me/reward-requests`) **không đổi**.

## 3. Việc cần làm

### 3.1 Repository thật cho C-00

Tạo `lib/features/customer_shop/data/customer_shop_remote_repository.dart`, implement `CustomerShopRepository`:

- `listMyShops()`: gọi `GET /api/v1/loyalty/me/shops` và map sang `CustomerShop`.
  - `code` = `subdomain` (xem 3.4).
  - `points` lấy từ BE.
  - **Tier lấy từ BE** (`tier`). Thêm field `tierName` (String) vào `CustomerShop`, vì tier do từng shop tự cấu hình. Getter `tier` (đang dùng `LoyaltyRules.tierFor`) chỉ giữ cho mock.
- `previewShop(code)`: gọi `GET /api/v1/tenants/public/by-subdomain/{code}`. 404 → `ApiException(notFound)` với `registerErrShopNotFound`. `status` khác active → báo shop không khả dụng.
- `joinShop(code)`: **không gọi API riêng**, mà gọi switch-shop (3.2). Sau đó invalidate `myShopsProvider` và trả về shop vừa vào. Bỏ lỗi "đã tham gia" (`shopAlreadyJoined`): BE upsert membership, nên vào lại shop đã tham gia chỉ là chuyển shop.

Thêm vào `lib/core/network/api_paths.dart`:
```dart
static const loyaltyMyShops = '/api/v1/loyalty/me/shops';
static const switchShop = '/api/v1/auth/switch-shop';
static String publicTenant(String subdomain) =>
    '/api/v1/tenants/public/by-subdomain/${Uri.encodeComponent(subdomain)}';
```

Sửa `customerShopRepositoryProvider`: dùng remote khi `USE_MOCK=false`, mock khi `USE_MOCK=true` (giống các repository khác). Xóa comment "Backend chưa có API -> luôn dùng mock".

### 3.2 Chuyển shop = đổi token

Đây là thay đổi quan trọng nhất. Hiện `selectedShopIdProvider` chỉ đổi state cục bộ, còn các provider loyalty truyền `shop.tenantId` xuống repository. BE lại **bỏ qua** tham số đó và dùng tenant trong JWT, nên nếu chỉ đổi state cục bộ, app sẽ **hiển thị điểm của shop cũ dưới tên shop mới**.

1. Thêm vào `AuthController` (`lib/features/auth/presentation/auth_controller.dart`):
   ```dart
   /// Đổi sang cửa hàng [subdomain]: BE cấp token mới mang tenant đó.
   Future<void> switchShop(String subdomain) async { ... }
   ```
   Gọi `POST /api/v1/auth/switch-shop` qua `AuthRepository`, map bằng `sessionFromAuthResponse`, rồi gọi `signIn(session)` để ghi cả access và refresh token và cập nhật state.
2. **Shop đang xem lấy từ phiên**: `currentShopProvider` chọn shop có `tenantId == session.tenantId`. Bỏ `SelectedShopNotifier` cục bộ, hoặc chỉ giữ nó làm trạng thái "đang chuyển".
3. `customer_shops_screen.dart`:
   - Bấm một shop gọi `switchShop(shop.code)` thay vì `selectedShopIdProvider.select(...)`.
   - Hiện loading trong lúc đổi token. Lỗi `TENANT_LOCKED` → thông báo shop đang bị khóa và giữ shop cũ.
4. Đổi session sẽ làm các provider đang `watch(currentSessionProvider)` tự tải lại (loyalty, voucher, storefront). Cần kiểm tra không còn provider nào giữ dữ liệu shop cũ trong cache.
5. `storefrontSubdomainProvider` (`storefront_screens.dart:41`) và chatbot: lấy subdomain từ `session.subdomain`.

### 3.3 Đăng nhập, mở app và phiên không có shop

- **Lưu shop dùng gần nhất**: thêm key `last_shop_subdomain` vào storage. Ghi mỗi lần login hoặc switch-shop thành công. Xóa khi logout.
- **Đăng nhập**: `AuthRemoteRepository.login` gửi thêm `subdomain` = shop gần nhất nếu có. Nếu BE trả `STORE_NOT_FOUND` hoặc `TENANT_LOCKED` cho shop đó: đăng nhập lại **không** kèm `subdomain` và xóa key.
- **Token không có tenant** (khách mới đăng ký không chọn shop, hoặc máy mới):
  1. Sau login, gọi `listMyShops()`.
  2. Có đúng một shop → tự `switchShop`. Nhiều shop → đưa vào C-00 để chọn. Không có shop → màn `no_shop_state.dart` (đã có) với nút tham gia theo mã.
  3. Trong trạng thái này **không** gọi các API loyalty: BE sẽ trả 403 vì thiếu tenant.
- `Session.tenantId` đang có comment "`null` với Super Admin và khách (không gắn tenant)". Sửa thành "tenant của cửa hàng đang dùng; `null` khi khách chưa chọn cửa hàng".
- **Mở app** (`_restoredState`): không đổi. Refresh giữ đúng shop của phiên.

### 3.4 Mã shop = subdomain (chữ thường)

`normalizeShopCode` đang **viết hoa** ("SHOPDEMO"), còn BE dùng subdomain **chữ thường** (`^[a-z0-9-]{3,30}$`, khớp `Validators.subdomain`).
- Đổi `normalizeShopCode` sang bỏ dấu cách và **viết thường**.
- Hiển thị thì dùng `name`, không dùng `code`.
- Cập nhật mock (`SHOPDEMO` → `shopdemo`, …) và các test liên quan (`customer_shop_test.dart`, `customer_shops_test.dart`).

### 3.5 Đăng ký

- `register_screen.dart`: ô mã cửa hàng thành **tùy chọn**. Bỏ `Validators.subdomain` bắt buộc; chỉ validate khi có nhập.
- `RegistrationRemoteRepository.register`: chỉ gửi `subdomain` khi có nhập.
- Lỗi `EMAIL_ALREADY_EXISTS`: thông điệp `registerErrEmailTaken` đổi ý thành "Email đã có tài khoản SmartOmni, hãy đăng nhập. Một tài khoản dùng được cho mọi cửa hàng." (cả `app_vi.arb` và `app_en.arb`).
- Đăng ký không có mã shop → vào luồng "token không có tenant" ở 3.3.

### 3.6 Tài liệu và dọn dẹp

- `docs/API_CONTRACT.md`:
  - mục 3: C-00 chuyển ✅, ghi endpoint thật ở bảng mục 2;
  - xóa hoặc cập nhật ghi chú L6 ("JWT của khách mang một tenantId cố định") và dòng C-11 "chờ cho khách chọn cửa hàng".
- Các repository loyalty đang nhận `tenantId` làm tham số (`getSummary(shop.tenantId)`, `getVouchers(...)`): bản remote không dùng tham số này. Giữ chữ ký để mock chạy, nhưng thêm comment "BE lấy tenant từ JWT".
- Chạy `tool/` kiểm tra chuỗi tiếng Việt hardcode (`hardcoded_vi_allowlist.txt`) sau khi thêm l10n mới.

## 4. Test cần có

| Test | Nội dung |
|---|---|
| `customer_shop_remote_test.dart` (mới) | Map `/loyalty/me/shops`. Preview 404 → notFound. `joinShop` gọi switch-shop |
| `auth_controller` / `login_flow_test.dart` | Login gửi `subdomain` gần nhất. Shop cũ lỗi thì login lại không kèm subdomain. Token không tenant → C-00 hoặc tự switch khi chỉ có 1 shop |
| `customer_shops_test.dart` | Bấm shop → gọi `switchShop` → session đổi tenant → `currentShopProvider` đổi theo |
| `loyalty_screen_test.dart` | Sau switch, điểm hiển thị là của shop mới (provider tải lại) |
| `register_test.dart` / `registration_test.dart` | Đăng ký không mã shop hợp lệ. `EMAIL_ALREADY_EXISTS` hiện thông điệp mới |
| `customer_shop_test.dart` | `normalizeShopCode` viết thường |

## 5. Ngoài phạm vi

- Không gộp điểm giữa các shop. Điểm, hạng và voucher luôn tính riêng theo từng shop.
- Không lưu nhiều cặp token (mỗi shop một cặp) trên máy. App chỉ giữ token của shop đang dùng; chuyển shop thì xin token mới.
- Push notification theo shop: để sau.

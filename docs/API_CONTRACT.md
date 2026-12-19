# Hợp đồng API (màn hình ↔ backend)

Backend: [Smart-Omni/SmartOmni_BE](https://github.com/Smart-Omni/SmartOmni_BE), nhánh `develop`, đối chiếu ở commit `e808fca` (Merge PR #61; gồm `d26b2b8` đổi STAFF → MANAGER (V29), `084b908` claim bằng mã đơn trên sàn). Lần đối chiếu trước: `f9495df` (thêm `/api/v1/tenants/subscription`), `361e8b5` (thêm `/api/v1/loyalty`), `9558375` (Merge PR #35 `fix/auth-b1-b5`), `3eb89ec` (tài liệu BE: `TAILIEU_SUA_LOI_SHOPEE_VA_NEN_TANG.md`), `4cae7a2`, `fda1ab2`.

- Mọi request đi qua **Nginx Gateway** `:8080`, header `Authorization: Bearer <JWT>` (trừ login/quên mật khẩu).
- Response chuẩn: `{ "success": bool, "message": string?, "code": string?, "data": T, "timestamp": ISO-8601 }`. `code` là mã lỗi ổn định (từ `4cae7a2`), vd. `TOKEN_REVOKED`, `FEATURE_NOT_AVAILABLE`, `SKU_LIMIT_EXCEEDED`, `VALIDATION_ERROR`. Từ `9558375` mọi 401 đều có `code`: `TOKEN_EXPIRED`, `TOKEN_REVOKED` hoặc `UNAUTHORIZED`.
- Phân trang có **2 kiểu** (app đọc cả hai ở `PageResult.fromJson`):
  - `Page` mặc định của Spring (products, inventory, orders): `?page=0&size=20&sort=createdAt,desc` (inventory không nhận `sort`, BE tự sắp theo `skuId`) → `data: { content: [...], totalElements, totalPages, number, size, first, last, … }`.
  - `PageResponse` snake_case (`/api/v1/users`): `?page=0&size=10&sortBy=createdAt&sortDir=desc` → `data: { content, total_elements, total_pages, page_number, page_size, first, last, has_next, has_previous }`.
- Enum gửi/nhận viết HOA: `SHOPEE`, `TIKTOK_SHOP`, `PENDING`, `TO_SHIP`...

Chú thích cột **Trạng thái**:
- ✅ **Thật** - backend đã có, app gọi API khi `USE_MOCK=false`.
- 🟡 **Mock** - backend chưa có API, app luôn dùng dữ liệu mẫu (màn hình có dải "Dữ liệu mẫu").
- ⚪ **Chưa làm** - chưa có màn hình (mục "Sắp có").
- 🔜 **Đang nối** - BE đã có API (`fda1ab2`), app đang nối trong nhánh `feature/api-be-1111`; tới khi xong vẫn dùng mock.

## 0. Tình trạng nối API (BE `develop` @ `f9495df`)

Khi `USE_MOCK=false`, chức năng nào gọi API thật được chọn ở `lib/app/config/api_availability.dart` (`connectedFeatures`); chức năng chưa nối được dùng Mock và hiện `SoMockBanner` (quy tắc ở mục 0.1). Mọi đường dẫn API nằm ở `lib/core/network/api_paths.dart`. BE sửa xong: sửa đường dẫn (nếu đổi) rồi thêm chức năng vào `connectedFeatures`.

### 0.1. Quy tắc `SoMockBanner` (nhánh `fix/mock-banner-cleanup`)

- `SoMockBanner` **chỉ** hiện khi **toàn bộ** dữ liệu của màn là mẫu: `ApiFeature` của màn chưa `usesRemote`, hoặc màn không có `ApiFeature` (BE chưa có API nào cho màn).
- Màn đã nối BE thật thì **không** hiện banner, kể cả khi còn một phần nhỏ chưa có API. Phần đó làm gọn theo DESIGN.md: **ẩn** nếu không cần, hoặc **giữ nhưng tắt** và gắn chip "Sắp có" ngay tại chỗ (`SoListRow(comingSoon: true)` hoặc `SoStatusTag('Sắp có', neutral)`).
- `USE_MOCK=true`: `usesRemote` luôn `false`, mọi màn hiện banner như cũ.

| Màn | `ApiFeature` | Đã nối thật? | Xử lý |
|---|---|---|---|
| A-05 Đăng ký (`register_screen`) | `register` | Có | Banner chỉ khi mock (đã đúng) |
| A-05 OTP (`register_otp_screen`) | `register` | Có, nhưng BE không có OTP | Giữ banner: màn chỉ mở được ở chế độ mock |
| M-10 Tổng quan Staff/Admin (`dashboard_screen`, `dashboard_blocks`) | `orderHub` + `returns` + `inventory` + `salesInsights` + `salesCalendar` + `shopHealth` | Có | Banner chỉ khi **mọi** chức năng các khối dùng đều mock. Mỗi khối tải / lỗi riêng (PR 9) |
| M-20 Đơn hàng (`order_hub_screen`) | `orderHub` | Có | Banner chỉ khi mock |
| M-21 Chi tiết đơn sàn (`hub_order_detail_screen`) + sheet Chuẩn bị hàng, Hủy đơn, Tiền về | `orderHub` | Có | Banner chỉ khi mock |
| M-20 tab Trả hàng, M-23 Chi tiết yêu cầu trả hàng + sheet đề xuất, khiếu nại, kiểm hàng (`features/returns`) | `returns` | Có | Banner chỉ khi mock |
| M-22 Tem vận đơn đơn sàn (`hub_label_screen`) | `orderHub` | Có (`shipping-document`) | Banner chỉ khi mock |
| M-22 Tem vận đơn đơn cũ (`shipping_label_screen`) | không có | Không | Giữ banner |
| M-30 Sản phẩm (`products_screen`) + sheet đồng bộ | `catalog` | Có | Banner chỉ khi mock |
| M-31 Chi tiết sản phẩm (`product_detail_screen`) + sheet giá vốn | `catalog` | Có | Banner chỉ khi mock |
| M-40 Tồn kho (`inventory_screen`) | `inventory` | Có | Banner chỉ khi mock (đã đúng) |
| M-51 Dự báo AI (`ai_screens`) | `aiForecast` + `inventory` | Có | Banner chỉ khi một trong hai chưa nối (đã đúng) |
| M-70 Sức khỏe gian hàng (`shop_health_screen`) | `shopHealth` | Có | Banner chỉ khi mock |
| M-71 Lịch bán hàng & sự kiện (`sales_calendar_screen`) + sheet chi tiết, form sự kiện | `salesCalendar` (+ `inventory` cho danh sách SKU) | Có | Banner chỉ khi mock |
| M-60 Hộp thư (`inbox_screen`) | không có | Không | Giữ banner |
| M-61 Hội thoại (`conversation_screen`) | không có | Không | Giữ banner |
| T-10 Kết nối sàn (`marketplace_screen`) | `marketplace` | Có | **Bỏ banner** khi BE thật. Công tắc tự nhập TikTok → dòng "Tự nhập sau khi kết nối" + chip "Sắp có" (cả thẻ sàn và sheet OAuth) |
| T-20 Nhân viên (`staff_screen`) + Lời mời (`invitations_section`) | `staff` | Có | Banner chỉ khi mock (đã đúng) |
| M-80 Voucher sàn (`vouchers_screen`) + form, chi tiết | `marketplaceVouchers` | Có | Banner chỉ khi mock |
| M-81 Yêu cầu voucher (`voucher_requests_screen`) | `voucherRequests` | Có | Banner chỉ khi mock |
| T-70 Đối soát TikTok (`settlements_screen`) | `tiktokSettlements` | Có | Banner chỉ khi mock |
| T-30 Mốc hạng theo sàn (`loyalty_tiers_screen`) | `loyaltyTiers` | Có (nhánh `feature/loyalty-milestones`) | Banner chỉ khi mock |
| T-40 Gói dịch vụ (`subscription_screen`, đầu màn) | `subscription` | Có | Banner chỉ khi mock (đã đúng) |
| T-40 Mức đã dùng (`subscription_screen`, `_Body`) | `subscription` | Có, thiếu hạn mức (P3) | **Bỏ banner riêng phần** khi BE thật; ẩn thẻ số mẫu, thay bằng dòng tắt "Hạn mức gói" + chip "Sắp có" |
| T-50 Hỗ trợ (`support_screen`) | `support` | Có | Banner chỉ khi mock |
| C-00 Cửa hàng của bạn (`customer_shops_screen`) | `customerShops` | Có (nhánh `feature/customer-global-account`) | Banner chỉ khi mock |
| C-10 / C-11 Storefront (`storefront_screens`) | `storefront` | Có (nhánh `feature/api-storefront`) | Banner chỉ khi mock |
| C-12 Trợ lý (`chatbot_screen`) | `chatbot` | Có | Banner chỉ khi mock |
| C-20 Điểm & hạng (`loyalty_screen`) | `loyalty` | Có | Banner chỉ khi mock (đã đúng) |
| C-30 Claim đơn (`claim_order_screen`) | `loyalty` | Có | Banner chỉ khi mock (đã đúng) |
| Gallery (`design_gallery_screen`, chỉ bản dev) | không có | - | Giữ (minh họa widget) |

### ✅ Nối được ngay

| Màn | API BE | Ghi chú |
|---|---|---|
| A-02 Đăng nhập | `POST /api/v1/auth/login` | Đọc dạng mới: vai trò nằm trong `userInfo` |
| Đăng xuất | `POST /api/v1/auth/logout` | |
| A-03 Quên mật khẩu | `POST /api/v1/auth/forgot-password` | Báo "Đã gửi email đặt lại mật khẩu". Link trong email mở trang web `/reset-password`; app không có bước nhập mã (A-04 chỉ còn route, không có nút mở) |
| Tham gia cửa hàng bằng QR | `GET /api/v1/tenants/public/by-subdomain/{subdomain}` (tên shop ở A-05), `POST /api/v1/auth/login` kèm `subdomain`, `POST /api/v1/auth/switch-shop`, `PUT /api/v1/loyalty/me/consent` | Link `https://<sub>.smartomni.ap.vn/...` (deep link hoặc quét trong app). Xem `docs/SETUP.md` mục 7 |
| A-04 Đặt lại mật khẩu | `POST /api/v1/auth/reset-password` | Gửi thêm ô nhập lại mật khẩu |
| Tự gia hạn phiên | `POST /api/v1/auth/refresh` | Không bị đá ra khi token hết hạn |
| A-05 Đăng ký khách | `POST /api/v1/auth/register` | Bỏ OTP khi dùng BE thật; mã cửa hàng **không bắt buộc**, có nhập thì gửi làm `subdomain` và BE gắn khách vào cửa hàng đó. Sai mã: 404 `STORE_NOT_FOUND` → "Không tìm thấy cửa hàng" dưới ô mã. Email đã có: "Email đã có tài khoản SmartOmni, hãy đăng nhập. Một tài khoản dùng được cho mọi cửa hàng." |
| M-50 Thông tin tài khoản | `GET /api/v1/users/me`, `GET /api/v1/tenants/me` | Tên, email, ảnh đại diện, tên cửa hàng thật |
| A-40 Hồ sơ cá nhân (mọi role) | `PUT /api/v1/users/me` `{ full_name (≤ 100), phone (≤ 50), avatar (link ≤ 500) }` → `UserProfileResponse` | BE nhận cả `fullName` / `full_name`; trường `null` bị bỏ qua, chuỗi được trim (app gửi chuỗi rỗng để xóa). Không có API tải ảnh lên: avatar là link |
| T-60 Hồ sơ cửa hàng (Tenant Admin) | `GET /api/v1/tenants/me`; `PUT /api/v1/tenants/storefront` `StorefrontConfigRequest { storeName (bắt buộc), logoUrl, bannerUrl, primaryColor, supportPhone, address }` → `TenantProfileResponse` | BE **ghi đè mọi trường** (kể cả `null`) nên app luôn gửi đủ; ô trống gửi `null`. Giới hạn độ dài theo form web (`ApiStoreSettings`). Link gian hàng `https://<subdomain>.smartomni.ap.vn` |
| Đổi mật khẩu (C-40, M-50 đang ghi "Sắp có") | `POST /api/v1/auth/change-password` | Bật lên được vì API đã có |
| T-50 Yêu cầu hỗ trợ (Tenant Admin, Manager) | `GET /api/v1/support-tickets?status=OPEN\|IN_PROGRESS\|RESOLVED&page=&size=20` → `Page<SupportTicketResponse>`; `POST /api/v1/support-tickets` `{ subject, description, priority: LOW\|MEDIUM\|HIGH\|CRITICAL, isSecurityRelated }` (tenant-service) | `SupportTicketResponse { id, subject, description, status, priority, isSecurityRelated, resolutionNote, slaDueAt, overdue, createdAt, updatedAt, resolvedAt, … }`. BE tự lọc theo tenant của token, mới tạo trước; hạn xử lý 24 giờ (HIGH, CRITICAL) hoặc 48 giờ. Lọc trạng thái trên BE, cuộn vô hạn. Không có API lấy một ticket: chi tiết lấy từ danh sách. Không có API sửa / đóng cho cửa hàng (Super Admin xử lý trên web). Lỗi BE (vd. 400 `INVALID_TICKET_PRIORITY`) hiện nguyên message trong form |
| C-12 Trợ lý cửa hàng (khách) | `POST /api/v1/ai/public/storefront/{subdomain}/chat` `{ message, productId?, variantId? }` → `{ reply, inScope, productName }` (ai-service, Gemini, công khai) | Không gắn token (`ApiPaths.isPublic`, tiền tố `/api/v1/ai/public/`). `subdomain` như C-10. Mở từ C-11 thì gửi `productId` + `variantId` đang chọn. `inScope = false`: hiện `reply` (câu từ chối của BE) kèm chú thích "Trợ lý chỉ trả lời về cửa hàng này". `productName` (BE chỉ trả khi hỏi kèm `productId`) trùng tên sản phẩm C-10 / C-11 đã tải thì hiện thẻ sản phẩm → C-11. 429 (BE giới hạn 20 câu / 10 phút mỗi IP và theo cửa hàng) → "Bạn hỏi hơi nhanh, thử lại sau ít phút" + Thử lại. Câu hỏi tối đa 1.000 ký tự (BE 400). BE không nhận lịch sử chat: mỗi câu độc lập; lịch sử chỉ giữ trong màn |
| M-30, M-31 Sản phẩm (catalog hợp nhất, như web) | `GET /api/v1/products/unified?page=&size=20&search=`, `PATCH /api/v1/products/skus/{skuId}/cost-price` `{ costPrice }` | `Page<UnifiedProductDto>` (ảnh, danh mục, link sàn, SKU kèm `availableQuantity`, `costPrice`, `shopeeMapping`/`tiktokMapping`). BE **không trả sản phẩm HIDDEN** nên M-30 bỏ segmented Đang bán/Đã ẩn. Không có GET theo id: M-31 lấy từ danh sách đã tải, mở thẳng thì dò các trang 100. Liên kết của sàn chưa kết nối BE không trả. M-40 vẫn dùng `GET /api/v1/products` + `/products/skus?productIds=…` để ghép tên SKU |
| M-30 Đồng bộ từ sàn, lịch sử đồng bộ | `POST /api/v1/marketplace-connections/shopee/products/import` → `ImportReport`; `POST /api/v1/tiktok/catalog/auto-import` → `TiktokAutoImportReportDto`; `GET …/shopee/products/import-runs?limit=10`, `GET /api/v1/tiktok/products/import-runs?limit=10` → `List<ImportReport>` | Giống nút trên web. Đồng bộ chạy xong mới trả, nhưng Nginx production cắt ở 60s (`proxy_read_timeout`): app chờ tối đa 70s; 502/504/hết giờ chờ = BE vẫn chạy → báo trung tính, tải lại danh sách sau 10s, khóa nút sàn đó 2 phút. `ImportReport.status` chữ thường: `running`, `completed`, `completed_with_errors`, `stopped_sku_limit`, `failed`; TikTok auto-import `STOPPED_SKU_LIMIT` = chạm giới hạn SKU gói. Lịch sử gộp 2 sàn, mới nhất trước; một sàn lỗi vẫn hiện sàn kia. `auto-import` TikTok không ghi `import-runs` (xem bảng gửi BE): lần gần nhất giữ trong bộ nhớ phiên, hiện ở đầu Lịch sử |
| M-20 Trung tâm đơn hàng (như web `OrderHubDemo`) | Shopee: `GET /api/v1/marketplace-connections/shopee/orders/page?pageSize=50&cursor=` → `ShopeeOrderPageResponse { orders: ShopeeOrderDetail[], more, nextCursor, totalCount, statusCounts }` (2 trường cuối chỉ ở trang đầu); TikTok: `GET /api/v1/tiktok/orders?pageSize=50&pageToken=` → `{ orders \| order_list, next_page_token, total_count }` (snake_case) | `ShopeeOrderDetail` camelCase, giờ là giây epoch (`createTime`, `updateTime`, `shipByDate`, `cancelRespondBy`); giá sản phẩm `discountedPrice` rồi `originalPrice`; SKU `modelSku` rồi `itemSku`. Hết trang khi `more = false` (Shopee) hoặc `next_page_token` rỗng (TikTok). Số đếm chip theo `statusCounts`; "Tồn đọng" luôn đếm trên đơn đã tải. SĐT / địa chỉ che như web (`orderPrivacy.js`) |
| M-20 Đồng bộ đơn | `POST …/shopee/orders/batch-sync?pageSize=50` → `List<WebhookOrderPayload>` (app chỉ đếm); `POST /api/v1/tiktok/orders/sync` `{}` → `TiktokOrderSyncResponse { totalFetched, enqueuedCount, failedCount, … }` | Như đồng bộ sản phẩm (PR 2): chờ tối đa 70s; 502/504/hết giờ chờ = BE vẫn chạy → báo trung tính, tải lại sau 10s, khóa nút sàn đó 2 phút |
| M-21 Giao hàng Shopee | `GET …/shopee/orders/{orderSn}/shipping-parameter` → `ShippingParameter { pickupAddresses[{ addressId, address, district, city, state, timeSlots[{ pickupTimeId, date, timeText }] }], dropoffBranches[{ branchId, address, … }] }`; `POST …/ship` `{ shippingMode: "pickup", addressId, pickupTimeId }` hoặc `{ shippingMode: "dropoff", branchId? }` → `ShipConfirmResult { trackingNumber, … }`; `POST …/handover` → `{ orderSn, handedOver }` | Body `ship` y như web `ShipOrderDialog` (`branchId` chỉ gửi khi Shopee có danh sách bưu cục). `handedOver = false` → báo lỗi. Đơn đã bàn giao trong phiên được nhớ ở app (web: localStorage) để ẩn Bàn giao / Hủy ngay |
| M-22 In vận đơn Shopee | `GET …/shopee/orders/{orderSn}/shipping-document` → `application/pdf` (AWB 100×150 mm) | Nhận dạng byte; lỗi JSON thì đọc lại để hiện `message` của BE. Xem trước bằng `printing` (vẽ trang thành ảnh), Chia sẻ PDF (`Printing.sharePdf`: lưu file tạm rồi mở bảng chia sẻ, mở được bằng trình xem PDF của máy), In (`Printing.layoutPdf`). Không thêm gói mới |
| M-21 Hủy đơn, yêu cầu hủy, tiền về (Shopee) | `POST …/{orderSn}/cancel` `{ cancelReason: OUT_OF_STOCK \| UNDELIVERABLE_AREA \| CUSTOMER_REQUEST }` → `{ orderSn, canceled }`; `POST …/{orderSn}/handle-cancellation` `{ operation: ACCEPT \| REJECT }` → `{ orderSn, success }`; `GET …/{orderSn}/escrow` → `EscrowDetail { escrowAmount, buyerTotalAmount, orderOriginalPrice, shopeeShippingRebate, commissionFee, serviceFee, sellerTransactionFee, reverseShippingFee, sellerReturnRefund, buyerPaymentMethod }` | `canceled` / `success` = `false` → "Shopee không chấp nhận…" (như web). Doanh thu dự kiến = `max(0, escrowAmount)` |
| M-21 Đơn TikTok | `GET /api/v1/tiktok/orders/{orderId}` → `List<TiktokOrderDetailResponse>` (lấy phần tử đầu; rỗng → "Không tìm thấy đơn trên sàn.") | Chỉ xem + Đồng bộ đơn (như web). Lỗi thì vẫn hiện dữ liệu từ danh sách kèm banner + Thử lại. Chưa làm: giao hàng / hủy / tiền về TikTok |
| M-20 Trả hàng & hoàn tiền (Shopee, như web `ReturnHubDemo`) | `GET …/shopee/returns/enriched?pageNo=1&pageSize=20&status=` → `{ returnList: ShopeeReturn[], more, total }`; `GET …/shopee/returns/{returnSn}` | `ShopeeReturn` camelCase, giờ giây epoch (`createTime`, `updateTime`, `dueDate`, `disputeDueDate`…). Lọc trạng thái ở BE; giai đoạn, hạn, tìm kiếm tính ở app như web (`getReturnMeta`, `getDueBadge`). App 20 / trang (web 50) vì BE gọi thêm chi tiết từng yêu cầu |
| M-23 Chấp nhận, đề xuất | `POST …/returns/{returnSn}/confirm` → `{ confirmed }`; `POST …/offer` `{ offerAmount (số nguyên VND), offerReason }` → `{ offered }` | `false` → "Shopee không chấp nhận…" |
| M-23 Khiếu nại kèm ảnh | `GET …/dispute-reasons` → `[{ reasonId, reasonText, … }]` (bỏ id 0); `POST …/returns/convert-image` multipart `file` + `returnSn` → `{ url, thumbnail }`; `POST …/dispute` `{ disputeReasonId, disputeTextReason, email, proofImages: [url] }` → `{ disputed }`; `POST …/upload-proof` `{ description, photos: [{ url, thumbnail }] }` → `{ uploaded }`; `GET …/proof` | Luồng như web (convert-image từng ảnh rồi dispute). `upload-proof` app gọi thêm sau dispute, web không gọi |
| M-23 Kiểm hàng hoàn kho | `GET /api/v1/returns?page&size=100&sort=id,desc` → `Page<ReturnDetailDto>` (snake_case: `id, external_return_id, platform, return_type, status, inspection_result, restocked, video_evidence_url, items[{ sku_id, item_name, quantity_returned, quantity_inspected }]`); `GET /api/v1/returns/{id}`; `POST /api/v1/returns/{id}/inspection` `{ result: MATCHED\|DAMAGED\|SWAPPED\|MISSING_ITEMS, video_evidence_url? }` | API không lọc theo mã hoàn nên đọc hết các trang (như web), giữ `SHOPEE` + `PHYSICAL_RETURN`. BE không giới hạn role |
| ~~M-21 cũ: đơn hợp nhất~~ (đã bỏ ở PR 9) | App **không còn gọi** `GET /api/v1/orders`, `GET /api/v1/orders/{id}`, `PATCH /api/v1/orders/{id}/status` | M-10 và Hộp thư chuyển sang đơn sàn của M-20. Xem USER_FLOWS (F-S2) |
| T-10 Kết nối sàn | `GET /api/v1/marketplace-connections/{shopee,tiktok-shop}`, `POST …/authorization`, `POST …/callback`, `POST …/disconnect`, `PATCH …/shopee/settings` | Kết nối qua OAuth (xem "Cách thử OAuth T-10"), ngắt kết nối, công tắc tự nhập Shopee. TikTok chưa có API settings: thay công tắc bằng dòng "Tự nhập sau khi kết nối" + chip "Sắp có" (BE tự nhập ngay sau khi kết nối). Staff không thấy nút Kết nối / Ngắt kết nối |
| M-10 Tổng quan (PR 9, ưu tiên việc cần làm) | Không có API riêng: dùng lại lời gọi của màn gốc. Khối 1 `GET /tenants/me`, `GET /users/me`; khối 2 trang đầu `…/shopee/orders/page` (`statusCounts`: `READY_TO_SHIP`, `IN_CANCEL`), `…/shopee/returns/enriched`, `GET /api/v1/inventory`; khối 3 `GET /ai/calendar?year&month` (tháng này, cần thì tháng sau); khối 4 `GET /ai/insights/sales?periodDays=7\|30\|90` (+ `?from=&to=` ô hôm nay, chỉ Admin); khối 5 `GET /ai/insights/health` | Mở màn đích (M-20, Trả hàng, Tồn kho, M-71, M-70) không gọi lại vì chung provider. Manager: khối 4 chỉ đọc `units` (top bán chạy theo số lượng), không hiện số tiền. Xem "M-10 doanh thu (BE `ae83b09`)" bên dưới |
| C-10 / C-11 Storefront (khách) | `GET /api/v1/products/public/by-subdomain/{subdomain}`, `…/{subdomain}/{productId}` (catalog-service, không cần đăng nhập) | Xem "Storefront công khai (BE `ae83b09`)" bên dưới |
| C-00 Cửa hàng của bạn (khách dùng chung mọi cửa hàng) | `GET /api/v1/loyalty/me/shops`, `GET /api/v1/tenants/public/by-subdomain/{subdomain}`, `POST /api/v1/auth/switch-shop` | Xem "Khách dùng chung mọi cửa hàng (V37)" bên dưới |
| M-70 Sức khỏe gian hàng | `GET /api/v1/ai/insights/health` → `ShopHealthInsightsResponse { updatedAt, totalDueSoon, shopee { state, unavailableReason, quarterLabel, weekLabel, penaltyPoints, penaltyEvents[{ referenceId, label, points, issueTimeEpochSec }], ongoingPunishments[], lsr, nfr: { currentPeriod, lastPeriod, targetValue, targetComparator, affectedCount }, dueSoon, lateOrdersCount }, tiktok { state, connected, windowLabel, checkedOrders, estimatedLdr, lateDispatchCount, sfcrState, estimatedSfcr, sfcrOrders, collectionDelayState, collectionDelayRate, lateCollectionCount, dueSoon } }` | `TENANT_ADMIN`, `MANAGER`. Shopee dùng được khi `state = AVAILABLE`; TikTok khi `connected` và `state ≠ UNAVAILABLE`; SFCR / trễ nhận hàng chỉ khi `…State = ESTIMATED`. `overallRating` của Shopee web không dùng nên app cũng bỏ |
| M-71 Lịch tháng | `GET /api/v1/ai/calendar/month?year&month` → `CalendarMonthResponse { seasonNotes[], events[CalendarEventItem { eventKey, id, templateKey, source: platform\|shop\|marketplace_live, name, platform: SHOPEE\|TIKTOK_SHOP\|BOTH, eventType, startDate, endDate (LocalDate), discountPercent, expectedUpliftPct, effectiveUpliftPct, prediction { predictedUpliftPct, confidence, source, sampleEventCount, sampleEventNames, baselineDailyUnits, estimatedDailyUnits }, appliesTo, skuIds, details, decision, isPast, isOngoing }] }` | `TENANT_ADMIN`, `MANAGER`. Ngày là ngày lịch giờ Việt Nam, app không đổi múi giờ |
| M-71 Quyết định mốc sàn | `PUT /api/v1/ai/calendar/decisions/{templateKey}` `{ decision: JOIN\|SKIP, expectedUpliftPct (0–500, null = tự động), notes }`; `DELETE …/decisions/{templateKey}` | `templateKey` được mã hóa URL |
| M-71 Sự kiện shop | `POST /api/v1/ai/calendar/events`, `PUT …/events/{id}` `UpsertShopEventRequest { name (≤ 100), platform, eventType, startDate, endDate, discountPercent (0–100), expectedUpliftPct (0–500), appliesTo: ALL\|SKU, skuIds, details }`; `DELETE …/events/{id}` | Body như web (`eventType` luôn tiếng Việt). BE chặn SKU không thuộc cửa hàng (`INVALID_SKU_IDS`), lỗi hiện nguyên message trong form |
| M-71 Hiệu quả thực tế | `GET /api/v1/ai/calendar/events/{eventKey}/impact` → `EventImpactResponse { state: AVAILABLE\|INSUFFICIENT_BASELINE, baselineQuality, baselineDays, eventRevenue, eventOrders, eventUnits, eventDailyRevenue, baselineDailyRevenue, revenueUpliftPct, ordersUpliftPct, topSkus[{ skuId, skuCode, name, units, revenue }] }` | Chỉ gọi với sự kiện đã qua / đang diễn ra, không phải khuyến mãi đang chạy trên sàn (như web). Manager: ẩn mọi số tiền |
| M-51 Dự báo AI | `GET /api/v1/ai/forecast/{skuId}?from=<hôm nay>&days=14` | BE lọc và sắp xếp; app vẫn sắp xếp, chỉ lấy từ hôm nay, tối đa 7 ngày; dòng không đọc được ngày bị bỏ. Danh sách SKU để chọn lấy từ tồn kho (M-40). Chỉ gói Pro (403 `FEATURE_NOT_AVAILABLE`) |
| M-40 Tồn kho | `GET /api/v1/inventory`, `POST /api/v1/inventory/{skuId}/adjust` | Đọc thẳng `InventoryItemDto` (mã SKU, tên sản phẩm, `availableQuantity`, đủ SKU kể cả tồn 0), giữ thứ tự BE. Tên biến thể ghép từ danh sách sản phẩm (dùng chung M-30). Dòng tồn không khớp SKU: BE trả `SKU-<id>` / "Unknown Product". Nhãn tồn ở M-30, M-31 hiện lại |
| T-20 Nhân viên | `GET /api/v1/users`, `PATCH /api/v1/users/{id}/status` | Danh sách (chủ cửa hàng và role `MANAGER`, giữ `STAFF` cũ), khóa / mở khóa. App chặn chủ cửa hàng tự khóa (BE không chặn). `POST /api/v1/users` (mật khẩu tạm) không còn nút từ PR 8 vì web đã bỏ với chủ cửa hàng |
| T-20 Lời mời | `GET /api/v1/users/invitations`, `POST /api/v1/users/invitations { email, role: "MANAGER" }`, `DELETE /api/v1/users/invitations/{id}` → `ManagerInvitationResponse { id, invitedEmail, status: PENDING\|ACCEPTED\|CANCELLED\|DECLINED\|EXPIRED, expiresAt, createdAt, … }` (camelCase) | Chỉ `TENANT_ADMIN`. Email gửi chữ thường. Lỗi: 404 `USER_NOT_FOUND`, 400 `USER_ALREADY_IN_TENANT` / `USER_NOT_MANAGER`, 409 `INVITATION_ALREADY_PENDING`, 400 `INVITATION_NOT_PENDING` (thu hồi), hiện nguyên message. Hạn 7 ngày; PENDING quá `expiresAt` app hiện Đã hết hạn |
| A-06 Lời mời của bạn | `GET /api/v1/users/me/invitations` → `ManagerInvitationResponse[] { id, tenantId, companyName, subdomain, invitedEmail, status, invitedBy (id), expiresAt, respondedAt, createdAt }`; `POST …/me/invitations/{id}/accept` → `AuthResponse` (snake_case như login, token mới mang `tenant_id`); `POST …/me/invitations/{id}/decline` → `ManagerInvitationResponse`; "Tôi đã nhận lời mời trên web": `POST /api/v1/auth/refresh` | Mọi tài khoản đã đăng nhập (Manager chưa có cửa hàng dùng được). App kiểm `user_info.id` của phiên mới trùng tài khoản đang dùng (như web). BE không trả tên người mời. Refresh: token mới có `tenantId` thì vào trang chủ Manager (như web 15/12), chưa có thì báo và ở lại; refresh bị từ chối thì đăng xuất |
| M-80 Voucher Shopee | `GET /api/v1/marketplace-connections/shopee/vouchers?status=all\|ongoing\|upcoming\|expired`, `GET …/{voucherId}`, `POST …` `CreateShopeeVoucherRequest { voucherName, voucherCode, rewardType: 1 (số tiền)\|2 (%), percentage, maxPrice, discountAmount, minBasketPrice, usageQuantity, visibility: public\|private, startTime, endTime (ISO UTC) }`, `POST …/{voucherId}/end` → `ShopeeVoucherDto { voucherId, voucherCode, voucherName, rewardType, usageQuantity, currentUsage, minBasketPrice, discountAmount, percentage, maxPrice, startTime, endTime, status, privateVoucher, smartomniLoyalty }` | Tenant Admin, Manager. Body như web: chỉ gửi trường của loại giảm đang chọn, trường tùy chọn trống thì bỏ. BE kiểm mã `^[A-Za-z0-9]{1,5}$` (400 `INVALID_SHOPEE_VOUCHER`) |
| M-80 Voucher TikTok | `GET /api/v1/tiktok/vouchers`, `POST /api/v1/tiktok/vouchers/sync` → `TiktokVoucherDto[] { id, tiktokVoucherId, voucherCode, title, discountType: PERCENT_OFF\|…, discountValue, maxDiscountAmount, minOrderAmount, usageLimit, redeemedCount, startTime, endTime, status }` | Tenant Admin, Manager. `POST /api/v1/tiktok/vouchers` (cấp mã cho một khách) không dùng, web cũng không |
| M-82 Khách hàng | `GET /api/v1/loyalty/customers?q=&earned=true&page=&size=20` → `LoyaltyMemberDto.Page { content[], page, size, totalElements, totalPages, summary { members, earned, consented } }`; mỗi khách `{ customerId, memberCode, fullName, email, phone, emailVerified, contactConsent, joinedAt, totalPoints, tier, claimedOrders, totalSpent, lastClaimedAt }` | Thật. Tenant Admin, Manager. `summary` là số cả cửa hàng (không theo ô tìm). `earned=true`: chỉ khách đã tích điểm. Email / SĐT BE đã che khi `contactConsent=false` và không tìm được: app hiện nguyên văn. Tìm debounce 400 ms, size tối đa 100 |
| M-83 Chi tiết khách | `GET /api/v1/loyalty/customers/{id}` → `Detail { customer, orders[] { orderId, platform, platformOrderId, amount, points, claimedAt }, spendByPlatform[] { platform, orders, amount }, vouchers[] (LoyaltyRewardRequestDto) }` | Thật. Tenant Admin, Manager |
| M-51 Chất lượng mô hình | `GET /api/v1/ai/forecast/summary` → `ForecastSummaryResponse { hasActiveModel, stale, staleThresholdDays, modelVersionId, versionNumber, algorithm, status, trainedAt, rmse, mae, wape, accuracyPct, baselineRmse, baselineMae, baselineWape, rmseImprovementPct, trainingRows, skuCount, historyDays, featureImportance[] { feature, importance }, backtestSeries[] { date, actual, predicted, baseline }, latestAttempt { modelVersionId, versionNumber, status, rollbackReason, rmse, baselineRmse, trainedAt } }`; `POST /api/v1/ai/forecast/run` → `ForecastRunResponse { activated, rollbackReason, versionNumber, … }` | Thật. Tenant Admin, Manager. `wape` và `accuracyPct` đã là % (`accuracyPct = 100 − wape`). App không hiện `accuracyPct` (dữ liệu thưa dễ ra 0%); ô đầu là "Giảm sai số so với cơ sở" = `(baselineWape − wape) / baselineWape × 100` (1 số lẻ, `baselineWape <= 0` → "—"), `wape > 100` thì thêm chú thích dữ liệu bán còn thưa. `latestAttempt.status = ROLLED_BACK` → dòng rollback, lý do là mã (`WORSE_THAN_BASELINE`, `WORSE_THAN_ACTIVE`, `MISSING_RMSE`, `SUPERSEDED_BY_NEWER_MODEL`), app đổi sang chữ. Huấn luyện lại chờ 70 giây; 502/504/hết giờ → "Máy chủ vẫn đang huấn luyện, xem lại sau ít phút". Sau khi chạy app hiện chữ của app theo `activated` (không dùng `message` BE, vì BE trả câu không dấu): `true` → "Đã huấn luyện và bật mô hình dự báo mới.", `false` → "Mô hình mới chưa tốt hơn nên vẫn giữ mô hình cũ." (+ "Lý do: …" nếu có `rollbackReason`). Dự báo SKU có `modelVersionId` → "Nguồn: mô hình ML v…", `null` → "Nguồn: tốc độ bán" |
| M-81 Yêu cầu voucher | `GET /api/v1/loyalty/reward-requests` → `LoyaltyRewardRequestDto[] { id, campaignName, platform (chữ thường: shopee\|tiktok_shop), shopName, discountPercent, customerId, status, code, failureReason, requestedAt, issuedAt }` | Tenant Admin, Manager. BE không trả tên khách, app hiện "Khách #id" như web |
| T-70 Đối soát TikTok | `GET /api/v1/tiktok/finance/settlements?fromDate&toDate (giây epoch)&pageSize=20&pageToken` → `{ settlements[{ statementId, statementTime (giây), settlementAmount, currency, status, paidTime }], nextPageToken, total, estimated, source, totals { orderCount, totalAmount, … } }`; `GET …/finance/escrow/{orderId}` → `TiktokEscrowDetail`; `POST …/finance/sync?fromDate&toDate` → `{ settledSynced, unsettledSynced, failed }` | BE cho `TENANT_ADMIN`, `MANAGER`; app chỉ mở cho Tenant Admin như web. DTO finance là camelCase. `409 TIKTOK_NOT_CONNECTED` → nút kết nối |
| C-20 Điểm & hạng (khách) | `GET /api/v1/loyalty/me` (có `platforms[]`), `GET /api/v1/loyalty/me/claims`, `GET /api/v1/loyalty/me/vouchers`, `POST /api/v1/loyalty/me/reward-requests` | Chỉ role `CUSTOMER`. Xem "Mốc hạng theo sàn (BE `ae83b09`)" bên dưới |
| C-20 / C-30 Xác minh email khách (thật) | `POST /api/v1/users/me/email-verification`, `POST /api/v1/users/me/email-verification/confirm`, `PUT /api/v1/loyalty/me/consent` | Xem "Xác minh email và mã thành viên (BE V39)" bên dưới |
| T-30 Mốc hạng theo sàn (chỉ Tenant Admin) | `GET`/`PUT /api/v1/loyalty/tiers`, `GET /api/v1/tiktok/vouchers/batches` | Xem "Mốc hạng theo sàn (BE `ae83b09`)" bên dưới |
| T-40 Gói dịch vụ (chỉ Tenant Admin) | `GET /api/v1/tenants/subscription/status`, `GET …/invoices`, `POST …/checkout`, `GET …/orders/{orderCode}/status` | Thẻ gói theo `/status` (tên, trạng thái, hạn, số ngày còn lại); hóa đơn theo `/invoices`. Nút Thanh toán / Nâng cấp PRO chỉ khi `FREE`, `EXPIRED` hoặc `canRenewEarly`: sheet VietQR (ảnh `qrUrl`, STK, ngân hàng, chủ TK, nội dung, số tiền, đếm ngược `expiresAt`), hỏi trạng thái đơn mỗi 5 giây khi sheet mở; `PAID` → đóng sheet, tải lại `/status`, `/invoices`, `tenants/me`. Hạn mức và mức đã dùng vẫn mẫu (P3). `simulate-pay` chỉ bản dev (P1). Xem "Gói dịch vụ: P1–P7" |

### 🆕 Thay đổi ở `e808fca` (app đã xử lý, nhánh `fix/be-e808fca`)

Đọc code BE (`V29__rename_staff_role_to_manager.sql`, `JwtAuthenticationFilter`, `UserServiceImpl`, `LoyaltyClaimService`, `LoyaltyCustomerService`, `LoyaltyTierCalculator`, `ClaimPointsRequest`), chưa chạy với BE thật.

| Thay đổi | BE | App |
|---|---|---|
| B14 vai trò đổi qua lại: `STAFF` → `MANAGER` | `d26b2b8` (V29) đổi lại `user_role` staff → manager, lời mời chỉ còn `MANAGER`. Tạo user role `STAFF` → 400 `INVALID_ROLE`. JWT cũ mang `STAFF` → 401 `TOKEN_REVOKED` (interceptor tự refresh, token mới mang `MANAGER`). 403 nhân viên chưa thuộc cửa hàng đổi mã thành `MANAGER_NO_TENANT` | T-20 gửi `role: "MANAGER"`; danh sách hiện `TENANT_ADMIN`/`ADMIN`/`MANAGER`/`STAFF` (giữ `STAFF` để an toàn). `UserRole.fromBackend`: `MANAGER` và `STAFF` đều là nhân viên. `MANAGER_NO_TENANT` và `STAFF_NO_TENANT` cùng hiện "Tài khoản nhân viên chưa thuộc cửa hàng nào. Liên hệ chủ cửa hàng."; chặn ở A-02 áp dụng cho cả hai role. Mock đổi sang `MANAGER` |
| Hạng Silver → Gold | `LoyaltyTierCalculator`: Standard < 500, Gold ≥ 500, Platinum ≥ 1.000, Diamond ≥ 1.500. Shop cấu hình mốc theo sàn thì `tier`/`nextTier` là tên mốc (`applyConfiguredTiers`) | `LoyaltyTier.gold`; C-20 hiện **đúng** chuỗi `tier`, `nextTier`, `pointsToNextTier` BE trả, chỉ tự tính khi thiếu `tier`. Tên lạ thì màu huy hiệu theo hạng chuẩn của số điểm. `"Silver"` (BE cũ) vẫn đọc là Gold |
| L2 đã sửa: claim bằng mã đơn trên sàn | `084b908`: `POST /api/v1/loyalty/claims` `{ "platformOrderId": "...", "platform": "shopee"\|"tiktok_shop" }` (`platform` tùy chọn, không phân biệt hoa thường, nhận cả `tiktok`; giá trị khác → 400 `INVALID_PLATFORM`) → 201 `LoyaltyClaimDto`. Lỗi: 404 `ORDER_NOT_FOUND`, 400 `ORDER_NOT_COMPLETED`, 400 `ORDER_NOT_ELIGIBLE_YET` (message có "(eligible from YYYY-MM-DD)", lịch Việt Nam), 400 `ORDER_HAS_APPROVED_RETURN`, 400 `ORDER_AMOUNT_TOO_LOW`, 409 `ORDER_ALREADY_CLAIMED`, 409 `PLATFORM_REQUIRED`, 409 `ORDER_SYNCING` (đang lấy đơn từ TikTok), 429 `TOO_MANY_CLAIM_ATTEMPTS` (10 mã không tồn tại / giờ, không có thời gian chờ) | C-30 gọi BE thật, gửi `platform` theo sàn khách chọn (`SHOPEE`/`TIKTOK_SHOP`), bỏ `SoMockBanner`. 7 mã lỗi chính → câu tiếng Việt (arb); ngày đủ điều kiện đọc từ message hoặc body. Mã khác → câu chung "Không claim được đơn này…". Thành công: báo +điểm, đọc lại `/me` để hiện điểm cũ → mới, tải lại C-20. Bản mock giữ quy tắc 15 ngày ở `LoyaltyRules` |
| L1 đã chốt | `specs/customer-loyalty-tiers.md` (2026-11-27): ví điểm chung mọi sàn, mốc và % riêng theo sàn (mỗi mốc = một `loyalty_reward_campaigns` của connection), khách bấm **Nhận voucher** ở mốc đã đạt, mỗi mốc một lần, không trừ điểm | **Chưa làm** (milestones trong `/me`, `reward-requests`, màn cấu hình mốc, storefront). Xem USER_FLOWS mục voucher |

### 🆕 Thay đổi ở `9558375` (app đã xử lý; phần role đã đổi lại ở `e808fca`, xem B14 ở trên)

Đọc code BE, chưa chạy với BE thật.

| Thay đổi | BE `9558375` | App |
|---|---|---|
| Bỏ role `MANAGER` | Migration V21 đổi `users.role` manager → staff, lời mời chỉ còn `STAFF`; `POST /api/v1/users` với role `MANAGER` trả 400 `INVALID_ROLE`. JWT cũ mang `MANAGER` bị 401 `TOKEN_REVOKED`; refresh đọc role từ DB nên token mới mang `STAFF` | T-20 thêm nhân viên gửi `role: "STAFF"`, danh sách bỏ `MANAGER`. `UserRole.fromBackend` vẫn nhận `MANAGER` (JWT cũ) và coi là nhân viên. Mock đổi sang `STAFF` |
| 401 có mã | `JwtAuthenticationFilter`: token hết hạn → 401 `TOKEN_EXPIRED` (trước là 403 body rỗng), bị thu hồi → 401 `TOKEN_REVOKED`, thiếu / sai token → 401 `UNAUTHORIZED` (`JsonAuthenticationEntryPoint`) | `TOKEN_EXPIRED`, `UNAUTHORIZED`: refresh rồi gọi lại; refresh thất bại → về đăng nhập, câu "hết hạn" (không phải "bị thu hồi"). Logic cũ đã đúng, chỉ thêm test. Vẫn refresh trước hạn theo `exp` |
| 403 `STAFF_NO_TENANT` | Nhân viên chưa thuộc cửa hàng (`tenantId` null) vẫn đăng nhập được, nhưng mọi API ngoài `/users/me*` và `/auth/*` trả 403 `STAFF_NO_TENANT` | Từ PR 8 (Phase 6): Manager `tenant_id` null **vào app** nhưng router chỉ cho ở A-06 "Lời mời của bạn" (chỉ gọi `/users/me/invitations*`), như web. Trước đó app chặn ở A-02. API trả 403 này thì vẫn hiện "Tài khoản nhân viên chưa thuộc cửa hàng nào. Liên hệ chủ cửa hàng." |

### ✅ BE đã sửa ở `3eb89ec` (trước đây trong bảng lỗi gửi BE)

Mã C2–C8, B4, B5 theo `TAILIEU_SUA_LOI_SHOPEE_VA_NEN_TANG.md` của BE. Đọc code BE, chưa chạy với BE thật.

| Mã | Lỗi cũ | BE `3eb89ec` | App |
|---|---|---|---|
| C4 | M-30 N+1: mỗi sản phẩm một lần gọi `/{id}/skus` | `GET /api/v1/products/skus?productIds=1,2,3` → `List<ProductSku>` (lọc tenant) | Đã dùng: 1 request cho cả danh sách |
| C2, C8 | M-21 không có sản phẩm của đơn | `GET /api/v1/orders/{id}` → `OrderDetailDto` kèm `items: [OrderItemDto { id, skuId, skuCode, productName, quantity, unitPrice, subtotal, imageUrl }]` | Đã dùng (xem dòng lỗi mới về `skuCode`/`productName`) |
| C5, C8 | M-40 thiếu SKU chưa đặt tồn, thiếu tên | `Page<InventoryItemDto> { skuId, skuCode, productName, quantityOnHand, reservedQuantity, availableQuantity }`, đủ SKU (tồn 0), sắp theo `skuId` | Đã dùng; bỏ `sort` |
| C6 | M-51 trả ngày đã qua, không sắp xếp | `?from=yyyy-MM-dd&days=`, `ORDER BY forecast_date ASC`, mặc định từ hôm nay | Đã dùng `from=<hôm nay>&days=14` |
| - | A-05 khách không gắn cửa hàng | `register` gắn theo `subdomain` (hoặc `tenant_id`); sai mã 404 `STORE_NOT_FOUND`, cửa hàng khóa 403 `TENANT_LOCKED` | Đã dùng |
| - | A-05 tra mã cửa hàng trả 404 | `c9caf20` thêm RLS cho đọc công khai tenant | Chưa chạy lại; ô mã vẫn chỉ kiểm định dạng khi dùng BE thật |
| B4 | App Key luôn 400 | Endpoint `POST /api/v1/marketplace-connections` đánh dấu `@Deprecated`, thông báo chỉ sang OAuth | Đã bỏ form App Key (cả mock) |
| C7 | Không có `autoImportProducts` | `ShopeeConnectionDto.autoImportProducts` + `PATCH /api/v1/marketplace-connections/shopee/settings` `{ auto_import_products }` | Đã dùng cho Shopee; TikTok vẫn mẫu |
| B5 | OAuth không quay về app | `POST /api/v1/marketplace-connections/shopee/authorization` nhận `redirect_uri` (whitelist `smartomni://*`, localhost, `*.smartomni.vn`) → `authorizationUrl` | Đã dùng: `redirect_uri = smartomni://oauth/shopee` |

### ✅ BE đã sửa ở `4cae7a2` (trước đây trong bảng lỗi gửi BE)

Đọc code BE, chưa chạy với BE thật. Kế hoạch sửa của BE: `specs/A1…A5` trong repo BE.

| Mã | Lỗi cũ | BE `4cae7a2` | Ảnh hưởng tới app |
|---|---|---|---|
| A1 | Khóa user xóa refresh token theo mẫu `…<id>*` (xóa nhầm user khác) | `UserRefreshTokenRevoker` xóa đúng 2 key của user đó; dùng cho cả khóa và đổi quyền | Không cần sửa app |
| A2 | Nhân viên bị khóa vẫn dùng access token cũ tới 24 giờ | JWT mang `tokenVersion`; `JwtAuthenticationFilter` so với Redis ở mọi service. Khóa / đổi quyền tăng phiên bản → 401 `TOKEN_REVOKED` ngay request kế tiếp | App báo "Phiên đăng nhập đã bị thu hồi…" (xem "Hành vi mới") |
| A3 | `adjust`/`restock` không lọc tenant, tự tạo dòng cho SKU bất kỳ | Tìm theo tenant + SKU; chỉ tạo dòng tồn khi SKU thuộc đúng tenant (sai → 404) | SKU chưa có dòng tồn vẫn đặt tồn được ngay |
| A4 | `updateStatus`, `createReturnRequest` không lọc tenant | `findByIdAndTenantId`; đơn / hoàn trả của tenant khác → 404 | Không cần sửa app |
| A5 | Không chặn chuyển trạng thái đơn sai | Nhân viên chỉ được `PENDING → TO_SHIP`, sai thì 409 `INVALID_ORDER_STATUS_TRANSITION`; webhook sàn có luật riêng | App vẫn giữ chặn ở repository (không gửi request sai) |
| Mã lỗi | Body lỗi không có mã | `ApiResponse` có thêm `code` (`VALIDATION_ERROR`, `UNAUTHORIZED`, `INTERNAL_ERROR` và mã của từng `BusinessException`). Lỗi 500 không còn lộ nội dung exception | App đọc `code` vào `ApiException.code` |

### 🆕 Hành vi mới ở `4cae7a2` (app đã xử lý)

| Màn | API | BE trả | App |
|---|---|---|---|
| Mọi màn cần đăng nhập | mọi API | 401 `{ code: "TOKEN_REVOKED", message: "Phiên đăng nhập đã bị thu hồi" }` khi tài khoản bị khóa hoặc đổi quyền; refresh token cũng bị thu hồi nên `refresh` trả 401 `INVALID_TOKEN` | Refresh thất bại sau `TOKEN_REVOKED` → đăng xuất, màn đăng nhập hiện "Phiên đăng nhập đã bị thu hồi (tài khoản bị khóa hoặc đổi quyền). Vui lòng đăng nhập lại." Hết phiên khác giữ câu cũ. Giới hạn: refresh trước hạn (token sắp hết `exp`) không thấy `TOKEN_REVOKED` nên vẫn báo "hết hạn" |
| M-51 Dự báo AI | `GET /api/v1/ai/forecast/{skuId}` | 403 `{ code: "FEATURE_NOT_AVAILABLE", message: "Tính năng AI chỉ khả dụng cho gói Pro." }` khi cửa hàng không ở gói PRO (`AiSubscriptionPlanFilter`) | Biết trước gói qua `planType` của `tenants/me` (khác `PRO`) → hiện ngay "Dự báo AI chỉ có ở gói Pro", không mở sheet chọn SKU, không gọi dự báo. Chưa biết gói → gọi như thường, gặp 403 này thì hiện cùng trạng thái kèm message BE, không có "Thử lại" |

### M-10 doanh thu (BE `ae83b09`)

Đối chiếu `SalesInsightsController`, `SalesInsightsService`, `dto/insights/SalesInsightsResponse` (đọc code, chưa chạy với BE thật).

- `GET /api/v1/ai/insights/sales`, role `TENANT_ADMIN` hoặc `MANAGER`, cửa hàng lấy từ JWT. Query `periodDays` (mặc định 7; chỉ nhận 7/30/60/90/180/365/730/1095, khác → 400 `INVALID_PERIOD`) hoặc `from` + `to` (Instant, `to` > `from`, thiếu một → 400 `INVALID_DATE_RANGE`). App chỉ gửi `periodDays` = 7 / 30 / 90.
- Ô "Doanh thu hôm nay" (thẻ kính M-10 Admin): `?from=<00:00 hôm nay giờ Việt Nam>&to=<bây giờ>`, gửi Instant UTC (vd. `from=2026-11-28T17:00:00.000Z`), lấy `totalSales`. Provider riêng (`todayRevenueProvider`): lỗi chỉ hiện "—" + "Không tải được" ở ô đó. Đúng 00:00 thì app đẩy `to` thêm 1 giây vì BE đòi `to` > `from`.
- Kỳ tính theo giờ Việt Nam, kết thúc hôm nay. `chart`: 7 ngày → 7 điểm nhãn `dd`; 30 / 90 ngày → 6 nhóm nhãn `dd/MM–dd/MM`. App ghi "Doanh thu theo ngày" nhưng kỳ dài là theo nhóm ngày.
- Response (camelCase): `periodDays`, `periodLabel`, `timezone`, `currency`, `generatedAt`, `earliestOrderAt`, `latestOrderAt`, `totalSales`, `totalOrders`, `totalRefunds`, `shopee` / `tiktok` {`connected`, `shopName`, `sales`, `orders`, `aov`, `refunds`, `cancelRate` (phần trăm, 12.5 = 12,5%), `trendPct` (phần trăm, **`null`** khi kỳ trước không có doanh thu), `orderSeries[{label, count}]`, `deductions{platformFees, sellerShippingCost, buyerRefunds, reverseShippingFee, otherAdjustments, totalDeductions, receivedEstimate, estimated, snapshotCoverageCount}`, `products[{skuId, sku, name, units, sales, mapped}]` (tối đa 10/sàn), `unmappedSkuUnits`, `unmappedSkuSales`}, `chart[{label, shopeeSales, tiktokSales}]`.
- Chưa có ảnh chụp phí từ sàn (`snapshotCoverageCount = 0`): BE để **`null`** `platformFees`, `sellerShippingCost`, `reverseShippingFee`, `otherAdjustments` và `estimated = true`. App giữ `null` → "—", không coi là 0; số tiền dự kiến nhận ghi "(ước tính)" khi `estimated`.
- Doanh thu / số đơn của BE bỏ đơn `pending` và `cancelled`; `aov` tổng không có, app tự tính `totalSales / totalOrders` (không có đơn → "—").
- Top 5 ở app: gộp `products` hai sàn (cùng `skuId` thì cộng), xếp theo `sales`. `mapped = false` → "chưa liên kết SKU". BE đã tách dòng không nhận ra được sang `unmappedSkuUnits/Sales` (app chưa hiện).
- PR 9: bỏ các ô đếm từ `/orders`. "Đơn chờ chuẩn bị" / "Yêu cầu hủy" lấy từ `statusCounts` của trang đầu đơn Shopee (đúng cho mọi trang); "Trả hàng chờ phản hồi" đếm trên trang đầu danh sách trả hàng (còn trang sau thì "N+"). Manager gọi `/ai/insights/sales?periodDays=` chỉ để xếp top bán chạy theo `units`; không gọi ô hôm nay.
- Chưa có: API cảnh báo AI (`/api/v1/ai/alerts`) → nhóm "Cảnh báo AI" là dòng tắt "Sắp có".

### BE mới có, app chưa dùng

- `3eb89ec`: `POST /api/v1/orders` (`CreateManualOrderRequest`, `source = MANUAL`) tạo đơn để thử ở môi trường dev; `POST /api/v1/returns/{id}/inspection` (kho kiểm hàng hoàn trước khi nhập lại kho); lời mời nhân viên `POST/GET /api/v1/users/invitations`, `DELETE /api/v1/users/invitations/{id}`, `GET /api/v1/users/me/invitations`, `POST /api/v1/users/me/invitations/{id}/accept` (người nhận thành role `STAFF`); OAuth và cài đặt Shopee ở trên (B5, C7).
- `POST /api/v1/tiktok/connect` (`TiktokConnectController`), body `TiktokConnectRequest { code, state, error, shopId, shopName }`: nhận kết quả OAuth của TikTok Shop. App chưa dùng.
- `TenantProfileResponse` có thêm `tenantUrl`.

### 🔜 BE đã sửa (`9e7c4da`), app đang nối

Trước `fda1ab2`, các đường dưới đây trả 404 (controller còn ở `/api/...`) hoặc 403 (T-20 chỉ cho `TENANT_OWNER`). Bước nào xong thì dòng đó chuyển lên bảng "Nối được ngay".

| Màn | API BE | Bước |
|---|---|---|
| M-22 In vận đơn | `/api/v1/marketplace-connections/shopee/...` | Để sau buổi review |

### Storefront công khai (BE `ae83b09`)

Đối chiếu `PublicStorefrontController`, `PublicStorefrontCatalogService`, `PublicStorefrontProductDto` và `specs/storefront-public-catalog.md`. Đọc code, chưa chạy với BE thật.

- `GET /api/v1/products/public/by-subdomain/{subdomain}?page=0&size=20&search=&sort=newest|name` → `ApiResponse<Page<PublicStorefrontProductDto>>` (Spring `Page`: `content`, `totalElements`, `totalPages`, `number`, `size` hoặc lồng trong `page`; app đọc bằng `PageResult`). `size` tối đa 50. App dùng `page` + `size=20`, nút "Xem thêm" khi còn trang; chưa dùng `search` / `sort`.
- `GET /api/v1/products/public/by-subdomain/{subdomain}/{productId}` → `PublicStorefrontProductDto`.
- DTO (camelCase, whitelist): `{ id, name, description, imageUrl, variants[{ id, variantName, offers[{ platform ("shopee" / "tiktok_shop"), price, currency, available, url }] }] }`. Không có giá gốc, mã SKU, số tồn. `variantName` trống thì BE ghi `"Standard"` (app không hiện chip phân loại khi chỉ có biến thể này). `available` = còn hàng (chỉ đúng/sai). `url` chỉ http/https, có thể `null`. `imageUrl` có thể `null` (app hiện ô placeholder).
- BE chỉ trả sản phẩm `active` có ít nhất một offer (link có giá, shop `connected`, listing đang bán). Sản phẩm hết hàng **vẫn trả**: app ghi "Hết hàng" ở C-10, C-11 tắt nút mua.
- C-11: nút "Mua trên Shopee / TikTok Shop" theo biến thể đang chọn, mở `offer.url` bằng `url_launcher` (`LaunchMode.externalApplication`); tắt khi `available = false` hoặc `url = null`.
- **Không gắn token** (`ApiPaths.isPublic`, tiền tố `/api/v1/products/public/`): `JwtAuthenticationFilter` vẫn từ chối token hết hạn kể cả ở path `permitAll`. 401 ở path này không làm app refresh / đăng xuất.
- `subdomain`: khi dùng BE thật lấy từ phiên của khách (`user_info.subdomain`, thiếu thì claim `subdomain` của JWT). Đổi cửa hàng ở C-00 là đổi token (switch-shop), nên `subdomain` của phiên luôn là cửa hàng đang xem (L6 đã sửa ở V37). Phiên chưa có cửa hàng thì C-10 hiện `NoShopState`, không gọi API.
- 404 (subdomain sai / không có, cửa hàng không `active`, sản phẩm ẩn / của cửa hàng khác / hết offer) → câu tiếng Việt (arb `storefrontErrStoreNotFound`, `storefrontErrProductNotFound`).
- C-12 Trợ lý đã nối API chat thật (xem bảng "Nối được ngay"). Trợ lý mẫu (chỉ `USE_MOCK=true`) lấy gợi ý từ trang đầu của cùng `StorefrontRepository` với C-10.

### Mốc hạng theo sàn (BE `ae83b09`)

Đối chiếu `specs/customer-loyalty-tiers.md`, `LoyaltyController`, `LoyaltyCustomerService.getMyProfile`, `LoyaltyTierService`, `LoyaltyRewardService`, `dto/loyalty` (`LoyaltyProfileDto`, `LoyaltyTierSetupDto`, `SaveLoyaltyTiersRequest`, `CreateRewardRequest`, `TiktokVoucherBatchDto`) và commit `2fdc516` (lô mã TikTok). Đọc code, chưa chạy với BE thật. JSON camelCase.

**C-20 (role `CUSTOMER`)**
- `GET /api/v1/loyalty/me` thêm `platforms[]`: `{ platform ("shopee" / "tiktok_shop"), connectionId, shopName, currentTier, nextTier, nextTierThreshold, pointsToNextTier, milestones[{ campaignId, name, requiredPoints, discountPercent, reached, availableQuantity, reward{ requestId, status, code, failureReason } | null }] }`. Chỉ có shop đang `connected` và campaign `active`; sàn chưa đặt mốc **không có** trong danh sách (app ghi "Cửa hàng chưa đặt mốc cho sàn này"). `totalPoints` vẫn là một ví chung.
- `POST /api/v1/loyalty/me/reward-requests` `{ campaignId, idempotencyKey }` → 202 `LoyaltyRewardRequestDto` (`pending`). **`idempotencyKey` bắt buộc** (`@NotBlank`; BE đọc dạng UUID, chuỗi khác thì băm thành UUID): app tạo UUID v4 mới mỗi lần bấm. Worker phát mã bất đồng bộ (`pending` → `issued` / `failed`), app đọc lại `/me` mỗi 2 giây, tối đa 10 lần.
- Lỗi POST → câu tiếng Việt (arb `rewardErr*`): `CAMPAIGN_QUOTA_EXHAUSTED` (409) hết voucher; `REWARD_ALREADY_REQUESTED` / `REWARD_RESERVATION_CONFLICT` (409) đã nhận; `INSUFFICIENT_LOYALTY_POINTS` (400) chưa đủ điểm; `CAMPAIGN_INACTIVE` (400) / `CAMPAIGN_NOT_FOUND` (404) mốc đã kết thúc; `CONNECTION_NOT_CONNECTED` (400) shop đã ngắt sàn. `failed` thì BE cho nhận lại (chỉ chặn `pending` / `issued`), app hiện `failureReason` + "Thử lại".
- Đọc đủ 10 lần mà `reward` vẫn `pending`: app dừng đọc, ghi "Đang tạo mã, vui lòng quay lại sau ít phút" + nút "Tải lại" (đọc `/me` một lần), không báo lỗi.
- `GET /api/v1/loyalty/me/vouchers` (`LoyaltyRewardRequestDto`, mới trước cũ) vẫn dùng cho nhóm "Voucher đã nhận": mã của mốc shop đã đóng không còn trong `platforms[]` nhưng vẫn có ở đây.

**T-30 (app chỉ mở cho `TENANT_ADMIN`; BE cho cả `MANAGER`, `ADMIN`)**
- `GET /api/v1/loyalty/tiers` → `[LoyaltyTierSetupDto]`: `{ connectionId, platform, shopName, provisioningMode ("api" Shopee / "import" TikTok), tiers[{ campaignId, name, requiredPoints, discountPercent, tiktokBatchTitle, quantity, availableQuantity, endsAt }], suggested[] }` (một phần tử mỗi shop Shopee / TikTok đang kết nối).
- `PUT /api/v1/loyalty/tiers` `{ connectionId, tiers[{ campaignId?, name, requiredPoints, discountPercent, tiktokBatchTitle? }] }` → `LoyaltyTierSetupDto` của shop đó. Có `campaignId` thì sửa, không có thì tạo; mốc bỏ khỏi danh sách bị đóng (`closed`).
- Quy tắc BE (`validate`), app kiểm tra trước khi gửi: 1–10 mốc; tên 1–60 ký tự, không trùng (không phân biệt hoa thường); điểm > 0, không trùng; % trong (0, 100]; **% phải là số nguyên ở cả hai sàn** (spec ghi "Shopee chỉ % nguyên", nhưng `2fdc516` bắt cả TikTok).
- TikTok (`2fdc516`): mỗi mốc phải gửi `tiktokBatchTitle` = **tiêu đề đúng** của một lô mã đang chạy trên Seller Center (không còn so tên mốc với tiêu đề lô như spec cũ); không hai mốc dùng chung lô; lô phải `PERCENT_OFF` đúng bằng % của mốc; mốc mới cần lô còn mã (`freeCodes ≥ 1`). Số lượng và hạn của mốc lấy theo lô. Danh sách lô: `GET /api/v1/tiktok/vouchers/batches` (integration-service, `TENANT_ADMIN` / `MANAGER`) → `[{ title, discountType, discountValue, maxDiscountAmount, minOrderAmount, startTime, endTime, ongoingCodes, freeCodes }]`.
- Lỗi lưu: 400 `INVALID_TIERS` (message tiếng Anh; câu có "TikTok" → arb `tierSaveErrBatch`, khác → `tierSaveErrGeneric`), 400 `CONNECTION_NOT_CONNECTED` → `tierSaveErrNotConnected`.

### Xác minh email và mã thành viên (BE V39)

Spec BE: `specs/customer-list-and-identity.md` (nhánh `develop`). Cả 3 endpoint đều **thật**.

- `POST /api/v1/users/me/email-verification` (auth-service, body rỗng): gửi mã 6 số về email của khách.
- `POST /api/v1/users/me/email-verification/confirm` `{ "code": "123456" }` (đúng 6 chữ số) → `UserProfileResponse` có `emailVerified: true`. Sai / hết hạn: app hiện nguyên `message` của BE trong sheet.
- `PUT /api/v1/loyalty/me/consent` `{ "granted": true|false }` (role `CUSTOMER`, tenant từ JWT): cho cửa hàng đang xem thấy đủ email/SĐT.
- `GET /api/v1/users/me` thêm `emailVerified`; `GET /api/v1/loyalty/me` thêm `emailVerified`, `memberCode`, `contactConsent`. Thiếu trường (BE cũ) thì app coi là `false` / `null`.
- Khách chưa xác minh: `POST /api/v1/loyalty/claims` và `POST /api/v1/loyalty/me/reward-requests` trả **403 `EMAIL_NOT_VERIFIED`** (kể cả tài khoản tạo trước V39). App đổi thành `EmailNotVerifiedFailure` và mở sheet "Xác minh email" thay vì báo lỗi chung; xác minh xong khách bấm lại.
- App: C-20 hiện thẻ cảnh báo khi `emailVerified == false`; C-40 hiện "Mã thành viên" (sao chép) và công tắc "Cho cửa hàng xem email và SĐT" (lỗi thì trả công tắc về cũ). Nút "Gửi lại mã" khóa 60 giây.

### Khách dùng chung mọi cửa hàng (V37, nhánh `feature/customer-global-account`)

Spec: `docs/specs/customer-global-account-mobile.md`. Một tài khoản khách cho mọi cửa hàng; **access token mang tenant của cửa hàng đang dùng**. Mọi `/api/v1/loyalty/*` (trừ `/me/shops`) đọc tenant từ JWT; app không gửi `X-Tenant-Id`.

- **C-00 danh sách:** `GET /api/v1/loyalty/me/shops` (order-service, camelCase) → `[{ tenantId, subdomain, name, logoUrl, tier, points, locked, joinedAt }]`. Gọi được khi token chưa có tenant. `tier` là tên mốc cửa hàng tự cấu hình, `null` → "Chưa có hạng". `locked = true` → nhãn "Đang tạm khóa", chạm thì báo lỗi, không gọi switch-shop.
- **Xem trước theo mã:** `GET /api/v1/tenants/public/by-subdomain/{subdomain}` (công khai, không gắn token) → `{ subdomain, storeName, logoUrl, status, ... }`. 404 → "Không tìm thấy cửa hàng với mã này."; cửa hàng khóa BE trả 400 (hoặc `status` ≠ `ACTIVE`) → "Cửa hàng này hiện không hoạt động."
- **Tham gia / chuyển cửa hàng:** `POST /api/v1/auth/switch-shop` `{ subdomain }` → `AuthResponse` (token mới mang tenant đó, BE tạo membership nếu chưa có). App ghi cả access và refresh token; các provider đọc theo phiên tự tải lại. Lỗi: `STORE_NOT_FOUND` (404), `TENANT_LOCKED` (403) → giữ cửa hàng cũ. Không còn lỗi "đã tham gia".
- **Mã cửa hàng = subdomain, chữ thường** (`normalizeShopCode`). Giao diện hiện `name`, không hiện mã.
- **Đăng nhập:** `POST /api/v1/auth/login` `{ email, password, subdomain? }`. App lưu `last_shop_subdomain` = `{ email, subdomain }` khi phiên khách có cửa hàng (đăng nhập, switch-shop), xóa khi đăng xuất; chỉ gửi `subdomain` khi email đang nhập trùng email đã lưu (tài khoản chủ cửa hàng / nhân viên trên cùng máy không bị gửi nhầm, BE sẽ trả `INVALID_TENANT`). `STORE_NOT_FOUND` / `TENANT_LOCKED` cho cửa hàng đã lưu → xóa key, đăng nhập lại không kèm `subdomain`.
- **Token chưa có tenant** (khách đăng ký không nhập mã, máy mới, nhiều cửa hàng): `CustomerShopGate` gọi `/me/shops`: một cửa hàng → tự switch-shop; nhiều → mở C-00; không có → `NoShopState` (tham gia theo mã). Trong lúc này app **không** gọi API loyalty / storefront (BE trả 403 khi thiếu tenant).
- **Gia hạn:** `POST /api/v1/auth/refresh` giữ nguyên cửa hàng của phiên.

### Loyalty (BE `361e8b5`): L1–L6

Đọc code BE (`LoyaltyController`, `LoyaltyCustomerService`, `LoyaltyRewardService`, `LoyaltyTierCalculator`, `dto/loyalty`), chưa chạy với BE thật. JSON camelCase như DTO Java (order-service không cấu hình snake_case), `Instant` là chuỗi ISO-8601, `BigDecimal` là số. Mọi endpoint lấy tenant và khách từ JWT (`TenantContext`), không đọc header `X-Tenant-Id`; thiếu thì 403 `TENANT_MISSING` / `TENANT_OR_USER_MISSING`.

DTO app đọc:
- `LoyaltyProfileDto` (`/me`): `{ customerId, tenantId, totalPoints, tier, nextTier, nextTierThreshold, pointsToNextTier }`. `tier` luôn là một trong `Standard`, `Gold`, `Platinum`, `Diamond` (hạng thấp nhất là `"Standard"`, không `null`); hạng cao nhất có `nextTier`, `nextTierThreshold` = `null`, `pointsToNextTier` = 0. Khách chưa có tài khoản điểm → 0 điểm, `Standard`.
- `LoyaltyClaimDto` (`/me/claims`, mới trước cũ, không phân trang): `{ id, orderId, customerId, eligibleAmountVnd, pointsAwarded, claimedAt }`.
- `LoyaltyRewardRequestDto` (`/me/vouchers`, mới trước cũ, không phân trang): `{ id, tenantId, campaignId, campaignName, discountPercent, customerId, requestKey, status, code, externalVoucherId, failureReason, requestedAt, issuedAt, updatedAt }`. `status` chữ thường `pending` / `issued` / `failed`; chỉ `issued` mới có `code`.

| Mã | Màn | API | Lỗi | Ảnh hưởng tới app / đề xuất |
|---|---|---|---|---|
| L1 ✅ Đã làm (`feature/loyalty-milestones`) | T-30 Mốc hạng theo sàn, C-20 Nhận voucher | `/api/v1/loyalty/tiers`, `POST /api/v1/loyalty/me/reward-requests` | Mô hình voucher trước đây chưa chốt | Đã chốt theo `specs/customer-loyalty-tiers.md` (2026-11-27) và đã nối ở BE `ae83b09`: xem "Mốc hạng theo sàn (BE `ae83b09`)". Đã bỏ luồng admin phát voucher theo đợt |
| L2 ✅ Đã sửa (`084b908`) | C-30 Claim đơn | `POST /api/v1/loyalty/claims` `{ platformOrderId, platform? }` | Trước đây đòi `orderId` nội bộ + `totalAmount` | Đã nối: `LoyaltyRemoteRepository.claimOrder` (xem bảng `e808fca` ở trên) |
| L3 | C-20 Lịch sử điểm | `GET /api/v1/loyalty/me/claims` | Không có mã đơn trên sàn và sàn | App tạm hiện "Đơn #<orderId>" (id nội bộ), ẩn nhãn sàn. Đề xuất thêm `platformOrderCode`, `platform` |
| L4 | C-20 Voucher đã nhận | `GET /api/v1/loyalty/me/vouchers` | Không có sàn dùng voucher và hạn dùng | App ẩn nhãn sàn và hạn dùng. Đề xuất thêm `platform`, `expiresAt` |
| L5 ✅ Đã rõ | C-20 Thẻ hạng | `GET /api/v1/loyalty/me` | Không phải lỗi. Câu hỏi: hạng thấp nhất BE trả `null` hay tên khác "Standard"? | `LoyaltyTierCalculator` luôn trả `"Standard"` (kể cả khách chưa có tài khoản điểm: 0 điểm), không trả `null`. App map về `LoyaltyTier.standard`; phòng hờ `tier` thiếu / lạ thì tự tính theo `totalPoints` |
| L6 | C-00 đổi cửa hàng → C-20, C-10 / C-11 | mọi `/api/v1/loyalty/me*`; storefront dùng `subdomain` trong JWT | ✅ Đã sửa (V37): tài khoản khách dùng chung mọi cửa hàng, đổi cửa hàng = `POST /auth/switch-shop` cấp token mới | Xem "Khách dùng chung mọi cửa hàng (V37)" ở trên |

### Gói dịch vụ (BE `f9495df`): P1–P7

Đọc code BE (`SubscriptionController`, `SubscriptionServiceImpl`, `dto/Subscription*`, `SepayVietQrHelper`, `SecurityConfig` của tenant-service), chưa chạy với BE thật. JSON camelCase; `LocalDate` là `yyyy-MM-dd`, `Instant` là ISO-8601, `BigDecimal` là số. Tenant lấy từ JWT. Mã lỗi nằm ở khóa `code` của `ApiResponse`.

DTO app đọc:
- `SubscriptionSummaryResponse` (`/status`): `{ planName, pro, status, periodStart, periodEnd, daysRemaining, canRenewEarly, currentInvoiceId }`. Field Java là `boolean isPro`, Lombok sinh getter `isPro()` nên Jackson ghi khóa **`"pro"`** (test controller của BE cũng đọc `$.data.pro`); app đọc cả `"pro"` lẫn `"isPro"`. `status`: `FREE` / `ACTIVE` / `EXPIRING_SOON` (còn ≤ 5 ngày) / `EXPIRED`. Gói FREE: ngày `null`, `daysRemaining` 0.
- `SubscriptionInvoiceDto` (`/invoices`, mới trước cũ): `{ id, invoiceNumber ("INV-<id>"), paymentCode, gatewayTransactionId, paymentMethod, period ("yyyy-MM-dd - yyyy-MM-dd"), amount, status, dueDate, paidAt, createdAt }`.
- `SubscriptionCheckoutResponse` (`POST /checkout`, không body): `{ orderCode ("PRO" + 4 số tenant + 5 số payment), amount, qrUrl (vietqr.app), accountNumber, bankId, accountHolder, memo (= orderCode), planName ("PRO"), expiresAt (+15 phút) }`. PRO còn > 5 ngày: 400 `SUBSCRIPTION_EARLY_RENEWAL_TOO_EARLY` → app hiện "Gói PRO còn hơn 5 ngày hiệu lực. Bạn chỉ gia hạn được khi còn từ 5 ngày trở xuống.", không có nút tạo lại.
- `SubscriptionOrderStatusResponse` (`/orders/{orderCode}/status`): `{ orderCode, status (PENDING/PAID/FAILED/EXPIRED), planName, paidAt }`. Mã sai / không thuộc tenant → `FAILED`.

| Mã | Màn | API | Lỗi | Ảnh hưởng tới app / đề xuất |
|---|---|---|---|---|
| P1 | T-40 sheet thanh toán | `POST /api/v1/tenants/subscription/orders/{orderCode}/simulate-pay` | Ai đăng nhập cũng gọi được, không tắt theo môi trường: tự lên PRO, sinh hóa đơn PAID mà không trả tiền | Nút "Giả lập đã thanh toán" chỉ có ở flavor dev (`AppConfig.allowsPaymentSimulation`); staging / prod không có. Luồng thật chỉ chờ webhook SePay và hỏi trạng thái đơn, không phụ thuộc API này. Đề xuất: chỉ bật API ở profile dev |
| P2 | T-40 | mọi `/api/v1/tenants/subscription/*` | Không kiểm role (chỉ cần `authenticated`): STAFF xem gói, hóa đơn và tạo được phiên thanh toán | App chỉ cho Tenant Admin mở T-40 (`resolveRedirect`). Đề xuất chỉ cho `TENANT_ADMIN` |
| P3 | T-40 Mức đã dùng | `GET …/status` | Thiếu giới hạn (SKU, kết nối sàn, dung lượng ảnh), mức đã dùng và giá gói | BE thật: không hiện số mẫu, mục "Mức đã dùng" chỉ có dòng tắt "Hạn mức gói" + chip "Sắp có" (mục 0.1). Chế độ mock vẫn hiện thẻ số liệu mẫu. Giá chỉ biết khi checkout (`amount`). Ngoài danh sách: BE cũng chưa có API đổi / hạ gói, app không hiện nút "Đổi gói" |
| P4 | T-40, M-51 | `SubscriptionServiceImpl.isProTenant` | Coi `planId == 2` là PRO (hardcode), trước cả khi tra tên gói | Không ảnh hưởng code app; dữ liệu gói đổi id thì `/status` sai. Đề xuất chỉ tra theo tên / mã gói |
| P5 | T-40 và M-51 | `GET …/subscription/status`, `GET /api/v1/tenants/me` | Shop PRO mà không có hóa đơn PAID (vd. đặt `plan_type = PRO` tay / seed) thì `/status` trả `FREE`, còn `/tenants/me` trả `planType: PRO` | T-40 hiện theo `/status` (FREE, có nút Nâng cấp PRO). M-51 vẫn theo `planType` của `/tenants/me`. Hai màn có thể lệch nhau tới khi BE thống nhất một nguồn |
| P6 | T-40 Hóa đơn | `GET …/invoices` | Chỉ trả hóa đơn `PAID` (checkout không tạo hóa đơn chờ) nên app không bao giờ có "Chưa thanh toán"; `period` là một chuỗi ghép `"yyyy-MM-dd - yyyy-MM-dd"`, không phải hai trường ngày | App tách `period` theo `" - "`; vẫn hiện nhãn "Chưa thanh toán" nếu BE sau này trả trạng thái khác `PAID`. Đề xuất `periodStart`, `periodEnd` riêng |
| P7 | T-40 sheet thanh toán | `POST …/checkout`, `GET …/orders/{code}/status` | `expiresAt` của mã QR là 15 phút, nhưng trạng thái đơn chỉ thành `EXPIRED` khi phiên tạo quá 24 giờ. Gọi checkout lại trong 15 phút dùng lại phiên cũ (cùng `orderCode`) nhưng trả `expiresAt` mới | Quá `expiresAt` mà vẫn `PENDING`: app hỏi trạng thái thêm một lần; `PAID` thì xử lý như thành công, còn lại báo "Mã đã hết hạn. Nếu bạn đã chuyển khoản, đừng chuyển lại - hệ thống sẽ ghi nhận trong vài phút, hãy tải lại trang Gói dịch vụ." + "Tạo mã mới", ngừng hỏi. Đề xuất trả `EXPIRED` theo đúng 15 phút |

### ❌ Chưa nối được: lỗi và nguyên nhân (gửi BE)

| Màn trong app | API | Lỗi | Nguyên nhân |
|---|---|---|---|
| M-60/61 | - | Chưa có API | BE chưa làm các chức năng này (M-10 doanh thu, C-10 / C-11 đã nối ở `ae83b09`; T-50, C-12 đã nối) |
| Mọi màn cần đăng nhập | `POST /api/v1/auth/refresh` | Không phân biệt phiên bị thu hồi với hết hạn | API refresh nên trả mã riêng (vd. `TOKEN_REVOKED`) khi refresh token bị thu hồi do khóa/đổi quyền, để app phân biệt với hết hạn thường. Hiện trả 401 `INVALID_TOKEN` cho cả hai |
| T-10 Công tắc tự nhập (TikTok) | `GET /api/v1/marketplace-connections/tiktok-shop` | Không có `autoImportProducts` | `3eb89ec` chỉ thêm cho Shopee (`ShopeeConnectionDto` + `PATCH …/shopee/settings`); `TiktokConnectionDto` chưa có. BE thật: app thay công tắc TikTok bằng dòng "Tự nhập sau khi kết nối" + chip "Sắp có" (mục 0.1); chế độ mock giữ công tắc mẫu |
| Lịch sử đồng bộ (M-30) | `POST /api/v1/tiktok/catalog/auto-import` | Lần đồng bộ TikTok không có trong lịch sử | `auto-import` không ghi `import-runs`; `GET /api/v1/tiktok/products/import-runs` chỉ có các lần chạy của `/tiktok/products/import`. **Đề xuất BE: auto-import TikTok nên ghi import-runs.** App tạm giữ kết quả lần gần nhất trong bộ nhớ phiên và hiện ở đầu Lịch sử, kèm ghi chú dưới tiêu đề |
| Chạy thử | - | Không có sẵn tài khoản | BE chưa có dữ liệu demo. Phải tự tạo: mở cửa hàng qua web FE (`/api/v1/tenants/onboarding`) và đăng ký khách qua app |

### Cách thử OAuth T-10 trên máy ảo Android

Cần tài khoản Tenant Admin (Staff không thấy nút Kết nối). App chạy với BE thật (`USE_MOCK=false`).

**Shopee:** BE mặc định trỏ simulator `https://shopee-simulator.onrender.com` (`SHOPEE_BASE_URL`, `SHOPEE_AUTHORIZATION_URL`, partner id/key mẫu có sẵn trong `application.yml`). Máy ảo có Internet là mở được trang ủy quyền; Render bản miễn phí có thể đang ngủ nên lần đầu tải chậm.
1. T-10 → thẻ Shopee → **Kết nối**: trình duyệt mở trang của simulator.
2. Đồng ý: simulator chuyển về `smartomni://oauth/shopee?code=…&shop_id=…&state=…`, app gửi callback, thẻ thành "Đã kết nối" và hiện "Đã kết nối Shopee". Từ chối: "Bạn đã từ chối cấp quyền".
3. Bấm Back về app mà không qua trang của sàn: nút Kết nối dùng lại được, không báo lỗi.

**TikTok Shop:** BE chưa có giá trị mẫu (mục B10 của BE), phải tự chạy simulator TikTok ở máy (cổng `3090`) và cấu hình BE:
- `TIKTOK_APP_KEY`, `TIKTOK_APP_SECRET`, `TIKTOK_AUTHORIZATION_URL` (trang ủy quyền của simulator), cùng `TIKTOK_TOKEN_BASE_URL`, `TIKTOK_OPEN_API_BASE_URL` trỏ về simulator.
- `TIKTOK_ALLOWED_REDIRECT_URIS` phải có `smartomni://oauth/tiktok` (BE TikTok chỉ nhận đúng địa chỉ trong danh sách; `docker-compose.yml` của BE đã đặt sẵn giá trị này).
- Cho máy ảo gọi được `localhost:3090` của máy tính: `adb reverse tcp:3090 tcp:3090`.

Rồi làm như Shopee với thẻ TikTok Shop; deep link là `smartomni://oauth/tiktok?code=…&state=…`.

Thử deep link bằng tay (chỉ có tác dụng khi vừa bấm Kết nối, link lạ bị bỏ qua): `adb shell am start -a android.intent.action.VIEW -d "smartomni://oauth/shopee?error=access_denied&state=x"`.

## 1. Xác thực

| Màn hình | Method & Path | Body / Query | Trạng thái | Ghi chú |
|---|---|---|---|---|
| Đăng nhập | `POST /api/v1/auth/login` | `{ email, password, subdomain? }` → `AuthResponse` (dưới bảng) | ✅ | Role: `SUPER_ADMIN` (app từ chối), `ADMIN`, `TENANT_ADMIN`, `MANAGER` (nhân viên; `tenant_id` null thì vào A-06 Lời mời của bạn, xem `MANAGER_NO_TENANT`), `CUSTOMER`. `STAFF` là tên cũ trước V29 (`e808fca`), app vẫn coi là nhân viên |
| Gia hạn phiên | `POST /api/v1/auth/refresh` | `{ refresh_token }` → `AuthResponse` | ✅ | BE xoay vòng refresh token: luôn lưu token mới. App refresh trước khi gửi nếu `exp` còn < 30 giây, và khi gặp 401 (gọi lại request một lần). 401 có `code: TOKEN_REVOKED` mà refresh thất bại → báo phiên bị thu hồi; `TOKEN_EXPIRED` / `UNAUTHORIZED` → báo hết hạn |
| Đăng xuất | `POST /api/v1/auth/logout` | header `Authorization` | ✅ | BE blacklist access token, xóa refresh token. Lỗi vẫn xóa token ở máy |
| Quên mật khẩu | `POST /api/v1/auth/forgot-password` | `{ email }` | ✅ | |
| Đặt lại mật khẩu | `POST /api/v1/auth/reset-password` | `{ token, new_password, confirm_password }` (6–100 ký tự) | ✅ | |
| Đăng ký khách (A-05) | `POST /api/v1/auth/register` | `{ email, password (6–100), full_name, phone, subdomain? }` → `AuthResponse` (201) | ✅ | Không có OTP: vào thẳng app. Ô "Mã cửa hàng" **không bắt buộc**; có nhập thì kiểm `^[a-z0-9-]{3,30}$` (chữ thường) rồi gửi làm `subdomain`, BE gắn khách vào cửa hàng đó, sai mã thì 404 `STORE_NOT_FOUND` ("Không tìm thấy cửa hàng" dưới ô mã). Không nhập: token chưa có cửa hàng (xem "Khách dùng chung mọi cửa hàng"). Email trùng (409 / `EMAIL_ALREADY_EXISTS`): "Email đã có tài khoản SmartOmni, hãy đăng nhập…". Mock vẫn có OTP |
| Chuyển / tham gia cửa hàng (C-00, khách) | `POST /api/v1/auth/switch-shop` | `{ subdomain }` → `AuthResponse` | ✅ | Cần token. Lỗi `STORE_NOT_FOUND` (404), `TENANT_LOCKED` (403) |
| Hồ sơ (M-50, C-40) | `GET /api/v1/users/me` | → `UserProfileResponse` (snake_case): `{ id, email, full_name, phone, avatar, role, status, tenant_id, subdomain, created_at, updated_at }` | ✅ | Thẻ hồ sơ hiện ảnh đại diện (`avatar`), họ tên, email. Chuỗi rỗng coi như chưa có |
| Sửa hồ sơ (A-40) | `PUT /api/v1/users/me` | `{ full_name, phone, avatar }` (≤ 100 / 50 / 500 ký tự) → `UserProfileResponse` | ✅ | `AccountRemoteRepository.updateProfile`. Lưu xong tải lại `users/me` (+ `tenants/me`) |
| Tên cửa hàng, gói (M-50, M-51) | `GET /api/v1/tenants/me` | → `TenantProfileResponse` (camelCase): `{ id, companyName, subdomain, tenantUrl, status, planType, …, storefront: { storeName, logoUrl, … } }` | ✅ | Chỉ gọi khi có `tenant_id`. Tên = `storefront.storeName`, trống thì `companyName`. `planType` (vd. `PRO`, `FREE`) quyết định M-51 có khóa sẵn không. Lỗi thì thẻ vẫn hiện tên, email |
| Đổi mật khẩu (C-40) | `POST /api/v1/auth/change-password` | `{ current_password, new_password (6–100), confirm_password }` | ✅ | Cần token. Lỗi 400 kèm `message` (sai mật khẩu hiện tại / trùng / không khớp). BE thu hồi refresh token nên app đăng xuất ngay, báo "Đã đổi mật khẩu, vui lòng đăng nhập lại." |
| Đăng ký tenant | `POST /api/v1/tenants/onboarding` | `{ businessName, subdomain, adminEmail, adminPassword, initialPlanName }` | - | Chỉ làm trên web portal, không làm trên mobile (chốt 22/10/2026) |

`AuthResponse` (tên trường snake_case theo `@JsonProperty`): `{ access_token, refresh_token, token_type: "Bearer", expires_in, user_info: { id, email, full_name, phone, avatar, role, tenant_id, subdomain } }`.

JWT payload: `{ sub: "<userId>", role, tenantId?, tenant_id?, subdomain?, iat, exp }` (HS256, hạn 24h; refresh token hạn 7 ngày, lưu ở Redis). Không có email.

Đường không cần token (`permitAll`): `login`, `register`, `refresh`, `forgot-password`, `reset-password`, `/api/v1/tenants/onboarding`.

## 2. Merchant (Staff + Tenant Admin)

| Màn hình | Method & Path | Body / Query | Trạng thái | Repository |
|---|---|---|---|---|
| Tổng quan | - | - | 🟡 | `dashboardSummaryProvider` |
| ~~Đơn hợp nhất (danh sách, chi tiết, chuyển trạng thái)~~ | `GET /api/v1/orders`, `GET /api/v1/orders/{id}`, `PATCH /api/v1/orders/{id}/status` | - | ⛔ bỏ ở PR 9 | Đơn đọc thẳng từ sàn (Trung tâm đơn hàng) |
| ~~Ghi nhận hoàn/trả~~ | `POST /api/v1/returns` | `CreateReturnRequest { orderId, reason }` | ⛔ bỏ ở PR 6 | Thay bằng tab Trả hàng & hoàn tiền |
| In vận đơn | `GET …/shopee/orders/{orderSn}/shipping-document` | → PDF | ✅ | `OrderHubRemoteRepository.shippingDocument` (chỉ đơn Shopee của M-20) |
| Danh sách sản phẩm | `GET /api/v1/products?page=0&size=100&sort=createdAt,desc` | → `Page<Product>` (camelCase: `id, name, description, status: ACTIVE\|HIDDEN`); SKU của cả trang lấy một lần `GET /api/v1/products/skus?productIds=1,2,3` → `[ProductSku { id, productId, skuCode, variantName, basePrice }]`, ghép theo `productId` | ✅ | `ProductsRemoteRepository.listProducts`. Chỉ tải trang đầu 100 |
| Chi tiết sản phẩm | `GET /api/v1/products/{id}` + `GET /api/v1/products/{id}/skus` | - | ✅ | |
| Tạo sản phẩm | `POST /api/v1/products` | `CreateProductRequest { name, description?, skus: [{ skuCode, variantName?, basePrice? }] }` | ✅ | |
| Danh sách tồn kho | `GET /api/v1/inventory?page=0&size=500` | → `Page<InventoryItemDto>` (camelCase: `skuId, skuCode, productName, quantityOnHand, reservedQuantity, availableQuantity`), đủ SKU, sắp theo `skuId`; tên biến thể ghép từ danh sách sản phẩm | ✅ | `InventoryRemoteRepository` + `buildInventoryItems`. Chỉ tải trang đầu 500 |
| Đặt lại tồn | `POST /api/v1/inventory/{skuId}/adjust` | `?quantity=<số tồn MỚI>` | ✅ | BE **gán** số lượng, không cộng/trừ |
| Dự báo theo SKU | `GET /api/v1/ai/forecast/{skuId}` | `?from=yyyy-MM-dd&days=14` → `[DemandForecast { skuId, forecastDate (yyyy-MM-dd), predictedQuantity, recommendedReorderQty }]` | ✅ | |
| Gợi ý sản phẩm | `GET /api/v1/ai/recommendations/{skuId}` | | ⚪ | Chưa có màn hình |
| Cảnh báo AI | - | - | 🟡 | Đề xuất `GET /api/v1/ai/alerts` |
| Hộp thư CSKH | - | - | ⚪ | Chờ Message Service |

### Chỉ Tenant Admin

| Màn hình | Method & Path | Body / Query | Trạng thái | Ghi chú |
|---|---|---|---|---|
| Trạng thái kết nối sàn | `GET /api/v1/marketplace-connections/shopee`, `/tiktok-shop` → `ShopeeConnectionDto` / `TiktokConnectionDto` (`id, status, needsReconnect, shopId, shopName, connectedAt, …`; Shopee thêm `autoImportProducts`; chưa kết nối: `data: null`); ngắt: `POST …/{shopee,tiktok-shop}/disconnect` (chỉ Tenant Admin) | - | ✅ | `MISSING_SCOPE`/`REFRESH_FAILED`/`REVOKED`/`ERROR` = lỗi kết nối |
| Kết nối sàn (OAuth) | `POST {base}/authorization` → `{ authorizationUrl, expiresAt }`; `POST {base}/callback` → DTO kết nối. `{base}` = `/api/v1/marketplace-connections/shopee` hoặc `/tiktok-shop`. Chỉ Tenant Admin, callback phải dùng JWT của user đã bắt đầu | authorization: `{ "redirect_uri": "smartomni://oauth/shopee" }` (TikTok: `smartomni://oauth/tiktok`). callback Shopee (snake_case): `{ code, shop_id, state, error, error_description }`; TikTok (camelCase): `{ code, state, error, errorDescription }` | ✅ | Sheet "Kết nối <sàn>" → **Mở <sàn>**: app mở `authorizationUrl` ngoài app (`url_launcher`), nhận deep link `smartomni://oauth/<shopee\|tiktok>?code=&state=(&shop_id=)` hoặc `?error=&state=` (`app_links`), rồi gửi callback; thành công thì (Shopee) gửi `PATCH …/settings` theo công tắc trong sheet và hiện thẻ "xong". Chỉ xử lý khi đang chờ đúng sàn đó (lưu trong secure storage). Lỗi: `INVALID_REDIRECT_URI`, `*_STATE_INVALID` / `_EXPIRED` / `_REUSED`, `*_AUTHORIZATION_DENIED` (hoặc link có `error`) → câu tiếng Việt. Quay lại app không qua deep link = hủy, không báo |
| Tự nhập sản phẩm (Shopee) | `PATCH /api/v1/marketplace-connections/shopee/settings` | `{ "auto_import_products": true\|false }` | ✅ | TikTok chưa có API: công tắc vẫn mẫu |
| Quản lý Staff | `GET /api/v1/users?page=0&size=100&sortBy=createdAt&sortDir=asc` → `PageResponse<UserProfileResponse>` (snake_case); `POST /api/v1/users` `{ email, password (6–100), full_name (bắt buộc, ≤ 100), role: "MANAGER" }` (409 `EMAIL_EXISTS`); `PATCH /api/v1/users/{id}/status` `{ status: ACTIVE\|DISABLED }` | | ✅ | `StaffRemoteRepository`. Chủ cửa hàng = role `TENANT_ADMIN`; chỉ hiện `TENANT_ADMIN`/`ADMIN`/`MANAGER`/`STAFF`. Chỉ tải trang đầu 100 người |
| Mốc hạng theo sàn (T-30) | `GET`/`PUT /api/v1/loyalty/tiers`, `GET /api/v1/tiktok/vouchers/batches` | - | ✅ | Thay "Phát voucher" (đã bỏ). Xem "Mốc hạng theo sàn (BE `ae83b09`)" ở mục 0 |
| Gói SaaS | `GET /api/v1/tenants/subscription/status`, `GET …/invoices`, `POST …/checkout`, `GET …/orders/{orderCode}/status`; `POST …/orders/{orderCode}/simulate-pay` (chỉ bản dev) | checkout: không body | ✅ | `SubscriptionRemoteRepository`. Hạn mức còn mock (P3). Xem "Gói dịch vụ: P1–P7" |
| Hỗ trợ (T-50) | `GET`/`POST /api/v1/support-tickets` | camelCase | ✅ | Tenant Admin và Manager. Xem mục 0, "Nối được ngay" |
| Hồ sơ cửa hàng (T-60) | `GET /api/v1/tenants/me`; `PUT /api/v1/tenants/storefront` | `{ storeName, logoUrl, bannerUrl, primaryColor, supportPhone, address }` (camelCase, gửi đủ, trống = `null`) | ✅ | `StoreProfileRemoteRepository`, cờ `ApiFeature.storeProfile`. Tên = `storefront.storeName`, trống thì `companyName`; gói = `features.planName`, không có thì `planType` |

## 3. Customer

| Màn hình | API đề xuất cho backend | Trạng thái |
|---|---|---|
| Danh sách sản phẩm (Storefront) | `GET /api/v1/products/public/by-subdomain/{subdomain}?page&size` (mục 0, "Storefront công khai") | ✅ |
| Chi tiết sản phẩm | `GET /api/v1/products/public/by-subdomain/{subdomain}/{productId}` | ✅ |
| Điểm & hạng | Đã nối `GET /api/v1/loyalty/me`, `GET /api/v1/loyalty/me/claims` (mục 0). Còn chờ: mã đơn trên sàn và sàn (L3) | ✅ |
| Voucher | Mốc theo sàn trong `GET /api/v1/loyalty/me` + `POST /api/v1/loyalty/me/reward-requests`; "Voucher đã nhận" từ `GET /api/v1/loyalty/me/vouchers` (mục 0, "Mốc hạng theo sàn"). Còn chờ: sàn và hạn dùng (L4) | ✅ |
| Claim đơn | `POST /api/v1/loyalty/claims` `{ platformOrderId, platform? }` → `LoyaltyClaimDto`; lỗi có `code` (bảng `e808fca` ở mục 0) | ✅ |
| Chatbot (C-12) | `POST /api/v1/ai/public/storefront/{subdomain}/chat` (mục 0) | ✅ |
| Đăng ký khách (A-05) | Đã có `POST /api/v1/auth/register` (mục 1), mã cửa hàng không bắt buộc. Còn chờ: OTP xác minh email nếu cần | ✅ (không OTP) |
| Cửa hàng của khách (C-00) | `GET /api/v1/loyalty/me/shops`; `GET /api/v1/tenants/public/by-subdomain/{subdomain}` (xem trước); `POST /api/v1/auth/switch-shop` `{ subdomain }` (tham gia / chuyển) | ✅ |

**Nhiều cửa hàng:** BE lấy tenant từ JWT (`/api/v1/loyalty/*` đọc `TenantContext`), Nginx xóa header `X-Tenant-Id`, nên app không gửi header này. Một tài khoản khách dùng cho mọi cửa hàng; token mang tenant của cửa hàng đang dùng, đổi cửa hàng thì gọi switch-shop để lấy token mới (mục 0, "Khách dùng chung mọi cửa hàng").

## 4. API app đang chờ backend (gửi team backend)

Cập nhật 22/10/2026, bản app v0.1.0. Mỗi dòng: màn hình dùng API, endpoint **đề xuất** (backend có thể đổi tên, chỉ cần báo lại), và repository mock đang thay thế trong app. Khi backend có API, app chỉ thêm `…RemoteRepository` cùng interface, màn hình không đổi.

Quy ước chung: response `{ success, message, data, timestamp }`, enum viết HOA, phân trang kiểu Spring (đầu file), header `Authorization: Bearer <JWT>`.

### 4.1. Xác thực

| Màn hình | Endpoint đề xuất | Mock đang thay thế |
|---|---|---|
| A-02 Đăng nhập (khách) | `POST /api/auth/login` trả thêm role `CUSTOMER` (hoặc `POST /api/customer/auth/login`) | `AuthMockRepository` (tài khoản demo) |
| A-05 Đăng ký khách | Đã nối `POST /api/v1/auth/register` (`RegistrationRemoteRepository`). Chờ BE gắn khách vào cửa hàng theo `subdomain` | - |
| A-05 OTP | `POST /api/customers/verify-email` `{ email, otp }`, `POST /api/customers/resend-otp` `{ email }` (BE chưa có OTP; app bỏ bước này khi dùng BE thật) | `RegistrationMockRepository.verifyEmail`, `.resendOtp` (chỉ chế độ mock) |

### 4.2. Merchant (Staff + Tenant Admin)

| Màn hình | Endpoint đề xuất | Mock đang thay thế |
|---|---|---|
| M-30/M-31 Sản phẩm | Đã nối `/products/unified` (mục 2). Còn đề xuất: `GET /api/v1/products/unified/{id}` cho M-31 mở thẳng | `CatalogMockRepository` (chỉ chế độ mock) |
| M-40 Tồn kho | Đã nối `GET /api/v1/inventory` (mục 2). Còn đề xuất: lọc `?lowStock=true`, trả kèm `variantName` | `InventoryMockRepository` (chỉ chế độ mock) |
| M-60 Hộp thư CSKH | `GET /api/conversations?filter=ALL\|COMPLAINT\|UNREPLIED&platform=` | `InboxMockRepository.listConversations` |
| M-61 Hội thoại | `GET /api/conversations/{id}`, `GET /api/conversations/{id}/messages`, `POST /api/conversations/{id}/messages` `{ text }` → tin có `deliveryStatus` (`SENDING` / `SENT` / `UNKNOWN`), `POST /api/conversations/{id}/read`, `POST /api/conversations/{id}/resolve`, `PUT /api/conversations/{id}/order` `{ orderId }` | `InboxMockRepository` (chờ Message Service) |

### 4.3. Chỉ Tenant Admin

| Màn hình | Endpoint đề xuất | Mock đang thay thế |
|---|---|---|
| T-10 Kết nối sàn | Đã nối OAuth, ngắt kết nối, tự nhập Shopee (mục 2). Còn chờ: API bật/tắt tự nhập cho TikTok | `MarketplaceMockRepository` (chỉ chế độ mock, OAuth giả không mở trình duyệt) |
| T-20 Nhân viên | Đã nối `/api/v1/users` (mục 2). Còn đề xuất: BE chặn chủ cửa hàng tự khóa mình | `StaffMockRepository` (chỉ chế độ mock) |
| T-30 Mốc hạng theo sàn | Đã có (`/api/v1/loyalty/tiers`). Còn đề xuất: BE kiểm tra % của mốc khớp lô ngay khi chọn (hiện chỉ báo khi lưu, message tiếng Anh) | `LoyaltyTierMockRepository` (chỉ chế độ mock) |
| T-40 Gói dịch vụ | Đã nối trạng thái gói, hóa đơn, thanh toán (mục 0). Còn đề xuất (P3): `GET /api/v1/tenants/subscription/usage` → `{ skus, connections, imageStorageGb }` (mỗi mục `{ used, limit }`, `limit: null` = không giới hạn); API đổi / hạ gói | `SubscriptionMockRepository.usage` (luôn mock) |
| T-50 Hỗ trợ | ✅ Đã nối `/api/v1/support-tickets`. Còn đề xuất: `GET /api/v1/support-tickets/{id}` (mở chi tiết từ thông báo / link) và trao đổi qua lại trong ticket (hiện chỉ có `resolutionNote`) | `SupportMockRepository` (chỉ chế độ mock) |

### 4.4. Customer

BE lấy tenant từ JWT, app không gửi `X-Tenant-Id`; đổi cửa hàng bằng switch-shop (mục 0, "Khách dùng chung mọi cửa hàng").

| Màn hình | Endpoint đề xuất | Mock đang thay thế |
|---|---|---|
| C-00 Cửa hàng của bạn | ✅ Đã nối (`CustomerShopRemoteRepository`, `AuthRepository.switchShop`). Còn đề xuất: `logoUrl` thật (BE đang luôn `null`) | `CustomerShopMockRepository` (chỉ chế độ mock) |
| C-10 Sản phẩm | Đã nối (`StorefrontRemoteRepository`). Còn đề xuất: ảnh sản phẩm (TikTok import chưa lưu ảnh, mọi `imageUrl` đang `null`) | `StorefrontMockRepository.listProducts` (chỉ chế độ mock) |
| C-11 Chi tiết sản phẩm | Đã nối | `StorefrontMockRepository.getProduct` (chỉ chế độ mock) |
| C-12 Trợ lý | ✅ Đã nối `/api/v1/ai/public/storefront/{subdomain}/chat`. Còn đề xuất: trả `productId` (hoặc danh sách sản phẩm gợi ý) thay vì chỉ `productName`, để app hiện thẻ sản phẩm cả khi hỏi chung; trả thời gian chờ khi 429 | `ChatbotMockRepository` (chỉ chế độ mock) |
| C-20 Điểm & hạng | Đã nối `/api/v1/loyalty/me` (cả `platforms[]`), `/me/claims`, `/me/vouchers`, `POST /me/reward-requests` (`LoyaltyRemoteRepository`). Còn đề xuất: L3, L4 | `LoyaltyMockRepository.getSummary`, `.getVouchers`, `.requestReward` (chỉ chế độ mock) |
| C-30 Claim đơn | ✅ Đã có (`084b908`). Còn đề xuất: 429 `TOO_MANY_CLAIM_ATTEMPTS` trả thời gian chờ; trả hạng mới trong `LoyaltyClaimDto` để khỏi gọi lại `/me` | `LoyaltyRemoteRepository.claimOrder` |

### 4.5. Yêu cầu chung

1. ~~Thêm role `CUSTOMER` vào login~~: đã có ở BE `develop` (`/api/v1/auth/login`).
2. **Trả DTO thay vì entity** (README backend đã nêu nguyên tắc này) để tránh lộ trường như `appSecretEncrypted`.
3. Giữ định dạng lỗi `{ success: false, message }` cho mọi lỗi (kể cả 401/403 từ Spring Security) để app hiển thị đúng.
4. Cấu hình CORS không cần cho mobile, nhưng cần cho web portal sau này.
5. **Trả kèm `errorCode`** trong body lỗi (`{ success: false, message, errorCode }`). `BusinessException` đã có mã (`INVALID_CREDENTIALS`, `ACCOUNT_TEMP_LOCKED`, `ACCOUNT_DISABLED`) nhưng `GlobalExceptionHandler` chưa gửi ra, nên màn A-02 đang phải đoán loại lỗi qua nội dung `message` (xem `lib/features/auth/domain/auth_failure.dart`).
6. **Khóa tenant khi đăng nhập (FR-003):** app chờ `403` với `errorCode: TENANT_LOCKED` (mock đang giả lập đúng như vậy).
7. ~~**Khách dùng nhiều cửa hàng**~~: đã có ở V37 (`/loyalty/me/shops`, `switch-shop`, tài khoản khách dùng chung). Còn chờ: OTP xác minh email khi đăng ký.
8. **Dự báo M-51, "Nên nhập thêm":** API dự báo trả `recommendedReorderQty` theo từng ngày. App đang hiển thị **giá trị lớn nhất trong 7 ngày** (`summarizeForecast` ở `lib/features/ai_insights/domain/demand_forecast.dart`). Cần backend xác nhận: đó là số nên nhập cho cả 7 ngày, hay phải cộng dồn, hay nên trả sẵn một con số tổng.

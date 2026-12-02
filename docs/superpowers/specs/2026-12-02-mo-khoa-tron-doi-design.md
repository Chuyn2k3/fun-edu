# Mở khóa trọn đời (thu phí) + hoàn thiện đăng nhập Apple — thiết kế

Ngày: 2026-12-02 · Nhánh `chipchip` · Trạng thái: chờ chủ dự án duyệt (đã qua rà soát của builder)

## 1. Ý định

App bắt đầu thu phí (kế hoạch "2E" trong `docs/PROJECT_STATE.md`). Chủ dự án chọn:
- **Mua một lần, mở khóa trọn đời** (không thuê bao).
- Bảng miễn phí / trả phí ở §4.
- Cách làm **kết hợp**: mua là mở khóa ngay trên máy (cả chế độ khách, cả khi mất
  mạng); nếu ba mẹ đã đăng nhập thì máy chủ FunEdu kiểm tra giao dịch với Apple/Google
  và mở khóa cho **cả gia đình** (mọi máy, khác hệ điều hành).

Kèm theo: hoàn thiện đăng nhập Apple (đã có từ 2D) bằng **nonce** chống dùng lại
token.

## 2. Mục tiêu / không làm / phản mục tiêu

**Mục tiêu**
- Một sản phẩm không tiêu hao `funedu_unlock_lifetime` (cùng id trên App Store và
  Google Play).
- Bé gặp ổ khóa thân thiện ("Phần này ba mẹ mở giúp bé nhé!"), không thấy nút mua.
- Ba mẹ mua / khôi phục trong Góc ba mẹ (sau cổng ba mẹ).
- Máy chủ kiểm tra giao dịch thật và lưu quyền mở khóa theo gia đình.

**Không làm**
- Thuê bao, dùng thử có hạn, khuyến mãi, mã giảm giá.
- Thống kê ẩn danh doanh thu (2E để sau).
- Xử lý hoàn tiền (thông báo từ kho, kiểm tra lại giao dịch): để việc sau; lần này
  đã mở là giữ.

**Phản mục tiêu**
- Bé (không qua cổng ba mẹ) mở được màn mua hay bấm mua.
- Đã mua mà mất quyền mở khóa vì mất mạng, đăng xuất, xóa dữ liệu bé, hay máy chủ lỗi.
- Chế độ khách hoặc app chưa đăng nhập gọi mạng tới máy chủ FunEdu (luật `AGENTS.md`).
  Gọi tới kho ứng dụng của hệ điều hành để mua là việc của kho, được phép.
- Gửi lên máy chủ thứ gì ngoài dữ liệu giao dịch cần kiểm tra.
- Tiến độ học của bé bị xóa hay "tụt cấp" khi khóa.

## 3. Ràng buộc

- `AGENTS.md`: Flutter 3.24.5; không nâng gói sẵn có. **Thêm gói mới** `in_app_purchase`
  (gói chính thức của Flutter) — chọn phiên bản tương thích Dart 3.5 / Flutter 3.24.5
  và ghim cứng như các gói khác (bước đầu tiên của kế hoạch: kiểm phiên bản qua mạng). Riverpod; tokens; nút bé ≥ 64, ba mẹ ≥ 48; tiếng Việt.
- App cho trẻ em: App Store (Kids) và Google Play (Families) — mua chỉ qua kho, chỉ
  sau cổng ba mẹ; không quảng cáo, không SDK theo dõi.
- Máy chủ: Spring Boot 3, Java 21, PostgreSQL, Flyway; `cd server && ./gradlew test`
  trước khi commit. Bí mật chỉ qua biến môi trường.
- Đổi bảng drift → tăng `schemaVersion`, migration, build_runner (tránh nếu được: §5
  dùng bảng `app_settings` sẵn có).

## 4. Miễn phí / trả phí (chủ dự án duyệt)

| Phần | Miễn phí | Cần mở khóa |
|---|---|---|
| Viết | nét cơ bản (`net-*`) + số 0–9 (`so-*`) | chữ thường, chữ hoa, dấu thanh |
| Toán | 3 cấp đầu (chỉ số 0–2) | cấp 4–12 |
| Tiếng Việt | 3 cấp đầu | cấp 4–9 |
| Tiếng Anh | 3 cấp đầu | cấp 4–9 |
| Bài hôm nay | luôn có, chỉ lấy bài trong phần miễn phí | — |
| Đua tên lửa, Nạp nhiên liệu | chơi được, câu hỏi/chữ trong phần miễn phí | — |
| Nghe – viết chữ / tiếng | chơi được với chữ trong phần miễn phí | — |
| Đảo Khám phá (khi mở) | đảo đầu tiên, 2 cấp đầu | phần còn lại |
| Đua bạn bè, Tủ khoe, Vở của bé, Sưu tập, Nhà Chíp | miễn phí | — |

Hệ quả cần giữ:
- Cấp hiện tại của bé (lưu trong `subject_levels`) **không bị sửa**. Khi chưa mở khóa,
  mọi nơi dùng cấp hiện tại dùng **cấp hiệu lực** = min(cấp hiện tại, cấp miễn phí cuối).
  Mở khóa xong là bé quay lại đúng cấp cũ.
- Bài xếp cấp lần đầu vẫn chạy đủ; kết quả lưu như cũ; chỉ cấp hiệu lực bị giới hạn.
- **Lên/xuống cấp khi đang khóa** *(quyết định của mình sau rà soát)*: luật cấp tính
  từ **cấp hiệu lực** (cấp bé thực sự chơi). Nếu cấp lưu đang **cao hơn** cấp miễn phí
  cuối (bé từng xếp cao / từng mở khóa) thì buổi học **không đổi** cấp lưu (không tụt).
  Nếu cấp lưu ≤ cấp miễn phí cuối thì ghi như thường — kể cả lên cấp bị khóa (ví dụ 2 →
  3): cấp 3 được lưu để mở khóa xong bé ở đúng chỗ, nhưng **không** chúc mừng "lên cấp"
  khi cấp hiệu lực không đổi. Viết (`viet`, chỉ số trên thang) theo cùng luật.
- Với Viết, "Bài hôm nay" và các lượt tự chọn chữ (Nghe – viết, Nạp nhiên liệu) chỉ
  lấy glyph miễn phí. Nghe – viết tiếng: chữ thường bị khóa nên chưa mở được (nút ẩn như
  khi chưa đủ chữ).
- Thẻ "Đã mở khóa" trong Góc ba mẹ.

## 5. Trên máy (app)

- **Quyền mở khóa** `UnlockState { bool unlocked; UnlockSource? source }` (`store` —
  từ giao dịch trên máy; `family` — máy chủ báo gia đình đã mở khóa). Lưu trong bảng
  `app_settings` (khoá `unlock.source`), **không** bị xóa khi "Xóa toàn bộ dữ liệu" của
  bé hay khi đăng xuất (mua là của máy/tài khoản kho; đăng xuất chỉ bỏ nguồn `family`
  nếu không có nguồn `store`).
- Provider `unlockProvider` (Riverpod) là nguồn duy nhất mọi màn đọc. Hàm thuần
  `isLevelFree(subject, index)`, `isGlyphFree(id)`, `isExploreFree(island, index)` ở
  `lib/billing/free_tier.dart`; `effectiveLevel(subject, level, unlocked)`.
- **Mua** (`lib/billing/purchase_service.dart`, bọc `in_app_purchase`):
  - Lắng nghe `purchaseStream` từ lúc app mở (bắt cả giao dịch dở dang, mua trên máy
    khác cùng tài khoản kho, khôi phục).
  - `purchased`/`restored` của `funedu_unlock_lifetime` → lưu `store`, rồi
    `completePurchase` (Android: acknowledge). Nếu ba mẹ đã đăng nhập → gửi lên máy chủ
    (§6), lỗi mạng thì giữ hàng đợi gửi lại lần sau (không ảnh hưởng mở khóa trên máy).
  - Lỗi / hủy → thông báo nhẹ cho ba mẹ, không đổi trạng thái.
  - Kho không khả dụng (máy không có kho, chạy test) → nút mua tắt kèm dòng giải thích.
- **Đăng nhập xong / mở app khi đã đăng nhập:** đọc `GET /api/v1/me` → có
  `entitlements: ["lifetime"]` thì lưu nguồn `family`; `/me` thành công mà **không** có
  → bỏ nguồn `family` (giữ `store` nếu có). `/me` lỗi mạng → giữ nguyên. *(Quyết định
  của mình.)*
- **Nguồn `store` không bao giờ bị app tự bỏ** (khôi phục không trả sản phẩm cũng không
  xóa) — tránh mất quyền vì kho trục trặc. *(Quyết định của mình; giá phải trả: ba mẹ
  được hoàn tiền vẫn giữ mở khóa trên máy đó cho tới khi có xử lý hoàn tiền ở việc
  sau.)*
- **Mua khi chưa đăng nhập** *(quyết định của mình)*: app lưu dữ liệu giao dịch cần
  kiểm tra (`platform`, `productId`, `transactionId`, `originalTransactionId` /
  `purchaseToken`) trong `app_settings` (khoá `unlock.pending`) và **gửi lên máy chủ
  ngay sau khi ba mẹ đăng nhập** (cùng hàng đợi gửi lại khi lỗi mạng), để cả gia đình
  được mở khóa mà không cần bấm "Khôi phục". Không gửi gì khi chưa đăng nhập.

## 6. Máy chủ

- Flyway **V7** `purchases(id, family_id FK, platform 'ios'|'android', product_id,
  purchase_key UNIQUE, transaction_id, purchased_at, verified_at, revoked_at NULL)`.
  `purchase_key` = `originalTransactionId` (iOS — StoreKit 1 đổi `transactionId` mỗi
  lần khôi phục) hoặc `purchaseToken` (Android). Một giao dịch chỉ gắn được với **một**
  gia đình: đã gắn gia đình khác → 409 `{error:"purchase_in_use"}`; cùng gia đình gửi
  lại → 200 như thường. *(Quyết định của mình sau rà soát.)* `revoked_at` để dành cho xử
  lý hoàn tiền sau này, lần này không ghi.
- `POST /api/v1/purchases` (cần đăng nhập): `{platform, productId, transactionId,
  purchaseToken?}` → kiểm tra với kho:
  - **iOS:** App Store Server API `GET /inApps/v1/transactions/{transactionId}` (JWT ký
    ES256 bằng khóa In-App Purchase: `APPSTORE_ISSUER_ID`, `APPSTORE_KEY_ID`,
    `APPSTORE_PRIVATE_KEY`, `APPSTORE_BUNDLE_ID`, `APPSTORE_ENV=sandbox|production`);
    đọc `signedTransactionInfo` (JWS) — **kiểm chữ ký theo chuỗi chứng chỉ Apple** —
    khớp `bundleId`, `productId`, không có `revocationDate`.
  - **Android:** Google Play Developer API `purchases.products.get(packageName,
    productId, token)` bằng tài khoản dịch vụ (`GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`,
    `GOOGLE_PLAY_PACKAGE`); `purchaseState == 0`.
  - Hợp lệ → lưu dòng, trả `{entitlements:["lifetime"]}`. Không hợp lệ → 422
    `{error:"invalid_purchase"}`. Chưa cấu hình khóa cho nền tảng đó → 503
    `{error:"store_not_configured"}` (app giữ hàng đợi, thử lại sau).
- `GET /api/v1/me` thêm `entitlements` (có dòng chưa `revoked_at` → `["lifetime"]`).
- Xóa tài khoản: xóa luôn các dòng `purchases` của gia đình (giao dịch vẫn còn trong kho;
  ba mẹ khôi phục được trên máy).
- Giới hạn tần suất như `/auth/**`. Không lưu biên lai thô; chỉ các trường trên.
- Thông báo hoàn tiền từ kho (App Store Server Notifications / Play RTDN) **không làm**
  lần này; ghi vào việc sau.

## 7. Giao diện

- **Bé chạm phần khóa** (ô cấp trên bản đồ môn, ô chữ trên bản đồ Viết, cấp đảo):
  ô có biểu tượng ổ khóa nhỏ, mờ nhẹ (chữ vẫn đủ tương phản); chạm → Chíp nói "Phần
  này ba mẹ mở giúp bé nhé!", không điều hướng.
- **Góc ba mẹ** (tab Cài đặt, thẻ mới "ChipChip trọn đời", sau cổng ba mẹ):
  - Chưa mở: mô tả ngắn phần được mở; nút **"Mở khóa trọn đời · {giá từ kho}"** và
    **"Khôi phục giao dịch"** (≥ 48).
  - Đã mở: "Đã mở khóa trọn đời" + nguồn ("trên máy này" / "cho cả gia đình").
- Chính sách quyền riêng tư (`privacySections`, website sinh lại dữ liệu chung): thêm
  đoạn "Mua trong ứng dụng": giao dịch do Apple/Google xử lý; nếu ba mẹ đăng nhập, mã
  giao dịch được gửi lên máy chủ FunEdu để mở khóa cho cả gia đình; không lưu thông tin
  thanh toán. Mua lúc chưa đăng nhập thì mã giao dịch được gửi khi ba mẹ đăng nhập.

## 8. Đăng nhập Apple: nonce

- App tạo nonce ngẫu nhiên (32 byte), gửi **SHA-256** của nonce cho Apple
  (`getAppleIDCredential(nonce: sha256)`), gửi **nonce gốc** kèm `id_token` lên
  `POST /api/v1/auth/apple`.
- Máy chủ: `id_token` có claim `nonce` phải bằng SHA-256(nonce gửi lên); thiếu/khác →
  401. Tạm chấp nhận app cũ không gửi nonce? **Không** — app chưa phát hành, bắt buộc
  luôn.
- Android (qua web Apple) dùng cùng cơ chế.

## 9. Kiểm thử

- Máy chủ: kiểm tra iOS/Android với API giả (hợp lệ, sai bundle/product, đã hoàn
  tiền, chưa cấu hình), giao dịch dùng lại cho gia đình khác (409), `GET /me`
  entitlements, xóa tài khoản xóa purchases, nonce (đúng / sai / thiếu). `./gradlew test`.
- App: `free_tier` (bảng §4), cấp hiệu lực, khóa trên các bản đồ, Bài hôm nay /
  Nghe – viết / Nạp nhiên liệu / câu hỏi đua chỉ lấy phần miễn phí khi chưa mở, mở khóa
  thì về đủ; luồng mua với `InAppPurchase` giả (mua, khôi phục, hủy, lỗi, kho không
  khả dụng, gửi máy chủ khi đã đăng nhập, hàng đợi khi lỗi mạng); "Xóa toàn bộ dữ liệu"
  và đăng xuất không làm mất `store`; chế độ khách không gọi máy chủ.
- `flutter analyze`, `flutter test`, `./gradlew test`, website `npm test && npm run
  build` (nếu đổi chính sách).

## 10. Việc của chủ dự án (không làm được trong code)

- Tạo sản phẩm `funedu_unlock_lifetime` (Non-Consumable / sản phẩm một lần) và đặt giá
  trên App Store Connect và Google Play Console; ký thỏa thuận trả phí, thông tin thuế /
  ngân hàng.
- Tạo khóa In-App Purchase (App Store Connect → Users and Access → Integrations) và tài
  khoản dịch vụ Google Play; điền các biến §6 vào `server/deploy/.env`.
- Thử mua bằng tài khoản sandbox (iOS) và license tester (Android).

## 11. Để builder tự quyết

- Bố cục thẻ trong Góc ba mẹ, biểu tượng ổ khóa, cách mờ ô khóa (đủ tương phản).
- Cách tách lớp bọc `in_app_purchase` để test được.
- Thư viện Java cho JWS/JWT (ưu tiên thứ máy chủ đã dùng cho id token).

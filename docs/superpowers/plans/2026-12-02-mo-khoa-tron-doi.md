# Mở khóa trọn đời + nonce Apple Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Gói mua một lần `funedu_unlock_lifetime` mở khóa phần trả phí; mua mở khóa ngay trên máy, máy chủ kiểm tra giao dịch và mở khóa cho cả gia đình; đăng nhập Apple có nonce.

**Architecture:** Máy chủ: nonce trong `AuthService`; gói `billing` mới (Flyway V7 `purchases`, `StoreVerifier` cho App Store Server API / Google Play Developer API, `POST /api/v1/purchases`, `entitlements` trong `/me`). App: `lib/billing/` (bảng miễn phí, trạng thái mở khóa trong `app_settings`, dịch vụ mua bọc `in_app_purchase`), `LevelRepository` trả **cấp hiệu lực**, ổ khóa trên bản đồ, thẻ trong Góc ba mẹ.

**Tech Stack:** Flutter 3.24.5 + `in_app_purchase: 3.2.3` (ghim), Riverpod, drift (không đổi schema); Spring Boot 3 / Java 21 / PostgreSQL / Flyway, Nimbus JOSE (sẵn trong oauth2-resource-server).

**Spec:** `docs/superpowers/specs/2026-12-02-mo-khoa-tron-doi-design.md`

## Global Constraints

- Mã sản phẩm: `funedu_unlock_lifetime`; quyền: `"lifetime"`.
- Câu bé nghe khi chạm phần khóa: "Phần này ba mẹ mở giúp bé nhé!".
- Nút Góc ba mẹ: "Mở khóa trọn đời · {giá}", "Khôi phục giao dịch"; đã mở: "Đã mở khóa trọn đời" + "trên máy này" / "cho cả gia đình".
- Miễn phí: Viết `net-*` + `so-*`; Toán/Tiếng Việt/Tiếng Anh chỉ số cấp 0–2; đảo Khám phá đầu tiên (`exploreIslands.first`) chỉ số 0–1; đảo khác khóa hết.
- `app_settings` khoá: `unlock.source` (`store`|`family`|`store,family`), `unlock.pending` (JSON). Không xóa khi xóa dữ liệu bé / đăng xuất (đăng xuất chỉ bỏ `family`).
- Không gọi máy chủ khi chưa đăng nhập. Bí mật chỉ qua biến môi trường.
- Trước commit: `flutter analyze` sạch + test liên quan; phần máy chủ `cd server && ./gradlew test`. Không chạy `dart format` cả thư mục (chỉ file mình sửa).
- Commit `chipchip` với 2 dòng trailer của phiên.

## Review Focus

1. Bé từng xếp cấp 7 Toán, chưa mở khóa → chơi cấp 3 (chỉ số 2), làm sai nhiều → cấp lưu vẫn 7 (Task 5 test).
2. Mất mạng khi gửi giao dịch lên máy chủ → vẫn mở khóa trên máy, gửi lại khi có mạng/lần mở app sau (Task 7 test).
3. "Xóa toàn bộ dữ liệu" của bé / đăng xuất → vẫn mở khóa nguồn `store` (Task 4 test).
4. Hai gia đình gửi cùng một giao dịch → gia đình thứ hai 409, gia đình đầu gửi lại 200 (Task 2 test).
5. Chế độ khách mua → không gọi máy chủ; đăng nhập sau → giao dịch chờ được gửi (Task 7 test).

---

### Task 1: Máy chủ — nonce cho đăng nhập Apple

**Files:** Modify `server/.../auth/AuthController.java` (`SignInRequest.nonce` `@Size(max=128)`), `AuthService.java` (`signIn(provider, idToken, authorizationCode, nonce, deviceId)`), `AppleCallbackController.java` nếu nó gọi `signIn`; Test `server/src/test/.../auth/AppleNonceTest.java`, cập nhật `TestIdTokens` (thêm claim `nonce`) và các test gọi `signIn` Apple.

- [ ] **Step 1: Failing tests:** Apple `id_token` có `nonce = sha256hex(n)` + body `nonce = n` → 200; khác → 401 `{error}`; thiếu nonce trong body hoặc token → 401; Google không cần nonce.
- [ ] **Step 2:** `./gradlew test --tests '*AppleNonceTest'` → FAIL. **Step 3:** implement (so sánh hằng thời gian, SHA-256 hex chữ thường — đúng định dạng plugin `sign_in_with_apple` gửi cho Apple). **Step 4:** `./gradlew test` → PASS (mọi test cũ cập nhật nonce). **Step 5: Commit** `feat(server): nonce cho đăng nhập Apple`.

### Task 2: Máy chủ — giao dịch và quyền mở khóa

**Files:** Create `server/src/main/resources/db/migration/V7__purchases.sql`; package `server/.../billing/`: `BillingProperties` (`appstore.{issuerId,keyId,privateKey,bundleId,environment}`, `play.{serviceAccountJson,packageName}`), `StoreVerifier` (interface), `AppStoreVerifier`, `PlayVerifier`, `PurchaseService`, `PurchaseController`; resource `apple-root-ca-g3.cer`; Modify `AuthController.MeResponse` (+ `List<String> entitlements`), `AuthService.deleteAccount` (xóa purchases), rate limit cho `/purchases`; `server/deploy/.env.example`; Test `server/src/test/.../billing/PurchaseFlowTest.java`, `AppStoreVerifierTest.java`.

**Produces (HTTP):** `POST /api/v1/purchases {platform:"ios"|"android", productId, transactionId, originalTransactionId?, purchaseToken?}` → 200 `{entitlements:["lifetime"]}` | 409 `{error:"purchase_in_use"}` | 422 `{error:"invalid_purchase"}` | 503 `{error:"store_not_configured"}` | 401. `GET /api/v1/me` → `{familyId, provider, email, entitlements}`.

```java
public interface StoreVerifier {
  /** Verified purchase or empty when the store says it is not valid. Throws StoreNotConfigured. */
  Optional<VerifiedPurchase> verify(PurchaseRequest req);
}
public record VerifiedPurchase(String purchaseKey, String transactionId, String productId, Instant purchasedAt) {}
```
- [ ] **Step 1: Failing tests** (verifier giả qua `@MockBean`/bean test): hợp lệ → 200 + `/me` có `lifetime`; sai product → 422; verifier `Optional.empty()` → 422; chưa cấu hình → 503; cùng `purchaseKey` gia đình khác → 409, cùng gia đình → 200; xóa tài khoản → dòng purchases mất; chưa đăng nhập → 401. `AppStoreVerifierTest`: JWS ký bằng chuỗi chứng chỉ test (root test được inject) hợp lệ / sai chữ ký / `bundleId` khác / có `revocationDate` / chuỗi không về root → rỗng; `purchaseKey = originalTransactionId`. `PlayVerifier`: `purchaseState 0` → hợp lệ, `purchaseKey = purchaseToken`, khác → rỗng (HTTP giả qua `MockRestServiceServer` hoặc server nhúng).
- [ ] **Step 2:** FAIL. **Step 3:** implement. App Store: JWT ES256 (`iss`=issuerId, `iat`, `exp` ≤ 20 phút, `aud`=`appstoreconnect-v1`, `bid`=bundleId, header `kid`) → `GET https://api.storekit[-sandbox].itunes.apple.com/inApps/v1/transactions/{transactionId}` → `signedTransactionInfo` → kiểm `x5c` về Apple Root CA G3 (resource) + chữ ký ES256 → `bundleId`, `productId`, không `revocationDate`. Play: JWT tài khoản dịch vụ → `https://oauth2.googleapis.com/token` → `GET https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{pkg}/purchases/products/{productId}/tokens/{token}`. **Step 4:** `./gradlew test` PASS. **Step 5:** `docs/online-setup.md` thêm mục "Mua trong ứng dụng" (biến môi trường, cách tạo khóa). **Commit** `feat(server): kiểm tra giao dịch và quyền mở khóa gia đình`.

### Task 3: App — nonce khi đăng nhập Apple

**Files:** Modify `lib/online/auth/identity_providers.dart` (`AppleSignIn` thêm `nonce`), `lib/online/auth/session_controller.dart` (gửi `nonce`); Test `test/online/...` (tìm test session_controller sẵn có).
- [ ] **Step 1: Failing test:** `PlatformIdentityProviders` tạo nonce ngẫu nhiên 32 byte (base64url), truyền `sha256` hex cho `getAppleIDCredential(nonce:)` (tách hàm thuần `appleNoncePair(Random) -> (raw, hashed)` để test: `hashed == sha256hex(raw)`, raw khác nhau mỗi lần); `signIn('apple')` gửi body có `nonce` = raw (fake identity + fake API).
- [ ] **Step 2–4.** Dùng `package:crypto` nếu đã có trong khóa phụ thuộc (kiểm `pubspec.lock`), nếu không tự cài SHA-256 bằng `dart:convert` + gói sẵn có — ghi Ruling. **Step 5: Commit** `feat(online): nonce khi đăng nhập Apple`.

### Task 4: App — bảng miễn phí và trạng thái mở khóa

**Files:** Create `lib/billing/free_tier.dart`, `lib/billing/unlock_store.dart`; Test `test/billing/free_tier_test.dart`, `test/billing/unlock_store_test.dart`.

**Produces:**
```dart
const lifetimeProductId = 'funedu_unlock_lifetime';
const freeLevelCount = 3;          // math, vietnamese, english
const freeExploreLevelCount = 2;   // first island only
bool isGlyphFree(String id);       // net-* or so-*
bool isLevelFree(String subject, int index); // 'toan'|'tieng-viet'|'tieng-anh': index < 3; 'viet': writingLadder[index] free; explore island id: first island && index < 2
int effectiveLevel(String subject, int stored, {required bool unlocked}); // unlocked → stored; else min(stored, last free index)
enum UnlockSource { store, family }
class UnlockState { final Set<UnlockSource> sources; bool get unlocked => sources.isNotEmpty; }
class UnlockStore { UnlockStore(AppDatabase db);
  Future<UnlockState> read(); Future<void> add(UnlockSource s); Future<void> remove(UnlockSource s);
  Future<List<Map<String,Object?>>> pending(); Future<void> addPending(Map<String,Object?> p); Future<void> clearPending(String purchaseKey); }
final unlockProvider = AsyncNotifierProvider<UnlockController, UnlockState>(...); // reload(), add/remove pass-through
```
- [ ] **Step 1: Failing tests:** bảng §4 (net-xien, so-9 miễn phí; chu-a, hoa-a, dau-sac khóa; toan 2 miễn phí, 3 khóa; 'viet' chỉ số của so-9 miễn phí, chu-* khóa; đảo đầu 0–1 miễn phí, 2 khóa; đảo thứ hai 0 khóa); `effectiveLevel('toan', 7, unlocked:false) == 2`, `unlocked:true == 7`, `('viet', idx(chu-a), false) == idx(so-9)`; `UnlockStore`: add/remove/read, pending thêm–xóa theo `purchaseKey`; `KidRepository.wipe…` (hàm xóa toàn bộ dữ liệu bé hiện có) giữ `unlock.*`.
- [ ] **Step 2–4. Step 5: Commit** `feat(billing): bảng miễn phí và trạng thái mở khóa`.

### Task 5: App — cấp hiệu lực ở mọi nơi chọn bài

**Files:** Modify `lib/progress/level_repository.dart` (nhận `unlocked`; `levelOf` giữ nguyên; thêm `effectiveLevelOf(subject)`; `record*Session` theo spec §4: tính từ cấp hiệu lực, không đổi khi cấp lưu > cấp miễn phí cuối và chưa mở khóa; providers `math/vietnamese/english/exploreLevelIndexProvider` trả cấp hiệu lực và watch `unlockProvider`), `lib/learning/today_lesson_provider.dart` (`viet` hiệu lực + chỉ glyph miễn phí khi khóa), `lib/features/game/race_controller.dart:290-291`, `lib/features/dictation/dictation_pick.dart` (`eligibleDictationIds(stats, {bool unlocked = true})` bỏ glyph khóa), các nơi gọi (`DictationScreen`, `FuelScreen`, `writing_map_screen` nút, `fuelHubProvider`, `eligibleSyllables` cũng theo `unlocked`); không chúc mừng lên cấp khi cấp hiệu lực không đổi (tìm nơi hiện chúc mừng sau buổi học). Test `test/progress/level_repository_lock_test.dart`, cập nhật test liên quan.
- [ ] **Step 1: Failing tests:** cấp lưu 7, khóa, buổi học kém → vẫn 7 (Review Focus 1); cấp lưu 2, khóa, buổi học tốt → lưu 3, provider vẫn trả 2; mở khóa → provider trả 3; Bài hôm nay khi khóa chỉ có glyph `net-*`/`so-*` và cấp ≤ 2; Nghe – viết/Nạp nhiên liệu không có chữ khi khóa; đua: câu hỏi Toán lấy ở cấp hiệu lực.
- [ ] **Step 2–4** (`flutter test` toàn bộ). **Step 5: Commit** `feat(billing): cấp hiệu lực khi chưa mở khóa`.

### Task 6: App — ổ khóa trên bản đồ

**Files:** Modify `lib/features/subject/{math,vietnamese,english,writing,geography}_map_screen.dart`, `lib/features/explore/explore_hub_screen.dart`; widget chung `lib/billing/locked_badge.dart` (`LockedBadge` biểu tượng ổ khóa) + hàm `sayLocked(WidgetRef)` nói câu khóa; Test `test/billing/map_locks_test.dart`.
- [ ] **Step 1: Failing tests:** khi khóa: ô Toán cấp 4 có `ValueKey('locked')`, chạm → `FakeSpeaker` nói "Phần này ba mẹ mở giúp bé nhé!", không điều hướng; ô cấp 1 bình thường; ô chữ `chu-a` trên bản đồ Viết khóa, `so-1` mở; khi mở khóa không có ô khóa nào; chữ trên ô khóa không nằm dưới `Opacity < 1`.
- [ ] **Step 2–4. Step 5: Commit** `feat(billing): ổ khóa trên bản đồ`.

### Task 7: App — dịch vụ mua, gửi máy chủ, đồng bộ gia đình

**Files:** pubspec `in_app_purchase: 3.2.3`; Create `lib/billing/purchase_service.dart` (`StoreGateway` interface bọc `InAppPurchase` để test; `PurchaseService`), `lib/billing/entitlement_sync.dart`; Modify `lib/app.dart` (khởi động lắng nghe), `lib/online/auth/session_controller.dart` (sau đăng nhập: gửi pending + đọc `/me`; đăng xuất: bỏ `family`); Test `test/billing/purchase_service_test.dart`.

**Produces:**
```dart
abstract class StoreGateway { Future<bool> isAvailable(); Future<String?> price(String productId); Stream<List<StorePurchase>> get purchases; Future<void> buy(String productId); Future<void> restore(); Future<void> complete(StorePurchase p); }
class StorePurchase { final String productId; final StorePurchaseStatus status; final String platform; final String transactionId; final String? originalTransactionId; final String? purchaseToken; final bool pendingComplete; }
final purchaseServiceProvider; // buy(), restore(), price, available
```
- [ ] **Step 1: Failing tests** (gateway giả, API giả): `purchased` → `unlock.source` có `store`, `complete` gọi 1 lần; đã đăng nhập → POST `/api/v1/purchases` đúng body (`purchaseKey` iOS = originalTransactionId), 200 → thêm `family`, xóa pending; lỗi mạng → pending còn, mở khóa vẫn còn (Review Focus 2); chưa đăng nhập → không gọi API, pending lưu (Review Focus 5); đăng nhập sau → pending được gửi; `/me` có `lifetime` → `family`, không có → bỏ `family` giữ `store`; `canceled`/`error` → không đổi; kho không khả dụng → `available == false`.
- [ ] **Step 2–4. Step 5: Commit** `feat(billing): mua, khôi phục và mở khóa gia đình`.

### Task 8: App — thẻ "ChipChip trọn đời", chính sách, tài liệu

**Files:** Create `lib/parent/screens/lifetime_card.dart`; Modify `lib/parent/screens/settings_tab.dart` (thêm thẻ), `lib/parent/screens/privacy_screen.dart` (`privacySections` thêm "Mua trong ứng dụng" — câu theo spec §7), website dữ liệu chính sách sinh lại theo `website/README.md`, `docs/PROJECT_STATE.md` (mục 6, 7: việc của chủ dự án §10, 8), `AGENTS.md` dòng mạng (thêm "kho ứng dụng khi mua"); Test `test/parent/lifetime_card_test.dart`, `test/website/privacy_export_test.dart` (đã có — sinh lại).
- [ ] **Step 1: Failing tests:** chưa mở: 2 nút (≥ 48), nút mua hiện giá từ gateway, bấm → `buy(lifetimeProductId)`; kho không khả dụng → nút mua tắt + dòng giải thích; đã mở `store` → "Đã mở khóa trọn đời" + "trên máy này"; `family` → "cho cả gia đình"; chính sách có đoạn "Mua trong ứng dụng".
- [ ] **Step 2–4:** `flutter analyze`, `flutter test`, `cd server && ./gradlew test`, `cd website && npm test && npm run build`. **Step 5: Commit** `feat(billing): thẻ mở khóa trong Góc ba mẹ, chính sách và tài liệu`.

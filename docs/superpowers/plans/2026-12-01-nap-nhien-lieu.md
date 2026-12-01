# Nạp nhiên liệu tên lửa Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Trò chơi viết trong Góc Chơi: 8 chữ, viết đúng nạp nhiên liệu (1 / ½ / 0 nấc), hết lượt tên lửa của bé phóng qua các mốc.

**Architecture:** Luật thuần Dart ở `lib/game/fuel/fuel_rules.dart`; lưu sao + kỷ lục qua `GameRepository`; màn `lib/features/game/fuel/` dùng lại bộ chấm Nghe – viết (`gradeDictation`, `dictationConfig`, `isShortBar`, `glyphInGroup`, `groupRuling`) và widget `DictationButton`, `DictationFlashPainter`, `dictationMessage`.

**Tech Stack:** Flutter 3.24.5, Riverpod, go_router, drift (không đổi schema).

**Spec:** `docs/superpowers/specs/2026-12-01-nap-nhien-lieu-design.md`

## Global Constraints

- `AGENTS.md`: dữ liệu trò chơi trong `lib/game/` + `game_*`; không gọi mạng; Riverpod; tokens; ảnh sẵn có qua `AppImages` / `RocketSprite.forItem(id).asset`; nút bé ≥ 64 / tablet ≥ 80; chuỗi tiếng Việt nguyên văn spec §5–6.
- Không bảng mới; không ghi `stroke_attempts`; kỷ lục chỉ trên máy (khoá thô `fuel.reach:<uuid>:<m>` trong `DeviceCounterStore`, không có dòng `game_counters`).
- Không đổi hành vi Nghe – viết, Đua tên lửa.
- Commit trên `chipchip` với 2 dòng trailer của phiên.

## Review Focus

1. Thoát màn giữa lượt / giữa lúc phóng → không cộng sao, không timer sót (Task 3 test).
2. Kho chữ đúng 3 chữ → lượt vẫn 8 chữ, không hai chữ giống nhau liền nhau (Task 1 test).
3. Reduce motion → màn phóng hiện ngay vị trí cuối, không animation treo test (Task 3 test).
4. Bấm "Chơi tiếp" hai lần nhanh / bấm "Xong" khi đang chờ chuyển chữ → không nhân đôi sao, không nhảy hai chữ (Task 2/3 test).
5. Thẻ kệ khi bé chưa có hồ sơ trò chơi (chưa chơi gì) → hiện "Kỷ lục: chưa có", không crash (Task 4 test).

---

### Task 1: Luật chơi + lưu trữ

**Files:** Create `lib/game/fuel/fuel_rules.dart`; Modify `lib/game/data/game_repository.dart`; Test `test/game/fuel_rules_test.dart`, `test/game/fuel_repository_test.dart`.

**Produces:**
```dart
const fuelRoundSize = 8;
enum FuelMilestone { none, clouds, moon, mars, saturn } // none: f < 2
String fuelMilestoneName(FuelMilestone m); // '', 'Mây', 'Mặt Trăng', 'Sao Hỏa', 'Sao Thổ'
FuelMilestone fuelMilestoneFor(double fuel); // ≥2 clouds, ≥4 moon, ≥6 mars, ≥8 saturn
double fuelFor({required int misses, required bool correct}); // correct&&misses==0 → 1, correct&&misses==1 → 0.5, else 0
List<String> pickFuelRound(List<String> eligible, math.Random rng, {Set<String> retry = const {}}); // length 8, retry first, refill by reshuffling, no equal neighbours (when eligible ≥ 2)
// GameRepository:
Future<int> addCosmicStars(int n);          // n ≤ 0 → no change; returns new total; bumps nothing else
Future<FuelMilestone> fuelBest();           // highest m with total(fuel.reach:<uuid>:<m.index>) > 0
Future<bool> recordFuelReach(FuelMilestone m); // adds 1 to that key (m != none); true when m > previous best
```
- [ ] **Step 1: Failing tests:** mốc ở 0, 1.5, 2, 3.5, 4, 6, 7.5, 8; `fuelFor` 3 trường hợp + (correct=false) → 0; `pickFuelRound` với 3 chữ (20 hạt giống): dài 8, mọi chữ thuộc eligible, không trùng liền kề, retry đứng đầu; với 10 chữ: 8 chữ khác nhau; repo (DB bộ nhớ, kid có uuid): `addCosmicStars(3)` tăng `totalStars()` 3; `addCosmicStars(0)` không đổi; `fuelBest()` ban đầu `none`; `recordFuelReach(moon)` → true, best = moon; `recordFuelReach(clouds)` → false, best vẫn moon; khoá không tạo dòng `game_counters`.
- [ ] **Step 2:** FAIL. **Step 3:** implement (`addCosmicStars` như `addTripStar` nhưng n; bump `gameDataRevisionProvider` là việc của màn). **Step 4:** PASS. **Step 5: Commit** `feat(game): luật và lưu trữ Nạp nhiên liệu`.

### Task 2: Màn viết một chữ (nạp)

**Files:** Create `lib/features/game/fuel/fuel_item.dart`; Test `test/features/game/fuel_item_test.dart`.

**Produces:**
```dart
class FuelItem extends ConsumerStatefulWidget {
  const FuelItem({required Glyph glyph, required GlyphRuling? group, required int step, required double fuel,
    required void Function(double gained, bool firstTry) onDone, super.key});
}
```
Bố cục: tiêu đề "Nạp nhiên liệu" + bước k/8; ô viết (như Nghe – viết, không mẫu); **bình nhiên liệu** (`ValueKey('fuel-tank')`, vẽ bằng code, 8 vạch, mức = `fuel` + nấc vừa nạp) bên phải ô viết (tablet) hoặc dưới ô viết (điện thoại); Chíp + câu; 3 nút "Nghe lại" / "Xóa" / "Xong".
- [ ] **Step 1: Failing tests** (glyph tổng hợp 2 nét như `dictation_item_test`, `FakeSpeaker`):
  - mở: "Nạp hai nét nào!" (spokenName "hai nét"); tiêu đề "Nạp nhiên liệu".
  - đúng lần đầu → "Tuyệt! Đầy một nấc!", 1.2 s → `onDone(1, true)`.
  - sai (2 nét đổi chỗ) → câu `dictationMessage(wrongOrder…)`, flash sau khi Chíp nói; viết đúng → "Được rồi! Thêm nửa nấc!" → `onDone(0.5, false)`.
  - sai hai lần → "Chữ này đây, mình viết chữ khác nhé!", flash cả chữ, sau khi nói xong → `onDone(0, false)`; không có guide/tô lại.
  - bấm "Xong" lần nữa trong lúc chờ → `onDone` chỉ 1 lần.
  - pop khi đang chờ → không `onDone`.
  - nút ≥ 64 (điện thoại) / ≥ 80 (tablet); có `fuel-tank`.
- [ ] **Step 2:** FAIL. **Step 3:** implement (dùng `gradeDictation(glyphInGroup(glyph, group), ink, dictationConfig(glyph, group), barConfig: …bar: true, isBar: isShortBar)`, `SpeechWait`, flash chỉ khi bé chưa viết lại). **Step 4:** PASS. **Step 5: Commit** `feat(game): màn nạp một chữ`.

### Task 3: Lượt + màn phóng + route

**Files:** Create `lib/features/game/fuel/fuel_screen.dart`, `lib/features/game/fuel/fuel_launch.dart`; Modify `lib/router.dart` (`/game/fuel`); Test `test/features/game/fuel_screen_test.dart`.

**Produces:** `class FuelScreen extends ConsumerStatefulWidget { const FuelScreen({math.Random? rng, super.key}); }` (`@visibleForTesting String? get currentGlyphId`), `class FuelLaunch extends StatefulWidget { const FuelLaunch({required String rocketAsset, required double fuel, required bool newRecord, required VoidCallback onAgain, required VoidCallback onBack}); }`.
- [ ] **Step 1: Failing tests** (DB bộ nhớ, đã tô `so-1`, `chu-a`, `hoa-a` với glyph tổng hợp 2 nét như `dictation_screen_test`):
  - 8 chữ đúng hết → màn phóng: "Tên lửa bay tới Sao Thổ!" và "Kỷ lục mới!"; `totalStars()` tăng đúng 8, một lần.
  - 8 chữ sai hai lần mỗi chữ → "Tên lửa bay lên một chút rồi! Lần sau mình nạp thêm nhé!", sao +0.
  - chơi lần 2 cùng mốc → không có "Kỷ lục mới!".
  - "Chơi tiếp" → lượt mới bắt đầu ở bước 1; "Về Góc Chơi" pop.
  - reduce motion (`MediaQuery(disableAnimations: true)`) → câu mốc hiện ngay, `pumpAndSettle` xong.
  - pop giữa lượt → sao không đổi.
- [ ] **Step 2:** FAIL. **Step 3:** implement. Màn phóng: `SpaceSkyPainter` làm nền, các mốc (Mây: icon `Icons.cloud`, Mặt Trăng: `Icons.nightlight_round`, Sao Hỏa: chấm tròn đỏ vẽ code, Sao Thổ: `AppImages.planet`) đặt ở 4 độ cao; tên lửa (`RocketSprite.forItem(selected).asset`) bay ≈ 2.5 s tới độ cao theo `fuel/8`; sao cộng và kỷ lục ghi **khi vào màn phóng**, một lần; `ref.read(gameDataRevisionProvider.notifier).state++` sau khi ghi. **Step 4:** PASS. **Step 5: Commit** `feat(game): lượt Nạp nhiên liệu và màn phóng`.

### Task 4: Thẻ trên kệ Góc Chơi

**Files:** Modify `lib/features/game/game_hub_screen.dart` (`_GameShelf` + thẻ `_FuelHero`); Test `test/features/game/game_hub_fuel_test.dart` (hoặc thêm vào test kệ sẵn có).

**Produces:** `final fuelHubProvider = FutureProvider<({bool open, FuelMilestone best, String rocket})>` (watch `gameDataRevisionProvider`, `writingStatsProvider` hoặc `glyphStats`).
- [ ] **Step 1: Failing tests:** chưa đủ chữ → thẻ "Nạp nhiên liệu" có "Bé tô thêm chữ để mở nhé!", chạm → Chíp nói câu đó, không điều hướng; đủ chữ → "Viết đúng để tên lửa bay cao!" + "Kỷ lục: chưa có", chạm → `/game/fuel`; có kỷ lục moon → "Kỷ lục: Mặt Trăng"; thẻ hiện cả khi công tắc đảo Khám phá tắt; cao ≥ 64.
- [ ] **Step 2:** FAIL. **Step 3:** implement (thẻ dưới thẻ đua; chiều cao như thẻ Chíp du lịch; kệ khi đảo tắt: đua + nạp nhiên liệu). **Step 4:** PASS; `flutter analyze` sạch; `flutter test` toàn bộ đạt (các test kệ cũ có thể cần cập nhật bố cục — ghi Ruling nếu sửa). **Step 5:** `docs/PROJECT_STATE.md` mục 6 thêm dòng "Nạp nhiên liệu tên lửa (2026-12-01)". **Commit** `feat(game): thẻ Nạp nhiên liệu trên kệ Góc Chơi`.

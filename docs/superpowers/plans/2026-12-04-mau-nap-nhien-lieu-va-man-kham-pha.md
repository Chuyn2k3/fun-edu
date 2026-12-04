# Mẫu Nạp nhiên liệu + màn chơi Đảo Khám phá Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Thẻ "Mẫu" + ô li chữ số trong Nạp nhiên liệu; màn chơi Khám phá ảnh to 2 + 1, nền cảnh đảo, ảnh nảy vào, lắc khi sai, thẻ đáp án + sao khi đúng.

**Architecture:** `RuledPaper` thêm `grid`; widget mẫu mới `GlyphModelCard` trong `lib/features/game/fuel/`. Màn khám phá tách phần trình bày ảnh sang `lib/features/explore/explore_choices.dart` (bố cục, hoạt ảnh, thẻ đáp án); `ShakeOnSeq` dùng chung ở `lib/ui/widgets/shake_on_seq.dart`.

**Tech Stack:** Flutter 3.24.5, Riverpod.

**Spec:** `docs/superpowers/specs/2026-12-04-mau-nap-nhien-lieu-va-man-kham-pha-design.md`

## Global Constraints

- `withOpacity`, tokens từ `tokens.dart`, ảnh qua `AppImages` / `island.islandImage`; `raisedDecoration`, `Pressable`.
- Nút/ảnh bé ≥ 64 (tablet ≥ 80); không tràn 320×568; chuỗi tiếng Việt: "Mẫu".
- Mọi hoạt ảnh tắt khi `MediaQuery.disableAnimations`.
- Không đổi chấm điểm, luật nấc, câu hỏi, thời gian chờ giọng; Nghe – viết không đổi.

## Review Focus

1. Nét bé vẽ đè vùng mẫu (bố cục góc) vẫn vào ô viết — Task 1 test.
2. Bấm ảnh khi thẻ đáp án đang hiện không làm gì / không nhân đôi — Task 2 test.
3. Chuyển câu khi hoạt ảnh nảy chưa xong: ảnh mới nảy lại từ đầu, không lỗi controller đã dispose — Task 2 test (pop giữa hoạt ảnh).
4. Câu ghép đôi ở 320×568 không tràn — Task 2 test.
5. Reduce motion: `pumpAndSettle` không treo — Task 2 test.

---

### Task 1: Mẫu + ô li Nạp nhiên liệu

**Files:** Modify `lib/features/writing/ruled_paper.dart`, `lib/features/game/fuel/fuel_item.dart`; Create `lib/features/game/fuel/glyph_model_card.dart`; Test `test/features/writing/ruled_paper_test.dart` (thêm), `test/features/game/fuel_item_test.dart` (thêm).

**Produces:** `RuledPaper({GlyphRuling? ruling, bool grid = false})`; `RuledPaper.gridColumns(Size) → List<double>` (x theo khoảng hàng, canh giữa); `GlyphModelCard({required Glyph model, required double size})` key ngoài `ValueKey('fuel-model')`.

- [ ] Test: `grid: true` không ruling → painter vẽ đường dọc (kiểm `gridColumns(Size(500,500))` không rỗng, khoảng cách = 100); mặc định không có.
- [ ] Test fuel: có `fuel-model` + text "Mẫu"; điện thoại 390×844 mẫu nằm trên ô viết (bottom của mẫu ≤ top của TracePad); tablet ngang 1180×820 mẫu đè góc, một nét vẽ bắt đầu trong vùng mẫu vẫn tạo ink (nút "Xong" bật); không tràn 320×568.
- [ ] FAIL → implement → PASS → commit `feat(game): mẫu chữ và ô li trong Nạp nhiên liệu`.

### Task 2: Màn chơi Đảo Khám phá

**Files:** Create `lib/ui/widgets/shake_on_seq.dart`, `lib/features/explore/explore_choices.dart`; Modify `lib/features/game/answer_keys.dart` (dùng `ShakeOnSeq`), `lib/features/explore/geography_session_screen.dart`; Test `test/features/explore/explore_choices_test.dart` (mới) + test màn cũ.

**Produces:** `ShakeOnSeq({required int seq, required Widget child})`; `ExploreChoices` nhận `questionIndex`, `choices`, `focus`, `subject`, `islandImage`, `wrongPick`, `wrongSeq`, `answeredIndex`, `onPick`, `landscape`; keys `geo-choice-i`, `geo-focus`, `explore-reveal`, `explore-scenery`.

- [ ] Test: 390×844 câu thường → choice 0 và 1 cùng `dy`, choice 2 thấp hơn và tâm x ≈ giữa; cỡ ≥ 150. Đúng → `explore-reveal` chứa tên; bấm choice khác không đổi gì. Sai → choice đó nằm trong `ShakeOnSeq`, câu "Thử lại nhé!". Reduce motion → `pumpAndSettle` xong, reveal có. Scenery có ở 390×844, không có ở 320×568. Không tràn 320×568 / 390×844 / 820×1180 / 1180×820 cho câu thường và ghép đôi.
- [ ] FAIL → implement → PASS; chạy `flutter test test/features/explore test/features/game` → commit `feat(explore): màn chơi ảnh to, cảnh đảo và hoạt ảnh`.

### Task 3: Hoàn tất

- [ ] `flutter analyze` sạch, `flutter test` đạt; PROJECT_STATE mục 6–7; commit + push.

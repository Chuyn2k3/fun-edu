# Nghe – viết tiếng Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Chíp đọc một tiếng ("cá"), bé tự viết cả tiếng trên ô li không mẫu, bấm "Xong" thì app chấm từng chữ và dấu.

**Architecture:** `lib/stroke/syllable.dart` tách tiếng thành glyph chữ + dấu, ghép tiếng mẫu trên một khung vuông cố định, và chấm bằng cách thử mọi cách gán nét (phần phụ liền/dồn sau, có/không dấu), mỗi chữ chấm bằng `gradeDictation` sẵn có. Màn `lib/features/dictation/syllable_*.dart` theo khuôn `DictationItem`/`DictationScreen`.

**Tech Stack:** Flutter 3.24.5 / Dart 3.5, Riverpod, go_router.

**Spec:** `docs/superpowers/specs/2026-12-01-nghe-viet-tieng-design.md`

## Global Constraints

- Như `AGENTS.md`: Riverpod; tokens; `AppImages` (ảnh Chíp có sẵn); `raisedDecoration`, `Pressable`; nút bé ≥ 64, tablet ≥ 80; tablet rẽ nhánh trong file; chuỗi tiếng Việt nguyên văn spec §8; offline.
- Không đổi `grader.dart`, `glyph_session.dart`, `writing_screen.dart`; không đổi hành vi Nghe – viết chữ (mọi test cũ trong `test/stroke/dictation*_test.dart`, `test/features/dictation/` giữ nguyên và xanh).
- Không bảng mới, không ghi `stroke_attempts`, không vở, không sao.
- Commit trên `chipchip` với 2 dòng trailer của phiên.

## Review Focus

1. Tiếng có chữ mà phần phụ nằm giữa (â: thân 2 nét + mũ; đ: thân + gạch) viết dồn mũ/gạch ra sau cùng với dấu thanh → vẫn đúng (Task 2 test "tôm"/"đồi").
2. Bé viết dấu thanh **trước** khi đội mũ ô (dồn sau, thứ tự lẫn) → vẫn đúng (Task 2 test "đồi" thứ tự dấu–mũ).
3. Bé bấm "Xong" với 1 nét → "thiếu nét", không crash (Task 2).
4. Tiếng 5 chữ "trăng" trên điện thoại 375 rộng: mọi chữ nằm trong khung, ô li không tràn (Task 1 test khung chứa mọi tiếng).
5. Thoát giữa lúc chờ 1.2 s → không timer, không `onDone` (Task 4).

---

### Task 1: Tách tiếng, ghép tiếng mẫu, khung viết

**Files:** Create `lib/stroke/syllable.dart`; Modify `lib/vietnamese/vietnamese_generator.dart` (xuất danh sách); Test `test/stroke/syllable_model_test.dart`.

**Interfaces — Produces:**
```dart
// vietnamese_generator.dart
const List<(String word, String spelling)> dictationSyllables; // từ 4 danh sách _syllableBuilds, _digraphs, _openRhymes, _closedRhymes (result, spellingSpeech)
// syllable.dart
class ParsedSyllable { final List<String> letterIds; final String? markId; final int? markOn; }
ParsedSyllable parseSyllable(String word);
class SyllableModel { final String word, spelling; final List<Glyph> letters; final Glyph? mark; final int? markOn; final GlyphRuling paper; }
SyllableModel buildSyllable(String word, String spelling, Map<String, Glyph> glyphs, GlyphRuling paper);
GlyphRuling syllablePaperFor(List<String> words, Map<String, Glyph> glyphs); // khung chung cho mọi tiếng
int bodyStrokeCount(Glyph letter); // số nét thân: nét 0 luôn là thân; các nét cuối liên tiếp ngắn hơn 2.5 ô li (0.2083 khung) là phần phụ
```
`letters`, `mark` ở toạ độ khung 12 ô li (đã dời); `paper` là khung vuông (frame units). Dùng `glyphInGroup(letter, paper)` / `glyphInGroup(mark, paper)` để có toạ độ khung viết.

- [ ] **Step 1: Failing tests** (`syllable_model_test.dart`, glyph thật từ `assets/glyphs`):
  - `parseSyllable`: "cá" → `[chu-c, chu-a]`, `dau-sac`, markOn 1; "trời" → `[chu-t, chu-r, chu-ow, chu-i]`, `dau-huyen`, 2; "quả" → `[chu-q, chu-u, chu-a]`, `dau-hoi`, 2; "khăn" → `[chu-k, chu-h, chu-aw, chu-n]`, null, null; "đồi" → `[chu-dd, chu-oo, chu-i]`, `dau-huyen`, 1; "ghế" → `[chu-g, chu-h, chu-ee]`, `dau-sac`, 2.
  - `every syllable parses to existing glyphs`: mọi mục `dictationSyllables` (40 mục) → mọi id có file trong `assets/glyphs/`.
  - `bodyStrokeCount`: chu-a 2, chu-i 1, chu-t 1, chu-oo 1, chu-aa 2, chu-dd 1? (đọc từ dữ liệu: thân = số nét trước chuỗi nét ngắn cuối), chu-c 1, chu-e 1.
  - `letters are left to right with a 0.6 ô li gap`: với "trời", maxX(chữ i) < minX(chữ i+1) và khoảng hở = 0.6/12 ± 1e-9.
  - `the mark sits over its vowel`: tâm x dấu = tâm x nguyên âm ± 1e-9; dấu trên: maxY(dấu) < minY(nguyên âm).
  - `one paper holds every syllable`: với `syllablePaperFor(tất cả 40 tiếng)`, mọi điểm của mọi chữ/dấu (sau `glyphInGroup`) nằm trong [0,1]; cạnh khung ≥ 14 ô li.
- [ ] **Step 2:** `flutter test test/stroke/syllable_model_test.dart` → FAIL (thiếu file).
- [ ] **Step 3: Implement.** Bảng tách dấu bằng map ký tự có dấu → (chữ gốc, dấu) cho mọi nguyên âm a ă â e ê i o ô ơ u ư y × 5 dấu. Ghép: theo spec §6 (khoảng 0.6 ô li, căn giữa ngang trong khung 12 ô li; dấu trên giữ khoảng cách dấu–đỉnh chữ a của mẫu gốc so với đỉnh nguyên âm; dấu nặng giữ khoảng cách so với đáy). `syllablePaperFor`: cạnh = max(14 ô li, rộng nhất + 2 ô li), tâm ngang 0.5, tâm dọc giữa đỉnh chữ cao nhất và đáy chữ thấp nhất của mọi tiếng; `cell`, `baseline` của chữ thường.
- [ ] **Step 4:** test → PASS; analyze sạch. **Step 5: Commit** `feat(stroke): tách và ghép tiếng mẫu cho Nghe – viết tiếng`.

### Task 2: Chấm một tiếng

**Files:** Modify `lib/stroke/dictation.dart` (tham số cỡ); Modify `lib/stroke/syllable.dart`; Test `test/stroke/syllable_grade_test.dart`.

**Interfaces:**
- Consumes: Task 1; `gradeDictation`, `dictationConfig`, `isShortBar`, `glyphInGroup`.
- Produces:
```dart
DictationResult gradeDictation(Glyph model, List<Stroke> drawn, GradeConfig config,
    {GradeConfig? barConfig, bool Function(Stroke, GradeConfig)? isBar,
     double minScale = dictationMinScale, double maxScale = dictationMaxScale});
enum SyllableError { missingStrokes, extraStrokes, forgotMark, wrongLetter, misplacedMark, wrongMark }
class SyllableResult { final bool ok; final SyllableError? error; final int? letterIndex;
  final DictationResult? inner; final List<List<Stroke>> letterStrokes; /* nét bé theo từng chữ (toạ độ khung viết) */
  final List<Stroke> markStrokes; }
SyllableResult gradeSyllable(SyllableModel model, List<Stroke> drawn);
const markMinScale = 0.5, markMaxScale = 2.5;
```

- [ ] **Step 1: Failing tests** (nét bé = nét mẫu trên khung viết, có biến đổi):
  - `every syllable written as the model is ok` (40 tiếng, thứ tự mẫu).
  - `each letter moved ±1 ô li and scaled 0.85–1.2 is ok` ("trời", "bóng", "khăn").
  - `details written after all bodies are ok`: "chim" = thân c, h, i, m rồi chấm i; "tôm" = t, o, m rồi gạch t, mũ ô, dấu; "đồi" = thân đ, o, i rồi **dấu huyền trước** rồi mũ, gạch đ, chấm i.
  - `a tone mark 1 ô li higher over ô is ok` ("tôm" không dấu thì dùng "đồi").
  - `a tone mark right of the hat is ok` ("ghế": dấu dời +1 ô li sang phải, ngang đỉnh mũ).
  - `sắc for huyền and hỏi for ngã are wrongMark` ("gà" viết sắc; "mũ" viết hỏi).
  - `a mark over the consonant is misplacedMark` ("cá": dấu dời lên trên chữ c).
  - `no mark is forgotMark` ("cá" bỏ nét dấu).
  - `có for cá is wrongLetter at 1` (không phải forgotMark).
  - `one stroke is missingStrokes`; `an extra stroke is extraStrokes`.
  - `the old dictation tests still pass` (chạy chung `test/stroke/dictation_test.dart`).
- [ ] **Step 2:** FAIL.
- [ ] **Step 3: Implement `gradeSyllable`.** Thuật toán:
  ```text
  bodies[i] = bodyStrokeCount(letter i); details[i] = n_i - bodies[i]; m = mark ? 1 : 0
  for each subset D ⊆ {i : details[i] > 0} (deferred letters), for each hasMark ∈ {m==1 ? [true,false] : [false]}:
    need = Σ n_i − Σ_{i∈D} details[i]   (inline part)  + Σ_{i∈D} details[i] + (hasMark?1:0)
    if need ≠ drawn.length: skip
    walk drawn: letter i takes bodies[i] strokes, then details[i] more if i ∉ D
    tail = remaining strokes; if hasMark: try each tail stroke as the mark (others to letters)
    assign other tail strokes to deferred letters: each to the deferred letter whose body bbox x-range
      (child coords) is nearest its centroid x, keeping order per letter; a letter must get exactly details[i]
    grade letters left→right with gradeDictation(glyphInGroup(letter, paper), strokes, dictationConfig(letter, paper), barConfig: …bar: true, isBar: isShortBar)
    if all letters ok and hasMark: position check (spec §7.4: x within vowel bbox −0.5/+1.5 ô li; above vowel body top = min y of its body strokes; nặng below max y)
      then gradeDictation(glyphInGroup(mark, paper), [markStroke], dictationConfig(mark, paper), minScale: 0.5, maxScale: 2.5)
  score = (allOk, lettersOkPrefix, markErrorsOnly) — pick best; none matched count → missing/extra by comparing drawn.length with Σn_i + m
  forgotMark only when the best candidate is hasMark=false with all letters ok and the word has a mark
  ```
- [ ] **Step 4:** PASS (+ `test/stroke/` toàn bộ). **Step 5: Commit** `feat(stroke): chấm một tiếng cho Nghe – viết tiếng`.

### Task 3: Chọn tiếng

**Files:** Modify `lib/features/dictation/dictation_pick.dart`; Test `test/features/dictation/dictation_pick_test.dart` (thêm test).

**Interfaces — Produces:**
```dart
List<String> eligibleSyllables(Map<String, GlyphStat> stats, {List<(String, String)> syllables = dictationSyllables}); // word list
```
`pickDictationRound` dùng lại cho danh sách word.

- [ ] **Step 1: Failing tests:** chỉ tiếng có mọi `letterIds` và `markId` có `completions ≥ 1`; "cá" cần chu-c, chu-a, dau-sac; thiếu dau-sac → loại; giữ thứ tự danh sách.
- [ ] **Step 2:** FAIL. **Step 3:** implement. **Step 4:** PASS. **Step 5: Commit** `feat(dictation): chọn tiếng cho Nghe – viết tiếng`.

### Task 4: Màn viết một tiếng

**Files:** Create `lib/features/dictation/syllable_item.dart`; Modify `lib/features/dictation/dictation_item.dart` (đổi `_FlashPainter` → `DictationFlashPainter` công khai, không đổi hành vi); Test `test/features/dictation/syllable_item_test.dart`.

**Interfaces — Produces:**
```dart
String syllableMessage(SyllableResult r, SyllableModel m); // câu theo bảng spec §8
class SyllableItemOutcome { final bool correct; }
class SyllableItem extends ConsumerStatefulWidget {
  const SyllableItem({required SyllableModel model, required int step, required int totalSteps,
    required void Function(SyllableResult wrong) onWrong, required void Function(SyllableItemOutcome) onDone, super.key});
}
```
- [ ] **Step 1: Failing tests** (glyph thật, `FakeSpeaker`, điện thoại 390×844 + tablet 1024×1366):
  - `syllableMessage` đủ 6 câu spec §8 ("Bé quên dấu sắc rồi!", "Tiếng này còn thiếu nét. Bé viết lại nhé!", "Tiếng này thừa nét rồi. Bé viết lại nhé!", "Chữ cờ chưa đúng. Bé xem Chíp viết nhé!" (spokenName chu-c), "Dấu sắc đặt trên chữ a nhé!", "Dấu sắc chưa đúng. Bé xem Chíp viết nhé!").
  - mở: "Bé viết tiếng cá nhé!"; tiêu đề "Nghe – viết tiếng"; không hiện "cá"; "Nghe lại" nói "cá. cờ a ca sắc cá".
  - dải viết hiển thị (`ValueKey('syllable-band')`).
  - viết đúng "cá" (nét mẫu) → "Đúng rồi! Bé viết tiếng cá đẹp lắm!", 1.2 s → `onDone(correct: true)`.
  - bỏ dấu → "Bé quên dấu sắc rồi!", `onWrong` 1 lần, flash (`ValueKey('dictation-flash')`) sau khi Chíp nói xong.
  - sai 3 lần → "Bé tô lại tiếng mẫu nhé!", guide = mọi nét mẫu; tô xong → `onDone(correct: false)`.
  - pop khi đang chờ → không `onDone`.
  - nút ≥ 64 / tablet ≥ 80.
- [ ] **Step 2:** FAIL. **Step 3: Implement** theo khuôn `DictationItem` (dùng `DictationButton`, `DictationFlashPainter`, `SpeechWait`, flash chỉ khi bé chưa viết lại). Flash chữ sai: nét mẫu của chữ đó căn theo bbox nét bé của chữ đó (dời + co như `gradeDictation`, chiều ngược lại); flash dấu: dấu mẫu dời tới trên nguyên âm của bé. Dải viết: `Container` màu `AppColors.background` phủ từ 3 ô li trên đường x-height tới 3 ô li dưới baseline, nằm dưới `RuledPaper`. Lần tô lại: `GlyphSession` trên glyph ghép mọi nét mẫu (chữ theo thứ tự rồi dấu).
- [ ] **Step 4:** PASS; test Nghe – viết chữ cũ vẫn xanh. **Step 5: Commit** `feat(dictation): màn viết một tiếng`.

### Task 5: Lượt, lối vào, tài liệu

**Files:** Create `lib/features/dictation/syllable_screen.dart`; Modify `lib/router.dart` (`/dictation/tieng`), `lib/features/subject/writing_map_screen.dart` (2 nút), `docs/PROJECT_STATE.md`; Test `test/features/dictation/syllable_screen_test.dart`, `test/features/writing_map_test.dart`.

**Interfaces — Produces:** `class SyllableDictationScreen extends ConsumerStatefulWidget { const SyllableDictationScreen({math.Random? rng, super.key}); }`

- [ ] **Step 1: Failing tests:**
  - bản đồ: đã tô chu-c, chu-a, dau-sac, chu-b, chu-l, chu-g, dau-huyen (đủ "cá", "lá", "gà", "ba"?) → có nút "Nghe – viết tiếng"; nút cũ nay là "Nghe – viết chữ"; < 3 tiếng → không có nút tiếng; bấm → `/dictation/tieng`.
  - lượt 3 tiếng (rng cố định, glyph thật) viết đúng hết → "Bé viết đúng 3/3 tiếng!" + "Chơi tiếp", "Về bản đồ"; không thêm dòng `stroke_attempts`.
  - "Chơi tiếp" đưa lại tiếng vừa sai.
- [ ] **Step 2:** FAIL. **Step 3: Implement** theo khuôn `DictationScreen` (đọc glyph list + stats một lần, `syllablePaperFor` cho mọi 40 tiếng, `KeyedSubtree` theo bước). **Step 4:** PASS; `flutter analyze` sạch; `flutter test` toàn bộ đạt.
- [ ] **Step 5:** `docs/PROJECT_STATE.md` mục 6 thêm dòng "Nghe – viết tiếng (2026-12-01)". **Commit** `feat(dictation): lượt Nghe – viết tiếng và nút trên bản đồ Viết`.

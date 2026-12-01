# Nghe – viết tiếng — thiết kế

Ngày: 2026-12-01 · Nhánh `chipchip` · Trạng thái: chờ chủ dự án duyệt (đã qua rà soát của builder)

## 1. Ý định

Mở rộng Nghe – viết (spec `2026-12-01-nghe-viet-design.md`, đã xong) từ **một chữ
cái** lên **một tiếng**: Chíp đọc "cá", bé tự viết "c", "a" rồi đánh dấu sắc trên
ô li, không có mẫu, bấm "Xong" thì app chấm từng chữ và dấu. Đây là bước bé tự viết
được điều đã học ở cấp "Ghép tiếng" của môn Tiếng Việt (ở đó bé chỉ chọn đáp án).

Không cần ảnh mới.

## 2. Mục tiêu / không làm / phản mục tiêu

**Mục tiêu**
- Lượt 5 tiếng; bé viết **tự do trên một dòng ô li** (chủ dự án chọn **A**), tự canh
  khoảng cách giữa các chữ.
- Viết hết chữ rồi mới đánh dấu (như ở trường); bấm "Xong" mới chấm.
- Sai: Chíp nói chữ nào / dấu nào sai, nét mẫu của chữ (hoặc dấu) đó chạy lại.
  Sai lần 3 → hiện cả tiếng mẫu để bé tô lại.

**Không làm (lần này)**
- Tiếng chưa có trong các danh sách môn Tiếng Việt; từ hai tiếng ("con mèo").
- Lưu tiếng vào "Vở của bé" (vở mỗi trang là một chữ cái) và ghi `stroke_attempts`.
- Chữ hoa trong tiếng.
- **Viết nối nét** (cả tiếng một nét liền): bé viết **rời từng chữ** như khi tô
  trong app. Viết nối thì số nét ít hơn → "Tiếng này còn thiếu nét". *(Quyết định
  của mình — app dạy chữ rời, lớp 1 mới tập nối nét.)*

**Phản mục tiêu**
- Bé viết đúng tiếng, chỉ khác khoảng cách giữa chữ hay chỗ đặt trên dòng, mà bị
  chấm sai.
- Dấu đúng hình nhưng cao/thấp hơn mẫu một chút (ví dụ trên ô, ơ, ê dấu nằm cao hơn
  trên a) mà bị chấm sai.
- Viết sai chữ, thiếu dấu, sai dấu (sắc ↔ huyền, hỏi ↔ ngã), dấu đặt lên chữ khác
  mà vẫn được khen.
- Gọi mạng.

## 3. Ràng buộc

- Như Nghe – viết chữ: quy tắc `AGENTS.md` (Flutter 3.24.5, Riverpod, tokens, ảnh
  qua `AppImages`, nút bé ≥ 64 / tablet ≥ 80, tiếng Việt, offline).
- **Không đổi** `grader.dart`, `glyph_session.dart`, `writing_screen.dart`, và
  **không đổi hành vi** của Nghe – viết chữ (`gradeDictation` chỉ được thêm tham số
  tuỳ chọn có giá trị mặc định giữ nguyên kết quả cũ).
- Không bảng mới, không đổi schema, không ghi dữ liệu nào cho tiếng.

## 4. Các hướng đã cân nhắc

1. **Ghép tiếng mẫu + tách nét theo số nét (đã chọn).** Xếp các chữ mẫu cạnh nhau
   thành tiếng mẫu; nét bé viết chia theo thứ tự: chữ 1 có n₁ nét → n₁ nét đầu,
   ..., dấu là (các) nét cuối. Mỗi chữ chấm riêng bằng `gradeDictation` (tự căn
   chữ, nên khoảng cách không quan trọng). Dấu chấm hình dạng + vị trí tương đối với
   nguyên âm.
2. Tách chữ theo khoảng trống giữa các nét: hỏng khi bé viết sát, và với chữ có nét
   rời (a, d, đ).
3. Nhận dạng chữ tự do: thừa, vì đã biết tiếng cần viết.

## 5. Nội dung

- Nguồn: 4 danh sách sẵn có trong `lib/vietnamese/vietnamese_generator.dart`:
  `_syllableBuilds`, `_digraphs`, `_openRhymes`, `_closedRhymes` (40 tiếng, mỗi
  tiếng có `result` và `spellingSpeech`). Xuất ra một danh sách công khai (ví dụ
  `const dictationSyllables = <(String word, String spelling)>[...]`) dùng lại đúng
  các mục đó — không chép tay.
- Tách tiếng thành chữ + dấu: mỗi ký tự có dấu thanh (á à ả ã ạ, ế ồ ở ...) tách
  thành chữ gốc + dấu. Chữ gốc → glyph: a `chu-a`, ă `chu-aw`, â `chu-aa`, đ
  `chu-dd`, ê `chu-ee`, ô `chu-oo`, ơ `chu-ow`, ư `chu-uw`, còn lại `chu-<chữ>`.
  Dấu → `dau-sac|huyen|hoi|nga|nang`. Mỗi tiếng có tối đa một dấu.
- **Tiếng đủ điều kiện:** mọi glyph chữ và glyph dấu của tiếng có
  `completions ≥ 1` (bé đã tô xong). Nút "Nghe – viết tiếng" hiện khi có **≥ 3**
  tiếng đủ điều kiện.

## 6. Tiếng mẫu và khung viết (`lib/stroke/syllable.dart`)

- Mọi glyph chữ nằm trong khung 12 ô li chung (cell 1/12, baseline 0.667), mỗi chữ
  căn giữa khung. **Ghép:** lấy khoảng x của từng chữ (min..max của các điểm), xếp
  trái sang phải, cách nhau **0.6 ô li**; cả tiếng căn giữa theo chiều ngang.
- **Dấu:** glyph dấu được vẽ sẵn ở vị trí trên chữ a (`context: chu-a`). Dời dấu
  theo chiều ngang cho tâm x của dấu trùng tâm x của nguyên âm mang dấu; chiều dọc:
  dấu trên (sắc, huyền, hỏi, ngã) đặt cách đỉnh nguyên âm đúng như khoảng cách
  dấu–đỉnh chữ a trong mẫu gốc; dấu nặng giữ cách đáy như với chữ a.
- **Khung viết:** một khung vuông **cố định cho mọi tiếng** (cỡ không lộ số chữ):
  cạnh = max(14 ô li, bề ngang tiếng dài nhất + 2 ô li), căn giữa theo chiều ngang
  khung 12 ô li, theo chiều dọc căn giữa dải viết (từ đường trên của chữ cao b/h/k
  đến đáy chữ có chân g/y/p). Vẽ bằng `RuledPaper` như cũ; **dải viết** (từ 3 ô li
  trên đường kẻ đậm x-height đến 3 ô li dưới baseline) tô nền nhạt để bé biết viết ở
  đâu; phần còn lại của khung để trắng.
- Kết quả: `SyllableModel { String word; String spelling; List<Glyph> letters;
  Glyph? mark; int? markOn; GlyphRuling paper; }` — `letters`/`mark` ở toạ độ khung
  12 ô li (đã dời), `markOn` = chỉ số chữ mang dấu.

## 7. Chấm một tiếng (`gradeSyllable`)

Đầu vào: `SyllableModel`, nét bé (toạ độ khung viết 0..1).

Mỗi chữ có **thân** (các nét đầu) và **phần phụ** (các nét cuối thuộc loại: chấm
của i, gạch của t và đ, mũ của â ê ô, ngoặc của ă, móc của ơ ư — builder đánh dấu
từ dữ liệu glyph: các nét cuối ngắn hơn 2.5 ô li, như `shortStrokeLength`).

1. **Thứ tự được chấp nhận** *(quyết định của mình sau rà soát)*: thân các chữ theo
   thứ tự trái sang phải; phần phụ của mỗi chữ **hoặc** viết ngay sau thân chữ đó,
   **hoặc** để dồn ra sau khi viết xong mọi thân chữ (bé hay viết "chim" rồi mới
   chấm i, "tôm" rồi mới đội mũ); dấu thanh là nét cuối cùng hoặc nằm trong nhóm
   viết dồn sau. Nét viết dồn được gán cho chữ có khoảng x gần tâm nét nhất (dấu
   thanh: nét dồn khớp hình dấu nhất, xem bước 4).
2. **Tách nét:** thử mọi cách hiểu hợp lệ — mỗi chữ "phần phụ liền" hay "dồn sau"
   (≤ 2⁵ = 32 cách), và với tiếng có dấu thì cả cách hiểu "bé quên dấu". Chấm từng
   cách (bước 3–4) và lấy cách **tốt nhất**: đúng hết > nhiều chữ đúng liên tiếp từ
   trái hơn > lỗi về dấu > lỗi về chữ. Không cách nào khớp số nét → **thiếu nét** /
   **thừa nét**. **Quên dấu** chỉ khi cách tốt nhất là mọi chữ đúng mà không có nét
   dấu. *(Nhờ vậy "có" viết thay "cá" ra **chữ sai**, không ra "quên dấu".)*
3. **Từng chữ:** `gradeDictation(letterOnPaper, nétCủaChữ, dictationConfig(letter,
   paper), barConfig: ..., isBar: isShortBar)` — dùng nguyên luật của Nghe – viết
   chữ (căn chữ riêng, cỡ 0.6–1.6×, nét ngang ngắn nới ×1.25). Chữ sai đầu tiên →
   lỗi **chữ sai** (kèm lỗi nét bên trong để chọn câu nói).
4. **Dấu** (khi mọi chữ đúng):
   - **Vị trí:** tâm dấu của bé phải nằm trong khoảng x của nguyên âm mang dấu (của
     bé, toạ độ gốc), nới thêm 0.5 ô li bên trái và **1.5 ô li bên phải**; dấu trên:
     tâm y **trên đỉnh thân** nguyên âm (đường x-height của bé, không tính mũ/móc) —
     nên dấu viết **trên mũ hoặc lệch phải cạnh mũ** của ê, ô, â đều đúng *(quyết
     định của mình)*; dấu nặng: tâm y **dưới đáy** nguyên âm (chưa tiếng nào trong 40
     tiếng có dấu nặng; giữ luật cho sau này). Sai → **dấu sai chỗ**.
   - **Hình:** `gradeDictation(markOnPaper, nétDấu, config của dấu)` với giới hạn cỡ
     riêng cho dấu **0.5–2.5×** (bé hay viết dấu to; thêm tham số tuỳ chọn
     `minScale/maxScale` cho `gradeDictation`, mặc định 0.6/1.6). Sai → **dấu sai**.
5. Kết quả: `SyllableResult { ok, error (SyllableError), letterIndex?, inner
   (DictationResult?), letterStrokes, markStrokes }` — nét bé theo từng chữ / dấu, để
   vẽ nét mẫu của chữ sai **đè đúng chỗ bé đã viết chữ đó** (căn nét mẫu vào khung bao
   nét bé).
6. **Thiếu hoặc thừa đúng một phần phụ / dấu** (tôm → tom, chim không chấm, con →
   cơn, ba → bá): app thử bỏ một phần phụ của từng chữ, hoặc bỏ từng nét thừa; cách nào
   khớp thì báo **chữ sai** ở chữ đó (nét thừa: chữ gần nét đó nhất) để Chíp chỉ đúng
   chữ. Chỉ khi không cách nào giải thích được mới báo "thiếu nét" / "thừa nét".
   *(Bổ sung sau rà soát.)*
7. **Chấm của chữ i** phải là một chấm hoặc gạch ngắn (≤ 1/4 cỡ chữ), không phải nét
   dài kết thúc gần chỗ chấm (áp dụng cả Nghe – viết chữ). *(Bổ sung sau rà soát.)*

Test bắt buộc (với glyph thật, trên khung viết): mọi tiếng trong danh sách viết đúng
mẫu → đúng; cùng tiếng viết phần phụ dồn sau ("chim": c, h, ı, m rồi chấm i; "tôm":
t, o, m rồi mũ rồi dấu) → đúng; "có" viết thay "cá" → chữ sai (không phải quên dấu); dời từng chữ ±1 ô li và co 0.85–1.2 → đúng; dấu cao hơn 1 ô li (ô, ơ, ê)
→ đúng; sắc ↔ huyền, hỏi ↔ ngã → sai; dấu đặt lên phụ âm → dấu sai chỗ; quên dấu;
thiếu/thừa nét; đổi một chữ (cá → có) → chữ sai.

## 8. Màn

- **Lối vào:** trên bản đồ Viết, cạnh nút "Nghe – viết" hiện có (đổi tên thành
  **"Nghe – viết chữ"**) thêm nút **"Nghe – viết tiếng"** (`/dictation/tieng`), mỗi
  nút chỉ hiện khi đủ điều kiện (≥ 3 chữ / ≥ 3 tiếng). Hai nút cùng một hàng (điện
  thoại: hai nút chia đôi hàng, cao ≥ 64).
- **Một tiếng:** giống `DictationItem` (tiêu đề "Nghe – viết tiếng" + bước k/5, 3 nút
  "Nghe lại" / "Xóa" / "Xong", tablet rẽ nhánh trong file):
  - Mở: "Bé viết tiếng {word} nhé!". **"Nghe lại"**: "{word}. {spelling}" (đánh vần
    giúp bé, ví dụ "cá. cờ a ca sắc cá").
  - Đúng: "Đúng rồi! Bé viết tiếng {word} đẹp lắm!" → 1.2 s sau sang tiếng tiếp.
  - Sai (câu theo lỗi, rồi nét mẫu chạy lại sau khi Chíp nói xong, chỉ khi bé chưa
    viết lại):

    | Lỗi | Câu | Nét mẫu chạy lại |
    |---|---|---|
    | quên dấu | "Bé quên dấu {tên dấu} rồi!" | dấu mẫu, trên nguyên âm của bé |
    | thiếu nét | "Tiếng này còn thiếu nét. Bé viết lại nhé!" | không |
    | thừa nét | "Tiếng này thừa nét rồi. Bé viết lại nhé!" | không |
    | chữ sai | "Chữ {chữ} chưa đúng. Bé xem Chíp viết nhé!" | cả chữ mẫu, đè chỗ bé viết chữ đó |
    | dấu sai chỗ | "Dấu {tên dấu} đặt trên chữ {nguyên âm} nhé!" (nặng: "dưới chữ") | dấu mẫu, trên nguyên âm của bé |
    | dấu sai | "Dấu {tên dấu} chưa đúng. Bé xem Chíp viết nhé!" | dấu mẫu, trên nguyên âm của bé |

    `{chữ}` đọc theo `spokenName` của glyph ("chữ cờ"); `{tên dấu}`: sắc, huyền,
    hỏi, ngã, nặng; `{nguyên âm}`: tên chữ ("a", "ô").
  - Sai lần 3: "Bé tô lại tiếng mẫu nhé!", hiện cả tiếng mẫu, bé tô theo thứ tự (các
    chữ rồi dấu) như màn tô, xong → "Bé tô đẹp lắm!" → sang tiếng tiếp, tính chưa
    đúng.
- **Cuối lượt:** "Bé viết đúng {k}/{n} tiếng!", "Chơi tiếp" (ưu tiên tiếng vừa sai)
  và "Về bản đồ". Không cộng sao, không lưu gì.

## 9. Kiểm thử

- Đơn vị: `test/stroke/syllable_model_test.dart` (tách/ghép) và `test/stroke/syllable_grade_test.dart` (danh sách §7) + tách tiếng (§5: "trời" →
  t, r, ơ + huyền trên ơ; "quả" → q, u, a + hỏi trên a; "khăn" → k, h, ă, n, không
  dấu).
- Widget: lối vào (hai nút, điều kiện hiện), một tiếng đúng / quên dấu / dấu sai chỗ
  / sai 3 lần, cuối lượt k/n, "Chơi tiếp", điện thoại + tablet.
- `flutter analyze` sạch, `flutter test` đạt hết; các test Nghe – viết chữ giữ
  nguyên.

## 10. Phần để builder tự quyết

- Cách dùng lại `DictationItem`/`DictationScreen` (tách phần chung hay màn riêng),
  miễn hành vi Nghe – viết chữ không đổi.
- Màu và độ đậm của dải viết (lấy từ tokens), tên file/route chi tiết.
- Cách xuất danh sách tiếng từ `vietnamese_generator.dart` (miễn không chép tay).

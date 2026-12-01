# Nghe – viết (dictation) — thiết kế

Ngày: 2026-12-01 · Nhánh `chipchip` · Trạng thái: chờ chủ dự án duyệt bản cuối

## 1. Ý định

Bé đã tô theo mẫu được nhiều chữ, số. Bước tiếp theo tự nhiên là **tự viết khi
nghe**: Chíp đọc "Bé viết chữ b nhé", bé viết lên ô li **không có nét mẫu**, app
chấm rồi khen hoặc dạy lại. Tính năng dựa vào thế mạnh riêng của app (chấm từng
nét đúng thứ tự, đúng chiều) và chuyển bé từ "tô" sang "viết".

Không cần ảnh mới (chủ dự án yêu cầu tính năng không phụ thuộc ảnh).

## 2. Mục tiêu / không làm / phản mục tiêu

**Mục tiêu**
- Một lượt Nghe – viết gồm 5 chữ, mở từ bản đồ Viết.
- Bé viết hết các nét, bấm **"Xong"**, app mới chấm (chủ dự án chọn **B**).
- Sai: Chíp nói nét nào sai, nét mẫu của nét đó chạy lại một lần trên ô, bé xóa và
  viết lại cả chữ.
- Chấm được chữ bé viết lệch chỗ hoặc to/nhỏ hơn mẫu một chút (xem §5).

**Không làm (lần này)**
- Nhận dạng chữ tự do (đoán bé viết chữ gì).
- Nghe – viết cả tiếng/từ (ví dụ "ba", "bà") — để sau.
- Dấu thanh đứng riêng (`dau-*`) và nét cơ bản (`net-*`): không hỏi.
- Không đổi màn tô (`WritingScreen`) hay luật chấm khi tô.

**Phản mục tiêu** (làm được nhưng coi như hỏng)
- Bé viết đúng hình, chỉ lệch chỗ/cỡ, mà vẫn bị chấm sai.
- Bé viết sai thứ tự nét hoặc ngược chiều mà vẫn được khen.
- Bé không biết phải làm gì tiếp sau khi sai (kẹt màn).
- Tính năng gọi mạng, hoặc gửi nét vẽ lên máy chủ.

## 3. Ràng buộc

- Quy tắc `AGENTS.md`: Flutter 3.24.5, Riverpod, màu/bóng từ `tokens.dart`, ảnh qua
  `lib/ui/assets.dart` (chỉ dùng ảnh Chíp có sẵn), thẻ `raisedDecoration`,
  `Pressable`, nút bé ≥ 64 (≥ 80 tablet), tablet rẽ nhánh trong cùng file, chuỗi
  tiếng Việt, tương phản ≥ 4.5:1.
- Offline 100%, không gọi mạng. `stroke_attempts` không rời máy.
- Không đổi bảng drift nếu tránh được (xem §7).
- Không đổi hành vi `lib/stroke/grader.dart`, `glyph_session.dart` (website dùng bản
  TS khớp từng luật qua `website/test/fixtures/grading.json`). Code mới đặt ở file
  mới trong `lib/stroke/`.

## 4. Các hướng đã cân nhắc

1. **Màn mới, dùng lại khối có sẵn (đã chọn).** `DictationScreen` riêng, dùng
   `TracePad` (không truyền `guide`), `RuledPaper`, `ChipSays`, giọng Chíp; thêm bộ
   chấm cả chữ `gradeDictation` trong file mới. Màn tô không bị đụng.
2. Thêm chế độ "ẩn mẫu" vào `WritingScreen`: ít file hơn nhưng màn ~650 dòng chạy
   theo kiểu chấm từng nét; trộn kiểu chấm cả chữ dễ làm hỏng phần tô.
3. Nhận dạng chữ tự do: thừa (đã biết chữ cần viết) và không chỉ được nét nào sai.

Chủ dự án giao phần "làm thế nào" cho mình; hướng 1 là lựa chọn của mình.

## 5. Chấm cả chữ (`lib/stroke/dictation.dart`)

Đầu vào: glyph mẫu **trong khung viết** (`glyph.inWindow()`), danh sách nét bé vẽ
(toạ độ pad 0..1 như khi tô), `GradeConfig.forGlyph(glyph)`.

1. **Số nét:** khác số nét mẫu → sai.
   - Ít hơn: lỗi "thiếu nét" (báo nét đầu tiên còn thiếu).
   - Nhiều hơn: lỗi "thừa nét".
2. **Căn chữ:** lấy khung bao (bounding box) của toàn bộ nét bé và của toàn bộ nét
   mẫu. Biến đổi chữ của bé bằng **dời + co giãn đều một hệ số** sao cho tâm khung
   trùng nhau và cạnh lớn của khung bằng nhau. Hệ số co giãn giới hạn trong
   [0.6, 1.6] — ngoài khoảng đó là chữ quá bé/quá to: lỗi "viết to/nhỏ quá" (vẫn
   nói được, không chấm hình). Trường hợp suy biến (mẫu hoặc bé chỉ có chấm, cạnh
   ≈ 0): chỉ dời, không co giãn.
3. **Chấm từng nét theo thứ tự** bằng `gradeStroke(nét bé đã căn [i], nét mẫu [i],
   config)` — dùng lại nguyên luật 1–6 (chấm chấm, quá ngắn, ngược chiều, lệch, nét
   ngắn đúng đầu cuối).
4. **Sai thứ tự:** nếu nét i sai nhưng khớp (ok hoặc chỉ ngược chiều) một nét mẫu j
   ≠ i → lỗi `wrongOrder` cho nét i (giống `GlyphSession`).
5. Kết quả: `DictationResult { ok, firstWrong (chỉ số nét mẫu), error, aligned
   (các nét đã căn, để lưu/hiển thị), perStroke }`. Đúng khi mọi nét ok.

Chữ thường và chữ hoa (o/O, c/C, s/S…): hệ số co giãn tính so với mẫu **trong
khung nhóm**, nên viết O cao ~2.5 lần o khi được hỏi "chữ o" sẽ vượt [0.6, 1.6] →
"Bé viết vừa trong ô li nhé!". *(Quyết định của mình.)*

Khoan dung: dùng đúng `config` của khi tô. Nếu thử thật thấy quá chặt, builder
được nới `tolerance` cho Nghe – viết **tối đa ×1.25** và phải ghi lại trong mục 6
của `PROJECT_STATE.md`. Test đơn vị phải có: chữ mẫu dời/co 0.8×/1.3× vẫn đúng;
đảo thứ tự 2 nét → `wrongOrder`; một nét vẽ ngược → `wrongDirection`; thiếu nét;
thừa nét; chữ khác (ví dụ vẽ "o" khi hỏi "c") → sai.

## 6. Màn Nghe – viết

**Vào:** nút "Nghe – viết" trên `WritingMapScreen` (dưới tiêu đề, trên lưới), bé
bấm → `/dictation`. Nút chỉ hiện khi có **≥ 3 chữ đủ điều kiện**.

**Chữ đủ điều kiện:** id trong `writingLadder`, bắt đầu bằng `so-`, `chu-` hoặc
`hoa-`, và `glyphStats()[id].completions ≥ 1` (bé đã tô xong ít nhất một lần).

**Chọn 5 chữ:** ngẫu nhiên không lặp trong các chữ đủ điều kiện; khi bé bấm
"Chơi tiếp", lượt mới ưu tiên các chữ vừa viết sai ở lượt trước (chỉ nhớ trong bộ
nhớ lúc đang chơi, không lưu sang ngày khác). *(Quyết định của mình.)* Có ít hơn 5 chữ thì lượt ngắn hơn
(3–4 chữ).

**Một chữ:**
1. Chíp nói: "Bé viết {spokenName} nhé!" (`glyph.spokenName`, ví dụ "chữ bê",
   "số ba"). Tiêu đề màn **không** hiện chữ (chỉ "Nghe – viết" + bước 2/5), vì hiện
   chữ là lộ đáp án. Nút **"Nghe lại"** đọc lại.
2. Ô li hiện dòng kẻ, **không** nét mẫu, không chấm xanh điểm đầu. *(Quyết định
   của mình sau rà soát.)* Không dùng khung riêng của từng chữ (`glyph.inWindow()`)
   vì khung đổi theo chữ làm lộ đáp án (chữ có nét cao thì ô cao hơn). Dùng **một
   khung cố định cho mỗi nhóm**: số, chữ thường (`chu-`), chữ hoa (`hoa-`) — Chíp
   đã đọc rõ nhóm ("số…", "chữ…", "chữ hoa…"). Builder chọn khung mỗi nhóm đủ chứa
   mọi chữ trong nhóm (ví dụ hợp các khung của nhóm) và ánh xạ glyph mẫu vào khung
   đó; căn chữ, kiểm cỡ, flash và `drawn` đều dùng toạ độ khung nhóm.
3. Bé vẽ; mỗi nét in ra như mực (`inked`). Nút **"Xóa"** xóa hết; nút **"Xong"**
   (chính, màu cam) bật khi có ≥ 1 nét.
4. Bấm "Xong" → chấm (§5):
   - **Đúng:** ảnh Chíp vui, "Đúng rồi! Bé viết {spokenName} đẹp lắm!", 1.2 s sau
     sang chữ tiếp.
   - **Sai:** Chíp động viên, câu theo lỗi (bảng dưới), nét mẫu **của nét sai**
     chạy lại một lần (cùng hiệu ứng flash của màn tô) đè lên chỗ đúng của ô. Chữ
     của bé mờ đi rồi được xóa khi bé chạm để viết lại (hoặc bấm "Xóa").
   - **Sai lần thứ 3** cùng một chữ: hiện cả chữ mẫu mờ (như khi tô) để bé tô lại
     một lần cho nhớ; tô xong (chấm theo `GlyphSession` như màn tô) thì sang chữ
     tiếp, chữ này tính "chưa đúng".

| Lỗi | Câu Chíp nói |
|---|---|
| thiếu nét | "Chữ này còn thiếu nét. Bé xem nét số {i+1} nhé!" |
| thừa nét | "Chữ này chỉ có {n} nét thôi. Bé viết lại nhé!" |
| to/nhỏ quá | "Bé viết vừa trong ô li nhé!" |
| `wrongOrder` | "Nét số {i+1} phải viết trước cơ. Bé xem nhé!" |
| `wrongDirection` | "Nét số {i+1} bé viết ngược chiều rồi. Bé xem nhé!" |
| `tooShort` / `offPath` | "Nét số {i+1} chưa giống. Bé xem Chíp viết nhé!" |

Chíp nói xong (dùng `SpeechWait`/`afterSpeech` có sẵn) mới chạy nét mẫu và mới sang
chữ tiếp — không cắt giọng.

**Cuối lượt:** màn khen (dùng lại khuôn của màn xong bài/practice nếu có, ảnh
`chipThumb`): "Bé viết đúng {k}/{n} chữ!" + 2 nút "Chơi tiếp" (lượt mới) và "Về
bản đồ". **Không cộng sao** — giống luyện tập trên bản đồ hiện nay (sao chỉ đến từ
"Bài hôm nay" và trò chơi).

**Bố cục:** điện thoại như `WritingScreen` (pad trong thẻ, Chíp + câu, hàng 3 nút
"Nghe lại" / "Xóa" / "Xong"). Tablet dọc/ngang rẽ nhánh trong cùng file như
`WritingScreen` (pad vuông bên trái, cột phải Chíp + nút), nút ≥ 80.

## 7. Dữ liệu

- **Không bảng mới, không đổi schema.**
- **Vở của bé nhận chữ Nghe – viết (chủ dự án chọn A).** Chữ bé tự viết đúng sẽ
  thường thay trang vở đang có (0 nét sai, trang mới hơn thắng); trang vở vẫn đồng
  bộ lên máy chủ qua `notebook_pages` như hiện nay.
- Ghi log: chỉ khi **cả chữ đúng**, ghi các nét vào `stroke_attempts` qua
  `db.logAttempt` (`strokeIndex` 0..n-1, `ok = true`, `drawn` = **nét đã căn** vào
  khung của glyph mẫu `glyph.inWindow()` — cùng toạ độ với các lần tô, để trang vở
  vẽ đúng chỗ). Lần bấm "Xong" bị sai: ghi **một** dòng `ok = false` cho nét sai
  đầu tiên (đủ cho `bestWritings` đếm lỗi, không tạo run dở).
- Sau khi ghi một chữ đúng, gọi `refreshNotebookPage(db, kidId, glyphId)` trực tiếp
  (hiện nó chỉ được gọi từ `recordGlyphCompleted`) rồi invalidate provider của vở.
- Chuyển nét từ khung nhóm (§6) sang khung glyph: phép dời + co giãn giữa hai khung
  (cùng một ánh xạ dùng khi đặt mẫu vào khung nhóm, theo chiều ngược lại).
- **Không** gọi `recordGlyphCompleted` (Nghe – viết không làm đổi sao/mức "đã
  thuộc" trên bản đồ Viết).
- Không thêm gì vào đồng bộ máy chủ (trang vở đã đồng bộ như cũ qua
  `notebook_pages`).

## 8. Kiểm thử

- Test đơn vị `test/stroke/dictation_test.dart` (danh sách ở §5), dùng glyph thật
  từ `assets/glyphs/` (ví dụ `so-1`, `chu-a`, `chu-b`, `chu-c`, `hoa-a`).
- Test chọn chữ: lọc đúng tiền tố và `completions ≥ 1`; < 3 chữ thì nút ẩn.
- Widget test màn: đúng → sang chữ; sai → câu đúng lỗi + flash; sai 3 lần → hiện
  mẫu; cuối lượt hiện k/n. Điện thoại + tablet.
- `flutter analyze` sạch, `flutter test` đạt hết.

## 9. Phần để builder tự quyết

- Tên file/route cụ thể (`lib/features/dictation/dictation_screen.dart`,
  `/dictation`), tên provider.
- Hiệu ứng mờ chữ của bé khi sai, thời lượng flash (dùng lại hằng số màn tô).
- Cách tách widget dùng chung với `WritingScreen` (chỉ tách khi không đổi hành vi
  màn tô).

# Mẫu chữ cho Nạp nhiên liệu + làm đẹp màn chơi Đảo Khám phá

Ngày: 2026-12-04. Nhánh `chipchip`.

## Vì sao

Chủ dự án chơi thử trên iPhone và góp ý hai điểm:

1. **Nạp nhiên liệu:** ô viết chỉ có 5 đường kẻ ngang (với chữ số), không có mẫu. Bé không biết chữ trông thế nào, cũng không biết đi nét ra sao. Chủ dự án muốn có "khuôn, mẫu hay ô li".
2. **Màn chơi Địa lý / Sinh học** "trông đơn giản quá": 3 ảnh nhỏ (≈ 110 pt) nằm một hàng ở nửa trên, nửa dưới màn hình trống. Lúc đổi câu hay trả lời đúng gần như không có gì chuyển động.

## Đã chọn

- Nạp nhiên liệu: **mẫu nhỏ luôn hiện** ở chỗ riêng; bé nhìn mẫu rồi tự viết lên ô li, không tô đè. Chữ số cũng có ô li.
- Màn Khám phá: **bố cục + hiệu ứng** (ảnh to lấp kín màn, cảnh đảo, ảnh nảy vào, đáp án đúng phóng to kèm tên và câu kể, sao bay). Chưa thêm kiểu chơi mới; làm sau nếu cần.

## Các cách đã cân nhắc

| | Cách | Được / mất | Chọn |
|---|---|---|---|
| Nạp | Mẫu nhỏ ở góc | Bé vẫn phải tự viết; trò chơi vẫn khác bài tô | ✔ |
| Nạp | Mẫu mờ trong ô viết | Dễ nhất, nhưng thành bài tô; chấm vẫn chặt như viết tự do nên lệch luật | ✘ |
| Nạp | Nút "Xem mẫu" | Giữ thử thách, nhưng phải thêm luật nửa nấc | ✘ |
| Khám phá | Bố cục + hiệu ứng | Chỉ sửa một màn, không đổi dữ liệu | ✔ |
| Khám phá | Thêm kiểu chơi | Đa dạng hơn, nhưng tốn nhiều công (dữ liệu, chấm, test) | sau |

## Phần 1 — Nạp nhiên liệu (`lib/features/game/fuel/fuel_item.dart`)

**Mục tiêu:** bé luôn thấy chữ cần viết, đúng tỉ lệ trên ô li, kèm thứ tự nét.
**Không làm:** đổi cách chấm, đổi luật nấc, sửa Nghe – viết (Nghe – viết giữ nguyên, không có mẫu: đó là mục đích của trò ấy).

- **Thẻ "Mẫu":** một ô vuông nhỏ có viền và nhãn "Mẫu". Bên trong vẽ ô li (cùng `RuledPaper` theo ruling của `_model`) cùng các nét của `_model` bằng màu mực. Mỗi nét có một chấm nhỏ ở điểm bắt đầu và số thứ tự nét (1, 2, …), để bé biết đi nét nào trước. Thẻ chỉ để xem: không bấm được, không chấm.
  - Cỡ: 96 pt trên điện thoại, 128 pt trên tablet.
- **Vị trí:** thẻ ô viết hiện cao hơn rộng (trên điện thoại còn thừa nhiều chỗ trên và dưới hình vuông). Nếu chiều cao thẻ còn dư ≥ cỡ mẫu + 12, mẫu nằm **phía trên** hình vuông, canh trái. Nếu không dư (tablet ngang), mẫu đè lên **góc trên trái** của ô viết, nền thẻ trắng đục 90 %, và `IgnorePointer` để nét bé vẽ đi xuyên qua.
- **Ô li cho chữ số:** chữ số không có `ruling`, nên giấy chỉ vẽ 5 đường ngang. Trong Nạp nhiên liệu, giấy không có ruling vẽ thêm **đường dọc cách đều đúng bằng khoảng cách hàng**, thành ô vuông, các đường đậm giữ như cũ. Thêm tham số `grid: true` cho `RuledPaper`; mặc định `false`, nên màn tô và Nghe – viết không đổi. Thẻ mẫu dùng cùng kiểu giấy.
- **Sai hai lần:** flash cả chữ như cũ; mẫu vẫn hiện.
- **Test:**
  - Có `ValueKey('fuel-model')` với nhãn "Mẫu", vẽ đúng số nét của chữ.
  - Mẫu không nhận chạm: một nét vẽ đè lên vùng mẫu (bố cục tablet ngang) vẫn vào ô viết.
  - Điện thoại 320×568 và tablet ngang không tràn.
  - `RuledPaper(grid: true)` không ruling có đường dọc; `grid: false` thì không.

## Phần 2 — Màn chơi Đảo Khám phá (`lib/features/explore/geography_session_screen.dart`)

Màn này dùng chung cho Địa lý và Sinh học (và Lịch sử sau này).

**Mục tiêu:** ảnh to, màn hình kín và vui mắt, phản hồi rõ khi chọn.
**Không làm:**
- Đổi câu hỏi, cách chấm, thời gian chờ Chíp nói, hay lưu cấp.
- Thêm ảnh mới (chỉ dùng ảnh đảo có sẵn: `island.islandImage`).
- Gọi mạng.

**Không được để xảy ra:**
- Bé chạm được ảnh khi đáp án đúng đang phóng to.
- Hoạt ảnh làm chậm lúc chuyển câu (thời gian chờ vẫn do giọng Chíp quyết định).
- Tràn màn ở 320×568.

### Bố cục (đứng: điện thoại và tablet dọc)

```
┌ ‹  Thời tiết            1/5   ★5 ┐
│ [Chíp]  (Đâu là Mưa?)       (🔊)  │
│                                   │
│   ┌────────┐   ┌────────┐         │
│   │  ảnh   │   │  ảnh   │         │
│   └────────┘   └────────┘         │
│         ┌────────┐                │
│         │  ảnh   │                │
│         └────────┘                │
│  ░░░░ cảnh đảo (mờ, sát đáy) ░░░░ │
└───────────────────────────────────┘
```

- **Ba ảnh xếp 2 + 1** (hàng trên 2 ảnh, hàng dưới 1 ảnh ở giữa).
  - Cỡ ảnh = min((rộng − gap) / 2, (cao còn lại − gap) / 2), kẹp trong [96 (tablet 140), 300].
  - Trên iPhone 6.1" mỗi ảnh khoảng 170–180 pt, thay vì khoảng 110 như hiện nay.
- **Câu ghép đôi** (có ảnh đề): ảnh đề ở trên (điện thoại 140, tablet 220), rồi 3 ảnh một hàng, mỗi ảnh = (rộng − 2·gap) / 3. Nếu không đủ cao thì cuộn, như hiện nay.
- **Nền:**
  - Giữ `DottedBackground`.
  - Thêm một dải màu nhạt của môn (`subject.tint`) chuyển dần về nền ở 1/3 trên màn.
  - Thêm **ảnh đảo** (`island.islandImage`) sát đáy giữa màn, rộng ≈ 70 % bề ngang, độ mờ 0.35, chỉ trang trí (`ExcludeSemantics`, `IgnorePointer`), nằm dưới các ảnh chọn. Chỉ hiện khi dưới các ảnh còn trống ≥ 120 pt, nên không bao giờ che ảnh chọn.
- **Tablet ngang:** giữ chia cột như cũ (Chíp bên trái, ảnh bên phải). Cột ảnh dùng 2 + 1 nếu vừa, không thì 3 ảnh dọc như cũ. Ảnh đảo trang trí nằm dưới Chíp ở cột trái.
- **Ảnh chọn:** bo góc, nền màu nhạt của môn như hiện nay, ảnh chiếm khoảng 85 % ô.

### Hiệu ứng (tắt hết khi `disableAnimations`)

1. **Vào câu mới:** ba ảnh lần lượt nảy vào: phóng từ 0.8 lên 1.0, mờ dần hiện, mỗi ảnh 280 ms, ảnh sau trễ 70 ms. Ảnh đề (câu ghép đôi) vào trước. Ảnh **bấm được ngay** cả khi đang nảy.
2. **Chọn sai:** ảnh đó lắc ngang khoảng 420 ms (cùng kiểu `_ShakeOnWrong` trong `answer_keys.dart`; tách ra thành widget dùng chung `ShakeOnSeq` ở `lib/ui/widgets/`), viền đỏ như cũ.
3. **Chọn đúng:**
   - Hai ảnh còn lại mờ còn 30 %.
   - Ảnh đúng nổi lên một **thẻ đáp án** ở giữa vùng ảnh: ảnh to (≈ 1.4 lần ô, tối đa 320), dưới ảnh là **tên** (chữ đậm, màu môn), viền xanh đúng, kèm dấu tích.
   - Có **5–6 ngôi sao nhỏ** bay tỏa ra rồi tắt trong khoảng 700 ms, vẽ bằng code, màu `GameColors` có sẵn.
   - Câu kể vẫn nằm trong bóng nói của Chíp như hiện nay (không lặp lại trong thẻ).
   - Thẻ đáp án không nhận chạm. Thẻ đóng khi sang câu mới (cùng lúc nhảy câu như hiện nay).
4. **Reduce motion:** không nảy, không lắc, không sao. Thẻ đáp án hiện ngay; các ảnh khác mờ ngay.

### Test (`test/features/explore/…`)

- Bố cục 2 + 1: ảnh `geo-choice-0/1` cùng hàng, `geo-choice-2` ở hàng dưới, nằm giữa. Cỡ ảnh ≥ 150 ở 390×844.
- Không tràn ở 320×568, 390×844, iPad dọc và iPad ngang, với cả câu thường và câu ghép đôi.
- Đúng → có `ValueKey('explore-reveal')` chứa tên đáp án; ảnh khác mờ (Opacity < 1); bấm lại ảnh không làm gì.
- Sai → ảnh đó có hoạt ảnh lắc (controller chạy), câu "Thử lại nhé!…" như cũ.
- Reduce motion → `pumpAndSettle` xong ngay, thẻ đáp án có.
- Ảnh đảo trang trí: có khi màn đủ cao, không có ở 320×568; không có `Semantics`.
- Các test hiện có của màn (luồng 5 câu, onCompleted, giọng) vẫn đạt.

## Để người làm quyết

- Thời lượng và đường cong hoạt ảnh trong khoảng đã nêu; vị trí bay của sao.
- Màu dải nền chính xác (lấy từ `subject.tint` / tokens).
- Cách tách thẻ đáp án (Overlay trong Stack của vùng ảnh hay AnimatedSwitcher), miễn sao không nhận chạm và không làm đổi thời gian chuyển câu.

# Nạp nhiên liệu tên lửa — thiết kế

Ngày: 2026-12-01 · Nhánh `chipchip` · Trạng thái: chờ chủ dự án duyệt

## 1. Ý định

Trò chơi **viết** đầu tiên của Góc Chơi: Chíp đọc chữ, bé tự viết (không mẫu), viết
đúng thì tên lửa được nạp nhiên liệu; hết lượt tên lửa của bé phóng lên, càng nhiều
nhiên liệu càng bay cao. Biến thế mạnh chấm từng nét của app thành trò chơi, gắn với
tên lửa bé đã quen. Không cần ảnh mới.

## 2. Mục tiêu / không làm / phản mục tiêu

**Mục tiêu**
- Lượt **8 chữ**, **không đồng hồ** (chủ dự án chọn **B**): thưởng viết đúng, không
  thưởng viết nhanh.
- Đúng ngay lần đầu: **1 nấc** nhiên liệu; sai rồi viết lại đúng: **½ nấc**.
- Hết lượt: tên lửa bé đang chọn ở Xưởng độ phóng qua các mốc theo số nấc.
- Kỷ lục độ cao để bé phá; sao vũ trụ như các trò khác.

**Không làm**
- Đồng hồ đếm ngược, tiếng (từ nhiều chữ), chơi đôi / qua mạng.
- Bước tô lại chữ mẫu (giữ nhịp trò chơi).

**Phản mục tiêu**
- Bé viết vội cho nhanh được lợi.
- Bé kẹt ở một chữ (không biết làm gì tiếp).
- Engine trò chơi gọi mạng; dữ liệu trò chơi trộn vào dữ liệu học.

## 3. Ràng buộc

- `AGENTS.md`: dữ liệu trò chơi tách khỏi dữ liệu học (`lib/game/`, `game_*`); engine
  không gọi mạng; Riverpod; tokens; ảnh qua `AppImages` (chỉ ảnh sẵn có: tên lửa,
  Chíp, hành tinh, sao chổi…); nút bé ≥ 64 / tablet ≥ 80; chuỗi tiếng Việt.
- Không bảng mới, không đổi schema. Không ghi `stroke_attempts`, không vở.
- Không đổi hành vi Nghe – viết và Đua tên lửa.

## 4. Các hướng đã cân nhắc

1. **Màn trò chơi riêng dùng thẳng bộ chấm (đã chọn):** màn mới (ô viết + bình
   nhiên liệu + màn phóng), dùng lại `gradeDictation`, `dictationConfig`,
   `isShortBar`, `glyphInGroup`/`groupRuling`, `eligibleDictationIds`,
   `pickDictationRound`, `DictationButton`, `DictationFlashPainter`, giọng Chíp.
2. Bọc `DictationItem` + thêm bình nhiên liệu: màn đó có bước tô lại sau 3 lần sai
   và dáng bài học; uốn thành trò chơi làm rối cả hai.

## 5. Luật chơi

- **Chữ:** chữ đủ điều kiện của Nghe – viết chữ (`eligibleDictationIds`: số, chữ
  thường, chữ hoa đã tô xong). Lượt = 8 chữ chọn bằng `pickDictationRound` (kích thước
  8; kho < 8 thì lặp lại chữ, không hai chữ giống nhau liền nhau). Ô li theo nhóm như
  Nghe – viết chữ.
- **Mở khoá:** ≥ 3 chữ đủ điều kiện (`dictationMinEligible`).
- **Một chữ:** Chíp nói "Nạp chữ {spokenName} nào!" (số: "Nạp số ba nào!" — dùng
  `spokenName`). Bé viết, bấm **"Xong"** (nút "Nghe lại", "Xóa", "Xong" như Nghe –
  viết).
  - Đúng lần đầu: "Tuyệt! Đầy một nấc!", bình +1 nấc (hiệu ứng đổ đầy), sang chữ tiếp.
  - Sai lần đầu: câu lỗi của Nghe – viết (`dictationMessage`), nét sai chạy lại khi
    Chíp nói xong (chỉ khi bé chưa viết lại), bé viết lại.
  - Sai rồi đúng: "Được rồi! Thêm nửa nấc!", bình +½.
  - Sai lần 2: "Chữ này đây, mình viết chữ khác nhé!", cả chữ mẫu chạy lại một lần,
    bình không thêm, sang chữ tiếp.
- **Phóng:** sau chữ 8, màn phóng: nền trời (vẽ bằng `SpaceSkyPainter` sẵn có / màu
  tokens), tên lửa bé đang chọn (`selectedRocket` → ảnh) bay lên tới độ cao theo số
  nấc **f** (0–8, bước ½), đi qua các mốc vẽ bằng chữ + biểu tượng có sẵn:
  - f ≥ 2: **Mây**, f ≥ 4: **Mặt Trăng**, f ≥ 6: **Sao Hỏa**, f = 8: **Sao Thổ**
    (ảnh `AppImages.planet`).
  - Chíp nói theo mốc cao nhất: "Tên lửa bay tới {mốc}!" (f < 2: "Tên lửa bay lên một
    chút rồi! Lần sau mình nạp thêm nhé!").
  - Phá kỷ lục mốc: thêm "Kỷ lục mới!".
  - Nút "Chơi tiếp" (lượt mới, ưu tiên chữ vừa sai như Nghe – viết) và "Về Góc Chơi".
  - Giảm chuyển động (reduce motion): không bay, hiện ngay vị trí cuối.
- **Sao vũ trụ:** **1 sao mỗi chữ đúng ngay lần đầu**, tối đa 8 / lượt, cộng khi
  phóng (một lần, qua `GameRepository`, như `addTripStar`; thêm hàm
  `addCosmicStars(int n)` dùng chung `_addCosmicStars`).
- **Kỷ lục:** **chỉ lưu trên máy** *(quyết định của mình sau rà soát — dữ liệu gửi
  lên máy chủ tối thiểu)*: bộ đếm cục bộ `DeviceCounterStore` với khoá thô
  `fuel.reach:<uuid>:<m>` (không có dòng `game_counters`, nên `exportAll()` không gửi
  đi); khi lượt chạm mốc m (1..4), `add(khoá, 1)`; kỷ lục = mốc lớn nhất có tổng > 0.
  Bé chơi trên hai máy thì mỗi máy một kỷ lục. Lần đầu chạm một mốc (kể cả lần chơi
  đầu tiên) tính là "Kỷ lục mới!".

## 6. Góc Chơi

- Thẻ **"Nạp nhiên liệu"** trên kệ (`_GameShelf`), dưới thẻ Đua tên lửa (và trên thẻ
  Chíp du lịch nếu có): nền không gian như thẻ đua, tên lửa của bé, dòng phụ "Viết
  đúng để tên lửa bay cao!" và kỷ lục ("Kỷ lục: Mặt Trăng"). Thẻ hiện **luôn** (không
  phụ thuộc công tắc đảo Khám phá). Chưa đủ chữ: thẻ mờ chữ "Bé tô thêm chữ để mở
  nhé!", chạm thì Chíp nói câu đó, không mở trò.
- Route `/game/fuel`.

## 7. Kiểm thử

- Đơn vị (thuần Dart, `lib/game/fuel/`): tính nấc (1 / ½ / 0), mốc theo f, sao
  (≤ 8, chỉ chữ đúng ngay), chọn 8 chữ khi kho < 8 (không lặp liền nhau), kỷ lục từ bộ
  đếm.
- Widget: đúng lần đầu → +1 nấc và câu; sai → câu lỗi + flash; sai rồi đúng → +½; sai
  hai lần → sang chữ, +0; sau 8 chữ → màn phóng với mốc đúng, sao được cộng một lần,
  "Kỷ lục mới!" khi phá; thẻ trên kệ (khoá / mở, kỷ lục); điện thoại + tablet; thoát
  giữa chừng không cộng sao, không timer sót.
- `flutter analyze` sạch, `flutter test` đạt hết.

## 8. Để builder tự quyết

- Hình bình nhiên liệu (vẽ bằng code, màu tokens / màu trò chơi sẵn có), hiệu ứng đổ
  đầy, đường bay và thời lượng phóng (≈ 2–3 s).
- Bố cục điện thoại / tablet (bình bên cạnh hay dưới ô viết), miễn ô viết đủ lớn.
- Tách phần dùng chung với Nghe – viết nếu cần, miễn không đổi hành vi.

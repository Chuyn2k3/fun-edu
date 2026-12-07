# Kéo người dùng (A): xin đánh giá + ảnh cho trang store

Ngày 2026-12-07. Chủ dự án chỉ phát hành qua App Store / Google Play; trước mắt cần kéo người dùng mới. Thứ tự đã chốt: A (bài này) → B (thẻ khoe chia sẻ) → C (ba phút đầu).

## Vì sao
Trên store, thứ hạng phụ thuộc nhiều vào số sao và lượt đánh giá; tỉ lệ bấm "Tải" phụ thuộc ảnh chụp màn hình. Hiện app không xin đánh giá và chưa có bộ ảnh store.

## Đã chốt (quyết định của Claude, chủ dự án duyệt "cứ làm")
- **Không hỏi bé.** Lời mời là thẻ **"Ba mẹ thấy ChipChip có ích không?"** đầu tab Tiến bộ của **Góc ba mẹ** (đã sau cổng ba mẹ — hợp quy định nhóm Trẻ em của Apple).
- **Khi hiện:** bé đang chọn đã học ≥ **3 ngày khác nhau** (`totalLearnedDays`), số lần mời < **3**, và đã tới hạn. "Để sau" → ẩn **14 ngày**. "Đánh giá" → mở hộp đánh giá của hệ điều hành (`in_app_review` 2.0.9, ghim), tính một lần mời, ẩn **120 ngày**. Lưu trong `app_settings` (`review.next`, `review.asks`) — của máy, không đồng bộ, giữ khi xóa dữ liệu bé.
- App không tự gọi mạng: hộp đánh giá là của hệ điều hành. Trong test / máy không phải iOS/Android: gateway rỗng.
- **Ảnh store:** công cụ `store_shots/` (test Flutter chạy riêng, `flutter test store_shots`), nạp phông Nunito thật, dữ liệu mẫu, chụp 5 màn (Trang chủ, Tô chữ, Nạp nhiên liệu, Đảo Khám phá, Góc ba mẹ) kèm một dòng giới thiệu tiếng Việt trên nền thương hiệu, xuất PNG đúng cỡ: iPhone 6.7" 1290×2796, 6.5" 1242×2688, iPad 12.9" 2048×2732, Android 1080×1920. Ra `build/store_shots/` (không commit).

## Không làm
SDK đo lường, liên kết ra ngoài, hỏi trong lúc bé chơi, tự mở trang store khi hệ điều hành không cho hiện hộp đánh giá.

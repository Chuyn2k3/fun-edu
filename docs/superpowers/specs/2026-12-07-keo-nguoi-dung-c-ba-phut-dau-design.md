# Kéo người dùng C — "3 phút đầu"

Ngày: 2026-12-07 · Nhánh `chipchip` · Người dùng duyệt: "ok làm C luôn đi".

## Vì sao

Lần mở app đầu tiên hiện ngay "Dành cho ba mẹ" + cổng + đồng ý + hồ sơ: bé chưa được chơi gì. Để bé (và ba mẹ đang nhìn) thấy "app này hay" trong vòng 30 giây, bé được tô một chữ cùng Chíp và nhận nhãn dán **trước** các bước cài đặt.

## Mục tiêu

- Màn đầu của lần cài mới (`/setup`, chưa có đồng ý): Chíp chào bằng giọng nói, bé tô **chữ o** (một nét) trên giấy ô li, chấm xanh + mũi tên chỉ chỗ bắt đầu và chiều tô.
- Tô đúng → Chíp khen, nhãn dán bật lên (đứng yên khi giảm chuyển động), nút "Gọi ba mẹ nào!" sang cổng ba mẹ.
- Sai thì có gợi ý nói ra; sai đủ 3 lần thì Chíp tô nốt và vẫn khen — phút đầu luôn thắng.
- "Ba mẹ bỏ qua" (≥ 48) đi thẳng sang cổng ba mẹ.

## Không làm / không được

- Không lưu gì (chưa có bé, chưa đồng ý): không ghi `stroke_attempts`, không cài đặt; không gọi mạng.
- Không bỏ hay đổi các bước cổng ba mẹ / đồng ý / hồ sơ.
- Đã đồng ý trước đó (xóa bé rồi vào lại) hoặc đã đăng nhập → bỏ qua bước này như cũ.

## Cách làm

Phương án: (1) **bước mới `_Step.hello` trong `FirstRunScreen`** (chọn) — không thêm đường dẫn, các nhánh bỏ qua sẵn có vẫn đúng; (2) đường dẫn `/hello` riêng trước `/setup` — phải sửa redirect và nhớ trạng thái; (3) đưa sau phần hồ sơ — bé vẫn chờ ba mẹ trước. Loại 2 và 3.

`lib/features/setup/hello_trace_step.dart` (`HelloTraceStep`, `HelloStartPainter`) dùng lại `GlyphSession`, `TracePad`, `RuledPaper`. Nhãn dán chỉ để khen ngay (không lưu vào bộ sưu tập).

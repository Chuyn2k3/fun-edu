# Kéo người dùng B — Thẻ khoe để ba mẹ chia sẻ

Ngày: 2026-12-07 · Nhánh `chipchip` · Người dùng đã duyệt: thêm `share_plus`, giữ tên gọi của bé.

## Vì sao

App chỉ phát hành qua kho ứng dụng, không quảng cáo. Ba mẹ khoe con lên Zalo/Facebook là kênh lan truyền miễn phí. Giấy khen hiện chỉ xuất PDF (khó đăng mạng xã hội); vở của bé chỉ in được cả cuốn.

## Mục tiêu

- Một ảnh PNG dọc 4:5 (1080×1350) đẹp, đăng thẳng được: giấy khen **hoặc** một trang vở bé tự viết, tên gọi của bé, ngày, chân thẻ "Học cùng ChipChip · Có trên App Store & Google Play".
- Chia sẻ qua bảng chia sẻ của hệ điều hành (`share_plus` 10.1.4), **sau cổng ba mẹ**.

## Không làm / không được

- App không gửi gì lên mạng; ảnh tạo trên máy, ba mẹ tự chọn nơi gửi. Không link theo dõi, không mã giới thiệu.
- Không ảnh, họ tên thật hay tuổi của bé — chỉ tên gọi đã đặt trong app.
- Không đụng nét vẽ thô (`stroke_attempts`); trang vở dùng nét đẹp nhất đã có trong `notebookProvider`.

## Cách làm (đã chọn)

Phương án cân nhắc:
1. **Vẽ widget ra ảnh ngoài màn hình + `share_plus` (chọn).** Dùng lại widget/màu sẵn có, ảnh nét, chia sẻ PNG thật.
2. `Printing.sharePdf` sẵn có — chỉ chia sẻ PDF, mạng xã hội không hiện xem trước. Loại.
3. Chụp màn hình hộp thoại đang mở — phụ thuộc cỡ máy, dính nút bấm. Loại.

Chi tiết:
- `lib/growth/share_card.dart`: `ShareCard` (360×450 điểm, vẽ ×3), nội dung kiểu `ShareSubject` (giấy khen / trang vở). Ảnh mascot và huy hiệu nạp trước thành `ui.Image` rồi vẽ bằng `RawImage` để việc vẽ ngoài màn hình không phải chờ.
- `renderShareCardPng` dựng cây widget ngoài màn hình (RenderView riêng) → PNG.
- `ShareGateway` (`SharePlusGateway` / `NoShareGateway` khi `FLUTTER_TEST`), `shareCardRendererProvider` để test thay được.
- `shareKidCard(context, ref, subject, origin)`: cổng ba mẹ → vẽ → mở bảng chia sẻ (truyền vị trí nút cho iPad).
- Nút "Khoe ảnh" trong hộp giấy khen (đã mở khóa) và trong hộp xem một trang vở.

## Để người làm tự quyết

Bố cục cụ thể của thẻ, chữ phụ; kiểm bằng test ở cỡ chữ lớn không tràn.

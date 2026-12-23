# Cho phép Admin trả phòng sớm

## Nghiệp vụ sau cập nhật
- Admin chỉ trả phòng khi Booking đang ở trạng thái `DANG_O`.
- Không còn yêu cầu `ngay_tra` phải nhỏ hơn hoặc bằng ngày hiện tại.
- `ngay_tra` vẫn là ngày trả dự kiến, không bị thay đổi khi khách rời khách sạn sớm.
- `ngay_thuc_tra` ghi thời điểm trả phòng thực tế. Booking lịch sử chưa biết thời điểm thực tế được giữ `NULL`.
- Khi Booking chuyển sang `HOAN_THANH`, trigger giải phóng phòng về `SAN_SANG` theo logic hiện có.

## SQLite
Ứng dụng tự động thêm cột `ngay_thuc_tra` vào database hiện có, sao lưu database trước khi migration và nạp lại trigger đã cập nhật khi khởi động.

## MySQL
`hotel_management_8_tables.sql` là script triển khai mới có cột và trigger/procedure đã cập nhật. Script này có chức năng rebuild schema và nạp dữ liệu mẫu; **không chạy trên database có dữ liệu cần giữ**. Với database MySQL đang sử dụng, chạy `mysql_migrations/20261218_allow_early_checkout.sql`; migration này chỉ thêm cột (nếu thiếu) và thay trigger/procedure cần thiết, không xóa bảng hay dữ liệu.

## API / giao diện Admin
Endpoint `POST /api/bookings/{id}/check-out` vẫn chỉ nhận Booking ở trạng thái `DANG_O`. API trả về `ngay_tra` (ngày dự kiến) và `ngay_thuc_tra` (thời điểm thực tế). Bảng Booking và màn hình chi tiết Admin hiển thị riêng hai mốc này.

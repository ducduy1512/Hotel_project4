# Chuyển project Hotel về ERD 8 bảng

## 1. Mô hình đích

Project hiện dùng đúng 8 bảng vật lý:

1. `loaiphong`
2. `phong`
3. `muacaodiem`
4. `khach`
5. `booking`
6. `dichvu`
7. `pay`
8. `hoadon`

Các bảng nghiệp vụ chính tiếp tục giữ khóa chính/khóa ngoại và cột giá snapshot cần thiết cho luồng đặt phòng, tính tiền, thanh toán và lập hóa đơn.

## 2. Cách gộp các bảng hỗ trợ cũ

| Cấu trúc cũ | Cách lưu mới | Lý do |
|---|---|---|
| `users` | Gộp vào `khach` qua `auth_id`, `username`, `password_hash`, `role`, `is_active`, `created_at` | Giữ đăng nhập và phân quyền mà không tạo bảng thứ 9 |
| `payment_qr` | Gộp vào `pay` qua `payment_code`, `qr_created_at`, `cổng thanh toán tự động (đã loại bỏ)_transaction_id`, `cổng thanh toán tự động (đã loại bỏ)_reference_code`, `received_amount`, `received_account_number`, `received_at` | Giữ tạo QR, đối soát callback và trạng thái thanh toán |
| `phong_muacaodiem` | Bỏ bảng nối; chuyển `phong_id` và `he_so_gia` vào `muacaodiem` | Mỗi bản ghi mùa cao điểm thuộc một phòng, đúng ERD mục tiêu |
| `sepay_webhook_events` | Loại bỏ hoàn toàn | Không còn webhook; Admin đối chiếu ngân hàng và xác nhận Pay thủ công |

SQLite có ba view tương thích tên cũ `users`, `payment_qr`, `phong_muacaodiem`; các view này không được tính là bảng vật lý. Các view báo cáo `v_*` cũng chỉ là view.

## 3. Giữ nguyên chức năng

- Đăng nhập/đăng ký: thông tin xác thực được lưu trong `khach`; tài khoản ADMIN là một dòng `khach` có `role='ADMIN'` và không tham gia danh sách khách đặt phòng.
- Mùa cao điểm: thao tác áp dụng cho tất cả phòng tạo một dòng `muacaodiem` cho từng phòng trong cùng transaction; giao diện vẫn chọn phòng, ngày bắt đầu, ngày kết thúc và hệ số như trước.
- Đặt phòng: trigger tiếp tục chặn ngày không hợp lệ, phòng bảo trì và lịch Booking bị chồng lấn; snapshot giá từng đêm được giữ trên Booking.
- Dịch vụ: danh mục dịch vụ chung, dịch vụ mặc định của phòng và dịch vụ gắn Booking vẫn được hỗ trợ.
- Thanh toán: Pay giữ thông tin giao dịch, QR và dữ liệu đối soát; xác nhận thanh toán thủ công bởi Admin vẫn kiểm tra mã thanh toán, số tiền và trạng thái.
- Hóa đơn: mỗi Pay có tối đa một hóa đơn; tổng hóa đơn gồm tiền phòng, phụ thu mùa cao điểm và dịch vụ.
- GUI: không thay đổi bố cục hoặc tên chức năng; thay đổi tập trung ở schema, migration và truy vấn backend.

## 4. Chạy / nâng cấp

### SQLite (ứng dụng hiện tại)

Chạy `python app.py`. Database mới được tạo từ `sqlite_database/schema.sql`, `seed_data.sql`, `views.sql`, `triggers.sql`. Với database cũ, `database.py` gọi `sqlite_database/migrate_legacy.py`; trước khi thay đổi, migration tạo bản sao `<database>.pre_8_tables.bak`.

### MySQL 8.0 (Workbench)

Mở và chạy toàn bộ `hotel_management_8_tables.sql`. Script tạo lại schema `hotel_management_erd`, nạp bộ dữ liệu của database project hiện tại, tạo các view, 15 trigger nghiệp vụ, 3 function và 18 stored procedure. Script có câu truy vấn cuối để kiểm tra danh sách 8 bảng vật lý. Script xóa các bảng/view cùng tên trong `hotel_management_erd` trước khi tạo lại; cần sao lưu database trước khi chạy nếu muốn giữ dữ liệu đang có.

> Script MySQL là bản SQL tham chiếu/triển khai MySQL. Ứng dụng GUI hiện tại vẫn sử dụng SQLite qua `database.py`.

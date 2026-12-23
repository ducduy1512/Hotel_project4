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
| `payment_qr` và metadata nhận tiền | Gộp metadata VietQR/đối soát thủ công vào `pay` qua `payment_code`, `qr_created_at`, `received_amount`, `received_account_number`, `received_at` | QR chỉ cung cấp thông tin chuyển khoản; Admin đối chiếu giao dịch thực nhận và xác nhận thủ công |
| `phong_muacaodiem` | Bỏ bảng nối; chuyển `phong_id` và `he_so_gia` vào `muacaodiem` | Mỗi bản ghi mùa cao điểm thuộc một phòng, đúng ERD mục tiêu |
| Bảng sự kiện thanh toán tự động cũ | Không còn trong mô hình 8 bảng | Admin đối chiếu ngân hàng và xác nhận Pay thủ công |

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

## 5. Quan hệ ba ngôi trong ERD Chen

`erd_chen.html` thể hiện hai nghiệp vụ dưới dạng quan hệ ba ngôi (ternary) để làm rõ ngữ cảnh nghiệp vụ:

- **Dùng (Phong–Booking–DichVu), 1:1:N:** mỗi dòng dịch vụ đã chọn thuộc đúng một phòng và một Booking; một cặp phòng–Booking có thể có nhiều dòng dịch vụ. `booking.phong_id` xác định phòng của Booking; `dichvu.booking_id` xác định lần đặt phòng; Trigger bảo đảm `dichvu.phong_id` khớp phòng của Booking. Bảng `dichvu` đồng thời chứa danh mục dùng chung và dịch vụ mặc định theo phòng, nên các dòng đó không tham gia quan hệ Dùng cho đến khi được snapshot vào một Booking.
- **Thanh toán (Booking–Khach–Pay), 1:1:N:** mỗi Pay thuộc đúng một Booking và đúng khách của Booking; một cặp Booking–khách có thể có nhiều lần thử thanh toán/lịch sử. `pay.booking_id` và `pay.khach_id` được kiểm tra bằng Trigger/API; không tạo bảng nối bổ sung.

Đây là cách biểu diễn nghiệp vụ trong sơ đồ Chen; nó **không yêu cầu** tạo thêm bảng thứ 9 hoặc thêm bảng nối SQL. Các khóa ngoại hiện hữu cùng Trigger đã thực thi sự nhất quán của các ID.

## 6. Bản số quan hệ theo schema vật lý

- `LoaiPhong` 1:N `Phong`.
- `Phong` 1:N `MuaCaoDiem` (mỗi dòng mùa cao điểm thuộc đúng một phòng; không còn quan hệ N:N/bảng nối `phong_muacaodiem`).
- `Phong` 1:N `Booking`; `Khach` 1:N `Booking`.
- `Booking` 1:N `Pay` theo lịch sử giao dịch. UNIQUE trên `active_booking_id` (MySQL) / partial UNIQUE index (SQLite) chỉ giới hạn tối đa một Pay đang `CHO_THANH_TOAN` hoặc `THANH_CONG` cho mỗi Booking, không giới hạn số Pay lịch sử.
- `Pay` 1:0..1 `HoaDon`: mỗi hóa đơn tham chiếu đúng một Pay; mỗi Pay có tối đa một hóa đơn, nhưng có thể chưa có hóa đơn.

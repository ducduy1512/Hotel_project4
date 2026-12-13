# Cập nhật Admin – Báo cáo doanh thu

## Giao diện

Trang Admin > Báo cáo doanh thu hiển thị một dòng cho mỗi giao dịch `PAY`/hóa đơn và các cột:

- Mã Booking và mã Pay;
- Tên khách hàng, số phòng;
- Ngày đặt (thời điểm hệ thống ghi nhận tạo Booking);
- Ngày nhận phòng, ngày thanh toán, ngày trả phòng;
- Phương thức và trạng thái thanh toán;
- Tiền phòng, phụ phí mùa cao điểm, tiền dịch vụ và tổng hóa đơn.

Bên dưới bảng là vùng JSON API thu gọn để kiểm tra dữ liệu kỹ thuật. Bộ lọc ngày lọc theo `pay.ngay_thanh_toan`.

## Database

Không thêm bảng. Bổ sung thuộc tính `booking.ngay_dat` và index `idx_pay_payment_date` để lưu thời điểm tạo Booking và tối ưu truy vấn báo cáo.

- Database mới: `ngay_dat` mặc định `CURRENT_TIMESTAMP`.
- Database SQLite 8 bảng đã tồn tại: ứng dụng tự thêm cột bằng migration không phá hủy dữ liệu. Các Booking lịch sử trước khi có cột này sẽ để `NULL` và giao diện hiển thị `Chưa lưu`; không suy đoán ngày tạo. Booking tạo mới sẽ ghi `CURRENT_TIMESTAMP`.
- MySQL 8.0: DDL đã được cập nhật trong `hotel_management_8_tables.sql`. Nếu muốn nâng cấp database MySQL đang dùng thay vì chạy lại script tạo mới, sao lưu trước rồi chạy migration riêng:

```sql
ALTER TABLE booking
  ADD COLUMN ngay_dat DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP AFTER id;

CREATE INDEX idx_pay_payment_date
  ON pay(ngay_thanh_toan);
```

## Mã nguồn

- `api/routers/reports.py`: lấy chi tiết từng Pay cùng dữ liệu hóa đơn.
- `frontend/app.js`: render bảng chi tiết và JSON API ở cuối trang.
- `database.py`, `sqlite_database/schema.sql`: lưu/migrate ngày tạo Booking.
- `tests/test_admin_revenue_report.py`: kiểm thử dữ liệu hóa đơn và migration.

## Kiểm thử

Đã chạy `PYTHONPATH=. pytest -q`: 18 passed. `node --check frontend/app.js` và `python -m py_compile` cho các module chỉnh sửa đều đạt.

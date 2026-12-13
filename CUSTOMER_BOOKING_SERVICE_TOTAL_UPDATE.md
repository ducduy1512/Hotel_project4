# Customer Portal – hiển thị tiền dịch vụ trong Booking của tôi

## Nội dung cập nhật

1. `api/routers/customer_portal.py`
   - Endpoint `GET /api/customer/bookings` bổ sung trường `tong_tien_dich_vu`.
   - Giá trị tính theo `COALESCE(SUM(don_gia * so_luong), 0)` với điều kiện `dichvu.booking_id = booking.id`.
   - Không cộng danh mục dịch vụ mặc định của phòng chưa được gắn vào Booking.

2. `frontend/app.js`
   - Thẻ Booking của Customer bổ sung mục **Tiền dịch vụ**.
   - Giá trị hiển thị lấy từ `tong_tien_dich_vu` do API trả về.

3. `frontend/styles.css`
   - Bổ sung lưới bốn cột cho thông tin Booking.
   - Màn hình vừa chuyển hai cột; màn hình nhỏ chuyển một cột.

4. `tests/test_customer_booking_service_total.py`
   - Kiểm tra tổng tiền dịch vụ của Booking #1 = 180.000 VND.

## Tác động dữ liệu

- Không thêm/xóa/sửa bảng vật lý.
- Không thay đổi ERD 8 bảng.
- Không cần migration SQLite.
- Không thay đổi luồng tạo Booking, thanh toán hoặc hóa đơn.

## Kiểm tra

- Python compile check: đạt.
- JavaScript syntax check (`node --check frontend/app.js`): đạt.
- Pytest: 15 passed, 1 warning Pydantic deprecation.

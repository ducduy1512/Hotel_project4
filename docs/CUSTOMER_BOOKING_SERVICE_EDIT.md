# Customer chỉnh sửa dịch vụ Booking

## Phạm vi
- Customer được thêm/bỏ dịch vụ và thay đổi số lượng khi Booking ở `CHO_XAC_NHAN` hoặc `DANG_O`.
- Chỉ chọn dịch vụ mặc định thuộc đúng phòng hoặc dịch vụ bổ sung toàn cục đang hoạt động.
- Giá, tên, nhóm và đơn vị tính được đọc từ danh mục server; client không được tự gửi giá.
- API thay thế các dòng dịch vụ snapshot của Booking trong một transaction. Customer, Admin, báo cáo Booking và hóa đơn tạo sau đó cùng đọc dữ liệu từ bảng `dichvu` hiện tại.
- Không thêm bảng vật lý, không thay đổi ERD 8 bảng.

## API
- `GET /api/customer/bookings/{booking_id}/services`: trả dịch vụ hiện tại, lựa chọn hợp lệ và cờ `editable`; luôn giới hạn theo `khach_id` từ token.
- `PUT /api/customer/bookings/{booking_id}/services`: payload `{ "services": [{"dichvu_id": 133, "so_luong": 2}] }`; danh sách rỗng nghĩa là bỏ toàn bộ dịch vụ.
- `GET /api/customer/bookings` tiếp tục trả tổng dịch vụ và tổng tiền dự kiến.
- `GET /api/bookings` và `GET /api/bookings/{id}` của Admin đọc cùng các dòng dịch vụ, bổ sung `tong_tien_dich_vu`, `so_dich_vu`, `tong_tien_du_kien`.

## Quy tắc tài chính
- Nếu Booking có Pay `CHO_THANH_TOAN`, thao tác chỉnh sửa chuyển Pay đó thành `THAT_BAI` để vô hiệu QR/tổng tiền cũ. Lịch sử Pay và hóa đơn cũ được giữ nguyên; khách phải tạo yêu cầu thanh toán mới.
- Nếu có Pay `THANH_CONG`, không cho chỉnh sửa dịch vụ vì sẽ làm sai lệch chứng từ đã thanh toán. UI thông báo liên hệ lễ tân để xử lý dịch vụ phát sinh; không sửa Pay/Hóa đơn lịch sử.
- Booking đã hủy, hoàn thành hoặc các trạng thái khác ngoài `CHO_XAC_NHAN`, `DANG_O` không được chỉnh sửa.
- Mỗi lần cập nhật dịch vụ là transaction; nếu có lỗi thì rollback toàn bộ.

## Kiểm thử
`tests/test_customer_booking_service_edit.py` bao gồm cập nhật dịch vụ và đồng bộ Admin, tổng hóa đơn tạo sau cập nhật, vô hiệu hóa Pay chờ, chặn truy cập Booking của Customer khác, bảo vệ giao dịch đã thanh toán và hỗ trợ Booking `DANG_O` chưa thanh toán.

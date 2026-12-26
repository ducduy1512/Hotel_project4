# Admin Booking – Action Row Layout

Build: `customer-booking-total-admin-actions-row-20261226-05`

## Thay đổi giao diện
- Bỏ cột `Thao tác` ghim bên phải vì cột này chiếm chiều rộng và che các cột `Dịch vụ` / `Tổng dự kiến` ở một số kích thước màn hình.
- Mỗi Booking được hiển thị thành hai hàng liên tiếp trong cùng `<tbody>`:
  1. `booking-data-row`: chỉ chứa đầy đủ 11 cột dữ liệu.
  2. `booking-actions-row`: chứa một ô `colspan` toàn bộ 11 cột, bên trong là thanh thao tác nằm ngang ngay dưới Booking tương ứng.
- Thanh thao tác hỗ trợ xuống dòng khi vùng hiển thị hẹp, không cắt nút.
- Giữ nguyên các selector và event handler hiện có: `data-action`, `data-booking-view`, `data-booking-edit`, `data-booking-services-edit`.
- Hàng dữ liệu vẫn có các trường Tiền phòng, Phụ phí, Dịch vụ và Tổng dự kiến; không bỏ cột hay thay đổi cách tính.

## Nghiệp vụ không thay đổi
- Giữ nguyên trạng thái Booking và điều kiện hiện nút Xác nhận / Nhận phòng / Trả phòng / Lập thanh toán / Sửa / Dịch vụ / Hủy.
- Không thay đổi API, Transaction, dữ liệu, schema SQLite, script MySQL, Trigger, Function hay Stored Procedure.
- Giữ nguyên phần Customer Total màu xanh đã có trong build trước.

## Xác minh
- `python -m pytest -q`: 73 passed.
- `python tools/check_data_contract.py`: PASS.
- `python -m compileall -q database.py api pages data_layer tests`: PASS.
- `node --check frontend/app.js`: PASS.
- Render thử trong Chromium ở viewport 1903×905: đủ 11 tiêu đề cột; hàng thao tác nằm ngay dưới mỗi Booking; không còn cột sticky.

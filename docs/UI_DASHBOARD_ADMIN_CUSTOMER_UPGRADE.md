# Nâng cấp Dashboard và giao diện Admin / Customer

Ngày cập nhật: 17/12/2026

## Phạm vi

Nâng cấp giao diện HTML5 được FastAPI phục vụ tại `/` (khởi chạy bằng `python app.py`). Không thay đổi database schema, trigger, procedure, API route, quy tắc nghiệp vụ Booking, dịch vụ, thanh toán, hóa đơn hoặc phân quyền. Các trang Tkinter trong `pages/` được giữ nguyên.

## Admin

- Sidebar được chia nhóm: Tổng quan, Vận hành, Danh mục và Tài chính.
- Dashboard hiển thị 6 chỉ số vận hành: phòng sẵn sàng, Booking đang xử lý, khách hàng, giao dịch chờ thanh toán, giao dịch thành công và giao dịch hoàn tiền.
- Trạng thái Booking và phòng hiển thị bằng thanh phân bố, số lượng và nhãn trạng thái tiếng Việt.
- Có lối tắt tới Booking, phòng, khách hàng và báo cáo.
- Hiển thị Booking và Pay gần đây.
- Không cộng tổng `THANH_CONG` rồi gắn nhãn “doanh thu thực thu”; các trạng thái thành công, chờ và hoàn tiền được trình bày riêng để không gây hiểu nhầm khi dữ liệu lịch sử còn ngoại lệ.

## Customer

- Trang tổng quan hiển thị số Booking, Booking đang xử lý và số hóa đơn.
- Hiển thị Booking sắp tới (nếu có) và liên kết tới lịch sử/hóa đơn.
- Danh sách loại phòng, giá, sức chứa và dịch vụ mặc định vẫn được giữ nguyên.
- Dữ liệu tổng quan lấy từ `/api/customer/bookings` và `/api/customer/invoices`; hai endpoint này vốn đã giới hạn dữ liệu theo Customer đang đăng nhập. Không gọi API quản trị để tạo các số liệu của Customer.

## Responsive và trải nghiệm

- Sidebar Admin/Customer có nhóm menu, trạng thái mục đang chọn, thanh topbar và thông tin tài khoản.
- Trên màn hình hẹp, sidebar chuyển thành menu trượt với nền che; Dashboard và Customer portal chuyển thành bố cục một cột.
- Giữ lại ô tìm kiếm Booking theo mã trong báo cáo doanh thu Admin.
- Đã tăng phiên bản query string CSS/JS để tránh trình duyệt tải lại tài nguyên cũ từ cache.

## Kiểm thử

- `node --check frontend/app.js`: PASS.
- Bộ test dự án: 42 PASS (bao gồm 5 kiểm thử giao diện ở mức hợp đồng frontend).
- Chạy thử render Admin và Customer bằng Chromium headless với dữ liệu API giả lập: không phát sinh lỗi JavaScript; Dashboard Admin hiển thị 6 thẻ chỉ số và các bảng gần đây; Customer hiển thị 3 thẻ tổng quan và 4 thẻ loại phòng.
- Ảnh preview chỉ dùng dữ liệu giả lập để kiểm tra bố cục, không phải dữ liệu live hoặc kết quả xác nhận nghiệp vụ thực tế.

## Khởi chạy

```bash
pip install -r requirements.txt
python app.py
```

Mở `http://127.0.0.1:8000`, đăng nhập bằng tài khoản Admin hoặc Customer hiện có. Giao diện tự hiển thị menu theo `role` từ phiên đăng nhập.

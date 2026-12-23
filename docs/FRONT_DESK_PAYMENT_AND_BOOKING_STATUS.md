# Đặt phòng tại quầy – thanh toán sau hoặc thu ngay

## Hai luồng được hỗ trợ

1. **Xác nhận Booking – thanh toán sau**: tạo Booking, chuyển trạng thái `CHO_XAC_NHAN` sang `DA_XAC_NHAN`, không tạo Pay/HoaDon. Áp dụng cả khách có tài khoản và khách vãng lai. Khi cần thu tiền, Admin dùng nút **Lập thanh toán** trong danh sách Booking. Khách có tài khoản cũng có thể thanh toán qua Customer Portal.
2. **Thu tiền và xác nhận tại quầy**: chỉ thực hiện khi nhân viên đánh dấu đã nhận đủ tiền/đã đối soát. Hệ thống tạo Pay + HoaDon, xác nhận Pay thành công và chuyển Booking sang `DANG_O`; phòng chuyển sang `DANG_SU_DUNG` để có thể ghi nhận dịch vụ phát sinh trong thời gian lưu trú.

## Các nút thao tác Booking

- `CHO_XAC_NHAN`: Xác nhận, Sửa, Dịch vụ, Hủy.
- `DA_XAC_NHAN`: Nhận phòng, Sửa, Dịch vụ, Lập thanh toán (nếu chưa có Pay hoạt động), Hủy.
- `DANG_O`: Trả phòng, Dịch vụ, Lập thanh toán nếu phù hợp, Hủy.
- `HOAN_THANH` / `DA_HUY`: chỉ hiển thị thao tác phù hợp, không cho chuyển trạng thái ngược.

Frontend chuẩn hóa trạng thái trước khi dựng nút và tăng phiên bản cache `app.js` để tránh trình duyệt tiếp tục dùng JavaScript cũ.

## Lưu ý nghiệp vụ

`DANG_O` nghĩa là khách đã nhận phòng, không đơn thuần là đã thanh toán. Trong project, yêu cầu của luồng thu tiền tại quầy là thanh toán ngay đồng thời nhận phòng; vì vậy hai hành động được thực hiện liên tiếp trong cùng quy trình tạo Booking. Với khách chỉ đặt trước và chưa nhận phòng, chọn thanh toán sau để Booking ở `DA_XAC_NHAN`, rồi bấm **Nhận phòng** khi khách thực tế đến.

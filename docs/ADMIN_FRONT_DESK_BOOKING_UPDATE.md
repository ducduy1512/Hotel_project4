# Cập nhật: Admin đặt phòng tại quầy

## Mục tiêu

Bổ sung quy trình lễ tân/Admin tạo Booking thay mặt khách đang có mặt tại sảnh. Booking được gắn với đúng `khach_id`, vì vậy Customer Portal và màn hình quản trị cùng đọc một hồ sơ Booking, không tạo bản ghi đặt phòng riêng cho lễ tân.

## Luồng sử dụng

1. Admin mở **Quản lý Booking → Đặt phòng tại quầy**.
2. Chọn hồ sơ Customer hiện có hoặc tạo hồ sơ khách vãng lai.
3. Nhập ngày nhận/trả và loại phòng.
4. Hệ thống gọi danh sách phòng khả dụng theo ngày, sau đó lọc đúng `loai_phong_id`. Phòng bị bảo trì hoặc có Booking giao nhau không được hiển thị.
5. Chọn phòng. Hệ thống hiển thị giá phòng, phụ phí cao điểm theo từng đêm và dịch vụ của phòng.
6. Dịch vụ mặc định miễn phí được chọn sẵn; nhân viên có thể bỏ chọn, thêm dịch vụ tùy chọn và điều chỉnh số lượng.
7. Chọn một trong hai cách:
   - **Khách thanh toán sau trong tài khoản Customer:** chỉ tạo Booking và dịch vụ, chưa tạo Pay/Hóa đơn. Admin xác nhận Booking ngay tại quầy trong cùng Transaction để Customer có thể vào Customer Portal yêu cầu thanh toán. Chỉ cho phép khi hồ sơ đã liên kết tài khoản đăng nhập Customer.
   - **Thu tiền tại quầy:** chọn Tiền mặt, Chuyển khoản hoặc Thẻ. Nhân viên phải xác nhận đã nhận đủ tiền/đã đối soát trước khi gửi. Hệ thống tạo Pay, Hóa đơn và xác nhận thanh toán trong cùng Transaction.

## Đồng bộ dữ liệu

- Booking lưu trong bảng `booking` với `khach_id` được chọn/tạo tại quầy.
- Dịch vụ đã chọn được lưu dưới `dichvu.booking_id` của chính Booking đó; không chỉ lưu ở frontend.
- Tiền phòng và phụ phí mùa cao điểm được tính theo logic Booking hiện hành, lưu snapshot trong Booking.
- Với khách thanh toán sau trong tài khoản, Admin gọi `sp_xac_nhan_booking` trong cùng Transaction sau khi tạo Booking. Customer Portal hiện cho phép yêu cầu thanh toán ở trạng thái `DA_XAC_NHAN`; chưa tạo Pay/Hóa đơn ở bước này.
- Khi thu tại quầy, `sp_tinh_tien_va_tao_hoa_don` tạo Pay và Hóa đơn; `sp_xac_nhan_thanh_toan` chuyển Pay sang `THANH_CONG`; Trigger đồng bộ Booking sang `DA_XAC_NHAN`.
- Nếu phương thức là chuyển khoản tại quầy, Pay lưu `received_amount` và `received_at` sau khi nhân viên xác nhận đối soát.
- Tất cả thao tác tạo hồ sơ khách mới, Booking, dịch vụ, Pay và Hóa đơn đều nằm trong một transaction của SQLite API hiện tại. Nếu bất kỳ bước nào lỗi, API rollback toàn bộ.

## Chỉnh sửa dịch vụ sau khi tạo Booking

Trong danh sách Booking, Admin có nút **Dịch vụ**. Chỉ cho phép chỉnh sửa khi Booking còn hoạt động và chưa phát sinh Pay. Với đơn vị `giường/đêm`, Admin nhập số giường mỗi đêm; hệ thống tự nhân số đêm lưu trú trước khi lưu tổng số lượng tính tiền, giống logic khi Customer đặt phòng. Khi đã có Pay/Hóa đơn, API từ chối chỉnh sửa để không làm sai lệch chứng từ đã tạo; cần xử lý khoản thu bổ sung riêng.

## Khách vãng lai và tài khoản Customer

Hồ sơ khách vãng lai được lưu trong `khach` và Booking được gắn vào `khach_id`, nên lịch sử vẫn truy xuất được trong hệ thống quản trị. Tuy nhiên, hồ sơ khách vãng lai chưa có `username` thì chưa thể đăng nhập Customer Portal. Lựa chọn thanh toán sau trong tài khoản chỉ mở cho hồ sơ đã có tài khoản Customer; khách vãng lai cần thanh toán tại quầy trong luồng hiện tại.

## API mới

- `GET /api/bookings/room-types`: loại phòng và số lượng phòng.
- `GET /api/bookings/available-rooms?ngay_nhan=YYYY-MM-DD&ngay_tra=YYYY-MM-DD&loai_phong_id=ID`: phòng khả dụng và báo giá.
- `GET /api/bookings/rooms/{room_id}/service-options`: dịch vụ mặc định và tùy chọn của phòng.
- `POST /api/bookings/front-desk`: tạo Booking tại quầy, dịch vụ và tùy chọn thu tiền.
- `GET /api/bookings/{booking_id}/service-options`: lấy tùy chọn để chỉnh dịch vụ Booking.
- `PUT /api/bookings/{booking_id}/services`: cập nhật dịch vụ trước khi phát sinh Pay.

## Kiểm thử

`tests/test_front_desk_booking.py` kiểm tra:
- Tạo khách vãng lai + Booking + dịch vụ + Pay + Hóa đơn + xác nhận thanh toán.
- Khách có tài khoản: Booking được lưu theo đúng `khach_id`, chuyển sang `DA_XAC_NHAN` để Customer có thể yêu cầu thanh toán trong Portal; không phát sinh Pay/Hóa đơn khi chọn thanh toán sau.
- Admin sửa dịch vụ khi chưa có Pay và kiểm tra số lượng/tổng tiền.

## Đồng bộ thanh toán khi trả phòng (cập nhật 21/12/2026)

- Khi Admin trả phòng một Booking ở trạng thái `DANG_O`, `sp_tra_phong` cập nhật Booking sang `HOAN_THANH`, lưu `ngay_thuc_tra` và giải phóng phòng.
- Trong cùng transaction, nếu Booking chưa có Pay đang `CHO_THANH_TOAN` hoặc `THANH_CONG`, hệ thống tạo một Pay và một Hóa đơn theo tổng `tiền phòng + phụ phí mùa cao điểm + dịch vụ`.
- Pay mới bắt đầu ở `status='CHO_THANH_TOAN'` và `method='CHUA_CHON'`. Đây chỉ là khoản phải thu đang chờ chọn phương thức; **không phải đã nhận tiền** và không được tính là doanh thu thực thu.
- Customer đăng nhập có thể mở Booking trong Customer Portal, chọn phương thức và tiếp tục thanh toán. Portal cập nhật phương thức trên Pay đang có, không tạo Pay/Hóa đơn thứ hai.
- Admin có thể chọn phương thức trong Quản lý Thanh toán; chỉ chuyển sang `THANH_CONG` sau khi tiền mặt đã nhận, thẻ được xác nhận hoặc giao dịch ngân hàng đã được đối soát thủ công. Với chuyển khoản do Admin xác nhận, Pay ghi `received_amount` và `received_at`.
- Với Booking đã hoàn thành từ phiên bản cũ nhưng chưa có Pay, Admin dùng nút **Lập thanh toán** trong danh sách Booking. Endpoint `/api/bookings/{booking_id}/create-payment` có tính idempotent: nếu đã có Pay đang chờ/thành công thì trả lại giao dịch hiện có, không tạo trùng. Booking đã hủy hoặc đã hoàn tiền bị chặn.
- Quy tắc database cho phép phương thức chỉ chuyển một lần từ `CHUA_CHON` sang `TIEN_MAT`, `CHUYEN_KHOAN` hoặc `THE` khi Pay còn chờ và chưa phát sinh mã QR/đối soát. Không cho xác nhận thành công khi phương thức vẫn là `CHUA_CHON`.

## Kiểm thử bổ sung

`tests/test_checkout_payment_sync.py` kiểm tra: trả phòng tự tạo Pay/Hóa đơn chờ; khôi phục Pay cho Booking hoàn thành từ bản cũ; thao tác lập thanh toán lặp không tạo trùng; Customer chọn phương thức và dùng lại hóa đơn hiện tại; Admin xác nhận chuyển khoản thủ công có ghi nhận số tiền/thời điểm nhận.

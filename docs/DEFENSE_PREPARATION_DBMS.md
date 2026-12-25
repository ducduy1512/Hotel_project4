# Bộ câu hỏi bảo vệ – Cơ sở dữ liệu Hotel Management

Tài liệu này là gợi ý trả lời ngắn. Khi bảo vệ, nên mở đúng đoạn SQL/API tương ứng để minh họa, không chỉ học thuộc định nghĩa.

## 1. Vì sao phải dùng cả Trigger, Stored Procedure và Function?

Ba đối tượng có điểm vào và trách nhiệm khác nhau:

- Trigger tự chạy theo INSERT/UPDATE/DELETE, dùng để giữ quy tắc bất biến ngay tại điểm dữ liệu thay đổi.
- Stored Procedure được gọi tường minh, nhận tham số, điều phối nhiều câu lệnh, Transaction, khóa dòng và có thể trả nhiều Result Set.
- Function đóng gói một phép tính trả một giá trị để dùng lại trong biểu thức SQL/SELECT/VIEW.

Dùng Trigger thay Procedure sẽ thiếu điểm gọi nghiệp vụ chủ động, tham số tùy ý và luồng điều phối; dùng Trigger thay Function sẽ không có hàm trả một giá trị để tái sử dụng trong SELECT. Ngược lại, chỉ dùng Procedure/API sẽ không bảo vệ dữ liệu khi ai đó ghi trực tiếp vào bảng.

## 2. Vì sao Trigger không thể thay `sp_tao_booking_customer`?

`sp_tao_booking_customer` nhận thông tin khách, phòng, ngày và JSON mảng dịch vụ; bắt đầu Transaction; khóa dòng phòng bằng `FOR UPDATE`; kiểm tra ngày và lịch trùng; dùng `JSON_TABLE` để kiểm tra danh sách; ghi Booking và các dòng dịch vụ; nếu có lỗi thì ROLLBACK toàn bộ. Trigger chỉ phản ứng sau một thao tác DML cụ thể, không phải một quy trình tạo Booking được gọi như API.

## 3. Vì sao dùng Function để tính tiền thay vì Trigger?

`fn_tinh_tien_phong`, `fn_tinh_tien_dich_vu` và `fn_tao_snapshot_mua_cao_diem` đóng gói phép tính/giá trị trả về. Có thể gọi trong `SELECT` hoặc biểu thức khác. Trigger không phải cơ chế tính toán có thể gọi tùy ý để lấy một giá trị trong truy vấn.

## 4. Trigger có vai trò gì nếu đã có API và Stored Procedure?

Trigger là lớp bảo vệ sâu. Ví dụ, `trg_booking_before_insert` ngăn Booking giao nhau; `trg_pay_before_insert` đối chiếu khách và tổng tiền; Trigger trên `hoadon` bảo vệ chứng từ đã thanh toán. Nếu có câu SQL chạy ngoài API, các quy tắc này vẫn được thực thi.

## 5. `FOR UPDATE` giải quyết Race Condition như thế nào?

Hai yêu cầu đồng thời có thể cùng đọc thấy phòng đang trống. `SELECT ... FOR UPDATE` khóa dòng phòng trong Transaction đầu tiên. Yêu cầu thứ hai phải đợi; sau khi được cấp khóa, nó kiểm tra lại điều kiện giao nhau và bị từ chối nếu yêu cầu trước đã ghi Booking. Khóa dòng không thay thế kiểm tra overlap; hai cơ chế phối hợp với nhau.

## 6. Tại sao dùng `active_booking_id` là Generated Virtual Column + UNIQUE?

Giá trị sinh bằng `booking_id` với Pay `CHO_THANH_TOAN` hoặc `THANH_CONG`; các trạng thái `THAT_BAI`/`HOAN_TIEN` trả `NULL`. UNIQUE trên cột này giới hạn tối đa một Pay đang hoạt động cho mỗi Booking, trong khi vẫn giữ nhiều lần thử giao dịch lịch sử. SQLite dùng partial UNIQUE index tương đương.

## 7. `CHUA_CHON` có phải đã thanh toán không?

Không. Đây là marker cho Pay đã được tạo nhưng khách/Admin chưa chọn phương thức thu thực tế, thường gặp ở thanh toán sau hoặc khi trả phòng. Trigger từ chối chuyển Pay sang `THANH_CONG` nếu method vẫn là `CHUA_CHON`. Chỉ xác nhận sau khi chọn `TIEN_MAT`, `CHUYEN_KHOAN` hoặc `THE` và Admin đã đối soát/nhận tiền.

## 8. Sửa dịch vụ khi Pay đang chờ xử lý ra sao?

Nếu Pay chờ có Hóa đơn tạm, hệ thống xóa Hóa đơn chưa thanh toán, chuyển Pay cũ sang `THAT_BAI` để giữ lịch sử, rồi thay Snapshot dịch vụ trong cùng Transaction. Giao dịch mới tạo Pay/Hóa đơn mới theo tổng tiền mới. Hóa đơn của Pay `THANH_CONG` hoặc `HOAN_TIEN` không được sửa/xóa.

## 9. Vì sao ERD biểu diễn quan hệ ba ngôi `Phong–Booking–DichVu`?

Để nhấn mạnh ngữ nghĩa: dịch vụ được ghi nhận cho một phòng trong một lần Booking cụ thể. Trong mô hình vật lý, `booking.phong_id` đã xác định phòng; `dichvu.booking_id` xác định Booking và `dichvu.phong_id` được kiểm tra phải khớp. Đây là cách diễn đạt khái niệm, không có nghĩa phải tạo thêm bảng ba khóa ngoại.

## 10. Vì sao ERD biểu diễn `Booking–Khach–Pay`?

Pay thuộc một Booking và phải đúng khách của Booking đó. `pay` lưu `booking_id` và `khach_id`; API/Stored Procedure lấy khách từ Booking, Trigger kiểm tra hai ID khớp. Booking đã xác định khách, nên quan hệ ba ngôi giúp nhấn mạnh điều kiện nghiệp vụ; không tự động hàm ý cần thêm bảng.

## 11. Data Upsert có phải nơi ghi mọi bảng không?

Không. `data_layer/upsert.py` chỉ cho phép các bảng danh mục nằm trong allow-list. Booking, Pay và Hóa đơn là dữ liệu giao dịch phải đi qua quy trình nghiệp vụ, Transaction, Trigger và kiểm tra quyền. `schema_inspector.py` phát hiện sai tên bảng/cột và API request fields; nó không thay thế migration, code review hoặc test.

## 12. SQLite đã test 65/65, có nghĩa MySQL cũng đã được chứng minh chạy chưa?

Không. 65/65 xác nhận bộ test SQLite/API. SQL MySQL được đối chiếu hợp đồng mã nguồn; muốn khẳng định runtime cần chạy script và smoke tests trên MySQL 8.0.16+ thực tế. SQLite không có Stored Procedure MySQL; phần tương đương chạy trong Python.

## 13. VietQR có tự động xác nhận tiền không?

Không. VietQR cung cấp thông tin chuyển khoản theo cấu hình `PAYMENT_BANK_CODE`, `PAYMENT_BANK_ACCOUNT`, `PAYMENT_ACCOUNT_NAME`. Admin phải đối chiếu giao dịch thực nhận và xác nhận thủ công. Không có webhook tự động trong phiên bản No-SePay.

## 14. Doanh thu và hoàn tiền được ghi nhận theo ngày nào?

Sau cập nhật, `ngay_thanh_toan` được ghi lại khi Pay chuyển `CHO_THANH_TOAN` sang `THANH_CONG`, tức thời điểm Admin xác nhận nhận tiền. `ngay_hoan_tien` ghi thời điểm thực hiện hoàn. Các khoản hoàn lịch sử không biết ngày giữ `NULL` và được thống kê riêng, không tự suy đoán.

# Rà soát chất lượng để nâng mức hoàn thiện đồ án

## 1. Phạm vi nguồn đã đối chiếu

- ZIP: `Hotel_Management_BookingActions_CacheFix_20261223` – thư mục project `Hotel_Management_No_SePay_Complete`.
- Script MySQL: `hotel_management_8_tables.sql`.
- File SQL người dùng cung cấp có SHA-256 trùng với file trong ZIP: `8e23180163a534fe6f2af4b6e81830fb7947eb99fd39fa18b087c7479e2f1fef`.

## 2. Kiểm kê SQL và ứng dụng

| Hạng mục | Kết quả đối chiếu |
|---|---:|
| Bảng vật lý MySQL | 8 |
| Khóa ngoại | 9 |
| VIEW | 13 |
| Trigger MySQL | 15 |
| Stored Function MySQL | 3 |
| Stored Procedure MySQL | 18 |
| Router FastAPI | 11 |
| Tệp kiểm thử Python | 14 |
| Test case | 65 |

MySQL và SQLite là hai phương án triển khai cùng mô hình nghiệp vụ. Ứng dụng đóng gói mặc định dùng SQLite; Stored Procedure MySQL được ánh xạ sang logic Python khi chạy SQLite.

## 3. Hai vấn đề được phát hiện và xử lý

### 3.1. Sửa dịch vụ khi Pay đang chờ và đã có Hóa đơn tạm

Trước khi sửa, test chỉ tạo Pay chờ mà không tạo Hóa đơn. Luồng thực tế có thể tạo cả Pay và Hóa đơn tạm; Trigger bảo vệ Hóa đơn khiến lệnh xóa dịch vụ bị từ chối, mặc dù chưa thu tiền.

Đã sửa `api/routers/customer_portal.py`:

1. Khóa Booking và các Pay liên quan trong Transaction.
2. Từ chối sửa nếu đã có Pay `THANH_CONG` hoặc `HOAN_TIEN`.
3. Xóa Hóa đơn tạm chỉ thuộc Pay `CHO_THANH_TOAN`/`THAT_BAI` (Trigger vẫn từ chối xóa chứng từ của Pay đã thanh toán/hoàn tiền).
4. Chuyển Pay chờ sang `THAT_BAI`, giữ bản ghi Pay để truy vết.
5. Cập nhật Snapshot dịch vụ, tính lại báo giá; lần thanh toán tiếp theo tạo Pay/Hóa đơn mới.

Test hồi quy được cập nhật để tạo đủ cặp Pay + Hóa đơn trước khi sửa dịch vụ. Test xác nhận Pay cũ còn trong lịch sử ở trạng thái `THAT_BAI`, Hóa đơn tạm bị loại bỏ và khoản thanh toán mới khớp tổng dịch vụ mới.

### 3.2. Ngày ghi nhận doanh thu khi Pay được xác nhận sau

Trước khi sửa, `ngay_thanh_toan` được tạo lúc Pay ở trạng thái chờ. Nếu Admin xác nhận nhiều giờ/ngày sau đó, báo cáo theo `ngay_thanh_toan` có thể xếp khoản thu vào ngày tạo yêu cầu thay vì ngày xác nhận thực nhận.

Đã đồng bộ quy tắc:

- Khi chuyển `CHO_THANH_TOAN` sang `THANH_CONG`, API và `sp_xac_nhan_thanh_toan` cập nhật `ngay_thanh_toan = CURRENT_TIMESTAMP`.
- MySQL Trigger và SQLite Trigger chỉ cho phép đổi mốc này trong chuyển trạng thái sang `THANH_CONG`, với timestamp gần thời điểm hệ thống hiện tại.
- Khi chuyển sang `HOAN_TIEN`, không thay đổi `ngay_thanh_toan`; `ngay_hoan_tien` tiếp tục ghi mốc chi tiền hoàn.
- Dữ liệu lịch sử hoàn tiền không có `ngay_hoan_tien` tiếp tục giữ `NULL`, không tự suy đoán ngày.

## 4. Các ca kiểm thử trọng tâm

| Ca kiểm thử | Cách chứng minh | Trạng thái |
|---|---|---|
| Đặt trùng phòng | Booking đầu tiên được chấp nhận; Booking giao nhau bị Trigger từ chối | PASS trên SQLite; có đối tượng Trigger tương ứng trong MySQL script |
| Pay sai số tiền | Chèn Pay lệch 1 đơn vị so với tiền phòng + phụ phí + dịch vụ | PASS trên SQLite; có `trg_pay_before_insert` tương ứng trong MySQL |
| Sửa dịch vụ khi Pay chờ có Hóa đơn | Xóa Hóa đơn tạm, đánh dấu Pay cũ thất bại, sửa dịch vụ, tạo Pay mới | PASS trên SQLite/API; trình tự DB được bảo vệ bởi Trigger MySQL/SQLite |
| Ngày doanh thu thực thu | Pay được tạo với timestamp lịch sử, khi xác nhận thì timestamp chuyển sang ngày hiện tại | PASS trên SQLite; `sp_xac_nhan_thanh_toan` và Trigger MySQL đã được đồng bộ |

## 5. Kết quả kiểm tra trong môi trường hiện tại

- `python -m pytest -q`: **65 passed**.
- `python tools/check_data_contract.py`: **PASS**.
- `python -m compileall -q database.py api pages data_layer tests`: **PASS**.
- `node --check frontend/app.js`: **PASS**.
- Static inventory: 8 tables / 9 FK / 13 views / 15 MySQL triggers / 3 functions / 18 procedures / 11 routers / 14 test files.

## 6. Giới hạn bằng chứng MySQL

Môi trường thực hiện lượt kiểm tra này không có `mysql`, `mysqld`, `mariadb`, Docker hoặc Podman. Vì vậy không thể tuyên bố script MySQL đã được chạy trên MySQL Server thực tế. File `tests/mysql_manual_quality_smoke.sql` được cung cấp để chạy trên MySQL 8.0.16+ trong một schema thử nghiệm riêng. Chỉ sau khi chạy script triển khai và smoke test trên server thật mới được ghi nhận “MySQL runtime verified”.

Không chạy script dựng lại trên database đang dùng nếu chưa sao lưu: script MySQL có cảnh báo DROP các bảng/VIEW đã biết trong schema `hotel_management_erd`.

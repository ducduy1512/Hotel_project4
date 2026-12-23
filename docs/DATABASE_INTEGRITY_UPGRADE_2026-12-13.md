# DATABASE INTEGRITY UPGRADE — 2026-12-13

## Phạm vi

- Giữ nguyên 8 bảng vật lý: `loaiphong`, `phong`, `khach`, `muacaodiem`, `booking`, `dichvu`, `pay`, `hoadon`.
- Không thêm bảng nghiệp vụ; không xóa hoặc ghi đè dữ liệu người dùng.
- Giữ nguyên SQLite nhúng trong ứng dụng. File `hotel_management_8_tables.sql` là script triển khai MySQL riêng.
- Giữ nguyên API và GUI hiện có, chỉ cập nhật phần nghiệp vụ dữ liệu và tương thích migration.

## Các thay đổi

### 1. Sửa công thức doanh thu khi hoàn tiền

`HOAN_TIEN` là trạng thái hoàn toàn bộ giao dịch. Khi Pay chuyển từ `THANH_CONG` sang `HOAN_TIEN`, khoản đó không còn là doanh thu thành công. Do đó:

- `doanh_thu_thuc_thu` = tổng `so_tien` của các Pay đang `THANH_CONG`.
- `tong_tien_hoan` = tổng `so_tien` của các Pay đang `HOAN_TIEN`.
- Không trừ `HOAN_TIEN` lần thứ hai khỏi doanh thu, vì trạng thái `HOAN_TIEN` đã bị loại khỏi tổng giao dịch thành công.
- Áp dụng thống nhất cho Stored Procedure SQLite, các reporting VIEW, và script MySQL chính.

**Giới hạn nghiệp vụ hiện tại:** bảng `PAY` chưa có cột ngày hoàn tiền riêng. Vì vậy giao dịch hoàn tiền được phân nhóm theo `ngay_thanh_toan` gốc, không phải ngày ngân hàng thực tế trả tiền. Không thêm cột mới trong đợt này để giữ nguyên ERD và cấu trúc dữ liệu đã yêu cầu. **[Đã lỗi thời: các đợt nâng cấp sau đã thêm `pay.ngay_hoan_tien` và `pay.ly_do_hoan_tien`; xem `docs/GIAI_DOAN_1_2_KIEM_THU_NGHIEM.md`.]**

### 2. Nâng cấp an toàn database cũ

- Khi khởi động, ứng dụng thêm `booking.ngay_dat` nếu database cũ chưa có cột này.
- Làm mới 3 reporting VIEW có công thức doanh thu thay đổi: `v_chi_tiet_booking`, `v_doanh_thu_theo_thang`, `v_thong_tin_khach_hang`.
- Không drop hoặc recreate các bảng nghiệp vụ.
- Kiểm tra khóa ngoại sau migration.

### 3. Tính tiền

Phần cộng tiền phòng, phụ phí và dịch vụ khi tạo Pay/HoaDon dùng `Decimal` và làm tròn `ROUND_HALF_UP` đến 2 chữ số thập phân trước khi bind vào SQLite.

### 4. Cảnh báo Pydantic

Đổi cấu hình `RegisterRequest` sang `ConfigDict(extra="forbid")`, giữ nguyên quy tắc từ chối field thừa và loại bỏ cảnh báo Pydantic v2.

## Kiểm thử

Lệnh chạy:

```bash
python -m pytest -q
python -m compileall -q .
node --check frontend/app.js
```

Kết quả trong môi trường đóng gói: **22 passed**, không còn cảnh báo pytest. **[Số liệu tại thời điểm đó; bộ test hiện tại: 47 passed.]**

Các kiểm thử mới bao gồm:

- Hoàn tiền không bị trừ hai lần khỏi doanh thu.
- Hoàn tiền được thống kê riêng.
- Không thể hoàn lại lần thứ hai giao dịch đã hoàn.
- Reporting VIEW cũ được làm mới sau khi khởi động phiên bản mới.
- Migration không thêm bảng thứ 9.
- Trigger từ chối Booking bị trùng lịch.
- Script MySQL chính có đúng 8 lệnh `CREATE TABLE` và không còn công thức doanh thu hoàn tiền âm.

## Kiểm tra database mẫu được đóng gói

| Bảng | Số dòng trước | Số dòng sau |
|---|---:|---:|
| `loaiphong` | 4 | 4 |
| `phong` | 12 | 12 |
| `khach` | 13 | 13 |
| `muacaodiem` | 12 | 12 |
| `booking` | 27 | 27 |
| `dichvu` | 184 | 184 |
| `pay` | 20 | 20 |
| `hoadon` | 18 | 18 |

Sau migration: 8 bảng vật lý, 13 VIEW, không có vi phạm `PRAGMA foreign_key_check`.

## Dữ liệu mẫu cần người quản trị xác nhận

Không tự ý sửa dữ liệu vì yêu cầu giữ nguyên dữ liệu hiện tại. Tuy nhiên, audit phát hiện một số dòng demo cần xem lại trước khi trình diễn:

- Booking #21, #23, #26, #27 có trạng thái `HOAN_THANH` nhưng ngày trả dự kiến nằm trong tương lai so với ngày đóng gói 2026-12-13. Phiên bản mới cho phép check-out sớm; các dòng lịch sử này vẫn cần xác minh vì chưa có `ngay_thuc_tra` để chứng minh thời điểm trả thực tế.
- Booking #22 và #23 có `tien_phong_du_kien = 0` trong khi loại phòng đang có giá cơ bản lớn hơn 0.
- Các Booking lịch sử trước migration có `ngay_dat = NULL` do phiên bản cũ không lưu thời điểm tạo; hệ thống hiển thị “Chưa lưu”, không tự suy đoán ngày.

Các dòng này được giữ nguyên, không chỉnh sửa âm thầm.

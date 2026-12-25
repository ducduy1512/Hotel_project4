# Hướng dẫn kiểm thử MySQL 8.0.16+ trên máy thật

## Mục đích

Bộ test tự động 65/65 hiện chạy trực tiếp trên SQLite/API. Script MySQL đã được kiểm kê và kiểm tra hợp đồng mã nguồn, nhưng cần một MySQL Server thực tế để xác nhận cú pháp/Trigger/Stored Routine tại runtime.

## Cảnh báo trước khi chạy

`hotel_management_8_tables.sql` dựng lại schema `hotel_management_erd` và có lệnh DROP các bảng/VIEW đã biết. Chỉ chạy trên schema hoặc instance thử nghiệm, không chạy lên dữ liệu khách sạn đang sử dụng. Sao lưu trước mọi lần chạy.

## Bước 1 – Xác nhận server

Chạy trên MySQL Workbench hoặc MySQL CLI:

```sql
SELECT VERSION() AS mysql_version, @@version_comment AS distribution;
SELECT @@sql_mode AS sql_mode;
```

Yêu cầu MySQL 8.0.16 trở lên để bảo đảm CHECK constraint được thực thi và hỗ trợ các tính năng được dùng trong script.

## Bước 2 – Nạp schema và dữ liệu

Mở `hotel_management_8_tables.sql` trong Workbench và chạy trên instance thử nghiệm. Kiểm tra cuối script không có lỗi DDL, Trigger, Function hoặc Procedure.

## Bước 3 – Kiểm kê đối tượng

```sql
SELECT TABLE_TYPE, COUNT(*) AS object_count
FROM information_schema.tables
WHERE table_schema = DATABASE()
GROUP BY TABLE_TYPE;

SELECT COUNT(*) AS foreign_key_count
FROM information_schema.table_constraints
WHERE constraint_schema = DATABASE() AND constraint_type = 'FOREIGN KEY';

SELECT routine_type, COUNT(*) AS routine_count
FROM information_schema.routines
WHERE routine_schema = DATABASE()
GROUP BY routine_type;

SELECT COUNT(*) AS trigger_count
FROM information_schema.triggers
WHERE trigger_schema = DATABASE();
```

Kết quả mong đợi: 8 BASE TABLE, 13 VIEW, 9 FOREIGN KEY, 15 TRIGGER, 3 FUNCTION và 18 PROCEDURE.

## Bước 4 – Chạy smoke tests

Mở `tests/mysql_manual_quality_smoke.sql` và chạy toàn bộ. Script tạo tạm `sp_quality_smoke_tests`, chạy các ca kiểm thử trong Transaction, ROLLBACK dữ liệu thử và xóa thủ tục kiểm thử.

Kết quả cuối mong đợi là một dòng `PASS` với nội dung:

- Booking chồng lấn bị Trigger từ chối.
- Pay sai số tiền bị Trigger từ chối.
- Xóa dịch vụ trực tiếp khi còn Hóa đơn tạm bị từ chối.
- Trình tự xóa Hóa đơn tạm → chuyển Pay cũ sang `THAT_BAI` → thay dịch vụ → tạo Pay/Hóa đơn mới hoạt động.
- Khi xác nhận `THANH_CONG`, `ngay_thanh_toan` được cập nhật về ngày thực nhận.
- Hóa đơn của Pay đã thanh toán không thể bị xóa.

## Bước 5 – Lưu bằng chứng cho báo cáo/bảo vệ

Chụp hoặc xuất kết quả sau:

1. `SELECT VERSION()`.
2. Bảng kiểm kê số lượng object.
3. Kết quả `PASS` của `mysql_manual_quality_smoke.sql`.
4. Nếu có lỗi, lưu nguyên văn message, số dòng và phiên bản server; không bỏ qua lỗi để ghi là PASS.

Chỉ sau khi các bước này chạy thành công mới được kết luận “MySQL runtime verified”. Không lấy kết quả 65/65 SQLite/API để thay thế bằng chứng MySQL.

# Chuẩn hóa Snapshot mùa cao điểm lịch sử

## Mục tiêu

Chuẩn hóa JSON chi tiết giá từng đêm trong `booking.chi_tiet_mua_cao_diem` và `pay.chi_tiet_mua_cao_diem` mà không thay đổi bất kỳ số tiền đã chốt nào trong Booking, Pay hoặc Hóa đơn.

## Cấu trúc chuẩn cho từng đêm

```json
{
  "ngay": "2026-12-20",
  "mua_cao_diem_id": 1,
  "he_so_gia": 0.2,
  "gia_co_ban": 500000,
  "tien_dem": 500000,
  "phi_mua_cao_diem": 100000
}
```

- `he_so_gia` là tỷ lệ phụ thu cộng thêm, ví dụ `0.2` = 20%; không phải hệ số nhân tổng giá phòng.
- `gia_co_ban` và `tien_dem` lưu tiền phòng cơ bản, chưa cộng phụ thu.
- `phi_mua_cao_diem` lưu riêng số tiền phụ thu của đêm đó.
- Đêm không áp dụng mùa cao điểm dùng `mua_cao_diem_id: null`, `he_so_gia: 0`, `phi_mua_cao_diem: 0`.
- Nếu mã cấu hình mùa cao điểm cũ không còn khớp phòng/ngày/tỷ lệ hiện tại, `mua_cao_diem_id` được đặt `null` để không giả dạng một liên kết hiện hành; mã nguồn cũ được lưu tại `mua_cao_diem_id_lich_su`. Tỷ lệ và khoản phụ thu đã chốt được giữ nguyên.

## Các dữ liệu được chuẩn hóa trong bộ dữ liệu hiện tại

- Những đêm không cao điểm trước đây lưu `he_so_gia = 1.00` (hệ số nhân cũ) được đổi về tỷ lệ phụ thu `0.00` và bổ sung `phi_mua_cao_diem = 0`.
- Các snapshot có mã mùa cao điểm không còn khớp cấu hình phòng/ngày/tỷ lệ hiện tại được lưu lại mã cũ trong `mua_cao_diem_id_lich_su`; không tra ngược mã đó để tính lại tiền.
- Những mức phụ thu lịch sử đã chốt (ví dụ 20%, 30%, 35%, 60%) và các tổng tiền đã lưu được giữ nguyên.
- Snapshot của Pay được chuẩn hóa cùng cấu trúc, nhưng vẫn nằm riêng trong Pay để giữ dấu vết chứng từ tại thời điểm giao dịch.


## Kết quả chuẩn hóa bộ dữ liệu đang đóng gói

- 46 snapshot trong seed đã được cập nhật: 26 dòng Booking có JSON và 20 dòng Pay.
- 100 chi tiết theo đêm đã được chuẩn hóa; 68 đêm không cao điểm dùng nhầm `he_so_gia = 1.00` theo quy ước nhân giá cũ được đổi thành `0.00`.
- 17 mã mùa cao điểm cũ không còn khớp dòng cấu hình hiện hành được giữ trong `mua_cao_diem_id_lich_su`.
- Không thay đổi bất kỳ cột tiền đã chốt nào. Tổng tiền từng đêm vẫn khớp tiền phòng và phụ phí lưu trong Booking/Pay; hóa đơn vẫn khớp tổng Pay.
- Chạy migration lần thứ hai không tạo thêm cập nhật (idempotent).

## Cơ chế áp dụng

- `sqlite_database/seed_data.sql` và `hotel_management_8_tables.sql` chứa dữ liệu mẫu đã chuẩn hóa để database mới có cùng dữ liệu.
- `data_layer/peak_snapshot_migration.py` xây dựng kế hoạch chuẩn hóa idempotent cho database SQLite đã tồn tại. Khi có thay đổi, `database.py` sao lưu database trước, tạm tắt đúng hai trigger bảo vệ snapshot, cập nhật JSON rồi tạo lại trigger.
- Bộ chuyển đổi kiểm tra tổng `tien_dem` và `phi_mua_cao_diem` theo đêm phải khớp các cột tiền đã chốt trước khi áp dụng. Nếu không khớp, migration dừng và không tự sửa số tiền.
- Giao diện Customer Portal nhận diện đêm cao điểm bằng khoản phụ phí đã chốt, vì một snapshot lịch sử có thể không còn mã nguồn hiện hành.

## Kiểm tra

```bash
python -m pytest -q
python tools/check_data_contract.py
```

Migration không tạo bảng mới, không sửa tỷ lệ hiện tại trong `muacaodiem`, không tính lại tiền Booking/Pay/HoaDon và không xóa mã mùa cao điểm lịch sử.

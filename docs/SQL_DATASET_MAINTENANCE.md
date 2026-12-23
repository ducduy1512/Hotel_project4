# Hướng dẫn chỉnh sửa SQL và dataset

## Hiện trạng

- `sqlite_database/schema.sql`: cấu trúc SQLite dùng khi khởi tạo database mới.
- `sqlite_database/seed_data.sql`: dataset mẫu dùng cho database SQLite mới.
- `sqlite_database/views.sql` và `sqlite_database/triggers.sql`: view và trigger SQLite.
- `hotel_management_8_tables.sql`: script MySQL đầy đủ gồm cấu trúc và dữ liệu mẫu.

File SQL MySQL đính kèm riêng cho project hiện tại trùng khớp với file MySQL bên trong ZIP; vì vậy không cần tạo migration hoặc chỉnh sửa dataset ở lần bổ sung Data Management Layer này. Bộ kiểm tra mới tự xác nhận tên 8 bảng, cột SQL và field API.

## Sửa dữ liệu mẫu

- Muốn thay đổi dữ liệu chỉ dành cho database SQLite mới: sửa `sqlite_database/seed_data.sql`.
- Muốn thay đổi dữ liệu cho MySQL cài mới: sửa các câu `INSERT` tương ứng trong `hotel_management_8_tables.sql`.
- Muốn cập nhật database đã được sử dụng: tạo migration có phiên bản, backup trước khi chạy và không nạp lại toàn bộ seed.
- Không sửa trực tiếp `data/hotel_management.db` bằng tay rồi commit; file này là database cục bộ của từng máy.

## Sửa cấu trúc bảng/cột

1. Cập nhật `sqlite_database/schema.sql`.
2. Cập nhật `hotel_management_8_tables.sql` để giữ hai dialect đồng bộ.
3. Tạo migration bổ sung cho database đã tồn tại (SQLite hoặc MySQL tùy môi trường), không dùng script rebuild để nâng cấp dữ liệu thật.
4. Cập nhật `api/schemas.py`, router và frontend nếu field được trao đổi qua API.
5. Bổ sung test và chạy `python tools/check_data_contract.py` cùng `python -m pytest -q`.

**Cảnh báo:** `hotel_management_8_tables.sql` là script tạo lại schema MySQL và có thao tác DROP các bảng/view chuẩn trong database `hotel_management_erd`. Chỉ dùng cho database mới hoặc sau khi đã sao lưu và chủ động chấp nhận việc tạo lại. Không dùng nó như migration cho dữ liệu thật đang chạy.

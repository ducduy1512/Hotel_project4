# Data Management Layer – Quy tắc đồng bộ dữ liệu nhóm

## 1. Mục tiêu

Lớp này giúp các thành viên làm việc độc lập hơn bằng cách kiểm tra hợp đồng dữ liệu giữa:

1. **SQL**: cấu trúc bảng và cột.
2. **Python Data Management**: kiểm tra tính tương thích, công cụ Upsert có giới hạn và quy trình thay đổi dữ liệu.
3. **API**: Pydantic request schemas và các endpoint.
4. **GUI**: chỉ gửi/nhận JSON theo hợp đồng API đã công bố.

Đây là lớp kiểm soát và quản lý dữ liệu nằm trong cùng project, không phải một server hoặc dịch vụ chạy riêng. Các luồng nghiệp vụ Booking/Pay/HoaDon hiện có được giữ nguyên để tránh thay đổi ngoài phạm vi.

## 2. Cấu trúc thư mục mới

```text
Hotel_Management_No_SePay_Complete/
├── api/                         # API và hợp đồng request/response Pydantic hiện hữu
│   ├── routers/                 # Mỗi nghiệp vụ/API một module
│   ├── schemas.py               # Request models đang được API sử dụng
│   └── database.py              # Dependency lấy kết nối
├── data_layer/                  # Lớp quản lý dữ liệu được bổ sung
│   ├── __init__.py
│   ├── schema_inspector.py      # So sánh SQL SQLite/MySQL/API
│   └── upsert.py                # Upsert có kiểm soát cho dữ liệu danh mục
├── sqlite_database/             # Nguồn tạo SQLite: schema, seed, views, triggers
├── mysql_migrations/            # Migration có phiên bản cho MySQL
├── tools/
│   └── check_data_contract.py   # Lệnh kiểm tra đồng bộ trước khi merge
├── tests/                       # Kiểm thử nghiệp vụ và kiểm thử hợp đồng dữ liệu
├── frontend/                    # GUI HTML/CSS/JavaScript
├── pages/                       # Giao diện Streamlit/Tkinter cũ nếu còn dùng
├── database.py                  # Kết nối, khởi tạo và nghiệp vụ SQLite hiện hữu
└── hotel_management_8_tables.sql# Script MySQL đầy đủ theo ERD
```

## 3. File nào là nguồn chuẩn?

| Nội dung | File nên sửa trước | File phải kiểm tra đồng bộ |
|---|---|---|
| Bảng/cột SQLite | `sqlite_database/schema.sql` | `hotel_management_8_tables.sql`, migration, API schema, test |
| Bảng/cột MySQL | `hotel_management_8_tables.sql` và migration tương ứng | SQLite schema, API schema, kiểm thử MySQL |
| Request body API | `api/schemas.py` | Router, GUI `frontend/app.js`, test API |
| Quy tắc nghiệp vụ SQLite | `database.py`, `sqlite_database/triggers.sql` | Router liên quan, test nghiệp vụ |
| Dữ liệu mẫu SQLite | `sqlite_database/seed_data.sql` | FK, UNIQUE, CHECK, trigger và test khởi tạo |
| Dữ liệu mẫu MySQL | Khối INSERT trong `hotel_management_8_tables.sql` | Kiểm tra FK và quy tắc dữ liệu MySQL |
| Giao diện | `frontend/` hoặc `pages/` | JSON API; không tự đổi tên field trả về |

**Không có một file nào tự động thay thế mọi nguồn trên.** Schema SQL là cấu trúc lưu trữ; `api/schemas.py` là hợp đồng request; `schema_inspector.py` kiểm tra các phần có thể so sánh tự động.

## 4. Chạy kiểm tra

Từ thư mục gốc project:

```bash
python tools/check_data_contract.py
python tools/check_data_contract.py --database data/hotel_management.db
python -m pytest -q
```

Lệnh đầu so sánh 8 bảng và tên cột giữa SQLite, MySQL và các API request models. Lệnh thứ hai kiểm tra thêm database SQLite đang chạy: bảng/cột bắt buộc và khóa ngoại. Cột bổ sung do migration cũ được báo WARNING, không tự xóa.

Nếu kết quả FAIL, không merge thay đổi. Đọc danh sách cột/model không khớp, sửa tất cả thành phần liên quan rồi chạy lại cả ba lệnh.

## 5. Cách xử lý một thay đổi nhỏ

Ví dụ chỉ sửa nhãn “Ngày trả phòng” trong GUI: sửa frontend, không sửa SQL hoặc API. Chạy frontend tests và toàn bộ test suite.

Ví dụ thêm field mới vào Booking:

1. Xác định field có cần lưu lâu dài trong SQL không.
2. Nếu cần lưu: cập nhật SQLite schema và MySQL schema; tạo migration tương ứng cho database đã tồn tại. Không sửa trực tiếp database của người dùng.
3. Cập nhật `api/schemas.py` và router liên quan.
4. Cập nhật GUI để gửi/hiển thị field theo đúng tên.
5. Bổ sung test cho dữ liệu mới và trường hợp cũ không gửi field (nếu field tùy chọn).
6. Chạy `python tools/check_data_contract.py`, `python -m pytest -q` và kiểm tra trên DB thử nghiệm.
7. Ghi rõ thay đổi trong Pull Request để thành viên phụ trách các lớp liên quan rà soát.

Nếu chỉ đổi tên field, phải cập nhật đồng bộ tất cả nơi sử dụng. Ưu tiên giữ tên field cũ và bổ sung alias/compatibility trong giai đoạn chuyển đổi khi có thể.

## 6. Quy tắc dùng Upsert

`data_layer/upsert.py` chỉ cho phép Upsert dữ liệu danh mục trong các bảng `loaiphong`, `phong`, `khach` (chỉ họ tên/CCCD/SĐT), `muacaodiem`. Hàm kiểm tra:

- Bảng có nằm trong danh sách cho phép không.
- Tên cột có thực sự tồn tại trong SQL không.
- Cột đối chiếu có PRIMARY KEY hoặc UNIQUE KEY thật không.
- Không sửa trường xác thực/nhạy cảm của tài khoản.
- Không cho ghi trực tiếp vào Booking, Pay, HoaDon hoặc dữ liệu tiêu thụ dịch vụ.

Ví dụ:

```python
import sqlite3
from data_layer.upsert import upsert_reference_record

with sqlite3.connect("data/hotel_management.db") as connection:
    connection.execute("PRAGMA foreign_keys = ON")
    result = upsert_reference_record(
        connection,
        table="loaiphong",
        values={"ten": "Standard", "gia_co_ban": 500000, "suc_chua": 2},
        conflict_columns=("ten",),
    )
    connection.commit()
    print(result.record_id, result.action)
```

Không dùng Upsert tổng quát để thay thế các endpoint hoặc transaction nghiệp vụ. Booking, Pay và HoaDon có quy trình tính giá, snapshot, kiểm soát trạng thái và trigger; phải tiếp tục dùng API/database service tương ứng.

## 7. Quy tắc Git cho nhóm

- Mỗi thành viên tạo branch riêng; không sửa trực tiếp branch tích hợp.
- Không commit `.env`, `data/*.db`, `data/*.bak`, token/secret hoặc thông tin ngân hàng thật.
- Mỗi thay đổi phải có test hoặc mô tả lý do không cần test.
- Không tự ý đổi tên cột, enum trạng thái, JSON field hoặc URL API.
- Một thay đổi liên quan nhiều lớp phải được một người phụ trách tích hợp kiểm tra.
- Chỉ merge khi contract checker và test suite đạt.

## 8. Phạm vi và giới hạn

Công cụ kiểm tra tự động so sánh tên 8 bảng, tên cột và field của API request models. Công cụ không thể chứng minh công thức tiền, trigger, transaction, quyền truy cập hoặc hành vi GUI luôn đúng. Những nghiệp vụ này vẫn cần test hồi quy và kiểm thử thủ công trên từng hệ quản trị CSDL.

SQLite là database chạy mặc định của ứng dụng. Script MySQL là phương án triển khai riêng và yêu cầu MySQL 8.0.16+. Không chạy script MySQL đầy đủ trên database có dữ liệu cần giữ vì script có thao tác DROP/rebuild; hãy backup và dùng migration cho cập nhật dữ liệu đang tồn tại.

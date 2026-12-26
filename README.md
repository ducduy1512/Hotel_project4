# Hotel Management System – SQLite Edition

Phiên bản chạy của project dùng **SQLite nhúng trong Python**. Người dùng không cần cài MySQL Server, không cần MySQL Workbench và không cần chạy file SQL thủ công.


## Giao diện Admin Booking mới nhất

Build frontend hiện tại: `customer-booking-total-admin-actions-row-20261226-05`.

Trong trang Quản lý Booking, hàng dữ liệu giữ đủ các cột Dịch vụ và Tổng dự kiến; thanh thao tác được đặt thành một hàng ngang riêng ngay bên dưới từng Booking. Chi tiết triển khai và kiểm thử xem `docs/BOOKING_ACTIONS_ROW_LAYOUT_2026-12-26.md`.

## Chạy project trên máy mới bằng PyCharm

1. Cài Python 3.10 trở lên và Git.
2. Clone repository rồi mở thư mục project bằng PyCharm.
3. Mở Terminal trong PyCharm và cài thư viện (chỉ cần làm lần đầu):

   ```bash
   pip install -r requirements.txt
   ```

4. Trong PyCharm, mở `app.py` và bấm **Run** (khuyến nghị). Bạn cũng có thể mở `api/main.py` và bấm **Run**; file này đã hỗ trợ tự khởi động Uvicorn. Hoặc chạy trong Terminal:

   ```bash
   python app.py
   ```

5. Mở `http://127.0.0.1:8000` để sử dụng giao diện; tài liệu API ở `http://127.0.0.1:8000/docs`.

## Database được tạo tự động

Trong lần chạy đầu tiên, ứng dụng tự tạo `data/hotel_management.db` từ các file SQLite nằm ngay trong Git repository:

- `sqlite_database/schema.sql`: **8 bảng vật lý theo ERD** (`loaiphong`, `phong`, `muacaodiem`, `khach`, `booking`, `dichvu`, `pay`, `hoadon`), khóa ngoại, CHECK, UNIQUE và index.
- `sqlite_database/seed_data.sql`: dữ liệu mẫu đầy đủ để khởi tạo database mới.
- `sqlite_database/views.sql`: 10 view báo cáo.
- `sqlite_database/triggers.sql`: 17 trigger nghiệp vụ và 4 trigger tương thích view (tổng 21 trigger SQLite).
- `hotel_management_8_tables.sql`: bản MySQL 8.0 tương ứng, gồm 8 bảng vật lý, 15 trigger nghiệp vụ, 3 function và 18 stored procedure.
- `erd_chen.html`: sơ đồ ERD Chen có thể mở trực tiếp bằng trình duyệt; gồm 8 thực thể, hai quan hệ ba ngôi `Dùng` và `Thanh toán`, cùng các bản số quan hệ khớp schema vật lý.

Lưu ý dữ liệu lịch sử: với database nâng cấp từ bản cũ, `booking.ngay_dat` và `booking.ngay_thuc_tra` của các Booking cũ để NULL (không rõ thời điểm gốc, không suy đoán); Pay hoàn tiền cũ có thể thiếu `ngay_hoan_tien` / hóa đơn. Đây là thiết kế có chủ đích, được đối soát bằng `sqlite_database/finance_reconciliation_audit.sql`.

Các dữ liệu hỗ trợ được gộp mà không tạo thêm bảng vật lý: thông tin đăng nhập lưu trong `khach`; thông tin VietQR lưu trong `pay`; không có cơ chế tự động xác nhận tiền vào. Admin xác nhận thủ công sau khi đối chiếu giao dịch ngân hàng. Quan hệ mùa cao điểm đã đổi từ bảng nối nhiều-nhiều thành `muacaodiem.phong_id` và `muacaodiem.he_so_gia`, tức mỗi phòng có bản ghi mùa cao điểm riêng. Ba tên cũ `users`, `payment_qr`, `phong_muacaodiem` vẫn có view tương thích trong SQLite; view không phải bảng vật lý.

Database chỉ được khởi tạo và nạp dữ liệu mẫu khi file chưa tồn tại. Các file chạy thực tế trong `data/` (`*.db`, `*.bak`, `.auth_secret`) là dữ liệu cục bộ, không nằm trong bản đóng gói và không được commit; chạy `python app.py` sẽ tự tạo lại từ `sqlite_database/`. Khi phát hiện database cũ có các bảng hỗ trợ trước đây, ứng dụng tự chạy migration sang 8 bảng, tạo bản sao `.pre_8_tables.bak` trước khi thay đổi và giữ lại dữ liệu nghiệp vụ. Khi database hiện có chứa snapshot mùa cao điểm theo định dạng cũ, ứng dụng tạo backup `.pre_finance_upgrade_*.bak` trước khi chuẩn hóa JSON; không ghi đè các tổng tiền Booking, Pay hoặc Hóa đơn. Những lần chạy sau sử dụng database cục bộ hiện có, không xóa hoặc nạp đè dữ liệu.

`data/hotel_management.db` và khóa ký token `data/.auth_secret` là dữ liệu riêng trên từng máy, được loại khỏi Git bằng `.gitignore`. Muốn khởi tạo lại dữ liệu demo từ đầu, hãy tắt ứng dụng, sao lưu rồi xóa `data/hotel_management.db`.


## ERD Chen và Snapshot mùa cao điểm lịch sử

- Mở `erd_chen.html` để xem sơ đồ Chen. Quan hệ `Dùng` là quan hệ ba ngôi `Phong–Booking–DichVu` (1:1:N); quan hệ `Thanh toán` là `Booking–Khach–Pay` (1:1:N). Đây là cách biểu diễn nghiệp vụ, không tạo thêm bảng vật lý.
- Các bản số vật lý được giữ riêng: `Phong–MuaCaoDiem` 1:N; `Booking–Pay` 1:N theo lịch sử giao dịch; `Pay–HoaDon` 1:0..1.
- Snapshot từng đêm dùng tỷ lệ phụ thu cộng thêm (`0.20` = 20%), lưu riêng tiền phòng cơ bản và `phi_mua_cao_diem`. Mã mùa cao điểm cũ không khớp cấu hình hiện tại được lưu trong `mua_cao_diem_id_lich_su`, không dùng làm khóa tham chiếu hiện hành.
- Bộ seed SQLite và script MySQL đã được chuẩn hóa. Với database SQLite có sẵn, `database.py` tự kiểm tra và chuẩn hóa khi khởi động; backup được tạo trước khi có thay đổi.
- Chi tiết: `docs/ERD_8_TABLES_MIGRATION.md` và `docs/HISTORICAL_PEAK_SNAPSHOT_NORMALIZATION.md`.

## Cập nhật code từ Git

Sau khi nhóm đẩy code mới lên GitHub, người dùng chạy `git pull` rồi khởi động lại `app.py`. Database cục bộ sẽ được giữ nguyên. Lưu ý: nếu phiên bản mới thay đổi cấu trúc bảng, nhóm phải cung cấp migration riêng; `git pull` không tự ghi đè database hiện có.

## Các nghiệp vụ database

SQLite không hỗ trợ Stored Procedure theo cú pháp MySQL. Những procedure được API sử dụng đã được chuyển thành logic Python trong `database.py`; 17 trigger nghiệp vụ (cùng 4 trigger adapter) và 10 view có phiên bản SQLite riêng. Các API hiện tại vẫn sử dụng chung luồng nghiệp vụ đặt phòng, snapshot giá từng đêm, phụ thu mùa cao điểm, dịch vụ, thanh toán và hóa đơn.

## Cấu hình tùy chọn và thanh toán QR VietQR (Admin đối soát thủ công)

Không cần tạo file `.env` để khởi động ứng dụng. Khóa ký token được tự tạo và lưu cục bộ tại `data/.auth_secret`.

Project vẫn chạy bình thường khi chưa cấu hình QR. Trong Customer Portal, phương thức **Chuyển khoản QR** sẽ không khả dụng; khách vẫn có thể chọn phương thức thanh toán khác đang được hỗ trợ.

Muốn bật QR VietQR, sao chép `.env.example` thành `.env`, sau đó điền thông tin tài khoản nhận tiền thật:

```env
PAYMENT_BANK_CODE=VCB
PAYMENT_BANK_ACCOUNT=SO_TAI_KHOAN_THAT
PAYMENT_ACCOUNT_NAME=TEN_CHU_TAI_KHOAN
```

Thay `VCB`, `SO_TAI_KHOAN_THAT` và `TEN_CHU_TAI_KHOAN` bằng thông tin đúng của tài khoản nhận tiền. Lưu `.env` rồi khởi động lại API. Không sử dụng ví dụ trên như thông tin ngân hàng thật.


## Lưu ý về file SQL MySQL cũ

File `hotel_management_8_tables.sql` là script MySQL 8.0 mới, được đồng bộ theo 8 bảng ERD và dùng khi cần tạo database MySQL bằng Workbench. Các script cũ trong `docs/mysql_legacy/` chỉ để tham khảo vì có cấu trúc nhiều bảng hơn và không còn là bản chuẩn. Ứng dụng GUI hiện tại vẫn chạy bằng SQLite; **không cần MySQL Server và không chạy SQL MySQL để khởi động project**. Database chạy thực tế được tạo từ `sqlite_database/`. Script MySQL xóa các bảng/view có tên chuẩn trong `hotel_management_erd` trước khi tạo lại, vì vậy hãy sao lưu database trước khi chạy nếu đang có dữ liệu cần giữ.

## An toàn khi đẩy lên GitHub

Không commit `.env`, `data/*.db`, `data/*.db-wal`, `data/*.db-shm` hoặc `data/.auth_secret`. Các mục này đã được khai báo trong `.gitignore`. Nếu file database đã từng được commit trước đó, `.gitignore` không tự bỏ theo dõi; hãy chạy `git rm --cached data/hotel_management.db` (chỉ khi file đang được Git theo dõi), rồi commit thay đổi.

## Cập nhật Customer Portal – hiển thị tiền dịch vụ trong Booking

Màn hình **Booking của tôi** hiển thị thêm trường **Tiền dịch vụ** trên từng thẻ Booking. API `/api/customer/bookings` tính tổng dịch vụ theo từng Booking bằng `SUM(don_gia * so_luong)` với điều kiện `dichvu.booking_id = booking.id`. Các dịch vụ mặc định chỉ gắn với phòng (`booking_id IS NULL`) không bị cộng vào chi phí Booking nếu khách chưa chọn chúng. Không thay đổi schema, số lượng bảng, dữ liệu hiện có hoặc quy trình đặt phòng.

Bố cục thẻ hiển thị bốn thông tin: thời gian lưu trú, tiền phòng, phụ phí mùa cao điểm và tiền dịch vụ. Lưới tự chuyển thành hai cột ở màn hình trung bình và một cột trên thiết bị nhỏ.

Bài kiểm thử hồi quy: `tests/test_customer_booking_service_total.py` xác nhận Booking #1 hiển thị tổng tiền dịch vụ 180.000 đồng.


## Báo cáo doanh thu Admin

Báo cáo hiển thị chi tiết theo từng giao dịch Pay/hóa đơn: khách hàng, phòng, ngày tạo Booking, ngày nhận/trả phòng, ngày thanh toán, phương thức, tiền phòng, phụ phí mùa cao điểm, tiền dịch vụ và tổng hóa đơn. Bộ lọc áp dụng theo ngày thanh toán. Xem `ADMIN_REVENUE_REPORT_UPDATE.md` để biết cấu trúc và lưu ý khi nâng cấp database hiện có.

## Tình trạng nghiệm thu tài chính và Database (17/12/2026)

Bản cập nhật gốc có test hồi quy cho Booking create/update/cancel và chống chồng lịch (bao gồm concurrency), tổng dịch vụ vào hóa đơn, chống thanh toán/hoàn tiền trùng, doanh thu tách ngày thu và ngày hoàn, Customer ownership, migration database cũ và xác nhận thanh toán thủ công bởi Admin retry. Bản bổ sung Data Management Layer, ERD Chen và chuẩn hóa snapshot mùa cao điểm có kiểm thử đồng bộ schema, Upsert và snapshot lịch sử; chạy `python -m pytest -q` để chạy toàn bộ bộ test hiện tại (62/62 PASS sau cập nhật). Biên bản nghiệp vụ gốc nằm tại `docs/GIAI_DOAN_1_2_KIEM_THU_NGHIEM.md`.

**Lưu ý dữ liệu lịch sử:** một số Booking cũ có trạng thái `HOAN_THANH` dù `ngay_tra` dự kiến nằm trong tương lai. Phiên bản hiện tại cho phép Admin trả phòng sớm và ghi nhận `ngay_thuc_tra`; các dòng lịch sử chưa có thời điểm trả thực tế được giữ `NULL` để đối soát, không tự suy đoán. Các ngoại lệ tài chính cũ (nếu còn) cần được kiểm tra bằng `sqlite_database/finance_reconciliation_audit.sql`. Script MySQL cần được kiểm thử riêng trên MySQL Server.

Script `hotel_management_8_tables.sql` ghi rõ yêu cầu **MySQL 8.0.16+**. Ứng dụng đang chạy bằng SQLite; kiểm thử MySQL phải thực hiện riêng trên một MySQL Server tương thích.


## Nâng cấp Dashboard Admin / Customer (17/12/2026)

Giao diện HTML5 hiện có Dashboard Admin mới với 6 chỉ số vận hành, tổng hợp trạng thái Booking/phòng, thao tác nhanh, Booking và Pay gần đây. Customer Portal có tổng quan Booking, Booking đang xử lý, số hóa đơn và Booking sắp tới; thông tin lấy từ các API customer-scoped hiện hữu. Sidebar được chia nhóm theo vai trò, có menu responsive cho màn hình nhỏ. Không thay đổi schema hoặc nghiệp vụ, không thay đổi các trang Tkinter, và giữ nguyên tìm kiếm Booking trong báo cáo doanh thu. Xem `docs/UI_DASHBOARD_ADMIN_CUSTOMER_UPGRADE.md`.


## Thanh toán QR VietQR và đối soát thủ công

- Cấu hình `PAYMENT_BANK_CODE`, `PAYMENT_BANK_ACCOUNT`, `PAYMENT_ACCOUNT_NAME` trong `.env`.
- Khách chọn chuyển khoản, hệ thống tạo VietQR kèm số tiền và mã `payment_code` (ví dụ `HTL00000015`).
- Khách chuyển tiền qua ứng dụng ngân hàng. Ứng dụng khách sạn không tự nhận diện tiền vào và không tự xác nhận giao dịch.
- Admin kiểm tra giao dịch trên tài khoản ngân hàng, đối chiếu đúng tài khoản nhận, số tiền và nội dung chuyển khoản, sau đó cập nhật Pay từ `CHO_THANH_TOAN` sang `THANH_CONG`. API chỉ chấp nhận xác nhận khi hóa đơn tồn tại và tổng tiền khớp.
- Không cần cấu hình tài khoản dịch vụ trung gian hoặc khóa API bổ sung.

## Đặt phòng tại quầy (Admin / Lễ tân)

Màn hình **Quản lý Booking → Đặt phòng tại quầy** cho phép nhân viên chọn Customer, ngày lưu trú, loại phòng, phòng khả dụng, dịch vụ và cách thanh toán. Booking luôn được lưu vào `booking.khach_id` của hồ sơ Customer đã chọn/tạo; dịch vụ được snapshot vào `dichvu.booking_id`.

- Khách có tài khoản Customer có thể chọn thanh toán sau trong cổng Customer; lúc đó chưa tạo Pay/Hóa đơn.
- Thu tại quầy hỗ trợ tiền mặt, chuyển khoản đã đối soát hoặc thẻ. Nhân viên phải xác nhận đã nhận tiền; hệ thống tạo Pay + Hóa đơn, xác nhận Pay và đồng bộ trạng thái Booking trong cùng Transaction.
- Hồ sơ khách vãng lai được lưu trong `khach` nhưng chưa có quyền đăng nhập Customer Portal; theo luồng hiện tại khách vãng lai thanh toán tại quầy.
- Dịch vụ có thể chỉnh sửa từ danh sách Booking khi Booking chưa phát sinh Pay. Khi đã phát sinh Pay/Hóa đơn, việc sửa bị chặn để bảo vệ tính toàn vẹn chứng từ.

Chi tiết API và quy tắc đồng bộ xem `docs/ADMIN_FRONT_DESK_BOOKING_UPDATE.md`.

## Đồng bộ Pay / Hóa đơn khi trả phòng (21/12/2026)

Khi Admin thực hiện trả phòng, nếu Booking chưa có giao dịch đang chờ hoặc thành công, database tự tạo **một Pay + một Hóa đơn** trong cùng transaction với thao tác trả phòng. Pay khởi tạo bằng `method='CHUA_CHON'`, `status='CHO_THANH_TOAN'`; đây là khoản phải thu, không được hiểu là đã thanh toán.

- Customer có tài khoản có thể vào Customer Portal chọn phương thức thanh toán; hệ thống tái sử dụng Pay/Hóa đơn đã tạo, không sinh giao dịch trùng.
- Admin có thể chọn phương thức trong màn hình Thanh toán và chỉ chuyển Pay sang `THANH_CONG` sau khi thực tế nhận/đối soát tiền.
- Với Booking đã hoàn thành từ database cũ nhưng chưa có Pay, vào **Quản lý Booking → Lập thanh toán**. Chức năng này tạo Pay/Hóa đơn chờ và có tính idempotent.
- Không thể xác nhận thành công khi phương thức vẫn là `CHUA_CHON`; chuyển phương thức chỉ được thực hiện một lần trước khi tạo QR hoặc ghi nhận tiền.

Kiểm thử hồi quy bổ sung: `tests/test_checkout_payment_sync.py`.

---

## Data Management Layer – đồng bộ dữ liệu khi làm việc nhóm

Project đã bổ sung `data_layer/` để kiểm tra hợp đồng dữ liệu giữa SQL SQLite, SQL MySQL và các Pydantic request models của API. Lớp này không thay thế luồng nghiệp vụ hiện tại và không tự ý sửa database.

```bash
python tools/check_data_contract.py
python -m pytest -q
```

Có thể kiểm tra thêm database SQLite đang chạy:

```bash
python tools/check_data_contract.py --database data/hotel_management.db
```

`data_layer/upsert.py` chỉ cho phép Upsert dữ liệu danh mục trong một số bảng được kiểm soát; không dùng thay thế logic Booking, Pay, HoaDon hoặc dữ liệu sử dụng dịch vụ. Hướng dẫn folder, quy trình thay đổi cột và quy tắc phối hợp nhóm nằm tại `docs/DATA_MANAGEMENT_LAYER.md`.

## Quality review và tài liệu bảo vệ

- `docs/QUALITY_REVIEW_GRADE9.md`: kết quả đối chiếu số lượng SQL/API/test, các điểm đã sửa và giới hạn kiểm thử.
- `docs/MYSQL_RUNTIME_VALIDATION_GUIDE.md`: hướng dẫn xác minh trên MySQL 8.0.16+ thật.
- `docs/DEFENSE_PREPARATION_DBMS.md`: câu hỏi phản biện về Trigger, Stored Procedure, Function, FOR UPDATE, quan hệ ba ngôi và Data Upsert.
- `tests/mysql_manual_quality_smoke.sql`: smoke test MySQL cho đặt trùng, Pay sai tiền, cập nhật dịch vụ khi giao dịch đang chờ và timestamp dòng tiền.

Chạy kiểm tra trên runtime SQLite/API:

```bash
python tools/check_data_contract.py
python -m pytest -q
python -m compileall -q database.py api pages data_layer tests
node --check frontend/app.js
```

Lưu ý: 65/65 test xác nhận SQLite/API. Muốn tuyên bố MySQL đã được kiểm thử runtime, cần chạy script triển khai và smoke test trong môi trường MySQL 8.0.16+ riêng biệt.

## Bản cập nhật Customer–Admin Booking/Payment (26/12/2026)

- Frontend build: `customer-booking-total-admin-actions-20261226-04`.
- Sửa hiển thị hành động Admin theo trạng thái Booking; `CHO_XAC_NHAN` có nút Xác nhận, `DA_XAC_NHAN` có Nhận phòng và `DANG_O` có Trả phòng.
- Sửa transaction để phương thức Customer chọn cho Pay chờ `CHUA_CHON` được commit và hiển thị nhất quán ở màn hình Admin.
- Admin chỉ chọn phương thức khi Pay còn `CHUA_CHON`; nếu Customer đã chọn Tiền mặt/Thẻ/Chuyển khoản, phương thức được hiển thị chỉ đọc.
- Chi tiết và cách kiểm thử: [`docs/CUSTOMER_ADMIN_BOOKING_PAYMENT_SYNC_FIX_2026-12-26.md`](docs/CUSTOMER_ADMIN_BOOKING_PAYMENT_SYNC_FIX_2026-12-26.md).

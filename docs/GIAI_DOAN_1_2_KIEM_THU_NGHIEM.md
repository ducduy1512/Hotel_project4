# Biên bản kiểm thử Giai đoạn 1–2 – Hotel Management

**Ngày rà soát:** 17/12/2026  
**Phạm vi:** Tài chính / dữ liệu và Database.  
**Nguyên tắc:** Không nâng cấp GUI trong đợt này; không xóa hay tự sửa giao dịch lịch sử khi chưa có chứng từ đối soát.

## 1. Kết luận điều hành

Bản code đã được gia cố và kiểm thử hồi quy cho các luồng nghiệp vụ mới: Booking, dịch vụ–hóa đơn, thanh toán–hoàn tiền, doanh thu theo ngày phát sinh, xác nhận thanh toán chuyển khoản thủ công và phân quyền dữ liệu Customer. Bộ kiểm thử trong môi trường hiện tại đạt **45/45 PASS**. Backend Python biên dịch thành công; `frontend/app.js` qua kiểm tra cú pháp Node.js. SQLite được xác nhận có đúng 8 bảng vật lý và không phát hiện lỗi khóa ngoại trên file dữ liệu hiện hữu.

Tuy nhiên, **chưa thể nghiệm thu hoàn tất Giai đoạn 1–2** vì còn ngoại lệ trong sổ dữ liệu lịch sử và chưa có MySQL Server để chạy thử script triển khai thật. Theo tiêu chí của chủ dự án, chưa chuyển sang nâng cấp GUI.

## 2. Hạng mục đã sửa trong code

- PAY bổ sung `ngay_hoan_tien` và `ly_do_hoan_tien` theo cách migration cộng thêm, idempotent; không suy đoán ngày hoàn cho giao dịch hoàn tiền cũ. Trước khi thêm cột vào DB hiện hữu, ứng dụng tạo bản sao SQLite nhất quán theo mẫu `<db>.pre_finance_upgrade_<timestamp>.bak`.
- Hoàn tiền là chuyển trạng thái của giao dịch gốc sang `HOAN_TIEN`; ghi nhận ngày hoàn riêng, lý do tùy chọn và chặn hoàn lần hai / sửa dữ liệu hoàn tiền sau khi đã ghi.
- Báo cáo doanh thu tách sự kiện thu tiền theo `ngay_thanh_toan` khỏi sự kiện chi hoàn theo `ngay_hoan_tien`. Giao dịch hoàn cũ chưa rõ ngày được thống kê riêng, không trừ vào một kỳ tùy ý.
- Chặn nhiều giao dịch thanh toán đang hoạt động cho cùng một Booking; vẫn cho phép giao dịch thất bại/đã hoàn được lưu như lịch sử và hỗ trợ một lần thu lại hợp lệ.
- VietQR chỉ tạo mã chuyển khoản; Admin đối chiếu giao dịch thực tế trên ngân hàng rồi cập nhật Pay sang THANH_CONG. Không có callback hoặc xác nhận tự động.
- Admin được trả phòng sớm khi Booking ở trạng thái `DANG_O`; `ngay_tra` dự kiến được giữ nguyên và `ngay_thuc_tra` ghi thời điểm thực tế. Trigger SQLite / MySQL không còn chặn hoàn thành chỉ vì ngày trả dự kiến còn ở tương lai; kiểm thử xác nhận phòng được giải phóng sau check-out.
- Bộ seed cho bản cài mới được chỉnh các Booking mẫu còn ở tương lai về trạng thái chưa hoàn thành. Booking mẫu #23 được tính lại: tiền phòng 3.000.000đ + phụ phí cao điểm 1.050.000đ + dịch vụ 105.000đ = **4.155.000đ**, đồng bộ Booking / Pay / hóa đơn.
- Script MySQL được chỉnh theo cùng quy tắc hoàn tiền, ngày dòng tiền, khóa giao dịch đang hoạt động và cho phép Admin trả phòng sớm có lưu `ngay_thuc_tra`. Yêu cầu phiên bản ghi trong script: **MySQL 8.0.16+**.

## 3. Kết quả kiểm thử

Chạy:

```bash
python -m pytest -q
python -m compileall -q database.py api sqlite_database tests pages
node --check frontend/app.js
```

Kết quả tại lần kiểm tra: **37 passed**; `compileall` và `node --check` không báo lỗi.

Các ca nghiệm thu được bao phủ trong `tests/test_stage1_stage2_acceptance.py` và test hiện hữu:

1. Tạo / sửa / hủy Booking; đặt phòng liền kề được phép; chồng lịch bị từ chối; hủy xong có thể đặt lại.
2. Hai yêu cầu đặt chồng lịch chạy đồng thời: chỉ một yêu cầu được chấp nhận.
3. Cộng dịch vụ theo `don_gia * so_luong`; hóa đơn / Pay khớp tổng; ngăn sửa dịch vụ làm sai hóa đơn đã lập.
4. Không tạo giao dịch thanh toán hoạt động thứ hai; một giao dịch thành công chỉ hoàn một lần; lịch sử cho phép giao dịch thanh toán lại hợp lệ sau khi giao dịch trước đã hoàn.
5. Doanh thu thu vào theo ngày giao dịch gốc; hoàn tiền theo ngày hoàn thực tế; khoản hoàn chưa rõ ngày được hiển thị riêng.
6. API Customer không đọc được Booking / Pay thuộc khách khác; API Booking ghi cùng database với nghiệp vụ lõi.
7. Luồng chuyển khoản QR được xác nhận thủ công: chỉ cho phép Admin chuyển Pay từ CHO_THANH_TOAN sang THANH_CONG khi hóa đơn tồn tại và số tiền khớp.
8. Migration từ cấu trúc 12 bảng sang 8 bảng qua fixture; giữ số dòng và dữ liệu, tạo backup, gộp thông tin xác thực / QR / metadata đối soát thủ công theo thiết kế.
9. Migration cộng cột trên cấu trúc 8 bảng cũ chạy hai lần không tạo bảng mới, không mất dòng và không làm hỏng FK.
10. Dữ liệu seed mới được kiểm tra số tiền và trạng thái Booking tương ứng.
11. Hợp đồng MySQL được kiểm tra tĩnh: đúng 8 lệnh tạo bảng, có khóa chặn booking chồng lịch, trường hoàn tiền, procedure hoàn tiền và yêu cầu phiên bản đích.

**Lưu ý:** test MySQL hiện là kiểm tra tĩnh nội dung script; chưa phải kiểm thử thực thi trên MySQL Server.

## 4. Đối chiếu migration trên dữ liệu dự án hiện tại

Đã sao chép file `data/hotel_management.db` sang file thử nghiệm, chạy `database.initialize_database()` trên bản sao, rồi so sánh trước / sau. File dữ liệu gốc không bị thay đổi.

| Bảng | Trước | Sau |
|---|---:|---:|
| `loaiphong` | 4 | 4 |
| `phong` | 12 | 12 |
| `khach` | 13 | 13 |
| `muacaodiem` | 12 | 12 |
| `booking` | 27 | 27 |
| `dichvu` | 184 | 184 |
| `pay` | 20 | 20 |
| `hoadon` | 18 | 18 |

Kết quả sau migration trên bản sao:

- Vẫn đúng 8 bảng vật lý.
- Hai cột `pay.ngay_hoan_tien`, `pay.ly_do_hoan_tien` được thêm.
- Dữ liệu Booking #23, Pay #11 và Hóa đơn #16 được giữ nguyên.
- `PRAGMA integrity_check` trả `ok`.
- `PRAGMA foreign_key_check` không trả dòng vi phạm.

Đây là diễn tập migration trên bản sao chính xác của DB hiện có, không phải thay đổi DB gốc tại máy người dùng.

Các truy vấn trong `sqlite_database/finance_reconciliation_audit.sql` đã được chạy trên bản sao sau migration; kết quả chính gồm: 8 bảng vật lý; 4 Booking lịch sử hoàn thành có ngày trả dự kiến ở tương lai và chưa có `ngay_thuc_tra`; 1 Booking có giá phòng bằng 0 dù loại phòng có giá; 1 Pay hoàn tiền không có hóa đơn liên kết; 1 Pay hoàn tiền thiếu ngày / lý do; 0 thanh toán đang hoạt động trùng Booking; 0 chênh lệch giữa tổng thành phần và tổng hóa đơn; 0 chênh lệch giữa Booking có hóa đơn và tổng giá snapshot + dịch vụ; 27 Booking thiếu `ngay_dat`. Không có lỗi `integrity_check` hoặc khóa ngoại.

## 5. Ngoại lệ dữ liệu lịch sử cần đối soát

Các dòng dưới đây vẫn được giữ nguyên trong file DB cũ. Seed của bản cài mới đã sửa các trạng thái / số tiền mẫu, nhưng không được tự động áp dụng ngược vào sổ giao dịch đang tồn tại.

| Đối tượng | Quan sát | Hướng xử lý trước nghiệm thu |
|---|---|---|
| Booking #21, #23, #26, #27 | `HOAN_THANH` trong khi `ngay_tra` nằm 20–22/12/2026, sau ngày rà soát 17/12/2026. | Xác minh dữ liệu demo / thực tế; nếu là dữ liệu demo sai thì phê duyệt sửa trạng thái sang `DA_XAC_NHAN`. |
| Booking #23 / Pay #18 / Hóa đơn #16 | Phòng 402 loại Family có giá cơ bản 1.500.000đ/đêm, ở hai đêm; Booking đang lưu tiền phòng 0đ và phụ phí 0đ. Hóa đơn 105.000đ chỉ khớp dịch vụ; không phản ánh giá phòng 3.000.000đ và phụ phí 1.050.000đ theo quy tắc seed mới. | Đối soát chứng từ / xác nhận đây là demo. Nếu phải điều chỉnh sổ thật, cần chứng từ điều chỉnh hóa đơn và giao dịch; không cập nhật thẳng tổng tiền lịch sử. |
| Pay #11 / Booking #1 | Pay 1.180.000đ đang `HOAN_TIEN`, không có hóa đơn liên kết và chưa có ngày / lý do hoàn đáng tin cậy. Pay #1 cùng Booking là giao dịch thành công riêng. | Xác minh đây có phải lần thử/thu trước đã hoàn rồi thanh toán lại hay không; bổ sung ngày và lý do chỉ khi có bằng chứng. |
| `booking.ngay_dat` cũ | Cả 27 Booking hiện có đều có `NULL`; không có nguồn chắc chắn để khôi phục timestamp tạo Booking. | Giữ `NULL`; không tự gán ngày hiện tại. |

Các ngoại lệ này có thể làm sai lệch doanh thu lịch sử theo nghĩa kế toán, dù phép tính của các luồng mới và số học Pay–hóa đơn đang được test. Không được xem 47 test PASS là bằng chứng các chứng từ cũ đã được đối soát.

## 6. Ma trận tiêu chí nghiệm thu của chủ dự án

| Tiêu chí | Trạng thái tại lần rà soát | Bằng chứng / giới hạn |
|---|---|---|
| Booking tạo / sửa / hủy / chống trùng | PASS ở luồng mới | Test nghiệp vụ và đồng thời đạt. Bốn Booking lịch sử có ngày trả dự kiến tương lai nhưng chưa lưu thời điểm trả thực tế vẫn cần xác minh chứng từ. |
| Dịch vụ tính vào hóa đơn | PASS ở luồng mới | Test số lượng × đơn giá; Booking #23 dữ liệu lịch sử vẫn chờ xác minh. |
| Thanh toán / hoàn tiền không trùng | PASS ở luồng mới | Trigger, unique active payment, refund idempotency, đối soát thủ công retry. Pay #11 lịch sử cần chứng từ. |
| Doanh thu khớp giao dịch | PARTIAL / BLOCKED | Quy tắc ngày thu/ngày hoàn đã sửa và test đạt; giao dịch hoàn #11 chưa rõ ngày, Booking #23 undercharged cần đối soát. |
| Customer không đọc dữ liệu khách khác | PASS theo API tests | Test truy cập chéo Booking/Pay trả 404; chưa thay đổi giao diện. |
| Nâng cấp DB cũ không mất dữ liệu | PASS trong migration rehearsal | Kiểm tra fixture 12 bảng và bản sao file DB hiện tại; migration cột có backup `.pre_finance_upgrade_<timestamp>.bak`; dữ liệu gốc không bị sửa. |
| GUI và API đồng bộ | PARTIAL | API Booking được gọi trực tiếp và xác nhận cập nhật cùng SQLite; chưa chạy kiểm thử E2E qua từng thao tác GUI. Không sửa GUI trong giai đoạn này. |
| MySQL script đúng 8 bảng và chạy trên phiên bản mục tiêu | PASS (2026-12-19, MySQL 8.0.46) | Đã chạy thật: nạp sạch 8 bảng, 15 trigger, 3 function, 18 procedure, 13 view và seed (4/12/13/12/27/184/20/18). Lần chạy đầu phát hiện lỗi 1215: MySQL cấm khóa ngoại `ON UPDATE CASCADE` trên cột gốc của cột sinh `STORED`; `pay.active_booking_id` đã đổi sang `VIRTUAL`, khóa duy nhất vẫn chặn Pay đang hoạt động trùng Booking. |

## 7. Điều kiện để mở khóa giai đoạn GUI

Chưa chuyển sang GUI cho tới khi hoàn tất các bước:

1. Chủ dự án xác nhận bốn Booking lịch sử đã trả phòng sớm hay chưa (do chưa có `ngay_thuc_tra`) và đối soát Booking #23 / Pay #18 / Hóa đơn #16 bằng chứng từ.
2. Đối soát Pay #11, ngày hoàn tiền thực tế, lý do hoàn và quan hệ với giao dịch Pay #1; không suy luận ngày hoàn từ `ngay_thanh_toan`.
3. Chạy `hotel_management_8_tables.sql` trên MySQL 8.0.16+ hoặc cao hơn ở database thử nghiệm sạch; kiểm tra tạo 8 bảng, trigger, procedure, view và seed, rồi chạy các ca SQL tài chính / đặt phòng.
4. Chạy smoke test GUI–API trên máy chạy ứng dụng trước khi bắt đầu nâng cấp giao diện.

## 8. File đối soát

Mở `sqlite_database/finance_reconciliation_audit.sql` trên **bản sao đã qua migration cộng cột PAY** của SQLite database để chạy các truy vấn SELECT / PRAGMA. File chỉ đọc, không sửa hoặc xóa dữ liệu. Nên lưu kết quả truy vấn kèm chứng từ phê duyệt điều chỉnh trước khi thực hiện bất kỳ thay đổi lịch sử nào.

## Bổ sung đồng bộ thanh toán sau trả phòng (21/12/2026)

Bản cập nhật mới nhất bổ sung `CHUA_CHON` làm phương thức trung gian chỉ dành cho Pay đang `CHO_THANH_TOAN`. Khi Admin trả phòng và Booking chưa có Pay đang hoạt động, hệ thống tạo Pay cùng Hóa đơn trong transaction trả phòng; không tự xác nhận đã thu tiền. Customer hoặc Admin chọn phương thức thật trước khi xác nhận thanh toán. Admin có thể lập Pay cho Booking hoàn thành từ database cũ chưa có giao dịch bằng nút **Lập thanh toán**; thao tác có tính idempotent.

Kiểm thử hồi quy sau cập nhật: **53/53 PASS** (`PYTHONPATH=. pytest -q`); `python -m compileall -q api pages app.py database.py` và `node --check frontend/app.js` đều thành công. Các test mới kiểm tra Pay/Hóa đơn khi check-out, khôi phục Booking cũ chưa có Pay, chọn phương thức từ Customer Portal và đối soát chuyển khoản thủ công. Đây là kết quả kiểm thử SQLite/API và kiểm tra cú pháp; script MySQL cần được chạy xác minh riêng trên MySQL Server 8.0.16+.

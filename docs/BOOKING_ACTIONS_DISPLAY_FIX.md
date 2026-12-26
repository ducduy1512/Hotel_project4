# Khắc phục nút thao tác Booking không hiển thị

## Triệu chứng

Bảng Booking chỉ hiện `Chi tiết`, `Sửa`, `Dịch vụ`, dù trạng thái là `CHO_XAC_NHAN`, `DA_XAC_NHAN` hoặc `DANG_O`. Các nút chuyển trạng thái đúng ra phải là:

| Trạng thái hiện tại | Nút nghiệp vụ |
|---|---|
| `CHO_XAC_NHAN` | `Xác nhận`, `Hủy` |
| `DA_XAC_NHAN` | `Nhận phòng`, `Lập thanh toán` (nếu chưa có Pay đang hoạt động), `Hủy` |
| `DANG_O` | `Trả phòng`, `Lập thanh toán` (nếu chưa có Pay đang hoạt động) |
| `HOAN_THANH` | `Lập thanh toán` nếu còn cần lập và không có Pay đang hoạt động |
| `DA_HUY` | Chỉ xem chi tiết |

## Những gì đã cập nhật

- Chuẩn hóa trạng thái từ mã SQL và nhãn tiếng Việt có dấu/không dấu trước khi quyết định nút hiển thị.
- Tách rõ nhánh thao tác cho `CHO_XAC_NHAN`, `DA_XAC_NHAN`, `DANG_O`, `HOAN_THANH`, `DA_HUY`.
- Chỉ hiển thị `Hủy` cho Booking chưa nhận phòng; không đưa ra hành động mà nghiệp vụ từ chối khi khách đang lưu trú.
- Tăng phiên bản frontend thành `booking-actions-20261223-02`.
- Không cache HTML, JavaScript và CSS; thêm mã build vào `/api-info`.
- `app.py` in đường dẫn project và mã frontend build lúc khởi động để nhận ra đang chạy nhầm thư mục hay không.
- Bổ sung test hồi quy cho toàn bộ ma trận nút.

## Cách khởi động đúng trên Windows

1. Đóng mọi cửa sổ Terminal đang chạy bản Hotel Management cũ bằng `Ctrl + C`.
2. Giải nén ZIP mới vào một thư mục riêng, không chép đè lẫn lộn lên thư mục cũ.
3. Mở Terminal tại đúng thư mục vừa giải nén (thư mục có `app.py`).
4. Chạy:

```powershell
py app.py
```

5. Xem Terminal phải in:

```text
PROJECT: <đường dẫn thư mục ZIP mới đã giải nén>
FRONTEND BUILD: booking-actions-20261223-02
```

6. Đăng nhập lại và mở `http://127.0.0.1:8000/api-info`. Phản hồi phải có:

```json
{
  "frontend_build": "booking-actions-20261223-02"
}
```

7. Mở trang Booking và nhấn `Ctrl + F5` một lần.

### Nếu báo cổng 8000 đã được sử dụng

Chạy:

```powershell
netstat -ano | findstr :8000
```

Xác định PID đang giữ cổng 8000, đóng đúng terminal tương ứng hoặc kết thúc đúng tiến trình cũ rồi chạy lại `py app.py`. Không chạy song song backend từ hai thư mục project khác nhau.

## Cách đọc kết quả

- Nếu `/api-info` **không** trả `booking-actions-20261223-02`, trình duyệt đang nói chuyện với Backend cũ hoặc Backend được khởi động từ một thư mục khác.
- Nếu `/api-info` đúng mã build nhưng nút vẫn vắng mặt, chụp thêm ảnh Terminal có dòng `PROJECT`, ảnh kết quả `/api-info` và Console của trình duyệt để xác định lỗi tiếp theo.


## Bản cập nhật 26/12/2026 – đồng bộ Customer/Admin

Frontend build hiện hành: `customer-booking-total-admin-actions-20261226-04`. Build mới bổ sung nhận diện trạng thái Booking theo cả mã chuẩn và nhãn tương thích, đồng thời hiển thị nút chuyển trạng thái ở đầu nhóm thao tác.

Luồng Customer chọn phương thức cho Pay chờ đã được sửa: khi tái sử dụng Pay `CHUA_CHON` đã có Hóa đơn, API khóa Booking/Pay, cập nhật method trong transaction và COMMIT trước khi báo thành công. Admin nhìn thấy đúng `TIEN_MAT`, `THE` hoặc `CHUYEN_KHOAN`; nếu method đã được chọn thì màn hình Admin hiển thị phương thức dạng chỉ đọc, không yêu cầu chọn lại. Chỉ Pay vẫn `CHUA_CHON` mới hiển thị bộ chọn phương thức.

Sau khi giải nén bản ZIP mới, tắt server cũ, chạy lại `python app.py`, kiểm tra `/api-info` có `frontend_build = customer-booking-total-admin-actions-20261226-04`, sau đó nhấn `Ctrl + F5`.

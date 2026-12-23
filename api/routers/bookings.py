from datetime import date, timedelta
from decimal import Decimal, ROUND_HALF_UP
import json

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field
from database import Error

from api.database import get_db
from api.schemas import BookingUpdate
from api.peak_season_display import enrich_peak_season_record, enrich_peak_season_records


class BookingCreateRequest(BaseModel):
    """Payload đúng với bảng Booking trong ERD 8 bảng."""

    model_config = ConfigDict(extra="forbid")

    phong_id: int = Field(gt=0)
    khach_id: int = Field(gt=0)
    ngay_nhan: date
    ngay_tra: date

class FrontDeskWalkInCustomer(BaseModel):
    """Hồ sơ khách vãng lai tạo tại quầy; không tự ý tạo thông tin đăng nhập."""

    model_config = ConfigDict(extra="forbid")

    ho_ten: str = Field(min_length=2, max_length=100)
    sdt: str = Field(min_length=8, max_length=20)
    cccd: str | None = Field(default=None, max_length=20)


class FrontDeskServiceSelection(BaseModel):
    dichvu_id: int = Field(gt=0)
    so_luong: int = Field(gt=0, le=99)


class FrontDeskBookingCreate(BaseModel):
    """Tạo Booking tại quầy, liên kết hồ sơ Customer và tùy chọn thu tiền."""

    model_config = ConfigDict(extra="forbid")

    loai_phong_id: int = Field(gt=0)
    phong_id: int = Field(gt=0)
    khach_id: int | None = Field(default=None, gt=0)
    khach_hang_moi: FrontDeskWalkInCustomer | None = None
    ngay_nhan: date
    ngay_tra: date
    dich_vu: list[FrontDeskServiceSelection] = Field(default_factory=list, max_length=50)
    payment_mode: str = "CUSTOMER_LATER"  # CUSTOMER_LATER | COUNTER
    method: str | None = None
    confirm_at_desk: bool = False


class FrontDeskServicesUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")
    services: list[FrontDeskServiceSelection] = Field(default_factory=list, max_length=50)

router = APIRouter(prefix="/api/bookings", tags=["Bookings"])


def validate_dates(ngay_nhan: date, ngay_tra: date) -> None:
    if ngay_tra <= ngay_nhan:
        raise HTTPException(
            status_code=422,
            detail="Ngày trả phòng phải sau ngày nhận phòng.",
        )


def read_procedure_rows(cursor):
    """Đọc hết mọi result set do stored procedure trả về."""
    rows = []
    for result_cursor in cursor.stored_results():
        try:
            rows.extend(result_cursor.fetchall())
        finally:
            result_cursor.close()
    return rows


def booking_select_sql(where_clause: str = "") -> str:
    return f"""
        SELECT
            b.id,
            b.phong_id,
            p.so_phong,
            b.khach_id,
            k.ho_ten,
            b.ngay_dat,
            b.ngay_nhan,
            b.ngay_tra,
            b.ngay_thuc_tra,
            b.trang_thai,
            b.tien_phong_du_kien,
            b.tien_phu_phi_mua_cao_diem,
            b.ap_dung_mua_cao_diem,
            b.chi_tiet_mua_cao_diem,
            COALESCE((SELECT SUM(d.don_gia*d.so_luong) FROM dichvu d WHERE d.booking_id=b.id),0) AS tong_tien_dich_vu,
            COALESCE((SELECT COUNT(*) FROM dichvu d WHERE d.booking_id=b.id),0) AS so_dich_vu,
            COALESCE((SELECT COUNT(*) FROM pay py WHERE py.booking_id=b.id
                      AND py.status IN ('CHO_THANH_TOAN','THANH_CONG')),0) AS so_pay_dang_hoat_dong,
            (SELECT MAX(py.id) FROM pay py WHERE py.booking_id=b.id) AS pay_moi_nhat_id,
            (SELECT py.status FROM pay py WHERE py.booking_id=b.id ORDER BY py.id DESC LIMIT 1) AS trang_thai_thanh_toan,
            b.tien_phong_du_kien + b.tien_phu_phi_mua_cao_diem +
              COALESCE((SELECT SUM(d.don_gia*d.so_luong) FROM dichvu d WHERE d.booking_id=b.id),0) AS tong_tien_du_kien
        FROM booking b
        JOIN phong p ON p.id = b.phong_id
        JOIN khach k ON k.id = b.khach_id
        {where_clause}
    """


@router.get("/")
def get_bookings(db=Depends(get_db)):
    cursor = db.cursor(dictionary=True)
    try:
        cursor.execute(booking_select_sql("ORDER BY b.id DESC"))
        rows = cursor.fetchall()
        enrich_peak_season_records(rows)
        return rows
    except Error as exc:
        raise HTTPException(status_code=500, detail=str(exc)) from exc
    finally:
        cursor.close()


# Giữ cả hai URL: GUI hiện tại đang gọi /available-rooms; URL /search
# cũng được giữ để các client/API docs cũ không bị hỏng.
@router.get("/available-rooms")
@router.get("/available-rooms/search")
def get_available_rooms(
    ngay_nhan: date = Query(...),
    ngay_tra: date = Query(...),
    loai_phong_id: int | None = Query(default=None, gt=0),
    db=Depends(get_db),
):
    validate_dates(ngay_nhan, ngay_tra)
    cursor = db.cursor(dictionary=True)
    try:
        cursor.callproc(
            "sp_kiem_tra_phong_trong",
            [ngay_nhan, ngay_tra],
        )
        available_rooms = []
        for result_cursor in cursor.stored_results():
            try:
                available_rooms.extend(result_cursor.fetchall())
            finally:
                result_cursor.close()

        if loai_phong_id is not None:
            cursor.execute("SELECT id, ten FROM loaiphong WHERE id = %s", (loai_phong_id,))
            room_type = cursor.fetchone()
            if room_type is None:
                raise HTTPException(status_code=404, detail="Loại phòng không tồn tại.")
            cursor.execute("SELECT id FROM phong WHERE loai_phong_id = %s", (loai_phong_id,))
            type_room_ids = {int(row["id"]) for row in cursor.fetchall()}
            available_rooms = [
                room for room in available_rooms
                if int(room.get("phong_id", room.get("id"))) in type_room_ids
            ]

        for room in available_rooms:
            room_id = int(room.get("phong_id", room.get("id")))
            quote = _front_desk_room_quote(cursor, room_id, ngay_nhan, ngay_tra)
            room.update(quote)

        return {
            "ngay_nhan": ngay_nhan,
            "ngay_tra": ngay_tra,
            "loai_phong_id": loai_phong_id,
            "total": len(available_rooms),
            "rooms": available_rooms,
        }
    except Error as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    finally:
        cursor.close()


def _front_desk_room_quote(cursor, room_id: int, ngay_nhan: date, ngay_tra: date):
    """Quote room and peak surcharge using the same nightly rule as Customer Portal."""
    cursor.execute(
        """SELECT lp.gia_co_ban FROM phong p
           JOIN loaiphong lp ON lp.id=p.loai_phong_id WHERE p.id=%s""",
        (room_id,),
    )
    room = cursor.fetchone()
    if room is None:
        raise HTTPException(status_code=404, detail="Không tìm thấy phòng.")
    base = Decimal(str(room["gia_co_ban"] or 0)).quantize(Decimal("0.01"))
    room_total = Decimal("0.00")
    peak_total = Decimal("0.00")
    nightly = []
    day = ngay_nhan
    while day < ngay_tra:
        cursor.execute(
            """SELECT id, he_so_gia FROM muacaodiem
               WHERE phong_id=%s AND %s BETWEEN tu_ngay AND den_ngay
               ORDER BY he_so_gia DESC, id DESC LIMIT 1""",
            (room_id, day),
        )
        season = cursor.fetchone()
        rate = Decimal(str(season["he_so_gia"])) if season else Decimal("0.00")
        fee = (base * rate).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
        room_total += base
        peak_total += fee
        nightly.append({
            "ngay": day.isoformat(),
            "gia_co_ban": float(base),
            "he_so_gia": float(rate),
            "phi_mua_cao_diem": float(fee),
            "mua_cao_diem_id": season["id"] if season else None,
        })
        day += timedelta(days=1)
    return {
        "so_dem": (ngay_tra - ngay_nhan).days,
        "tien_phong_du_kien": float(room_total),
        "tien_phu_phi_mua_cao_diem": float(peak_total),
        "tong_tien_phong_va_phu_phi": float(room_total + peak_total),
        "chi_tiet_mua_cao_diem": nightly,
    }


@router.get("/room-types")
def get_front_desk_room_types(db=Depends(get_db)):
    """Room types and inventory summary for the front-desk booking form."""
    cursor = db.cursor(dictionary=True)
    try:
        cursor.execute(
            """SELECT lp.id, lp.ten, lp.gia_co_ban, lp.suc_chua,
                      COUNT(p.id) AS tong_so_phong
               FROM loaiphong lp LEFT JOIN phong p ON p.loai_phong_id=lp.id
               GROUP BY lp.id, lp.ten, lp.gia_co_ban, lp.suc_chua
               ORDER BY lp.id"""
        )
        return cursor.fetchall()
    except Error as exc:
        raise HTTPException(status_code=500, detail=str(exc)) from exc
    finally:
        cursor.close()


@router.get("/rooms/{room_id}/service-options")
def get_front_desk_service_options(room_id: int, db=Depends(get_db)):
    """Return room defaults and active shared paid services for a new Booking."""
    cursor = db.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id, so_phong, loai_phong_id FROM phong WHERE id=%s", (room_id,))
        room = cursor.fetchone()
        if room is None:
            raise HTTPException(status_code=404, detail="Phòng không tồn tại.")
        cursor.execute(
            """SELECT id AS dichvu_id, ten, don_gia, so_luong, loai_dichvu,
                      nhom_dich_vu, don_vi_tinh,
                      CASE WHEN loai_dichvu='MAC_DINH' THEN 1 ELSE 0 END AS mac_dinh_chon
               FROM dichvu
               WHERE dang_hoat_dong=1 AND booking_id IS NULL
                 AND ((phong_id=%s AND loai_dichvu='MAC_DINH' AND don_gia=0)
                   OR (phong_id IS NULL AND loai_dichvu='TUY_CHON' AND don_gia>0))
               ORDER BY loai_dichvu, nhom_dich_vu, ten, id""",
            (room_id,),
        )
        return {"room": room, "services": cursor.fetchall()}
    except HTTPException:
        raise
    except Error as exc:
        raise HTTPException(status_code=500, detail=str(exc)) from exc
    finally:
        cursor.close()


@router.post("/front-desk", status_code=201)
def create_front_desk_booking(data: FrontDeskBookingCreate, db=Depends(get_db)):
    """Atomic front-desk flow: customer + booking + selected services + optional desk payment."""
    validate_dates(data.ngay_nhan, data.ngay_tra)
    if data.ngay_nhan < date.today():
        raise HTTPException(status_code=422, detail="Ngày nhận phòng tại quầy không được nằm trong quá khứ.")
    if data.payment_mode not in {"CUSTOMER_LATER", "COUNTER"}:
        raise HTTPException(status_code=422, detail="Hình thức thanh toán không hợp lệ.")
    if data.payment_mode == "COUNTER":
        if data.method not in {"TIEN_MAT", "CHUYEN_KHOAN", "THE"}:
            raise HTTPException(status_code=422, detail="Chọn phương thức thanh toán tại quầy.")
        if not data.confirm_at_desk:
            raise HTTPException(status_code=422, detail="Cần xác nhận đã nhận đủ tiền trước khi ghi nhận thanh toán thành công.")
    elif data.method is not None:
        raise HTTPException(status_code=422, detail="Không chọn phương thức thu tại quầy khi khách thanh toán sau trong tài khoản.")

    selected_ids = [item.dichvu_id for item in data.dich_vu]
    if len(selected_ids) != len(set(selected_ids)):
        raise HTTPException(status_code=422, detail="Không được chọn trùng dịch vụ.")

    cursor = db.cursor(dictionary=True)
    try:
        # SQLite uses BEGIN IMMEDIATE in this project: overlapping desk/customer
        # requests are serialized before availability is checked and inserted.
        db.start_transaction()

        cursor.execute(
            "SELECT id, loai_phong_id, trang_thai FROM phong WHERE id=%s",
            (data.phong_id,),
        )
        room = cursor.fetchone()
        if room is None or int(room["loai_phong_id"]) != data.loai_phong_id:
            raise HTTPException(status_code=409, detail="Phòng không thuộc loại phòng đã chọn hoặc không còn tồn tại.")
        if room["trang_thai"] == "BAO_TRI":
            raise HTTPException(status_code=409, detail="Phòng đang bảo trì, không thể đặt.")

        if data.khach_id is not None and data.khach_hang_moi is not None:
            raise HTTPException(status_code=422, detail="Chỉ chọn khách hàng hiện có hoặc nhập hồ sơ khách mới.")
        if data.khach_id is None and data.khach_hang_moi is None:
            raise HTTPException(status_code=422, detail="Chọn khách hàng hoặc nhập thông tin khách mới.")

        if data.khach_hang_moi is not None:
            full_name = data.khach_hang_moi.ho_ten.strip()
            phone = data.khach_hang_moi.sdt.strip()
            national_id = data.khach_hang_moi.cccd.strip() if data.khach_hang_moi.cccd else None
            cursor.execute(
                """INSERT INTO khach (ho_ten, cccd, sdt, role, is_active)
                   VALUES (%s, %s, %s, 'CUSTOMER', 1)""",
                (full_name, national_id, phone),
            )
            customer_id = cursor.lastrowid
            customer_has_account = False
        else:
            cursor.execute(
                "SELECT id, role, username FROM khach WHERE id=%s",
                (data.khach_id,),
            )
            customer = cursor.fetchone()
            if customer is None or customer["role"] != "CUSTOMER":
                raise HTTPException(status_code=404, detail="Không tìm thấy hồ sơ khách hàng hợp lệ.")
            customer_id = int(customer["id"])
            customer_has_account = bool(customer.get("username"))

        # The same stored procedure as the Customer Portal creates the booking,
        # snapshots nightly prices and copies only the services selected here.
        cursor.callproc(
            "sp_tao_booking_customer",
            [
                data.phong_id,
                customer_id,
                data.ngay_nhan,
                data.ngay_tra,
                json.dumps(
                    [{"dichvu_id": item.dichvu_id, "so_luong": item.so_luong} for item in data.dich_vu],
                    ensure_ascii=False,
                ),
            ],
        )
        created_rows = read_procedure_rows(cursor)
        procedure_result = created_rows[0] if created_rows else {}
        booking_id = procedure_result.get("booking_id") if isinstance(procedure_result, dict) else None
        if not booking_id:
            raise HTTPException(status_code=500, detail="Không đọc được mã Booking vừa tạo.")

        payment_result = None
        invoice_id = None
        pay_id = None
        if data.payment_mode == "CUSTOMER_LATER":
            # Front-desk staff confirms the reservation before handing it to the
            # signed-in customer for payment in Customer Portal. This preserves
            # the existing rule that customers can only request payment after
            # hotel confirmation, while keeping Booking and confirmation atomic.
            cursor.callproc("sp_xac_nhan_booking", [booking_id])
            read_procedure_rows(cursor)

        if data.payment_mode == "COUNTER":
            cursor.callproc("sp_tinh_tien_va_tao_hoa_don", [booking_id, data.method])
            payment_rows = read_procedure_rows(cursor)
            payment_result = payment_rows[0] if payment_rows else {}
            pay_id = payment_result.get("pay_id") if isinstance(payment_result, dict) else None
            if not pay_id:
                raise HTTPException(status_code=500, detail="Không tạo được giao dịch Pay tại quầy.")
            if data.method == "CHUYEN_KHOAN":
                # Counter bank transfers are only confirmed after staff manually
                # verifies receipt; preserve the received amount/time on PAY.
                cursor.execute(
                    "UPDATE pay SET received_amount=so_tien, received_at=CURRENT_TIMESTAMP WHERE id=%s",
                    (pay_id,),
                )
            cursor.callproc("sp_xac_nhan_thanh_toan", [pay_id])
            confirmation_rows = read_procedure_rows(cursor)
            confirmation = confirmation_rows[0] if confirmation_rows else {}
            invoice_id = confirmation.get("hoadon_id") if isinstance(confirmation, dict) else None
            # Đã thu đủ tiền tại quầy đồng nghĩa khách nhận phòng ngay.
            # Chuyển Booking sang DANG_O để tiếp tục ghi nhận dịch vụ phát sinh.
            cursor.callproc("sp_nhan_phong", [booking_id])
            read_procedure_rows(cursor)

        cursor.execute(booking_select_sql("WHERE b.id=%s"), (booking_id,))
        booking = cursor.fetchone()
        cursor.execute(
            """SELECT id AS dichvu_id, ten, don_gia, so_luong, loai_dichvu,
                      nhom_dich_vu, don_vi_tinh, don_gia*so_luong AS thanh_tien
               FROM dichvu WHERE booking_id=%s ORDER BY id""",
            (booking_id,),
        )
        saved_services = cursor.fetchall()
        db.commit()
        return {
            "message": "Đã tạo Booking tại quầy và đồng bộ vào hồ sơ khách hàng.",
            "booking_status": booking.get("trang_thai"),
            "booking_id": booking_id,
            "khach_id": customer_id,
            "customer_has_account": customer_has_account,
            "booking": booking,
            "dich_vu": saved_services,
            "tong_tien_dich_vu": sum((Decimal(str(item["don_gia"])) * int(item["so_luong"]) for item in saved_services), Decimal("0.00")),
            "payment_mode": data.payment_mode,
            "pay_id": pay_id,
            "invoice_id": invoice_id,
            "payment_status": "THANH_CONG" if pay_id else None,
            "next_step": "KHACH_THANH_TOAN_TRONG_TAI_KHOAN" if not pay_id else "DA_THU_TAI_QUAY",
        }
    except HTTPException:
        db.rollback()
        raise
    except Error as exc:
        db.rollback()
        raise HTTPException(status_code=409, detail=f"Không thể tạo Booking tại quầy: {exc}") from exc
    except Exception as exc:
        db.rollback()
        raise HTTPException(status_code=500, detail=f"Không thể hoàn tất giao dịch tại quầy: {exc}") from exc
    finally:
        cursor.close()


@router.get("/{booking_id}/service-options")
def get_admin_booking_service_options(booking_id: int, db=Depends(get_db)):
    cursor = db.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id, phong_id, khach_id, trang_thai, ngay_nhan, ngay_tra FROM booking WHERE id=%s", (booking_id,))
        booking = cursor.fetchone()
        if booking is None:
            raise HTTPException(status_code=404, detail="Booking không tồn tại.")
        cursor.execute(
            """SELECT id AS dichvu_id, ten, don_gia, so_luong, loai_dichvu,
                      nhom_dich_vu, don_vi_tinh
               FROM dichvu WHERE booking_id=%s ORDER BY id""",
            (booking_id,),
        )
        current = cursor.fetchall()
        cursor.execute(
            """SELECT id AS dichvu_id, ten, don_gia, so_luong, loai_dichvu,
                      nhom_dich_vu, don_vi_tinh
               FROM dichvu
               WHERE dang_hoat_dong=1 AND booking_id IS NULL
                 AND ((phong_id=%s AND loai_dichvu='MAC_DINH')
                   OR (phong_id IS NULL AND loai_dichvu='TUY_CHON'))
               ORDER BY loai_dichvu, nhom_dich_vu, ten, id""",
            (booking["phong_id"],),
        )
        options = cursor.fetchall()
        start_date = booking["ngay_nhan"] if isinstance(booking["ngay_nhan"], date) else date.fromisoformat(str(booking["ngay_nhan"])[:10])
        end_date = booking["ngay_tra"] if isinstance(booking["ngay_tra"], date) else date.fromisoformat(str(booking["ngay_tra"])[:10])
        nights = max(1, (end_date - start_date).days)
        cursor.execute("SELECT COUNT(*) AS n FROM pay WHERE booking_id=%s", (booking_id,))
        has_pay = bool((cursor.fetchone() or {}).get("n"))
        editable = booking["trang_thai"] in {"CHO_XAC_NHAN", "DA_XAC_NHAN", "DANG_O"} and not has_pay
        return {"booking_id": booking_id, "editable": editable, "has_pay": has_pay,
                "so_dem": nights, "current_services": current, "options": options}
    except HTTPException:
        raise
    except Error as exc:
        raise HTTPException(status_code=500, detail=str(exc)) from exc
    finally:
        cursor.close()


@router.put("/{booking_id}/services")
def update_admin_booking_services(
    booking_id: int,
    data: FrontDeskServicesUpdate,
    db=Depends(get_db),
):
    selected_ids = [item.dichvu_id for item in data.services]
    if len(selected_ids) != len(set(selected_ids)):
        raise HTTPException(status_code=422, detail="Không được chọn trùng dịch vụ.")
    cursor = db.cursor(dictionary=True)
    try:
        db.start_transaction()
        cursor.execute("SELECT phong_id, trang_thai, ngay_nhan, ngay_tra FROM booking WHERE id=%s", (booking_id,))
        booking = cursor.fetchone()
        if booking is None:
            raise HTTPException(status_code=404, detail="Booking không tồn tại.")
        if booking["trang_thai"] not in {"CHO_XAC_NHAN", "DA_XAC_NHAN", "DANG_O"}:
            raise HTTPException(status_code=409, detail="Không thể sửa dịch vụ của Booking đã hủy hoặc hoàn thành.")
        cursor.execute("SELECT id FROM pay WHERE booking_id=%s LIMIT 1", (booking_id,))
        if cursor.fetchone():
            raise HTTPException(status_code=409, detail="Booking đã phát sinh Pay. Không sửa dịch vụ để tránh làm sai lệch giao dịch/hóa đơn; hãy xử lý khoản thu bổ sung riêng.")

        room_id = int(booking["phong_id"])
        start_date = booking["ngay_nhan"] if isinstance(booking["ngay_nhan"], date) else date.fromisoformat(str(booking["ngay_nhan"])[:10])
        end_date = booking["ngay_tra"] if isinstance(booking["ngay_tra"], date) else date.fromisoformat(str(booking["ngay_tra"])[:10])
        nights = max(1, (end_date - start_date).days)
        selected = []
        for item in data.services:
            cursor.execute(
                """SELECT id, ten, don_gia, loai_dichvu, nhom_dich_vu, don_vi_tinh
                   FROM dichvu WHERE id=%s AND booking_id IS NULL AND dang_hoat_dong=1
                     AND ((phong_id=%s AND loai_dichvu='MAC_DINH')
                       OR (phong_id IS NULL AND loai_dichvu='TUY_CHON'))""",
                (item.dichvu_id, room_id),
            )
            source = cursor.fetchone()
            if source is None:
                raise HTTPException(status_code=409, detail=f"Dịch vụ #{item.dichvu_id} không còn khả dụng cho phòng này.")
            selected.append((source, item.so_luong))

        cursor.execute("DELETE FROM dichvu WHERE booking_id=%s", (booking_id,))
        for source, quantity in selected:
            # The form accepts a per-night quantity for bed/night services;
            # persist the total billable quantity so invoice SUM(price*qty)
            # matches the nightly pricing convention used by Customer booking.
            stored_quantity = quantity * nights if str(source["don_vi_tinh"] or "").strip().lower() == "giường/đêm" else quantity
            cursor.execute(
                """INSERT INTO dichvu
                   (ten, don_gia, so_luong, phong_id, booking_id, loai_dichvu,
                    nhom_dich_vu, don_vi_tinh, dang_hoat_dong)
                   VALUES (%s,%s,%s,%s,%s,%s,%s,%s,1)""",
                (source["ten"], source["don_gia"], stored_quantity, room_id, booking_id,
                 source["loai_dichvu"], source["nhom_dich_vu"], source["don_vi_tinh"]),
            )
        cursor.execute("SELECT COALESCE(SUM(don_gia*so_luong),0) AS total FROM dichvu WHERE booking_id=%s", (booking_id,))
        service_total = Decimal(str(cursor.fetchone()["total"] or 0))
        cursor.execute("SELECT tien_phong_du_kien,tien_phu_phi_mua_cao_diem FROM booking WHERE id=%s", (booking_id,))
        room_totals = cursor.fetchone()
        grand_total = (Decimal(str(room_totals["tien_phong_du_kien"] or 0))
                       + Decimal(str(room_totals["tien_phu_phi_mua_cao_diem"] or 0))
                       + service_total).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
        db.commit()
        return {"message": "Đã cập nhật dịch vụ Booking.", "booking_id": booking_id,
                "tong_tien_dich_vu": float(service_total), "tong_tien_du_kien": float(grand_total)}
    except HTTPException:
        db.rollback()
        raise
    except Error as exc:
        db.rollback()
        raise HTTPException(status_code=409, detail=f"Không thể cập nhật dịch vụ: {exc}") from exc
    finally:
        cursor.close()


@router.get("/{booking_id}")
def get_booking(booking_id: int, db=Depends(get_db)):
    cursor = db.cursor(dictionary=True)
    try:
        cursor.execute(
            booking_select_sql("WHERE b.id = %s"),
            (booking_id,),
        )
        booking = cursor.fetchone()
        if booking is None:
            raise HTTPException(status_code=404, detail="Không tìm thấy Booking.")

        cursor.execute(
            """
            SELECT
                id AS dichvu_id,
                ten,
                don_gia,
                so_luong,
                loai_dichvu,
                nhom_dich_vu,
                don_vi_tinh,
                don_gia * so_luong AS thanh_tien
            FROM dichvu
            WHERE booking_id = %s
            ORDER BY id
            """,
            (booking_id,),
        )
        booking["dich_vu"] = cursor.fetchall()
        enrich_peak_season_record(booking)
        return booking
    except HTTPException:
        raise
    except Error as exc:
        raise HTTPException(status_code=500, detail=str(exc)) from exc
    finally:
        cursor.close()


@router.post("/", status_code=201)
def create_booking(booking: BookingCreateRequest, db=Depends(get_db)):
    validate_dates(booking.ngay_nhan, booking.ngay_tra)

    # Dịch vụ mặc định được trg_booking_after_insert sao chép từ các dòng
    # dichvu có booking_id IS NULL. Dịch vụ phát sinh được thêm sau qua /api/services/.

    cursor = db.cursor(dictionary=True)
    try:
        # sp_tao_booking tự START TRANSACTION và COMMIT bên trong procedure.
        # Không mở transaction bên ngoài ở API vì nested START/COMMIT có thể
        # commit sớm transaction của API và làm rollback không còn hiệu lực.
        cursor.callproc(
            "sp_tao_booking",
            [
                booking.phong_id,
                booking.khach_id,
                booking.ngay_nhan,
                booking.ngay_tra,
            ],
        )
        procedure_rows = read_procedure_rows(cursor)
        procedure_result = procedure_rows[0] if procedure_rows else {}
        new_id = procedure_result.get("booking_id") if isinstance(
            procedure_result, dict
        ) else None

        if not new_id:
            # Fallback an toàn cho connector/procedure trả kết quả khác dạng.
            cursor.execute(
                """
                SELECT id
                FROM booking
                WHERE phong_id = %s
                  AND khach_id = %s
                  AND ngay_nhan = %s
                  AND ngay_tra = %s
                  AND trang_thai = 'CHO_XAC_NHAN'
                ORDER BY id DESC
                LIMIT 1
                """,
                (
                    booking.phong_id,
                    booking.khach_id,
                    booking.ngay_nhan,
                    booking.ngay_tra,
                ),
            )
            row = cursor.fetchone()
            new_id = row["id"] if row else None

        if not new_id:
            raise HTTPException(
                status_code=500,
                detail="Procedure đã chạy nhưng API không lấy được Booking ID.",
            )

        cursor.execute(
            booking_select_sql("WHERE b.id = %s"),
            (new_id,),
        )
        new_booking = cursor.fetchone()
        if new_booking is None:
            raise HTTPException(
                status_code=500,
                detail="Không tìm thấy Booking vừa tạo.",
            )

        cursor.execute(
            """
            SELECT
                id AS dichvu_id,
                ten,
                don_gia,
                so_luong,
                loai_dichvu,
                nhom_dich_vu,
                don_vi_tinh,
                don_gia * so_luong AS thanh_tien
            FROM dichvu
            WHERE booking_id = %s
            ORDER BY id
            """,
            (new_id,),
        )
        services = cursor.fetchall()

        return {
            "message": "Tạo Booking thành công",
            "id": new_id,
            "booking": new_booking,
            "dich_vu": services,
            "tong_so_dich_vu": len(services),
        }
    except HTTPException:
        # Procedure có EXIT HANDLER tự rollback nếu phát sinh lỗi bên trong.
        raise
    except Error as exc:
        raise HTTPException(status_code=409, detail=str(exc)) from exc
    finally:
        cursor.close()


@router.put("/{booking_id}")
def update_booking(
    booking_id: int,
    booking: BookingUpdate,
    db=Depends(get_db),
):
    validate_dates(booking.ngay_nhan, booking.ngay_tra)
    cursor = db.cursor(dictionary=True)
    try:
        db.start_transaction()
        db.start_transaction()
        cursor.callproc("sp_cap_nhat_booking", [
            booking_id, booking.phong_id, booking.khach_id,
            booking.ngay_nhan, booking.ngay_tra,
        ])
        read_procedure_rows(cursor)
        cursor.execute(booking_select_sql("WHERE b.id = %s"), (booking_id,))
        updated = cursor.fetchone()
        db.commit()
        return {"message": "Cập nhật Booking thành công", "booking": updated}
    except HTTPException:
        db.rollback()
        raise
    except Error as exc:
        db.rollback()
        raise HTTPException(status_code=409, detail=str(exc)) from exc
    except Exception as exc:
        db.rollback()
        raise HTTPException(status_code=500, detail=str(exc)) from exc
    finally:
        cursor.close()


def run_booking_status_procedure(booking_id: int, procedure_name: str, success_message: str, db):
    """Gọi procedure chuyển trạng thái; procedure tự quản lý transaction."""
    cursor = db.cursor(dictionary=True)
    try:
        cursor.callproc(procedure_name, [booking_id])
        procedure_rows = read_procedure_rows(cursor)
        procedure_result = procedure_rows[0] if procedure_rows else {}
        cursor.execute(booking_select_sql("WHERE b.id = %s"), (booking_id,))
        booking = cursor.fetchone()
        if booking is None:
            raise HTTPException(status_code=404, detail="Không tìm thấy Booking sau khi cập nhật.")
        response = {"message": success_message, "id": booking_id,
                    "booking": booking, "trang_thai": booking["trang_thai"]}
        if procedure_name == "sp_tra_phong" and isinstance(procedure_result, dict):
            response.update({
                "pay_id": procedure_result.get("pay_id"),
                "invoice_id": procedure_result.get("hoadon_id"),
                "payment_status": procedure_result.get("trang_thai_thanh_toan"),
            })
        return response
    except HTTPException:
        raise
    except Error as exc:
        raise HTTPException(status_code=409, detail=str(exc)) from exc
    finally:
        cursor.close()


@router.post("/{booking_id}/confirm")
def confirm_booking(booking_id: int, db=Depends(get_db)):
    return run_booking_status_procedure(booking_id, "sp_xac_nhan_booking", "Xác nhận Booking thành công", db)


@router.post("/{booking_id}/check-in")
def check_in_booking(booking_id: int, db=Depends(get_db)):
    return run_booking_status_procedure(booking_id, "sp_nhan_phong", "Nhận phòng thành công", db)


@router.post("/{booking_id}/check-out")
def check_out_booking(booking_id: int, db=Depends(get_db)):
    """Admin check-out: only an in-house Booking can be completed.

    The scheduled `ngay_tra` is retained; the database records the actual
    checkout moment in `ngay_thuc_tra`, including an early checkout.
    """
    return run_booking_status_procedure(booking_id, "sp_tra_phong", "Trả phòng thành công", db)


@router.post("/{booking_id}/create-payment", status_code=201)
def create_booking_payment(booking_id: int, db=Depends(get_db)):
    """Create one pending Pay + invoice for a Booking that has not been billed yet.

    The neutral CHUA_CHON method keeps the amount visible in Admin Finance while
    allowing the signed-in Customer or staff to choose a real payment method later.
    It never marks the transaction as paid.
    """
    cursor = db.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id, trang_thai FROM booking WHERE id=%s", (booking_id,))
        booking = cursor.fetchone()
        if booking is None:
            raise HTTPException(status_code=404, detail="Booking không tồn tại.")
        if booking["trang_thai"] == "DA_HUY":
            raise HTTPException(status_code=409, detail="Booking đã hủy, không thể lập thanh toán.")

        cursor.execute(
            """SELECT py.id AS pay_id, py.status, py.method, h.id AS hoadon_id, h.tong_tien
               FROM pay py LEFT JOIN hoadon h ON h.pay_id=py.id
               WHERE py.booking_id=%s AND py.status IN ('CHO_THANH_TOAN','THANH_CONG')
               ORDER BY py.id DESC LIMIT 1""",
            (booking_id,),
        )
        existing = cursor.fetchone()
        if existing:
            return {
                "message": "Booking đã có giao dịch đang hoạt động.",
                "booking_id": booking_id,
                "pay_id": existing["pay_id"],
                "invoice_id": existing["hoadon_id"],
                "payment_status": existing["status"],
                "method": existing["method"],
                "already_exists": True,
            }

        cursor.execute("SELECT status FROM pay WHERE booking_id=%s ORDER BY id DESC LIMIT 1", (booking_id,))
        latest_pay = cursor.fetchone()
        if latest_pay and latest_pay["status"] == "HOAN_TIEN":
            raise HTTPException(status_code=409, detail="Booking đã được hoàn tiền. Cần đối soát giao dịch hoàn trước khi lập khoản thu mới.")

        cursor.callproc("sp_tinh_tien_va_tao_hoa_don", [booking_id, "CHUA_CHON"])
        rows = read_procedure_rows(cursor)
        result = rows[0] if rows else {}
        pay_id = result.get("pay_id") if isinstance(result, dict) else None
        invoice_id = result.get("hoadon_id") if isinstance(result, dict) else None
        if not pay_id:
            raise HTTPException(status_code=500, detail="Không tạo được giao dịch thanh toán.")
        if not invoice_id:
            cursor.execute("SELECT id FROM hoadon WHERE pay_id=%s", (pay_id,))
            invoice = cursor.fetchone()
            invoice_id = invoice["id"] if invoice else None
        if not invoice_id:
            raise HTTPException(status_code=500, detail="Pay được tạo nhưng không tìm thấy hóa đơn.")
        return {
            "message": "Đã tạo Pay và hóa đơn ở trạng thái chờ chọn phương thức / thanh toán.",
            "booking_id": booking_id,
            "pay_id": pay_id,
            "invoice_id": invoice_id,
            "payment_status": "CHO_THANH_TOAN",
            "method": "CHUA_CHON",
            "already_exists": False,
        }
    except HTTPException:
        raise
    except Error as exc:
        raise HTTPException(status_code=409, detail=f"Không thể lập thanh toán: {exc}") from exc
    finally:
        cursor.close()


@router.delete("/{booking_id}")
def cancel_booking(booking_id: int, db=Depends(get_db)):
    cursor = db.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id FROM booking WHERE id = %s", (booking_id,))
        if cursor.fetchone() is None:
            raise HTTPException(status_code=404, detail="Không tìm thấy Booking.")

        # sp_huy_booking được lớp SQLite quản lý transaction.
        cursor.callproc("sp_huy_booking", [booking_id])
        read_procedure_rows(cursor)

        cursor.execute(
            "SELECT id, trang_thai FROM booking WHERE id = %s",
            (booking_id,),
        )
        cancelled = cursor.fetchone()
        return {
            "message": "Hủy Booking thành công",
            "id": booking_id,
            "booking": cancelled,
        }
    except HTTPException:
        raise
    except Error as exc:
        raise HTTPException(status_code=409, detail=str(exc)) from exc
    finally:
        cursor.close()

from __future__ import annotations

import database
from api.routers.bookings import (
    FrontDeskBookingCreate,
    FrontDeskServiceSelection,
    FrontDeskServicesUpdate,
    FrontDeskWalkInCustomer,
    create_front_desk_booking,
    get_admin_booking_service_options,
    get_available_rooms,
    update_admin_booking_services,
)
from datetime import date


def fresh_db(monkeypatch, tmp_path):
    path = tmp_path / "front_desk_hotel.db"
    monkeypatch.setattr(database, "DB_PATH", path)
    database._initialized_path.discard(str(path.resolve()))
    database.initialize_database()
    return path


def _get_service_ids(cursor, room_id):
    cursor.execute(
        """SELECT id, loai_dichvu FROM dichvu
           WHERE booking_id IS NULL AND dang_hoat_dong=1
             AND phong_id=%s AND loai_dichvu='MAC_DINH'
           ORDER BY loai_dichvu, id""",
        (room_id,),
    )
    return cursor.fetchall()


def test_front_desk_booking_with_counter_payment_is_atomic_and_reconciled(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id, loai_phong_id FROM phong WHERE id=1")
        room = cursor.fetchone()
        cursor.execute("SELECT id FROM dichvu WHERE booking_id IS NULL AND phong_id IS NULL AND loai_dichvu='TUY_CHON' AND dang_hoat_dong=1 ORDER BY id LIMIT 1")
        paid_service = cursor.fetchone()
        defaults = _get_service_ids(cursor, room["id"])
        selected = [FrontDeskServiceSelection(dichvu_id=row["id"], so_luong=1) for row in defaults]
        if paid_service:
            selected.append(FrontDeskServiceSelection(dichvu_id=paid_service["id"], so_luong=2))

        payload = FrontDeskBookingCreate(
            loai_phong_id=room["loai_phong_id"],
            phong_id=room["id"],
            khach_hang_moi=FrontDeskWalkInCustomer(
                ho_ten="Khach tai quay test", sdt="0988111222", cccd="FDTEST001"
            ),
            ngay_nhan=date(2028, 5, 10),
            ngay_tra=date(2028, 5, 12),
            dich_vu=selected,
            payment_mode="COUNTER",
            method="TIEN_MAT",
            confirm_at_desk=True,
        )
        result = create_front_desk_booking(payload, conn)
        assert result["booking_id"] > 0
        assert result["pay_id"] > 0
        assert result["invoice_id"] > 0

        cursor.execute("SELECT khach_id, trang_thai FROM booking WHERE id=%s", (result["booking_id"],))
        booking = cursor.fetchone()
        assert booking["khach_id"] == result["khach_id"]
        assert booking["trang_thai"] == "DANG_O"
        cursor.execute("SELECT trang_thai FROM phong WHERE id=%s", (room["id"],))
        assert cursor.fetchone()["trang_thai"] == "DANG_SU_DUNG"

        cursor.execute("SELECT status, so_tien FROM pay WHERE id=%s", (result["pay_id"],))
        pay = cursor.fetchone()
        assert pay["status"] == "THANH_CONG"

        cursor.execute("SELECT tong_tien FROM hoadon WHERE id=%s", (result["invoice_id"],))
        invoice = cursor.fetchone()
        assert invoice is not None
        assert round(float(invoice["tong_tien"]), 2) == round(float(pay["so_tien"]), 2)

        cursor.execute("SELECT COUNT(*) AS n FROM dichvu WHERE booking_id=%s", (result["booking_id"],))
        assert cursor.fetchone()["n"] == len(selected)
    finally:
        cursor.close()
        conn.close()


def test_front_desk_customer_later_booking_is_in_customer_history(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id, loai_phong_id FROM phong WHERE id=2")
        room = cursor.fetchone()
        # Walk-in / non-account customer must still be allowed to pay later.
        cursor.execute("UPDATE khach SET username=NULL, auth_id=NULL WHERE id=1")
        conn.commit()

        available = get_available_rooms(
            ngay_nhan=date(2028, 6, 10), ngay_tra=date(2028, 6, 12),
            loai_phong_id=room["loai_phong_id"], db=conn,
        )
        assert any(int(r["phong_id"]) == room["id"] for r in available["rooms"])

        result = create_front_desk_booking(
            FrontDeskBookingCreate(
                loai_phong_id=room["loai_phong_id"],
                phong_id=room["id"],
                khach_id=1,
                ngay_nhan=date(2028, 6, 10),
                ngay_tra=date(2028, 6, 12),
                dich_vu=[],
                payment_mode="CUSTOMER_LATER",
            ),
            conn,
        )
        cursor.execute("SELECT COUNT(*) AS n FROM booking WHERE id=%s AND khach_id=1", (result["booking_id"],))
        assert cursor.fetchone()["n"] == 1
        cursor.execute("SELECT trang_thai FROM booking WHERE id=%s", (result["booking_id"],))
        assert cursor.fetchone()["trang_thai"] == "DA_XAC_NHAN"
        assert result["booking"]["trang_thai"] == "DA_XAC_NHAN"
        assert result["customer_has_account"] is False
        cursor.execute("SELECT COUNT(*) AS n FROM pay WHERE booking_id=%s", (result["booking_id"],))
        assert cursor.fetchone()["n"] == 0
        cursor.execute("SELECT COUNT(*) AS n FROM hoadon h JOIN pay p ON p.id=h.pay_id WHERE p.booking_id=%s", (result["booking_id"],))
        assert cursor.fetchone()["n"] == 0
    finally:
        cursor.close()
        conn.close()


def test_admin_can_edit_booking_services_before_payment_only(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id, loai_phong_id FROM phong WHERE id=3")
        room = cursor.fetchone()
        cursor.execute("SELECT id FROM khach WHERE role='CUSTOMER' ORDER BY id LIMIT 1")
        customer = cursor.fetchone()
        cursor.execute("UPDATE khach SET username='service_edit_customer', auth_id=992 WHERE id=%s", (customer["id"],))
        cursor.execute("SELECT id FROM dichvu WHERE booking_id IS NULL AND phong_id IS NULL AND loai_dichvu='TUY_CHON' AND dang_hoat_dong=1 ORDER BY id LIMIT 1")
        option = cursor.fetchone()
        conn.commit()
        result = create_front_desk_booking(
            FrontDeskBookingCreate(
                loai_phong_id=room["loai_phong_id"], phong_id=room["id"], khach_id=customer["id"],
                ngay_nhan=date(2028, 7, 10), ngay_tra=date(2028, 7, 12),
                dich_vu=[], payment_mode="CUSTOMER_LATER",
            ),
            conn,
        )
        options = get_admin_booking_service_options(result["booking_id"], conn)
        assert options["editable"] is True
        assert options["has_pay"] is False
        update = update_admin_booking_services(
            result["booking_id"],
            FrontDeskServicesUpdate(services=[FrontDeskServiceSelection(dichvu_id=option["id"], so_luong=2)]),
            conn,
        )
        assert update["tong_tien_dich_vu"] > 0
        cursor.execute("SELECT ten, so_luong, booking_id FROM dichvu WHERE booking_id=%s", (result["booking_id"],))
        saved = cursor.fetchone()
        assert saved["so_luong"] == 2
        assert saved["booking_id"] == result["booking_id"]
    finally:
        cursor.close()
        conn.close()


def test_admin_service_edit_multiplies_bed_per_night_quantity(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id, loai_phong_id FROM phong WHERE id=3")
        room = cursor.fetchone()
        cursor.execute("SELECT id FROM khach WHERE role='CUSTOMER' ORDER BY id LIMIT 1")
        customer = cursor.fetchone()
        cursor.execute("UPDATE khach SET username='bed_edit_customer', auth_id=993 WHERE id=%s", (customer["id"],))
        cursor.execute("SELECT id FROM dichvu WHERE booking_id IS NULL AND phong_id IS NULL AND loai_dichvu='TUY_CHON' AND don_vi_tinh='giường/đêm' AND dang_hoat_dong=1 ORDER BY id LIMIT 1")
        bed = cursor.fetchone()
        assert bed is not None
        conn.commit()
        result = create_front_desk_booking(
            FrontDeskBookingCreate(
                loai_phong_id=room["loai_phong_id"], phong_id=room["id"], khach_id=customer["id"],
                ngay_nhan=date(2028, 8, 10), ngay_tra=date(2028, 8, 13),
                dich_vu=[], payment_mode="CUSTOMER_LATER",
            ),
            conn,
        )
        options = get_admin_booking_service_options(result["booking_id"], conn)
        assert options["so_dem"] == 3
        update = update_admin_booking_services(
            result["booking_id"],
            FrontDeskServicesUpdate(services=[FrontDeskServiceSelection(dichvu_id=bed["id"], so_luong=2)]),
            conn,
        )
        cursor.execute("SELECT so_luong, don_gia FROM dichvu WHERE booking_id=%s", (result["booking_id"],))
        saved = cursor.fetchone()
        assert saved["so_luong"] == 6
        assert round(float(update["tong_tien_dich_vu"]), 2) == round(float(saved["don_gia"]) * 6, 2)
    finally:
        cursor.close()
        conn.close()


def test_front_desk_ui_supports_pay_later_and_status_actions():
    from pathlib import Path
    root = Path(__file__).resolve().parents[1]
    js = (root / "frontend" / "app.js").read_text(encoding="utf-8")
    html = (root / "frontend" / "index.html").read_text(encoding="utf-8")
    assert "Xác nhận Booking – thanh toán sau" in js
    assert "ĐÃ XÁC NHẬN" in js and "ĐANG Ở" in js
    assert 'data-action="confirm"' in js
    assert 'data-action="check-in"' in js
    assert 'data-action="check-out"' in js
    assert "customer-booking-total-admin-actions-row-20261226-05" in html

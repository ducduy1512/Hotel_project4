from __future__ import annotations

import database
import pytest
from fastapi import HTTPException

from api.routers.customer_portal import (
    CustomerBookingServicesUpdate,
    CustomerServiceSelection,
    get_my_booking_services,
    update_my_booking_services,
)
from api.routers.bookings import get_booking


def _fresh_db(monkeypatch, tmp_path):
    path = tmp_path / "customer_service_edit.db"
    monkeypatch.setattr(database, "DB_PATH", path)
    database._initialized_path.discard(str(path.resolve()))
    database.initialize_database()
    conn = database.get_connection()
    cur = conn.cursor()
    # Create an isolated future Booking with no payment history.
    cur.execute("""INSERT INTO booking(ngay_dat,phong_id,khach_id,ngay_nhan,ngay_tra,trang_thai,
                   tien_phong_du_kien,tien_phu_phi_mua_cao_diem,ap_dung_mua_cao_diem)
                   VALUES(CURRENT_TIMESTAMP,1,1,'2030-01-10','2030-01-12','CHO_XAC_NHAN',1000000,0,0)""")
    booking_id = cur.lastrowid
    conn.commit()
    cur.close()
    return conn, booking_id


def test_customer_can_replace_services_and_admin_sees_same_snapshot(monkeypatch, tmp_path):
    conn, booking_id = _fresh_db(monkeypatch, tmp_path)
    try:
        owner = {"khach_id": 1}
        before = get_my_booking_services(booking_id, current_user=owner, db=conn)
        assert before["editable"] is True
        free = next(x for x in before["options"] if x["loai_dichvu"] == "MAC_DINH")
        paid = next(x for x in before["options"] if x["loai_dichvu"] == "TUY_CHON")

        result = update_my_booking_services(
            booking_id,
            CustomerBookingServicesUpdate(services=[
                CustomerServiceSelection(dichvu_id=free["dichvu_id"], so_luong=2),
                CustomerServiceSelection(dichvu_id=paid["dichvu_id"], so_luong=3),
            ]),
            current_user=owner,
            db=conn,
        )
        assert result["tong_tien_dich_vu"] == float(paid["don_gia"] * 3)
        assert result["tong_tien_du_kien"] == float(
            result["tong_tien_dich_vu"]
            + conn.raw.execute("SELECT tien_phong_du_kien+tien_phu_phi_mua_cao_diem FROM booking WHERE id=?", (booking_id,)).fetchone()[0]
        )

        # Admin booking detail reads the exact same dichvu rows written by Customer.
        admin_detail = get_booking(booking_id, db=conn)
        assert len(admin_detail["dich_vu"]) == 2
        assert sum(x["thanh_tien"] for x in admin_detail["dich_vu"]) == result["tong_tien_dich_vu"]

        # A payment/invoice created after the edit must use the updated service snapshot.
        payment_cursor = conn.cursor(dictionary=True)
        payment_cursor.callproc("sp_tinh_tien_va_tao_hoa_don", [booking_id, "CHUYEN_KHOAN"])
        for result_cursor in payment_cursor.stored_results():
            result_cursor.fetchall()
            result_cursor.close()
        invoice = conn.raw.execute(
            "SELECT tien_dich_vu,tong_tien FROM hoadon WHERE pay_id=(SELECT MAX(id) FROM pay WHERE booking_id=?)",
            (booking_id,),
        ).fetchone()
        assert invoice[0] == result["tong_tien_dich_vu"]
        assert invoice[1] == result["tong_tien_du_kien"]
        payment_cursor.close()
    finally:
        conn.close()


def test_pending_payment_and_provisional_invoice_are_invalidated_when_customer_changes_services(monkeypatch, tmp_path):
    conn, booking_id = _fresh_db(monkeypatch, tmp_path)
    try:
        # Model the real customer flow: a pending payment request creates both
        # Pay and its provisional invoice before the customer edits services.
        cur = conn.cursor(dictionary=True)
        cur.callproc("sp_tinh_tien_va_tao_hoa_don", [booking_id, "CHUYEN_KHOAN"])
        created = []
        for result_cursor in cur.stored_results():
            created.extend(result_cursor.fetchall())
            result_cursor.close()
        assert created and created[0]["pay_id"]
        old_pay_id = created[0]["pay_id"]
        assert conn.raw.execute("SELECT COUNT(*) FROM hoadon WHERE pay_id=?", (old_pay_id,)).fetchone()[0] == 1
        cur.close()

        options = get_my_booking_services(booking_id, current_user={"khach_id": 1}, db=conn)["options"]
        paid = next(x for x in options if x["loai_dichvu"] == "TUY_CHON")
        update_my_booking_services(
            booking_id, CustomerBookingServicesUpdate(services=[CustomerServiceSelection(dichvu_id=paid["dichvu_id"], so_luong=1)]),
            current_user={"khach_id": 1}, db=conn,
        )

        # The old transfer attempt remains as failed history, while its
        # provisional invoice is removed because the amount is now obsolete.
        status = conn.raw.execute("SELECT status FROM pay WHERE id=?", (old_pay_id,)).fetchone()[0]
        assert status == "THAT_BAI"
        assert conn.raw.execute("SELECT COUNT(*) FROM hoadon WHERE pay_id=?", (old_pay_id,)).fetchone()[0] == 0

        # A fresh payment request must use the updated service snapshot.
        cur = conn.cursor(dictionary=True)
        cur.callproc("sp_tinh_tien_va_tao_hoa_don", [booking_id, "CHUYEN_KHOAN"])
        new_payment = []
        for result_cursor in cur.stored_results():
            new_payment.extend(result_cursor.fetchall())
            result_cursor.close()
        assert new_payment and new_payment[0]["pay_id"] != old_pay_id
        invoice = conn.raw.execute("SELECT tong_tien FROM hoadon WHERE pay_id=?", (new_payment[0]["pay_id"],)).fetchone()
        expected_services = conn.raw.execute(
            "SELECT COALESCE(SUM(don_gia*so_luong),0) FROM dichvu WHERE booking_id=?", (booking_id,)
        ).fetchone()[0]
        expected_room = conn.raw.execute(
            "SELECT tien_phong_du_kien+tien_phu_phi_mua_cao_diem FROM booking WHERE id=?", (booking_id,)
        ).fetchone()[0]
        assert invoice[0] == expected_room + expected_services
        cur.close()
    finally:
        conn.close()


def test_customer_cannot_edit_another_customers_booking(monkeypatch, tmp_path):
    conn, booking_id = _fresh_db(monkeypatch, tmp_path)
    try:
        with pytest.raises(HTTPException) as error:
            update_my_booking_services(
                booking_id, CustomerBookingServicesUpdate(services=[]),
                current_user={"khach_id": 2}, db=conn,
            )
        assert error.value.status_code == 404
    finally:
        conn.close()


def test_paid_booking_services_are_immutable(monkeypatch, tmp_path):
    conn, booking_id = _fresh_db(monkeypatch, tmp_path)
    try:
        cur = conn.cursor()
        cur.execute("INSERT INTO pay(booking_id,khach_id,so_tien,method,status,tien_phong_ap_dung,tien_phu_phi_mua_cao_diem,ap_dung_mua_cao_diem) VALUES(?,1,1000000,'CHUYEN_KHOAN','CHO_THANH_TOAN',1000000,0,0)", (booking_id,))
        conn.commit()
        pay_id = cur.lastrowid
        cur.execute("INSERT INTO hoadon(pay_id,tien_phong,tien_phu_phi_mua_cao_diem,tien_dich_vu,tong_tien) VALUES(?,1000000,0,0,1000000)", (pay_id,))
        conn.commit()
        cur.execute("UPDATE pay SET status='THANH_CONG', ngay_thanh_toan=CURRENT_TIMESTAMP WHERE booking_id=?", (booking_id,))
        conn.commit()
        cur.close()
        with pytest.raises(HTTPException) as error:
            update_my_booking_services(
                booking_id, CustomerBookingServicesUpdate(services=[]),
                current_user={"khach_id": 1}, db=conn,
            )
        assert error.value.status_code == 409
    finally:
        conn.close()


def test_customer_can_edit_services_while_staying(monkeypatch, tmp_path):
    conn, booking_id = _fresh_db(monkeypatch, tmp_path)
    try:
        cur = conn.cursor()
        cur.execute("UPDATE booking SET trang_thai='DA_XAC_NHAN' WHERE id=?", (booking_id,))
        cur.execute("UPDATE booking SET trang_thai='DANG_O' WHERE id=?", (booking_id,))
        conn.commit()
        cur.close()
        options = get_my_booking_services(booking_id, current_user={"khach_id": 1}, db=conn)
        assert options["editable"] is True
        paid = next(x for x in options["options"] if x["loai_dichvu"] == "TUY_CHON")
        result = update_my_booking_services(
            booking_id,
            CustomerBookingServicesUpdate(services=[CustomerServiceSelection(dichvu_id=paid["dichvu_id"], so_luong=2)]),
            current_user={"khach_id": 1}, db=conn,
        )
        assert result["tong_tien_dich_vu"] == float(paid["don_gia"] * 2)
    finally:
        conn.close()

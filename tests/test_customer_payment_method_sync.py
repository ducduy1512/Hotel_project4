from __future__ import annotations

import database
import pytest

from api.routers.customer_portal import CustomerPaymentRequest, request_booking_payment
from api.routers.payments import get_payments


def _fresh_db(monkeypatch, tmp_path):
    path = tmp_path / "customer_payment_method_sync.db"
    monkeypatch.setattr(database, "DB_PATH", path)
    database._initialized_path.discard(str(path.resolve()))
    database.initialize_database()
    return path


def _create_confirmed_booking_with_unselected_pay(conn, customer_id: int = 1) -> tuple[int, int]:
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id FROM phong WHERE trang_thai <> 'BAO_TRI' ORDER BY id LIMIT 1")
        room = cursor.fetchone()
        assert room is not None
        cursor.callproc(
            "sp_tao_booking_customer",
            [room["id"], customer_id, "2032-06-10", "2032-06-12", "[]"],
        )
        rows = []
        for result_cursor in cursor.stored_results():
            rows.extend(result_cursor.fetchall())
            result_cursor.close()
        booking_id = rows[0]["booking_id"]
        cursor.execute("UPDATE booking SET trang_thai='DA_XAC_NHAN' WHERE id=%s", (booking_id,))
        conn.commit()

        # Reproduce the real state created by checkout / Admin's pending-payment action.
        cursor.callproc("sp_tinh_tien_va_tao_hoa_don", [booking_id, "CHUA_CHON"])
        pay_rows = []
        for result_cursor in cursor.stored_results():
            pay_rows.extend(result_cursor.fetchall())
            result_cursor.close()
        pay_id = pay_rows[0]["pay_id"]
        assert conn.raw.execute("SELECT COUNT(*) FROM hoadon WHERE pay_id=?", (pay_id,)).fetchone()[0] == 1
        return booking_id, pay_id
    finally:
        cursor.close()


@pytest.mark.parametrize("method", ["TIEN_MAT", "THE", "CHUYEN_KHOAN"])
def test_customer_selected_method_is_committed_and_visible_to_admin(
    monkeypatch, tmp_path, method
):
    import api.routers.customer_portal as customer_portal

    _fresh_db(monkeypatch, tmp_path)
    monkeypatch.setattr(
        customer_portal,
        "get_qr_config",
        lambda: {
            "bank_code": "VCB",
            "account_number": "0123456789",
            "account_name": "HOTEL TEST",
        },
    )

    conn = database.get_connection()
    booking_id, pay_id = _create_confirmed_booking_with_unselected_pay(conn)
    result = request_booking_payment(
        booking_id,
        CustomerPaymentRequest(method=method),
        current_user={"khach_id": 1},
        db=conn,
    )

    assert result["success"] is True
    assert result["invoice"]["pay_id"] == pay_id
    assert result["invoice"]["method"] == method
    assert result["invoice"]["status"] == "CHO_THANH_TOAN"
    conn.close()

    # Closing/reopening the app connection must not roll the selected method back.
    reopened = database.get_connection()
    try:
        saved = reopened.raw.execute(
            "SELECT method, status FROM pay WHERE id=? AND booking_id=?",
            (pay_id, booking_id),
        ).fetchone()
        assert tuple(saved) == (method, "CHO_THANH_TOAN")

        # The Admin payment list consumes the same persisted method.
        admin_list = get_payments(db=reopened)
        admin_pay = next(item for item in admin_list["payments"] if item["id"] == pay_id)
        assert admin_pay["method"] == method
        assert admin_pay["status"] == "CHO_THANH_TOAN"
        assert reopened.raw.execute("SELECT COUNT(*) FROM pay WHERE booking_id=?", (booking_id,)).fetchone()[0] == 1
        assert reopened.raw.execute("SELECT COUNT(*) FROM hoadon WHERE pay_id=?", (pay_id,)).fetchone()[0] == 1
    finally:
        reopened.close()


def test_customer_payment_without_existing_pay_creates_pay_with_selected_method(monkeypatch, tmp_path):
    _fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id FROM phong WHERE trang_thai <> 'BAO_TRI' ORDER BY id LIMIT 1")
        room_id = cursor.fetchone()["id"]
        cursor.callproc(
            "sp_tao_booking_customer",
            [room_id, 1, "2032-07-10", "2032-07-12", "[]"],
        )
        rows = []
        for result_cursor in cursor.stored_results():
            rows.extend(result_cursor.fetchall())
            result_cursor.close()
        booking_id = rows[0]["booking_id"]
        cursor.execute("UPDATE booking SET trang_thai='DA_XAC_NHAN' WHERE id=%s", (booking_id,))
        conn.commit()

        result = request_booking_payment(
            booking_id,
            CustomerPaymentRequest(method="TIEN_MAT"),
            current_user={"khach_id": 1},
            db=conn,
        )
        assert result["invoice"]["method"] == "TIEN_MAT"
        pay_id = result["invoice"]["pay_id"]
        assert conn.raw.execute("SELECT method FROM pay WHERE id=?", (pay_id,)).fetchone()[0] == "TIEN_MAT"
        assert conn.raw.execute("SELECT COUNT(*) FROM hoadon WHERE pay_id=?", (pay_id,)).fetchone()[0] == 1
    finally:
        cursor.close()
        conn.close()

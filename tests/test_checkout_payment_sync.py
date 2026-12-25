from datetime import date
import json

import database
from api.routers.bookings import (
    check_out_booking,
    create_booking_payment,
    read_procedure_rows,
)
from api.routers.customer_portal import CustomerPaymentRequest, request_booking_payment
from api.routers.payments import update_payment
from api.schemas import PaymentUpdate


def fresh_db(monkeypatch, tmp_path):
    path = tmp_path / "checkout_payment_sync.db"
    monkeypatch.setattr(database, "DB_PATH", path)
    database._initialized_path.discard(str(path.resolve()))
    database.initialize_database()
    return path


def create_checked_out_booking(conn, cursor, room_id, customer_id, checkin, checkout):
    cursor.callproc(
        "sp_tao_booking_customer",
        [room_id, customer_id, checkin, checkout, json.dumps([])],
    )
    rows = read_procedure_rows(cursor)
    booking_id = rows[0]["booking_id"]
    cursor.callproc("sp_xac_nhan_booking", [booking_id])
    read_procedure_rows(cursor)
    cursor.callproc("sp_nhan_phong", [booking_id])
    read_procedure_rows(cursor)
    result = check_out_booking(booking_id, db=conn)
    return booking_id, result


def test_checkout_creates_pending_pay_and_invoice_in_same_booking_flow(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id FROM phong WHERE id=12")
        room_id = cursor.fetchone()["id"]
        cursor.execute("SELECT id FROM khach WHERE role='CUSTOMER' ORDER BY id LIMIT 1")
        customer_id = cursor.fetchone()["id"]

        booking_id, result = create_checked_out_booking(
            conn, cursor, room_id, customer_id, date(2099, 3, 10), date(2099, 3, 12)
        )
        assert result["trang_thai"] == "HOAN_THANH"
        assert result["pay_id"] > 0
        assert result["invoice_id"] > 0
        assert result["payment_status"] == "CHO_THANH_TOAN"

        cursor.execute(
            "SELECT booking_id, khach_id, method, status, so_tien FROM pay WHERE id=%s",
            (result["pay_id"],),
        )
        pay = cursor.fetchone()
        assert pay["booking_id"] == booking_id
        assert pay["khach_id"] == customer_id
        assert pay["method"] == "CHUA_CHON"
        assert pay["status"] == "CHO_THANH_TOAN"

        cursor.execute("SELECT pay_id, tong_tien FROM hoadon WHERE id=%s", (result["invoice_id"],))
        invoice = cursor.fetchone()
        assert invoice["pay_id"] == result["pay_id"]
        assert round(float(invoice["tong_tien"]), 2) == round(float(pay["so_tien"]), 2)

        # Checkout must not silently mark money as received.
        cursor.execute("SELECT received_amount, received_at FROM pay WHERE id=%s", (result["pay_id"],))
        receipt = cursor.fetchone()
        assert receipt["received_amount"] is None
        assert receipt["received_at"] is None
    finally:
        cursor.close()
        conn.close()


def test_legacy_completed_booking_can_be_billed_once_and_customer_can_choose_method(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id FROM phong WHERE id=12")
        room_id = cursor.fetchone()["id"]
        cursor.execute("SELECT id FROM khach WHERE role='CUSTOMER' ORDER BY id LIMIT 1")
        customer_id = cursor.fetchone()["id"]
        booking_id, checkout_result = create_checked_out_booking(
            conn, cursor, room_id, customer_id, date(2099, 4, 10), date(2099, 4, 12)
        )

        # Simulate an older application version where checkout completed the
        # Booking but no Pay/Invoice had been created.
        old_pay_id = checkout_result["pay_id"]
        cursor.execute("DELETE FROM hoadon WHERE pay_id=%s", (old_pay_id,))
        cursor.execute("DELETE FROM pay WHERE id=%s", (old_pay_id,))
        conn.commit()

        created = create_booking_payment(booking_id, db=conn)
        assert created["already_exists"] is False
        assert created["pay_id"] > 0
        assert created["invoice_id"] > 0
        assert created["method"] == "CHUA_CHON"

        # Repeating the action is idempotent and must not create a duplicate.
        repeated = create_booking_payment(booking_id, db=conn)
        assert repeated["already_exists"] is True
        assert repeated["pay_id"] == created["pay_id"]

        # Customer's existing account reuses the same pending invoice and picks
        # one actual payment method; no second Pay/Invoice is inserted.
        customer_result = request_booking_payment(
            booking_id,
            CustomerPaymentRequest(method="TIEN_MAT"),
            current_user={"khach_id": customer_id},
            db=conn,
        )
        assert customer_result["success"] is True
        assert customer_result["invoice"]["pay_id"] == created["pay_id"]

        cursor.execute("SELECT method, status FROM pay WHERE id=%s", (created["pay_id"],))
        selected_pay = cursor.fetchone()
        assert selected_pay["method"] == "TIEN_MAT"
        assert selected_pay["status"] == "CHO_THANH_TOAN"

        # Admin then confirms only after actual receipt; Booking/Pay/Invoice stay linked.
        confirmed = update_payment(
            created["pay_id"],
            PaymentUpdate(method="TIEN_MAT", status="THANH_CONG"),
            db=conn,
        )
        assert confirmed["payment"]["status"] == "THANH_CONG"
        cursor.execute("SELECT ngay_thanh_toan FROM pay WHERE id=%s", (created["pay_id"],))
        assert str(cursor.fetchone()["ngay_thanh_toan"]).startswith(date.today().isoformat())
        cursor.execute("SELECT COUNT(*) AS n FROM pay WHERE booking_id=%s", (booking_id,))
        assert cursor.fetchone()["n"] == 1
        cursor.execute("SELECT COUNT(*) AS n FROM hoadon h JOIN pay p ON p.id=h.pay_id WHERE p.booking_id=%s", (booking_id,))
        assert cursor.fetchone()["n"] == 1
    finally:
        cursor.close()
        conn.close()


def test_admin_selects_bank_transfer_and_manual_confirmation_records_receipt(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id FROM phong WHERE id=12")
        room_id = cursor.fetchone()["id"]
        cursor.execute("SELECT id FROM khach WHERE role='CUSTOMER' ORDER BY id LIMIT 1")
        customer_id = cursor.fetchone()["id"]
        booking_id, checkout_result = create_checked_out_booking(
            conn, cursor, room_id, customer_id, date(2099, 5, 10), date(2099, 5, 11)
        )
        pay_id = checkout_result["pay_id"]

        # The Admin edit form submits method and status together. The API must
        # first assign the method while pending, then confirm receipt in order.
        confirmed = update_payment(
            pay_id, PaymentUpdate(method="CHUYEN_KHOAN", status="THANH_CONG"), db=conn
        )
        assert confirmed["payment"]["status"] == "THANH_CONG"
        cursor.execute("SELECT received_amount, received_at FROM pay WHERE id=%s", (pay_id,))
        receipt = cursor.fetchone()
        assert round(float(receipt["received_amount"]), 2) == round(float(confirmed["payment"]["so_tien"]), 2)
        assert receipt["received_at"] is not None
        cursor.execute("SELECT ngay_thanh_toan FROM pay WHERE id=%s", (pay_id,))
        assert str(cursor.fetchone()["ngay_thanh_toan"]).startswith(date.today().isoformat())
    finally:
        cursor.close()
        conn.close()


def test_existing_sqlite_pay_table_is_upgraded_without_losing_payment_or_invoice(monkeypatch, tmp_path):
    from pathlib import Path
    import shutil

    project_root = Path(database.__file__).resolve().parent
    legacy_sql_dir = tmp_path / "legacy_sqlite_schema"
    legacy_sql_dir.mkdir()
    for name in ("schema.sql", "seed_data.sql", "views.sql", "triggers.sql"):
        shutil.copy2(project_root / "sqlite_database" / name, legacy_sql_dir / name)

    # Simulate a prior release where the method CHECK did not include CHUA_CHON.
    schema_path = legacy_sql_dir / "schema.sql"
    schema = schema_path.read_text(encoding="utf-8")
    schema = schema.replace("('TIEN_MAT','CHUYEN_KHOAN','THE','CHUA_CHON')", "('TIEN_MAT','CHUYEN_KHOAN','THE')")
    schema_path.write_text(schema, encoding="utf-8")

    db_path = tmp_path / "existing_project.db"
    monkeypatch.setattr(database, "DB_PATH", db_path)
    monkeypatch.setattr(database, "SQLITE_DIR", legacy_sql_dir)
    database._initialized_path.discard(str(db_path.resolve()))
    database.initialize_database()

    legacy_conn = database.get_connection()
    try:
        before = legacy_conn.cursor(dictionary=True)
        before.execute("SELECT id, booking_id, so_tien, method, status FROM pay WHERE id=1")
        before_pay = before.fetchone()
        before.execute("SELECT id, pay_id, tong_tien FROM hoadon WHERE pay_id=1")
        before_invoice = before.fetchone()
        assert before_pay is not None and before_invoice is not None
    finally:
        legacy_conn.close()

    # The next application version runs its data-preserving migration automatically.
    monkeypatch.setattr(database, "SQLITE_DIR", project_root / "sqlite_database")
    database._initialized_path.discard(str(db_path.resolve()))
    database.initialize_database()

    upgraded = database.get_connection()
    try:
        cur = upgraded.cursor(dictionary=True)
        cur.execute("SELECT sql FROM sqlite_master WHERE type='table' AND name='pay'")
        assert "CHUA_CHON" in cur.fetchone()["sql"]
        cur.execute("SELECT id, booking_id, so_tien, method, status FROM pay WHERE id=1")
        after_pay = cur.fetchone()
        cur.execute("SELECT id, pay_id, tong_tien FROM hoadon WHERE pay_id=1")
        after_invoice = cur.fetchone()
        assert after_pay == before_pay
        assert after_invoice == before_invoice
        cur.execute("PRAGMA foreign_key_check")
        assert cur.fetchall() == []
    finally:
        upgraded.close()

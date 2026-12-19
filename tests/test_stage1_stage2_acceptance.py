from __future__ import annotations

import json
import sqlite3
import threading
from concurrent.futures import ThreadPoolExecutor
from datetime import date
from pathlib import Path

import pytest

import database
from api.routers.reports import get_revenue_statistics


def fresh_db(monkeypatch, tmp_path):
    path = tmp_path / "acceptance_hotel.db"
    monkeypatch.setattr(database, "DB_PATH", path)
    database._initialized_path.discard(str(path.resolve()))
    database.initialize_database()
    return path


def callproc(cursor, name, args):
    cursor.callproc(name, args)
    results = cursor.stored_results()
    try:
        return [result.fetchall() for result in results]
    finally:
        for result in results:
            result.close()


def get_room_and_customer(cursor):
    cursor.execute("SELECT id FROM phong WHERE trang_thai='SAN_SANG' ORDER BY id LIMIT 1")
    room = cursor.fetchone()
    cursor.execute("SELECT id FROM khach WHERE role='CUSTOMER' ORDER BY id LIMIT 1")
    customer = cursor.fetchone()
    assert room and customer
    return room["id"], customer["id"]


def create_booking(cursor, room_id, customer_id, start, end):
    rows = callproc(cursor, "sp_tao_booking", [room_id, customer_id, start, end])
    return rows[0][0]["booking_id"]


def test_booking_create_edit_cancel_and_rebook_after_cancel(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        room_id, customer_id = get_room_and_customer(cursor)
        first = create_booking(cursor, room_id, customer_id, "2028-02-10", "2028-02-12")
        second = create_booking(cursor, room_id, customer_id, "2028-02-12", "2028-02-14")

        # Adjacent reservations are valid, but changing the second into an overlap is not.
        with pytest.raises(sqlite3.IntegrityError, match="trung lich"):
            callproc(cursor, "sp_cap_nhat_booking", [second, room_id, customer_id, "2028-02-11", "2028-02-13"])
        conn.rollback()
        cursor.execute("SELECT ngay_nhan, ngay_tra FROM booking WHERE id=%s", (second,))
        assert cursor.fetchone() == {"ngay_nhan": "2028-02-12", "ngay_tra": "2028-02-14"}

        callproc(cursor, "sp_huy_booking", [first])
        cursor.execute("SELECT trang_thai FROM booking WHERE id=%s", (first,))
        assert cursor.fetchone()["trang_thai"] == "DA_HUY"

        # Once the conflicting booking is cancelled, edit and subsequent cancellation work.
        updated = callproc(cursor, "sp_cap_nhat_booking", [second, room_id, customer_id, "2028-02-10", "2028-02-12"])
        assert updated[0][0]["ngay_nhan"] == "2028-02-10"
        callproc(cursor, "sp_huy_booking", [second])
        third = create_booking(cursor, room_id, customer_id, "2028-02-10", "2028-02-12")
        assert third not in {first, second}
        cursor.execute("SELECT COUNT(*) AS n FROM booking WHERE phong_id=%s AND ngay_nhan='2028-02-10' AND trang_thai<>'DA_HUY'", (room_id,))
        assert cursor.fetchone()["n"] == 1
    finally:
        cursor.close()
        conn.close()


def test_service_quantities_are_included_exactly_in_the_invoice(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        room_id, customer_id = get_room_and_customer(cursor)
        booking_id = create_booking(cursor, room_id, customer_id, "2028-03-10", "2028-03-12")
        cursor.execute(
            """INSERT INTO dichvu
               (ten, don_gia, so_luong, phong_id, booking_id, loai_dichvu,
                nhom_dich_vu, don_vi_tinh, dang_hoat_dong)
               VALUES ('Minibar test', 25000, 3, %s, %s, 'TUY_CHON', 'MINIBAR', 'lon', 1)""",
            (room_id, booking_id),
        )
        cursor.execute(
            """INSERT INTO dichvu
               (ten, don_gia, so_luong, phong_id, booking_id, loai_dichvu,
                nhom_dich_vu, don_vi_tinh, dang_hoat_dong)
               VALUES ('Giặt ủi test', 30000, 2, %s, %s, 'TUY_CHON', 'GIAT_UI', 'áo', 1)""",
            (room_id, booking_id),
        )
        conn.commit()

        created = callproc(cursor, "sp_tinh_tien_va_tao_hoa_don", [booking_id, "TIEN_MAT"])[0][0]
        cursor.execute(
            """SELECT b.tien_phong_du_kien, b.tien_phu_phi_mua_cao_diem,
                      SUM(d.don_gia*d.so_luong) AS service_total,
                      h.tien_dich_vu, h.tong_tien, py.so_tien
               FROM booking b JOIN pay py ON py.booking_id=b.id
               JOIN hoadon h ON h.pay_id=py.id
               JOIN dichvu d ON d.booking_id=b.id
               WHERE b.id=%s GROUP BY b.id, py.id, h.id""",
            (booking_id,),
        )
        invoice = cursor.fetchone()
        expected_service = invoice["service_total"]
        assert invoice["tien_dich_vu"] == expected_service
        assert invoice["tong_tien"] == invoice["tien_phong_du_kien"] + invoice["tien_phu_phi_mua_cao_diem"] + expected_service
        assert invoice["so_tien"] == invoice["tong_tien"] == created["tong_tien"]

        with pytest.raises(sqlite3.IntegrityError, match="hoa don"):
            cursor.execute("UPDATE dichvu SET so_luong=4 WHERE booking_id=%s AND ten='Minibar test'", (booking_id,))
        conn.rollback()
    finally:
        cursor.close()
        conn.close()


def test_payment_refund_is_idempotent_and_allows_one_retry_only(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        room_id, customer_id = get_room_and_customer(cursor)
        booking_id = create_booking(cursor, room_id, customer_id, "2028-04-10", "2028-04-11")
        first = callproc(cursor, "sp_tinh_tien_va_tao_hoa_don", [booking_id, "CHUYEN_KHOAN"])[0][0]
        first_pay_id = first["pay_id"]

        with pytest.raises(sqlite3.IntegrityError, match="giao dich dang cho"):
            callproc(cursor, "sp_tinh_tien_va_tao_hoa_don", [booking_id, "TIEN_MAT"])
        conn.rollback()

        callproc(cursor, "sp_xac_nhan_thanh_toan", [first_pay_id])
        refunded = callproc(cursor, "sp_hoan_tien", [first_pay_id, "Khách đề nghị hoàn toàn bộ"])[0][0]
        assert refunded["trang_thai_thanh_toan"] == "HOAN_TIEN"
        assert refunded["ngay_hoan_tien"]
        assert refunded["ly_do_hoan_tien"] == "Khách đề nghị hoàn toàn bộ"

        with pytest.raises(sqlite3.IntegrityError, match="Chi hoan tien"):
            callproc(cursor, "sp_hoan_tien", [first_pay_id, "Hoàn lần 2"])
        conn.rollback()

        second = callproc(cursor, "sp_tinh_tien_va_tao_hoa_don", [booking_id, "TIEN_MAT"])[0][0]
        assert second["pay_id"] != first_pay_id
        cursor.execute("SELECT status, COUNT(*) AS n FROM pay WHERE booking_id=%s GROUP BY status", (booking_id,))
        states = {row["status"]: row["n"] for row in cursor.fetchall()}
        assert states == {"HOAN_TIEN": 1, "CHO_THANH_TOAN": 1}

        # The partial unique index exists in addition to the trigger-level guard.
        cursor.execute("PRAGMA index_list(pay)")
        assert "uq_pay_one_active_per_booking" in {row["name"] for row in cursor.fetchall()}
    finally:
        cursor.close()
        conn.close()


def test_revenue_uses_original_receipt_date_and_actual_refund_date(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        callproc(cursor, "sp_hoan_tien", [1, "Kiểm thử hoàn tiền theo ngày phát sinh"])
        cursor.execute("SELECT ngay_thanh_toan, ngay_hoan_tien FROM pay WHERE id=1")
        paid = cursor.fetchone()
        receipt_day = str(paid["ngay_thanh_toan"])[:10]
        refund_day = str(paid["ngay_hoan_tien"])[:10]
        assert receipt_day != refund_day

        receipt_summary = callproc(cursor, "sp_thong_ke_doanh_thu", [receipt_day, receipt_day])[0][0]
        assert receipt_summary["tong_tien_thu_vao"] >= 1_180_000
        assert receipt_summary["tong_tien_hoan"] == 0
        assert receipt_summary["doanh_thu_thuc_thu"] == receipt_summary["tong_tien_thu_vao"]

        refund_summary = callproc(cursor, "sp_thong_ke_doanh_thu", [refund_day, refund_day])[0][0]
        assert refund_summary["tong_tien_hoan"] == 1_180_000
        assert refund_summary["doanh_thu_thuc_thu"] == refund_summary["tong_tien_thu_vao"] - 1_180_000
        assert refund_summary["tong_tien_hoan_chua_ro_ngay"] >= 1_180_000

        payload = get_revenue_statistics(
            tu_ngay=date.fromisoformat(refund_day),
            den_ngay=date.fromisoformat(refund_day),
            db=conn,
        )
        assert any(row["pay_id"] == 1 for row in payload["refund_details"])
        assert any(row["pay_id"] == 11 for row in payload["legacy_refund_details"])
        assert payload["total_refund_details"] == len(payload["refund_details"])
    finally:
        cursor.close()
        conn.close()


def test_upgrade_adds_refund_columns_without_losing_ledger_rows(monkeypatch, tmp_path):
    path = fresh_db(monkeypatch, tmp_path)
    raw = sqlite3.connect(path)
    try:
        before_counts = {
            table: raw.execute(f'SELECT COUNT(*) FROM "{table}"').fetchone()[0]
            for table in ("booking", "dichvu", "pay", "hoadon")
        }
        raw.executescript("""
            DROP TRIGGER IF EXISTS trg_pay_bi_validate;
            DROP TRIGGER IF EXISTS trg_pay_bu_validate;
            DROP TRIGGER IF EXISTS trg_pay_au_refund_timestamp;
            DROP INDEX IF EXISTS idx_pay_refund_date;
            DROP VIEW IF EXISTS v_doanh_thu_theo_thang;
            ALTER TABLE pay DROP COLUMN ly_do_hoan_tien;
            ALTER TABLE pay DROP COLUMN ngay_hoan_tien;
        """)
        raw.commit()
    finally:
        raw.close()

    database._initialized_path.discard(str(path.resolve()))
    database.initialize_database()
    database._initialized_path.discard(str(path.resolve()))
    database.initialize_database()  # idempotent second startup

    raw = sqlite3.connect(path)
    try:
        pay_columns = {row[1] for row in raw.execute("PRAGMA table_info(pay)")}
        assert {"ngay_hoan_tien", "ly_do_hoan_tien"}.issubset(pay_columns)
        assert raw.execute("SELECT status, ngay_hoan_tien FROM pay WHERE id=11").fetchone() == ("HOAN_TIEN", None)
        for table, count in before_counts.items():
            assert raw.execute(f'SELECT COUNT(*) FROM "{table}"').fetchone()[0] == count
        physical_tables = {
            row[0] for row in raw.execute(
                "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
            )
        }
        assert physical_tables == {"loaiphong", "phong", "khach", "muacaodiem", "booking", "dichvu", "pay", "hoadon"}
        assert raw.execute("PRAGMA foreign_key_check").fetchall() == []
        backups = list(tmp_path.glob(path.name + ".pre_finance_upgrade_*.bak"))
        assert len(backups) == 1
        backup_conn = sqlite3.connect(backups[0])
        try:
            old_pay_columns = {row[1] for row in backup_conn.execute("PRAGMA table_info(pay)")}
            assert "ngay_hoan_tien" not in old_pay_columns
            assert backup_conn.execute("SELECT COUNT(*) FROM booking").fetchone()[0] == before_counts["booking"]
            assert backup_conn.execute("SELECT COUNT(*) FROM pay").fetchone()[0] == before_counts["pay"]
        finally:
            backup_conn.close()
    finally:
        raw.close()


def test_concurrent_overlapping_booking_requests_serialize(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    setup = database.get_connection()
    setup_cursor = setup.cursor(dictionary=True)
    try:
        room_id, customer_id = get_room_and_customer(setup_cursor)
    finally:
        setup_cursor.close()
        setup.close()

    barrier = threading.Barrier(2)

    def create_concurrently():
        conn = database.get_connection()
        cursor = conn.cursor(dictionary=True)
        try:
            barrier.wait(timeout=5)
            create_booking(cursor, room_id, customer_id, "2028-05-10", "2028-05-13")
            return "created"
        except sqlite3.IntegrityError:
            return "rejected"
        finally:
            cursor.close()
            conn.close()

    with ThreadPoolExecutor(max_workers=2) as pool:
        outcomes = list(pool.map(lambda _: create_concurrently(), range(2)))
    assert sorted(outcomes) == ["created", "rejected"]

    verify = database.get_connection()
    cursor = verify.cursor(dictionary=True)
    try:
        cursor.execute(
            """SELECT COUNT(*) AS n FROM booking
               WHERE phong_id=%s AND ngay_nhan='2028-05-10' AND ngay_tra='2028-05-13'
                 AND trang_thai<>'DA_HUY'""",
            (room_id,),
        )
        assert cursor.fetchone()["n"] == 1
    finally:
        cursor.close()
        verify.close()


def test_mysql_deployment_contract_includes_refund_and_race_guards():
    project = Path(database.__file__).resolve().parent
    sql = (project / "hotel_management_8_tables.sql").read_text(encoding="utf-8")
    ddl = [line for line in sql.splitlines() if line.strip().upper().startswith("CREATE TABLE")]
    assert len(ddl) == 8
    assert "MySQL 8.0.16+" in sql
    assert "ngay_hoan_tien DATETIME DEFAULT NULL" in sql
    assert "ly_do_hoan_tien VARCHAR(500) DEFAULT NULL" in sql
    assert "uq_pay_one_active_per_booking" in sql
    assert "SET NEW.ngay_hoan_tien = CURRENT_TIMESTAMP" in sql
    assert "ngay_hoan_tien >= p_tu_ngay" in sql
    assert "ngay_thanh_toan >= p_tu_ngay" in sql
    assert "Chua den ngay tra phong, khong the hoan thanh Booking" not in sql
    assert "ngay_thuc_tra DATETIME DEFAULT NULL" in sql
    assert "ngay_thuc_tra = CURRENT_TIMESTAMP" in sql
    assert "FOR UPDATE" in sql


def test_webhook_processing_event_can_be_recovered_but_final_event_is_idempotent(monkeypatch, tmp_path):
    from api.routers import sepay_event_store

    path = tmp_path / "webhook_events.json"
    monkeypatch.setattr(sepay_event_store, "EVENTS_PATH", path)
    event = {
        "transaction_id": "SEPAY-RECOVERY-001",
        "processing_result": "PROCESSING",
        "received_at": "2026-12-17 09:00:00",
        "raw_payload": '{"id":"SEPAY-RECOVERY-001"}',
    }

    first_id = sepay_event_store.add_event(event)
    assert first_id is not None
    recovered_id = sepay_event_store.add_event({
        **event,
        "received_at": "2026-12-17 09:01:00",
        "raw_payload": '{"id":"SEPAY-RECOVERY-001","retry":true}',
    })
    assert recovered_id == first_id
    recovered = sepay_event_store.list_events()[0]
    assert recovered["retry_count"] == 1
    assert recovered["last_retry_at"] == "2026-12-17 09:01:00"
    assert recovered["processing_result"] == "PROCESSING"

    sepay_event_store.update_event(first_id, processing_result="PAID", processed_at="2026-12-17 09:01:01")
    assert sepay_event_store.add_event(event) is None
    final = sepay_event_store.list_events()[0]
    assert final["processing_result"] == "PAID"


def test_mysql_refund_procedure_accepts_reason_and_returns_refund_timestamp():
    sql = Path(__file__).resolve().parents[1].joinpath("hotel_management_8_tables.sql").read_text(encoding="utf-8")
    start = sql.index("CREATE PROCEDURE `sp_hoan_tien`")
    end = sql.index("END$$", start)
    procedure = sql[start:end]
    assert "IN p_ly_do_hoan_tien VARCHAR(500)" in procedure
    assert "ly_do_hoan_tien = NULLIF(TRIM(p_ly_do_hoan_tien), '')" in procedure
    assert "ngay_hoan_tien, ly_do_hoan_tien" in procedure


def test_seed_booking_23_has_consistent_peak_room_payment_and_invoice_totals(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute(
            """SELECT b.trang_thai, b.ngay_tra, b.tien_phong_du_kien,
                      b.tien_phu_phi_mua_cao_diem, py.so_tien,
                      py.tien_phong_ap_dung, py.tien_phu_phi_mua_cao_diem AS pay_peak,
                      h.tien_phong, h.tien_phu_phi_mua_cao_diem AS invoice_peak,
                      h.tien_dich_vu, h.tong_tien,
                      COALESCE((SELECT SUM(d.don_gia*d.so_luong)
                                FROM dichvu d WHERE d.booking_id=b.id),0) AS service_total
               FROM booking b JOIN pay py ON py.booking_id=b.id
               JOIN hoadon h ON h.pay_id=py.id WHERE b.id=23"""
        )
        row = cursor.fetchone()
        assert row is not None
        assert row["trang_thai"] == "DA_XAC_NHAN"
        assert row["ngay_tra"] == "2026-12-22"
        assert row["tien_phong_du_kien"] == 3_000_000
        assert row["tien_phu_phi_mua_cao_diem"] == 1_050_000
        assert row["pay_peak"] == row["invoice_peak"] == 1_050_000
        assert row["tien_phong_ap_dung"] == row["tien_phong"] == 3_000_000
        assert row["tien_dich_vu"] == row["service_total"] == 105_000
        assert row["so_tien"] == row["tong_tien"] == 4_155_000

        cursor.execute("""SELECT COUNT(*) AS n FROM booking
                          WHERE id IN (21,23,26,27) AND trang_thai='HOAN_THANH'
                            AND ngay_tra > date('now','localtime')""")
        assert cursor.fetchone()["n"] == 0

        cursor.execute(
            """SELECT h.id FROM hoadon h JOIN pay py ON py.id=h.pay_id
               JOIN booking b ON b.id=py.booking_id
               WHERE abs(h.tong_tien-(h.tien_phong+h.tien_phu_phi_mua_cao_diem+h.tien_dich_vu))>0.01
                  OR abs(h.tong_tien-py.so_tien)>0.01
                  OR abs(h.tien_dich_vu-COALESCE((SELECT SUM(d.don_gia*d.so_luong)
                       FROM dichvu d WHERE d.booking_id=b.id),0))>0.01"""
        )
        assert cursor.fetchall() == []
    finally:
        cursor.close()
        conn.close()


def test_booking_api_writes_the_same_database_state_used_by_core_logic(monkeypatch, tmp_path):
    from api.routers.bookings import (
        BookingCreateRequest, create_booking as api_create_booking,
        update_booking as api_update_booking, cancel_booking as api_cancel_booking,
    )
    from api.schemas import BookingUpdate

    fresh_db(monkeypatch, tmp_path)
    db = database.get_connection()
    cursor = db.cursor(dictionary=True)
    try:
        room_id, customer_id = get_room_and_customer(cursor)
        payload = BookingCreateRequest(
            phong_id=room_id, khach_id=customer_id,
            ngay_nhan=date(2028, 5, 10), ngay_tra=date(2028, 5, 12),
        )
        created = api_create_booking(payload, db=db)
        booking_id = created["id"]
        cursor.execute("SELECT trang_thai FROM booking WHERE id=%s", (booking_id,))
        assert cursor.fetchone()["trang_thai"] == "CHO_XAC_NHAN"

        update_payload = BookingUpdate(
            phong_id=room_id, khach_id=customer_id,
            ngay_nhan=date(2028, 5, 12), ngay_tra=date(2028, 5, 14),
        )
        updated = api_update_booking(booking_id, update_payload, db=db)
        assert updated["booking"]["ngay_nhan"] == "2028-05-12"
        cursor.execute("SELECT ngay_nhan, ngay_tra FROM booking WHERE id=%s", (booking_id,))
        assert cursor.fetchone() == {"ngay_nhan": "2028-05-12", "ngay_tra": "2028-05-14"}

        cancelled = api_cancel_booking(booking_id, db=db)
        assert cancelled["booking"]["trang_thai"] == "DA_HUY"
        cursor.execute("SELECT trang_thai FROM booking WHERE id=%s", (booking_id,))
        assert cursor.fetchone()["trang_thai"] == "DA_HUY"
    finally:
        cursor.close()
        db.close()


def test_customer_portal_cannot_read_another_customers_booking_or_payment(monkeypatch, tmp_path):
    from fastapi import HTTPException
    from api.routers.customer_portal import my_booking_detail, get_customer_payment_status

    fresh_db(monkeypatch, tmp_path)
    db = database.get_connection()
    cursor = db.cursor(dictionary=True)
    try:
        cursor.execute("SELECT khach_id FROM booking WHERE id=1")
        booking_owner = cursor.fetchone()["khach_id"]
        cursor.execute("SELECT id FROM khach WHERE id<>? AND role='CUSTOMER' ORDER BY id LIMIT 1", (booking_owner,))
        other_customer = cursor.fetchone()["id"]

        with pytest.raises(HTTPException) as booking_error:
            my_booking_detail(1, current_user={"role":"CUSTOMER", "khach_id":other_customer}, db=db)
        assert booking_error.value.status_code == 404

        with pytest.raises(HTTPException) as payment_error:
            get_customer_payment_status(1, current_user={"role":"CUSTOMER", "khach_id":other_customer}, db=db)
        assert payment_error.value.status_code == 404

        own_booking = my_booking_detail(1, current_user={"role":"CUSTOMER", "khach_id":booking_owner}, db=db)
        assert own_booking["booking_id"] == 1
    finally:
        cursor.close()
        db.close()


def test_legacy_twelve_table_database_migrates_to_eight_tables_without_losing_records(monkeypatch, tmp_path):
    path = tmp_path / "legacy_12_tables.db"
    monkeypatch.setattr(database, "DB_PATH", path)
    database._initialized_path.discard(str(path.resolve()))
    old = sqlite3.connect(path)
    old.executescript("""
        CREATE TABLE loaiphong(id INTEGER PRIMARY KEY, ten TEXT, gia_co_ban NUMERIC, suc_chua INTEGER);
        CREATE TABLE phong(id INTEGER PRIMARY KEY, so_phong TEXT, loai_phong_id INTEGER, trang_thai TEXT);
        CREATE TABLE khach(id INTEGER PRIMARY KEY, ho_ten TEXT, cccd TEXT, sdt TEXT);
        CREATE TABLE muacaodiem(id INTEGER PRIMARY KEY, tu_ngay TEXT, den_ngay TEXT);
        CREATE TABLE phong_muacaodiem(muacaodiem_id INTEGER, phong_id INTEGER, he_so_phu_thu NUMERIC);
        CREATE TABLE booking(id INTEGER PRIMARY KEY, phong_id INTEGER, khach_id INTEGER,
            ngay_nhan TEXT, ngay_tra TEXT, trang_thai TEXT, tien_phong_du_kien NUMERIC,
            tien_phu_phi_mua_cao_diem NUMERIC, ap_dung_mua_cao_diem INTEGER,
            chi_tiet_mua_cao_diem TEXT);
        CREATE TABLE dichvu(id INTEGER PRIMARY KEY, ten TEXT, don_gia NUMERIC, so_luong INTEGER,
            loai_dichvu TEXT, nhom_dich_vu TEXT, don_vi_tinh TEXT, dang_hoat_dong INTEGER,
            phong_id INTEGER, booking_id INTEGER);
        CREATE TABLE pay(id INTEGER PRIMARY KEY, booking_id INTEGER, khach_id INTEGER,
            ngay_thanh_toan TEXT, so_tien NUMERIC, method TEXT, status TEXT,
            tien_phong_ap_dung NUMERIC, tien_phu_phi_mua_cao_diem NUMERIC,
            ap_dung_mua_cao_diem INTEGER, chi_tiet_mua_cao_diem TEXT);
        CREATE TABLE hoadon(id INTEGER PRIMARY KEY, pay_id INTEGER, tien_phong NUMERIC,
            tien_phu_phi_mua_cao_diem NUMERIC, tien_dich_vu NUMERIC, tong_tien NUMERIC, ngay_lap TEXT);
        CREATE TABLE users(id INTEGER PRIMARY KEY, khach_id INTEGER, full_name TEXT,
            username TEXT, password_hash TEXT, role TEXT, is_active INTEGER, created_at TEXT);
        CREATE TABLE payment_qr(pay_id INTEGER, payment_code TEXT, created_at TEXT,
            sepay_transaction_id TEXT, sepay_reference_code TEXT, received_amount NUMERIC,
            received_account_number TEXT, received_at TEXT);
        CREATE TABLE sepay_webhook_events(id INTEGER PRIMARY KEY, transaction_id TEXT, gateway TEXT,
            account_number TEXT, payment_code TEXT, transfer_type TEXT, transfer_amount NUMERIC,
            reference_code TEXT, transaction_date TEXT, pay_id INTEGER, processing_result TEXT,
            raw_payload TEXT, received_at TEXT, processed_at TEXT);
    """)
    snapshot = json.dumps([{
        "ngay": "2028-06-01", "mua_cao_diem_id": 1, "he_so_gia": 0.2,
        "gia_co_ban": 100, "tien_dem": 100, "phi_mua_cao_diem": 20,
    }])
    old.executescript("""
        INSERT INTO loaiphong VALUES (1,'Standard',100,2);
        INSERT INTO phong VALUES (1,'101',1,'SAN_SANG');
        INSERT INTO khach VALUES (1,'Khách cũ','123456789','0900000001');
        INSERT INTO muacaodiem VALUES (1,'2028-06-01','2028-06-05');
        INSERT INTO phong_muacaodiem VALUES (1,1,0.2);
        INSERT INTO dichvu VALUES (1,'Dịch vụ cũ',10,1,'TUY_CHON','KHAC','lần',1,1,1);
        INSERT INTO users VALUES (1,NULL,'Quản trị cũ','admin_old','hash-admin','ADMIN',1,'2026-01-01 00:00:00');
        INSERT INTO users VALUES (2,1,'Khách cũ','customer_old','hash-customer','CUSTOMER',1,'2026-01-01 00:00:00');
    """)
    old.execute("""INSERT INTO booking VALUES (1,1,1,'2028-06-01','2028-06-02','DA_XAC_NHAN',100,20,1,?)""", (snapshot,))
    old.execute("""INSERT INTO pay VALUES (1,1,1,'2026-12-01 10:00:00',130,'CHUYEN_KHOAN','CHO_THANH_TOAN',100,20,1,?)""", (snapshot,))
    old.execute("INSERT INTO hoadon VALUES (1,1,100,20,10,130,'2026-12-01 10:00:00')")
    old.execute("""INSERT INTO payment_qr VALUES (1,'HTL00000001','2026-12-01 10:00:00',
        'SEPAY-OLD-1','REF-OLD-1',130,'123456789','2026-12-01 10:01:00')""")
    old.execute("""INSERT INTO sepay_webhook_events VALUES (1,'SEPAY-OLD-1','BANK','123456789',
        'HTL00000001','in',130,'REF-OLD-1','2026-12-01 10:01:00',1,'PAID','{}',
        '2026-12-01 10:00:00','2026-12-01 10:01:00')""")
    old.commit()
    old.close()

    database.initialize_database()
    migrated = sqlite3.connect(path)
    migrated.row_factory = sqlite3.Row
    try:
        tables = {row[0] for row in migrated.execute(
            "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
        )}
        assert tables == {"loaiphong", "phong", "khach", "muacaodiem", "booking", "dichvu", "pay", "hoadon"}
        assert migrated.execute("SELECT COUNT(*) FROM booking").fetchone()[0] == 1
        assert migrated.execute("SELECT COUNT(*) FROM dichvu").fetchone()[0] == 1
        assert migrated.execute("SELECT COUNT(*) FROM pay").fetchone()[0] == 1
        assert migrated.execute("SELECT COUNT(*) FROM hoadon").fetchone()[0] == 1
        assert migrated.execute("SELECT payment_code,sepay_transaction_id FROM pay WHERE id=1").fetchone()[:] == (
            "HTL00000001", "SEPAY-OLD-1"
        )
        users = {row["username"]: row for row in migrated.execute(
            "SELECT id AS khach_id,username,role,auth_id,password_hash FROM khach WHERE username IS NOT NULL"
        )}
        assert users["admin_old"]["role"] == "ADMIN"
        assert users["admin_old"]["auth_id"] == 1
        assert users["customer_old"]["role"] == "CUSTOMER"
        assert users["customer_old"]["auth_id"] == 2
        assert users["customer_old"]["khach_id"] == 1
        assert migrated.execute("PRAGMA foreign_key_check").fetchall() == []
    finally:
        migrated.close()

    backup = sqlite3.connect(str(path) + ".pre_8_tables.bak")
    try:
        old_tables = {row[0] for row in backup.execute(
            "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
        )}
        assert len(old_tables) == 12
        assert backup.execute("SELECT COUNT(*) FROM sepay_webhook_events").fetchone()[0] == 1
    finally:
        backup.close()

    sidecar = tmp_path / "sepay_webhook_events.json"
    assert sidecar.exists()
    events = json.loads(sidecar.read_text(encoding="utf-8"))
    assert len(events) == 1 and events[0]["transaction_id"] == "SEPAY-OLD-1"


def test_sepay_webhook_commit_then_sidecar_failure_recovers_without_double_payment(monkeypatch, tmp_path):
    import hashlib
    import hmac
    import time
    from fastapi.testclient import TestClient
    from api.database import get_db
    from api.routers import payment_gateway, sepay_event_store

    path = fresh_db(monkeypatch, tmp_path)
    monkeypatch.setattr(sepay_event_store, "EVENTS_PATH", tmp_path / "sepay_events.json")
    secret = "acceptance-test-secret"
    monkeypatch.setenv("SEPAY_WEBHOOK_AUTH_MODE", "HMAC_SHA256")
    monkeypatch.setenv("SEPAY_WEBHOOK_SECRET", secret)
    monkeypatch.delenv("SEPAY_WEBHOOK_ACCOUNT_NUMBER", raising=False)
    monkeypatch.delenv("PAYMENT_BANK_ACCOUNT", raising=False)

    import api.main as api_main

    def override_db():
        connection = database.get_connection()
        try:
            yield connection
        finally:
            connection.close()

    api_main.app.dependency_overrides[get_db] = override_db
    original_update = payment_gateway.update_event
    failed_once = {"value": False}

    def fail_once(event_id, **changes):
        if not failed_once["value"]:
            failed_once["value"] = True
            raise OSError("simulated process interruption after DB commit")
        return original_update(event_id, **changes)

    monkeypatch.setattr(payment_gateway, "update_event", fail_once)
    payload = {
        "id": "SEPAY-ACCEPTANCE-001",
        "transferType": "in",
        "transferAmount": 500000,
        "content": "Thanh toan HTL00000015",
        "accountNumber": "",
        "gateway": "TEST BANK",
        "referenceCode": "REF-ACCEPTANCE-001",
        "transactionDate": "2026-12-17 09:00:00",
    }
    raw = json.dumps(payload, separators=(",", ":")).encode("utf-8")
    timestamp = str(int(time.time()))
    signature = "sha256=" + hmac.new(
        secret.encode("utf-8"), timestamp.encode("ascii") + b"." + raw, hashlib.sha256
    ).hexdigest()
    headers = {"X-SePay-Timestamp": timestamp, "X-SePay-Signature": signature}

    try:
        with TestClient(api_main.app) as client:
            first = client.post("/api/webhooks/sepay", content=raw, headers=headers)
            assert first.status_code == 500  # DB commit succeeded; audit JSON update was interrupted.

            ledger = database.get_connection()
            cursor = ledger.cursor(dictionary=True)
            try:
                cursor.execute("SELECT status,sepay_transaction_id,received_amount FROM pay WHERE id=15")
                paid = cursor.fetchone()
                assert paid == {
                    "status": "THANH_CONG",
                    "sepay_transaction_id": "SEPAY-ACCEPTANCE-001",
                    "received_amount": 500000,
                }
            finally:
                cursor.close()
                ledger.close()

            second = client.post("/api/webhooks/sepay", content=raw, headers=headers)
            assert second.status_code == 200
            assert second.json()["result"] == "DUPLICATE_ALREADY_APPLIED"

            third = client.post("/api/webhooks/sepay", content=raw, headers=headers)
            assert third.status_code == 200
            assert third.json()["duplicate"] is True

        events = sepay_event_store.list_events()
        assert len(events) == 1
        assert events[0]["processing_result"] == "DUPLICATE_ALREADY_APPLIED"
        check = sqlite3.connect(path)
        try:
            assert check.execute(
                "SELECT COUNT(*) FROM pay WHERE sepay_transaction_id='SEPAY-ACCEPTANCE-001'"
            ).fetchone()[0] == 1
        finally:
            check.close()
    finally:
        api_main.app.dependency_overrides.pop(get_db, None)


def test_admin_can_check_out_early_and_refund_fields_remain_immutable(monkeypatch, tmp_path):
    fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        # A Booking scheduled far in the future can still be checked in and checked out early.
        room_id, customer_id = get_room_and_customer(cursor)
        booking_id = create_booking(cursor, room_id, customer_id, "2099-02-10", "2099-02-12")
        callproc(cursor, "sp_xac_nhan_booking", [booking_id])
        callproc(cursor, "sp_nhan_phong", [booking_id])

        # Exercise the same API handler used by the Admin check-out button.
        from api.routers.bookings import check_out_booking
        api_result = check_out_booking(booking_id, db=conn)
        assert api_result["trang_thai"] == "HOAN_THANH"
        completed = api_result["booking"]
        assert completed["trang_thai"] == "HOAN_THANH"
        assert completed["ngay_tra"] == "2099-02-12"  # scheduled date remains unchanged
        assert completed["ngay_thuc_tra"]  # actual checkout timestamp was recorded

        cursor.execute("SELECT trang_thai FROM phong WHERE id=%s", (room_id,))
        assert cursor.fetchone()["trang_thai"] == "SAN_SANG"

        callproc(cursor, "sp_hoan_tien", [1, "Lý do đã xác nhận"])
        with pytest.raises(sqlite3.IntegrityError, match="Ly do hoan tien da ghi"):
            cursor.execute("UPDATE pay SET ly_do_hoan_tien='Sửa lý do sau hoàn' WHERE id=1")
        conn.rollback()

        with pytest.raises(sqlite3.IntegrityError, match="Ngay hoan tien"):
            cursor.execute("UPDATE pay SET ngay_hoan_tien='2026-01-01 00:00:00' WHERE id=1")
        conn.rollback()

        # An old refund has no known refund date. Do not let a random historic date be fabricated.
        with pytest.raises(sqlite3.IntegrityError, match="Ngay hoan tien"):
            cursor.execute("UPDATE pay SET ngay_hoan_tien='2026-01-01 00:00:00' WHERE id=11")
        conn.rollback()
    finally:
        cursor.close()
        conn.close()

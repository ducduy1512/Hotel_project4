from __future__ import annotations

import sqlite3

import pytest

import database


def _fresh_db(monkeypatch, tmp_path):
    path = tmp_path / "hotel_financial_integrity.db"
    monkeypatch.setattr(database, "DB_PATH", path)
    database._initialized_path.discard(str(path.resolve()))
    database.initialize_database()
    return path


def _call(cursor, name, args):
    cursor.callproc(name, args)
    results = cursor.stored_results()
    try:
        return [result.fetchall() for result in results]
    finally:
        for result in results:
            result.close()


def test_full_refund_records_event_date_reason_and_is_not_double_counted(monkeypatch, tmp_path):
    _fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT so_tien, status, ngay_thanh_toan FROM pay WHERE id=1")
        before = cursor.fetchone()
        assert before["status"] == "THANH_CONG"
        refund_amount = before["so_tien"]

        _call(cursor, "sp_hoan_tien", [1, "Khách yêu cầu hoàn toàn bộ giao dịch"])

        cursor.execute("SELECT status, ngay_hoan_tien, ly_do_hoan_tien FROM pay WHERE id=1")
        refunded = cursor.fetchone()
        assert refunded["status"] == "HOAN_TIEN"
        assert refunded["ngay_hoan_tien"] is not None
        assert refunded["ly_do_hoan_tien"] == "Khách yêu cầu hoàn toàn bộ giao dịch"

        payment_day = str(before["ngay_thanh_toan"])[:10]
        refund_day = str(refunded["ngay_hoan_tien"])[:10]
        receipt_sets = _call(cursor, "sp_thong_ke_doanh_thu", [payment_day, payment_day])
        receipt_summary = receipt_sets[0][0]
        assert receipt_summary["tong_tien_thanh_cong"] >= refund_amount
        assert receipt_summary["tong_tien_hoan"] == (refund_amount if refund_day == payment_day else 0)
        assert receipt_summary["doanh_thu_thuc_thu"] == (
            receipt_summary["tong_tien_thanh_cong"] - receipt_summary["tong_tien_hoan"]
        )

        if refund_day != payment_day:
            refund_sets = _call(cursor, "sp_thong_ke_doanh_thu", [refund_day, refund_day])
            refund_summary = refund_sets[0][0]
            assert refund_summary["tong_tien_hoan"] == refund_amount
            assert refund_summary["doanh_thu_thuc_thu"] <= 0

        # The immutable invoice remains as the historical amount billed, while
        # the customer-level net cash position of a fully-refunded Pay is zero.
        cursor.execute("SELECT tien_thuc_thu FROM v_chi_tiet_booking WHERE booking_id=1")
        assert cursor.fetchone()["tien_thuc_thu"] == 0

        with pytest.raises(sqlite3.IntegrityError, match="Chi hoan tien"):
            _call(cursor, "sp_hoan_tien", [1, "Hoàn lần hai"])
    finally:
        cursor.close()
        conn.close()


def test_existing_database_refreshes_reporting_views_without_adding_tables(monkeypatch, tmp_path):
    path = _fresh_db(monkeypatch, tmp_path)
    raw = sqlite3.connect(path)
    try:
        # Simulate a prior application version whose view used the old double-subtraction formula.
        raw.executescript("""
            DROP VIEW v_doanh_thu_theo_thang;
            CREATE VIEW v_doanh_thu_theo_thang AS
            SELECT 2026 AS nam, 11 AS thang,
                   SUM(CASE WHEN status='THANH_CONG' THEN so_tien
                            WHEN status='HOAN_TIEN' THEN -so_tien ELSE 0 END) AS doanh_thu_thuc_thu
            FROM pay;
        """)
        raw.commit()
    finally:
        raw.close()

    database._initialized_path.discard(str(path.resolve()))
    database.initialize_database()

    raw = sqlite3.connect(path)
    try:
        sql = raw.execute("SELECT sql FROM sqlite_master WHERE type='view' AND name='v_doanh_thu_theo_thang'").fetchone()[0]
        assert "THEN -py.so_tien" not in sql
        tables = {row[0] for row in raw.execute(
            "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
        )}
        assert tables == {"loaiphong", "phong", "khach", "muacaodiem", "booking", "dichvu", "pay", "hoadon"}
        assert raw.execute("PRAGMA foreign_key_check").fetchall() == []
    finally:
        raw.close()


def test_booking_overlap_is_rejected_by_database_trigger(monkeypatch, tmp_path):
    _fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id FROM phong WHERE trang_thai='SAN_SANG' ORDER BY id LIMIT 1")
        room_id = cursor.fetchone()["id"]
        cursor.execute("SELECT id FROM khach WHERE role='CUSTOMER' ORDER BY id LIMIT 1")
        customer_id = cursor.fetchone()["id"]

        cursor.execute("""INSERT INTO booking
            (phong_id, khach_id, ngay_nhan, ngay_tra, trang_thai)
            VALUES (%s,%s,'2028-01-10','2028-01-13','CHO_XAC_NHAN')""",
            (room_id, customer_id))
        conn.commit()

        with pytest.raises(sqlite3.IntegrityError, match="Booking trung"):
            cursor.execute("""INSERT INTO booking
                (phong_id, khach_id, ngay_nhan, ngay_tra, trang_thai)
                VALUES (%s,%s,'2028-01-12','2028-01-14','CHO_XAC_NHAN')""",
                (room_id, customer_id))
        conn.rollback()
    finally:
        cursor.close()
        conn.close()


def test_mysql_deployment_script_keeps_exactly_eight_tables_and_correct_refund_formula():
    from pathlib import Path

    project = Path(database.__file__).resolve().parent
    sql = (project / "hotel_management_8_tables.sql").read_text(encoding="utf-8")
    table_ddl = [line for line in sql.splitlines() if line.strip().upper().startswith("CREATE TABLE")]
    assert len(table_ddl) == 8
    assert "THEN -py.so_tien" not in sql
    assert "THEN -so_tien" not in sql
    assert "THEN py.so_tien ELSE 0 END" in sql
    # Revenue is dated at manual confirmation of receipt, not at pending-Pay creation.
    assert "SET status = 'THANH_CONG', ngay_thanh_toan = CURRENT_TIMESTAMP" in sql
    assert "NEW.ngay_thanh_toan BETWEEN DATE_SUB(CURRENT_TIMESTAMP, INTERVAL 10 SECOND)" in sql
    sqlite_triggers = (project / "sqlite_database" / "triggers.sql").read_text(encoding="utf-8")
    assert "NEW.status='THANH_CONG'" in sqlite_triggers
    assert "julianday(NEW.ngay_thanh_toan) BETWEEN julianday('now','-10 seconds')" in sqlite_triggers

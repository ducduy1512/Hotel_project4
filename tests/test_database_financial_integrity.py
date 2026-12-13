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


def test_full_refund_is_reported_separately_and_never_subtracted_twice(monkeypatch, tmp_path):
    _fresh_db(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT so_tien, status FROM pay WHERE id=1")
        before = cursor.fetchone()
        assert before["status"] == "THANH_CONG"
        refund_amount = before["so_tien"]

        _call(cursor, "sp_hoan_tien", [1])

        cursor.execute("SELECT status FROM pay WHERE id=1")
        assert cursor.fetchone()["status"] == "HOAN_TIEN"

        summary_sets = _call(cursor, "sp_thong_ke_doanh_thu", ["2026-11-10", "2026-11-10"])
        summary = summary_sets[0][0]
        assert summary["tong_tien_hoan"] == refund_amount
        assert summary["doanh_thu_thuc_thu"] == 1_150_000
        assert summary["doanh_thu_thuc_thu"] >= 0

        method_rows = summary_sets[1]
        assert all(row["doanh_thu_thuc_thu"] >= 0 for row in method_rows)

        cursor.execute("""SELECT SUM(CASE WHEN status='THANH_CONG' THEN so_tien ELSE 0 END)
                           AS doanh_thu, SUM(CASE WHEN status='HOAN_TIEN' THEN so_tien ELSE 0 END)
                           AS tien_hoan FROM pay
                           WHERE ngay_thanh_toan >= '2026-11-10'
                             AND ngay_thanh_toan < '2026-11-11'""")
        totals = cursor.fetchone()
        assert totals["doanh_thu"] == summary["doanh_thu_thuc_thu"]
        assert totals["tien_hoan"] == summary["tong_tien_hoan"]

        cursor.execute("SELECT tien_thuc_thu FROM v_chi_tiet_booking WHERE booking_id=1")
        assert cursor.fetchone()["tien_thuc_thu"] == 0

        with pytest.raises(sqlite3.IntegrityError, match="Chi hoan tien"):
            _call(cursor, "sp_hoan_tien", [1])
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

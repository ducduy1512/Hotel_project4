from datetime import date
import sqlite3

import database
from api.routers.reports import get_revenue_details, get_revenue_statistics


def test_revenue_report_returns_invoice_style_payment_details(monkeypatch, tmp_path):
    db_path = tmp_path / "hotel_revenue_report.db"
    monkeypatch.setattr(database, "DB_PATH", db_path)
    database._initialized_path.discard(str(db_path.resolve()))
    database.initialize_database()

    conn = database.get_connection()
    try:
        rows = get_revenue_details(conn, date(2026, 11, 1), date(2026, 11, 30))
        row = next(item for item in rows if item["pay_id"] == 7)

        assert row["ten_khach_hang"] == "Dang Quoc Bao"
        assert row["hoa_don_id"] == 7
        assert row["so_phong"] == "401"
        assert row["ngay_dat"]
        assert row["ngay_nhan"] == "2026-12-21"
        assert row["ngay_thanh_toan"].startswith("2026-11-13")
        assert row["ngay_tra"] == "2026-12-24"
        assert row["phuong_thuc_thanh_toan"] == "CHUYEN_KHOAN"
        assert row["tien_phong"] == 4_500_000
        assert row["tien_phu_phi_mua_cao_diem"] == 2_700_000
        assert row["tien_dich_vu"] == 200_000
        assert row["tong_tien"] == 7_400_000
        assert row["trang_thai_thanh_toan"] == "THANH_CONG"

        # Exercise the full endpoint function: summary and invoice-detail rows
        # must be returned together for the frontend.
        payload = get_revenue_statistics(
            tu_ngay=date(2026, 11, 1),
            den_ngay=date(2026, 11, 30),
            db=conn,
        )
        assert payload["total_details"] == len(payload["details"])
        assert any(item["pay_id"] == 7 for item in payload["details"])
    finally:
        conn.close()


def test_existing_eight_table_database_gets_additive_ngay_dat_column(monkeypatch, tmp_path):
    path = tmp_path / "old_eight_table.db"
    raw = sqlite3.connect(path)
    for table in ("loaiphong", "phong", "khach", "muacaodiem", "booking", "dichvu", "pay", "hoadon"):
        if table == "booking":
            raw.execute("CREATE TABLE booking (id INTEGER PRIMARY KEY, ngay_nhan TEXT, ngay_tra TEXT)")
        elif table == "pay":
            raw.execute("CREATE TABLE pay (id INTEGER PRIMARY KEY, ngay_thanh_toan TEXT)")
        else:
            raw.execute(f'CREATE TABLE "{table}" (id INTEGER PRIMARY KEY)')
    raw.execute("INSERT INTO booking(id, ngay_nhan, ngay_tra) VALUES (1, '2027-01-10', '2027-01-11')")
    raw.commit()
    raw.close()

    monkeypatch.setattr(database, "DB_PATH", path)
    database._initialized_path.discard(str(path.resolve()))
    database.initialize_database()

    check = sqlite3.connect(path)
    columns = {row[1] for row in check.execute("PRAGMA table_info(booking)")}
    assert "ngay_dat" in columns
    assert check.execute("SELECT COUNT(*) FROM booking").fetchone()[0] == 1
    table_count = check.execute("SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'").fetchone()[0]
    assert table_count == 8
    assert check.execute("SELECT ngay_dat FROM booking WHERE id=1").fetchone()[0] is None
    check.close()


def test_new_booking_saves_actual_booking_creation_timestamp(monkeypatch, tmp_path):
    db_path = tmp_path / "hotel_new_booking_date.db"
    monkeypatch.setattr(database, "DB_PATH", db_path)
    database._initialized_path.discard(str(db_path.resolve()))
    database.initialize_database()

    conn = database.get_connection()
    try:
        cursor = conn.cursor(dictionary=True)
        cursor.callproc("sp_tao_booking", [12, 1, date(2027, 1, 10), date(2027, 1, 11)])
        result_sets = cursor.stored_results()
        try:
            created = result_sets[0].fetchone()
        finally:
            for result in result_sets:
                result.close()
        booking_id = created["booking_id"]
        cursor.execute("SELECT ngay_dat FROM booking WHERE id=%s", (booking_id,))
        saved = cursor.fetchone()
        assert saved["ngay_dat"]
        assert len(str(saved["ngay_dat"])) >= 10
    finally:
        conn.close()

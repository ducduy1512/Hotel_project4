from __future__ import annotations

import sqlite3

import pytest

import database


def _fresh_database(monkeypatch, tmp_path):
    db_path = tmp_path / "hotel_test.db"
    monkeypatch.setattr(database, "DB_PATH", db_path)
    database._initialized_path.discard(str(db_path.resolve()))
    database.initialize_database()
    return db_path


def test_database_initializes_schema_seed_and_integrity(monkeypatch, tmp_path):
    db_path = _fresh_database(monkeypatch, tmp_path)
    conn = sqlite3.connect(db_path)
    try:
        tables = {row[0] for row in conn.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        views = {row[0] for row in conn.execute("SELECT name FROM sqlite_master WHERE type='view'")}
        triggers = {row[0] for row in conn.execute("SELECT name FROM sqlite_master WHERE type='trigger'")}
        expected_tables = {
            "booking", "dichvu", "hoadon", "khach", "loaiphong", "muacaodiem", "pay", "phong",
        }
        assert tables - {"sqlite_sequence"} == expected_tables
        assert {"users", "payment_qr", "phong_muacaodiem"}.issubset(views)
        assert len(views) == 13
        assert len(triggers) == 21
        assert conn.execute("SELECT COUNT(*) FROM booking").fetchone()[0] == 27
        assert conn.execute("SELECT COUNT(*) FROM dichvu").fetchone()[0] == 184
        assert conn.execute("PRAGMA foreign_key_check").fetchall() == []
    finally:
        conn.close()


def test_database_does_not_overwrite_existing_user_data(monkeypatch, tmp_path):
    db_path = _fresh_database(monkeypatch, tmp_path)
    conn = sqlite3.connect(db_path)
    try:
        conn.execute("UPDATE khach SET ho_ten='SQLite Keep Test' WHERE id=1")
        conn.commit()
    finally:
        conn.close()

    # Simulate a new application process using the same existing DB file.
    database._initialized_path.discard(str(db_path.resolve()))
    database.initialize_database()
    conn = sqlite3.connect(db_path)
    try:
        name = conn.execute("SELECT ho_ten FROM khach WHERE id=1").fetchone()[0]
        assert name == "SQLite Keep Test"
    finally:
        conn.close()


def test_business_flow_create_booking_payment_invoice(monkeypatch, tmp_path):
    db_path = _fresh_database(monkeypatch, tmp_path)
    conn = database.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT id FROM phong WHERE trang_thai='SAN_SANG' ORDER BY id LIMIT 1")
        room_id = cursor.fetchone()["id"]
        cursor.execute("SELECT id FROM khach WHERE role <> 'ADMIN' ORDER BY id LIMIT 1")
        customer_id = cursor.fetchone()["id"]

        cursor.callproc("sp_tao_booking", [room_id, customer_id, "2027-02-10", "2027-02-12"])
        created = []
        for result in cursor.stored_results():
            created.extend(result.fetchall())
            result.close()
        booking_id = created[0]["booking_id"]

        # Direct SQL must not be able to create a Pay whose amount differs
        # from the server-side room + peak-fee + service calculation.
        with pytest.raises(sqlite3.IntegrityError, match="So tien Pay phai bang"):
            cursor.execute(
                """INSERT INTO pay
                   (booking_id,khach_id,so_tien,method,status,tien_phong_ap_dung,
                    tien_phu_phi_mua_cao_diem,ap_dung_mua_cao_diem,chi_tiet_mua_cao_diem)
                   SELECT b.id,b.khach_id,
                          b.tien_phong_du_kien+b.tien_phu_phi_mua_cao_diem+
                          COALESCE((SELECT SUM(d.don_gia*d.so_luong) FROM dichvu d WHERE d.booking_id=b.id),0)+1,
                          'CHUYEN_KHOAN','CHO_THANH_TOAN',b.tien_phong_du_kien,
                          b.tien_phu_phi_mua_cao_diem,b.ap_dung_mua_cao_diem,b.chi_tiet_mua_cao_diem
                   FROM booking b WHERE b.id=?""",
                (booking_id,),
            )

        cursor.callproc("sp_tinh_tien_va_tao_hoa_don", [booking_id, "CHUYEN_KHOAN"])
        created_payment = []
        for result in cursor.stored_results():
            created_payment.extend(result.fetchall())
            result.close()
        assert created_payment[0]["pay_id"] > 0

        pay_id = created_payment[0]["pay_id"]
        cursor.execute("SELECT tong_tien FROM hoadon WHERE pay_id=?", (pay_id,))
        invoice = cursor.fetchone()
        assert invoice is not None

        cursor.execute("UPDATE pay SET status='THANH_CONG', ngay_thanh_toan=CURRENT_TIMESTAMP WHERE id=?", (pay_id,))
        conn.commit()
        cursor.execute("SELECT trang_thai FROM booking WHERE id=?", (booking_id,))
        assert cursor.fetchone()["trang_thai"] == "DA_XAC_NHAN"

        # A Pay created earlier as CHO_THANH_TOAN must move its cash-in date
        # to the later Admin confirmation time, not remain on the request date.
        cursor.callproc("sp_tao_booking", [room_id, customer_id, "2027-02-20", "2027-02-22"])
        second_booking_rows = []
        for result in cursor.stored_results():
            second_booking_rows.extend(result.fetchall())
            result.close()
        second_booking_id = second_booking_rows[0]["booking_id"]
        cursor.execute(
            """INSERT INTO pay
               (booking_id,khach_id,ngay_thanh_toan,so_tien,method,status,
                tien_phong_ap_dung,tien_phu_phi_mua_cao_diem,ap_dung_mua_cao_diem,chi_tiet_mua_cao_diem)
               SELECT b.id,b.khach_id,'2020-01-01 00:00:00',
                      b.tien_phong_du_kien+b.tien_phu_phi_mua_cao_diem+
                      COALESCE((SELECT SUM(d.don_gia*d.so_luong) FROM dichvu d WHERE d.booking_id=b.id),0),
                      'CHUYEN_KHOAN','CHO_THANH_TOAN',b.tien_phong_du_kien,
                      b.tien_phu_phi_mua_cao_diem,b.ap_dung_mua_cao_diem,b.chi_tiet_mua_cao_diem
               FROM booking b WHERE b.id=?""",
            (second_booking_id,),
        )
        second_pay_id = cursor.lastrowid
        cursor.execute(
            """INSERT INTO hoadon(pay_id,tien_phong,tien_phu_phi_mua_cao_diem,tien_dich_vu,tong_tien)
               SELECT py.id,b.tien_phong_du_kien,b.tien_phu_phi_mua_cao_diem,
                      COALESCE((SELECT SUM(d.don_gia*d.so_luong) FROM dichvu d WHERE d.booking_id=b.id),0),
                      py.so_tien
               FROM pay py JOIN booking b ON b.id=py.booking_id WHERE py.id=?""",
            (second_pay_id,),
        )
        cursor.callproc("sp_xac_nhan_thanh_toan", [second_pay_id])
        for result in cursor.stored_results():
            result.fetchall()
            result.close()
        cursor.execute("SELECT ngay_thanh_toan,status FROM pay WHERE id=?", (second_pay_id,))
        confirmed = cursor.fetchone()
        assert confirmed["status"] == "THANH_CONG"
        assert str(confirmed["ngay_thanh_toan"]).startswith(__import__("datetime").date.today().isoformat())
    finally:
        cursor.close()
        conn.close()


def test_compatibility_views_keep_login_and_qr_flows_in_eight_tables(monkeypatch, tmp_path):
    db_path = _fresh_database(monkeypatch, tmp_path)
    conn = sqlite3.connect(db_path)
    try:
        conn.execute(
            "INSERT INTO khach (ho_ten, cccd, sdt) VALUES (?, ?, ?)",
            ("Khách thử đăng ký", "TESTCCCD001", "0900000001"),
        )
        customer_id = conn.execute(
            "SELECT id FROM khach WHERE cccd='TESTCCCD001'"
        ).fetchone()[0]
        conn.execute(
            """INSERT INTO users (username, full_name, password_hash, role, khach_id, is_active)
               VALUES (?, ?, ?, 'CUSTOMER', ?, 1)""",
            ("test_view_user", "Khách thử đăng ký", "hash-for-test", customer_id),
        )
        account = conn.execute(
            "SELECT id, khach_id, role FROM users WHERE username='test_view_user'"
        ).fetchone()
        assert account[0] > 0
        assert account[1:] == (customer_id, "CUSTOMER")

        conn.execute(
            "INSERT INTO payment_qr (pay_id, payment_code) VALUES (15, 'HTL_TEST_15')"
        )
        qr = conn.execute(
            "SELECT payment_code FROM pay WHERE id=15"
        ).fetchone()
        assert qr == ("HTL_TEST_15",)

        # The old junction name is now a read-only view over direct room-season rows.
        direct_count = conn.execute("SELECT COUNT(*) FROM muacaodiem").fetchone()[0]
        view_count = conn.execute("SELECT COUNT(*) FROM phong_muacaodiem").fetchone()[0]
        assert direct_count == view_count == 12

        physical_tables = {
            row[0] for row in conn.execute(
                "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
            )
        }
        assert physical_tables == {
            "loaiphong", "phong", "khach", "muacaodiem",
            "booking", "dichvu", "pay", "hoadon",
        }
    finally:
        conn.close()

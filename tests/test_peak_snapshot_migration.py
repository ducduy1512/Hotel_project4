from __future__ import annotations

import json
import sqlite3
from decimal import Decimal

import database
from data_layer.peak_snapshot_migration import build_peak_snapshot_migration_plan


def _fresh_db(monkeypatch, tmp_path):
    path = tmp_path / "hotel_peak_snapshot.db"
    monkeypatch.setattr(database, "DB_PATH", path)
    database._initialized_path.discard(str(path.resolve()))
    database.initialize_database()
    return path


def _snapshot_total(items, field):
    return sum((Decimal(str(item.get(field) or 0)) for item in items), Decimal("0"))


def test_seed_peak_snapshots_are_canonical_and_accounting_totals_match(monkeypatch, tmp_path):
    path = _fresh_db(monkeypatch, tmp_path)
    conn = sqlite3.connect(path)
    conn.row_factory = sqlite3.Row
    try:
        plan = build_peak_snapshot_migration_plan(conn)
        assert plan.is_empty

        for row in conn.execute(
            "SELECT id, tien_phong_du_kien, tien_phu_phi_mua_cao_diem, "
            "ap_dung_mua_cao_diem, chi_tiet_mua_cao_diem FROM booking"
        ):
            if not row["chi_tiet_mua_cao_diem"]:
                continue
            items = json.loads(row["chi_tiet_mua_cao_diem"])
            assert all("phi_mua_cao_diem" in item for item in items)
            assert _snapshot_total(items, "tien_dem") == Decimal(str(row["tien_phong_du_kien"]))
            assert _snapshot_total(items, "phi_mua_cao_diem") == Decimal(str(row["tien_phu_phi_mua_cao_diem"]))
            if not row["ap_dung_mua_cao_diem"]:
                assert all(Decimal(str(item["he_so_gia"])) == 0 for item in items)
                assert all(Decimal(str(item["phi_mua_cao_diem"])) == 0 for item in items)

        # Historical IDs remain auditable but are not advertised as live source rows.
        booking_7 = json.loads(conn.execute(
            "SELECT chi_tiet_mua_cao_diem FROM booking WHERE id=7"
        ).fetchone()[0])
        assert booking_7[0]["mua_cao_diem_id"] is None
        assert booking_7[0]["mua_cao_diem_id_lich_su"] == 4
        assert booking_7[0]["he_so_gia"] == 0.6
        assert booking_7[0]["phi_mua_cao_diem"] == 900000
    finally:
        conn.close()


def test_existing_sqlite_database_is_migrated_with_backup_and_no_money_change(monkeypatch, tmp_path):
    path = _fresh_db(monkeypatch, tmp_path)
    conn = sqlite3.connect(path)
    try:
        before = conn.execute(
            """SELECT b.tien_phong_du_kien, b.tien_phu_phi_mua_cao_diem,
                      py.so_tien, py.tien_phong_ap_dung, py.tien_phu_phi_mua_cao_diem,
                      h.tong_tien
               FROM booking b JOIN pay py ON py.booking_id=b.id
               JOIN hoadon h ON h.pay_id=py.id WHERE b.id=1 ORDER BY py.id LIMIT 1"""
        ).fetchone()
        old_json = json.loads(conn.execute(
            "SELECT chi_tiet_mua_cao_diem FROM booking WHERE id=1"
        ).fetchone()[0])
        # Simulate a pre-normalization snapshot: old 1.00 multiplier, no explicit fee.
        for item in old_json:
            item["he_so_gia"] = 1.0
            item.pop("phi_mua_cao_diem", None)
        old_snapshot = json.dumps(old_json, ensure_ascii=False)
        conn.execute("DROP TRIGGER IF EXISTS trg_booking_bu_validate")
        conn.execute("DROP TRIGGER IF EXISTS trg_pay_bu_validate")
        conn.execute("UPDATE booking SET chi_tiet_mua_cao_diem=? WHERE id=1", (old_snapshot,))
        conn.execute("UPDATE pay SET chi_tiet_mua_cao_diem=? WHERE id=1", (old_snapshot,))
        conn.commit()
    finally:
        conn.close()

    # Simulate the next application start with an existing local database.
    database._initialized_path.discard(str(path.resolve()))
    database.initialize_database()

    backups = list(tmp_path.glob("hotel_peak_snapshot.db.pre_finance_upgrade_*.bak"))
    assert backups, "Migration must make a safety backup before changing an existing DB"

    conn = sqlite3.connect(path)
    conn.row_factory = sqlite3.Row
    try:
        booking_json = json.loads(conn.execute(
            "SELECT chi_tiet_mua_cao_diem FROM booking WHERE id=1"
        ).fetchone()[0])
        pay_json = json.loads(conn.execute(
            "SELECT chi_tiet_mua_cao_diem FROM pay WHERE id=1"
        ).fetchone()[0])
        assert booking_json == pay_json
        assert all(item["he_so_gia"] == 0 for item in booking_json)
        assert all(item["phi_mua_cao_diem"] == 0 for item in booking_json)

        after = conn.execute(
            """SELECT b.tien_phong_du_kien, b.tien_phu_phi_mua_cao_diem,
                      py.so_tien, py.tien_phong_ap_dung, py.tien_phu_phi_mua_cao_diem,
                      h.tong_tien
               FROM booking b JOIN pay py ON py.booking_id=b.id
               JOIN hoadon h ON h.pay_id=py.id WHERE b.id=1 ORDER BY py.id LIMIT 1"""
        ).fetchone()
        assert tuple(after) == before
        assert conn.execute("PRAGMA foreign_key_check").fetchall() == []
        trigger_names = {r[0] for r in conn.execute(
            "SELECT name FROM sqlite_master WHERE type='trigger'"
        )}
        assert "trg_booking_bu_validate" in trigger_names
        assert "trg_pay_bu_validate" in trigger_names
    finally:
        conn.close()

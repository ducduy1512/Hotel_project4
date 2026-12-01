"""One-time migration from the previous 12-table SQLite layout to the 8-table ERD."""
from __future__ import annotations

import json
import os
import shutil
import sqlite3
from datetime import datetime
from pathlib import Path
from typing import Any

CORE_TABLES = {"loaiphong", "phong", "khach", "muacaodiem", "booking", "dichvu", "pay", "hoadon"}
LEGACY_ONLY_TABLES = {"users", "payment_qr", "sepay_webhook_events", "phong_muacaodiem"}


def _rows(conn: sqlite3.Connection, table: str) -> list[dict[str, Any]]:
    names = {r[0] for r in conn.execute("SELECT name FROM sqlite_master WHERE type='table'")}
    if table not in names:
        return []
    return [dict(row) for row in conn.execute(f'SELECT * FROM "{table}"')]


def _insert_many(conn: sqlite3.Connection, table: str, columns: list[str], rows: list[dict[str, Any]]) -> None:
    if not rows:
        return
    placeholders = ",".join("?" for _ in columns)
    col_sql = ",".join(f'"{c}"' for c in columns)
    sql = f'INSERT INTO "{table}" ({col_sql}) VALUES ({placeholders})'
    conn.executemany(sql, [tuple(row.get(c) for c in columns) for row in rows])


def migrate_legacy_database(db_path: str | Path, schema_path: str | Path,
                             views_path: str | Path, triggers_path: str | Path) -> bool:
    """Migrate an existing 12-table database in place, preserving business data.

    A timestamp-independent backup is written only once next to the original DB.
    Returns False when the database already has the new 8-table shape.
    """
    db_path = Path(db_path)
    conn = sqlite3.connect(db_path, timeout=30)
    conn.row_factory = sqlite3.Row
    try:
        table_names = {r[0] for r in conn.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        if not CORE_TABLES.issubset(table_names):
            return False
        if not (table_names & LEGACY_ONLY_TABLES):
            return False
        # Use SQLite's backup API so a live WAL database is captured consistently.
        backup_path = db_path.with_suffix(db_path.suffix + ".pre_8_tables.bak")
        if not backup_path.exists():
            backup_conn = sqlite3.connect(backup_path)
            conn.backup(backup_conn)
            backup_conn.close()
        old = {name: _rows(conn, name) for name in CORE_TABLES | LEGACY_ONLY_TABLES}
    finally:
        conn.close()

    temp_path = db_path.with_suffix(db_path.suffix + ".8tables.tmp")
    if temp_path.exists():
        temp_path.unlink()
    new = sqlite3.connect(temp_path, timeout=30)
    new.row_factory = sqlite3.Row
    events: list[dict[str, Any]] = []
    try:
        new.execute("PRAGMA foreign_keys=OFF")
        new.executescript(Path(schema_path).read_text(encoding="utf-8"))

        _insert_many(new, "loaiphong", ["id", "ten", "gia_co_ban", "suc_chua"], old["loaiphong"])
        _insert_many(new, "phong", ["id", "so_phong", "loai_phong_id", "trang_thai"], old["phong"])

        customers = old["khach"]
        customer_by_id = {int(row["id"]): row for row in customers}
        migration_time = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
        _insert_many(new, "khach", ["id", "ho_ten", "cccd", "sdt", "auth_id", "username",
                                         "password_hash", "role", "is_active", "created_at"],
                     [{**row, "auth_id": None, "username": None, "password_hash": None,
                       "role": "CUSTOMER", "is_active": 1,
                       "created_at": row.get("created_at") or migration_time}
                      for row in customers])

        # Merge user credentials into their customer row. The admin identity is
        # stored as a system account row (id=0) inside KHACH, not a ninth table.
        for user in sorted(old["users"], key=lambda x: int(x.get("id") or 0)):
            khach_id = user.get("khach_id")
            if khach_id is None:
                new.execute("""INSERT INTO khach
                    (id,ho_ten,cccd,sdt,auth_id,username,password_hash,role,is_active,created_at)
                    VALUES(0,?,NULL,NULL,?,?,?,?,?,?)""",
                    (user.get("full_name") or "Quản trị viên", user.get("id"), user.get("username"),
                     user.get("password_hash"), user.get("role") or "ADMIN",
                     user.get("is_active", 1), user.get("created_at")))
            elif int(khach_id) in customer_by_id:
                new.execute("""UPDATE khach SET auth_id=?,username=?,password_hash=?,role=?,
                    is_active=?,created_at=? WHERE id=?""",
                    (user.get("id"), user.get("username"), user.get("password_hash"),
                     user.get("role") or "CUSTOMER", user.get("is_active", 1),
                     user.get("created_at"), int(khach_id)))

        # Convert the old M:N peak-season mapping into one direct MuaCaoDiem
        # row per room. New IDs are allocated independently so several legacy
        # campaigns cannot collide with IDs auto-generated for earlier rooms.
        old_seasons = {int(row["id"]): row for row in old["muacaodiem"]}
        links_by_season: dict[int, list[dict[str, Any]]] = {}
        for link in old["phong_muacaodiem"]:
            links_by_season.setdefault(int(link["muacaodiem_id"]), []).append(link)

        season_id_map: dict[tuple[int, int], int] = {}
        for season_id in sorted(old_seasons):
            season = old_seasons[season_id]
            # Also accept a partially migrated legacy layout which already has
            # phong_id/he_so_gia columns on MuaCaoDiem.
            if season.get("phong_id") is not None:
                links = [{"phong_id": season["phong_id"],
                          "he_so_phu_thu": season.get("he_so_gia", 0.0)}]
            else:
                links = sorted(links_by_season.get(season_id, []),
                               key=lambda x: int(x["phong_id"]))
            for link in links:
                new.execute("""INSERT INTO muacaodiem(tu_ngay,den_ngay,he_so_gia,phong_id)
                    VALUES(?,?,?,?)""", (season["tu_ngay"], season["den_ngay"],
                    link.get("he_so_gia", link.get("he_so_phu_thu")), link["phong_id"]))
                season_id_map[(season_id, int(link["phong_id"]))] = int(new.execute(
                    "SELECT last_insert_rowid()"
                ).fetchone()[0])

        def remap_peak_snapshot(raw_snapshot, room_id):
            if raw_snapshot is None or room_id is None:
                return raw_snapshot
            try:
                snapshot = json.loads(raw_snapshot) if isinstance(raw_snapshot, str) else raw_snapshot
            except (TypeError, json.JSONDecodeError):
                return raw_snapshot
            if not isinstance(snapshot, list):
                return raw_snapshot
            changed = False
            for night in snapshot:
                if not isinstance(night, dict) or night.get("mua_cao_diem_id") is None:
                    continue
                try:
                    old_id = int(night["mua_cao_diem_id"])
                    mapped_id = season_id_map.get((old_id, int(room_id)))
                except (TypeError, ValueError):
                    mapped_id = None
                if mapped_id is not None:
                    night["mua_cao_diem_id"] = mapped_id
                    changed = True
            return json.dumps(snapshot, ensure_ascii=False) if changed else raw_snapshot

        room_by_booking = {int(row["id"]): int(row["phong_id"]) for row in old["booking"]}
        booking_rows = []
        for row in old["booking"]:
            copied = dict(row)
            copied["chi_tiet_mua_cao_diem"] = remap_peak_snapshot(
                copied.get("chi_tiet_mua_cao_diem"), copied.get("phong_id")
            )
            booking_rows.append(copied)
        _insert_many(new, "booking", ["id", "phong_id", "khach_id", "ngay_nhan", "ngay_tra",
                                            "trang_thai", "tien_phong_du_kien", "tien_phu_phi_mua_cao_diem",
                                            "ap_dung_mua_cao_diem", "chi_tiet_mua_cao_diem"], booking_rows)
        _insert_many(new, "dichvu", ["id", "ten", "don_gia", "so_luong", "loai_dichvu", "nhom_dich_vu",
                                           "don_vi_tinh", "dang_hoat_dong", "phong_id", "booking_id"], old["dichvu"])

        qr_by_pay = {int(row["pay_id"]): row for row in old["payment_qr"]}
        pay_rows = []
        for row in old["pay"]:
            qr = qr_by_pay.get(int(row["id"]))
            pay_rows.append({
                **row,
                "chi_tiet_mua_cao_diem": remap_peak_snapshot(
                    row.get("chi_tiet_mua_cao_diem"), room_by_booking.get(int(row["booking_id"]))
                ),
                "payment_code": qr.get("payment_code") if qr else None,
                "qr_created_at": qr.get("created_at") if qr else None,
                "sepay_transaction_id": qr.get("sepay_transaction_id") if qr else None,
                "sepay_reference_code": qr.get("sepay_reference_code") if qr else None,
                "received_amount": qr.get("received_amount") if qr else None,
                "received_account_number": qr.get("received_account_number") if qr else None,
                "received_at": qr.get("received_at") if qr else None,
            })
        _insert_many(new, "pay", ["id", "booking_id", "khach_id", "ngay_thanh_toan", "so_tien", "method",
                                     "status", "tien_phong_ap_dung", "tien_phu_phi_mua_cao_diem",
                                     "ap_dung_mua_cao_diem", "chi_tiet_mua_cao_diem", "payment_code",
                                     "qr_created_at", "sepay_transaction_id", "sepay_reference_code",
                                     "received_amount", "received_account_number", "received_at"], pay_rows)
        _insert_many(new, "hoadon", ["id", "pay_id", "tien_phong", "tien_phu_phi_mua_cao_diem",
                                          "tien_dich_vu", "tong_tien", "ngay_lap"], old["hoadon"])

        events = []
        for row in old["sepay_webhook_events"]:
            events.append({
                "id": row.get("id"), "transaction_id": row.get("transaction_id"),
                "gateway": row.get("gateway"), "account_number": row.get("account_number"),
                "payment_code": row.get("payment_code"), "transfer_type": row.get("transfer_type"),
                "transfer_amount": row.get("transfer_amount"), "reference_code": row.get("reference_code"),
                "transaction_date": row.get("transaction_date"), "pay_id": row.get("pay_id"),
                "processing_result": row.get("processing_result"), "raw_payload": row.get("raw_payload"),
                "received_at": row.get("received_at"), "processed_at": row.get("processed_at"),
            })

        new.executescript(Path(views_path).read_text(encoding="utf-8"))
        new.executescript(Path(triggers_path).read_text(encoding="utf-8"))
        new.execute("PRAGMA foreign_keys=ON")
        violations = new.execute("PRAGMA foreign_key_check").fetchall()
        if violations:
            raise RuntimeError(f"Migration co loi khoa ngoai: {[tuple(r) for r in violations[:10]]}")
        new.commit()
        new.close()
        os.replace(temp_path, db_path)

        events_path = db_path.parent / "sepay_webhook_events.json"
        if not events_path.exists():
            events_path.write_text(json.dumps(events, ensure_ascii=False, indent=2), encoding="utf-8")
        return True
    except Exception:
        try:
            new.close()
        except Exception:
            pass
        if temp_path.exists():
            temp_path.unlink()
        raise

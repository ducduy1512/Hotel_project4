"""Normalize historical peak-season snapshots without changing accounting totals.

Canonical nightly snapshot fields:
- ngay: ISO date
- mua_cao_diem_id: current source row ID only when it still matches room/date/rate
- mua_cao_diem_id_lich_su: original ID when the old source row no longer matches
- he_so_gia: additive surcharge rate (0.00 when no surcharge applied)
- gia_co_ban / tien_dem: base room amount, excluding the surcharge
- phi_mua_cao_diem: the separately charged nightly surcharge

The persisted Booking/Pay money columns are treated as the accounting source of
truth. This migration validates that the per-night components still add up and
never recomputes or changes Booking, Pay, or invoice totals.
"""
from __future__ import annotations

import json
import sqlite3
from dataclasses import dataclass
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from pathlib import Path
from typing import Any

CENT = Decimal("0.01")
ZERO = Decimal("0.00")


@dataclass(frozen=True)
class SnapshotUpdate:
    table: str
    row_id: int
    json_value: str
    booking_id: int


@dataclass
class SnapshotMigrationPlan:
    updates: list[SnapshotUpdate]
    normalized_nights: int = 0
    legacy_no_peak_nights: int = 0
    stale_source_ids: int = 0

    @property
    def changed_rows(self) -> int:
        return len(self.updates)

    @property
    def is_empty(self) -> bool:
        return not self.updates


def _money(value: Any, *, field: str) -> Decimal:
    try:
        return Decimal(str(value if value is not None else 0)).quantize(
            CENT, rounding=ROUND_HALF_UP
        )
    except (InvalidOperation, TypeError, ValueError) as exc:
        raise ValueError(f"Giá trị {field} không phải số hợp lệ: {value!r}") from exc


def _json_number(value: Decimal) -> int | float:
    value = value.normalize()
    if value == value.to_integral_value():
        return int(value)
    return float(value)


def _snapshot_dump(items: list[dict[str, Any]]) -> str:
    return json.dumps(items, ensure_ascii=False, separators=(",", ":"))


def _load_snapshot(value: Any, *, table: str, row_id: int) -> list[dict[str, Any]] | None:
    if value is None or value == "":
        return None
    try:
        parsed = json.loads(value) if isinstance(value, str) else value
    except (TypeError, ValueError) as exc:
        raise ValueError(f"{table} #{row_id}: JSON snapshot không hợp lệ") from exc
    if parsed is None:
        return None
    if not isinstance(parsed, list) or any(not isinstance(item, dict) for item in parsed):
        raise ValueError(f"{table} #{row_id}: snapshot phải là mảng JSON các object")
    return parsed


def _source_matches(
    source_id: Any,
    room_id: int,
    day: str,
    rate: Decimal,
    peak_rows: dict[int, dict[str, Any]],
) -> bool:
    if source_id is None:
        return False
    try:
        source = peak_rows.get(int(source_id))
    except (TypeError, ValueError):
        return False
    if source is None:
        return False
    try:
        source_rate = _money(source["he_so_gia"], field="muacaodiem.he_so_gia")
    except (KeyError, ValueError):
        return False
    return (
        int(source["phong_id"]) == int(room_id)
        and str(source["tu_ngay"]) <= day <= str(source["den_ngay"])
        and source_rate == rate
    )


def _normalize_snapshot(
    items: list[dict[str, Any]],
    *,
    table: str,
    row_id: int,
    room_id: int,
    applied_flag: bool,
    stored_base: Decimal,
    stored_fee: Decimal,
    peak_rows: dict[int, dict[str, Any]],
) -> tuple[list[dict[str, Any]], dict[str, int]]:
    normalized: list[dict[str, Any]] = []
    stats = {"nights": 0, "legacy_no_peak": 0, "stale_ids": 0}

    for index, source_item in enumerate(items, start=1):
        item = dict(source_item)
        day = str(item.get("ngay") or "")
        if not day:
            raise ValueError(f"{table} #{row_id}, đêm {index}: thiếu ngày")

        base = _money(item.get("gia_co_ban", item.get("tien_dem", 0)), field="gia_co_ban")
        old_nightly_amount = _money(item.get("tien_dem", base), field="tien_dem")
        try:
            rate = Decimal(str(item.get("he_so_gia", 0) or 0))
        except (InvalidOperation, TypeError, ValueError) as exc:
            raise ValueError(f"{table} #{row_id}, đêm {index}: hệ số không hợp lệ") from exc

        source_id = item.get("mua_cao_diem_id")
        explicit_fee = item.get("phi_mua_cao_diem")

        # Older snapshots used a total-price multiplier (for example 1.20)
        # and stored the increased amount in tien_dem. Convert to additive form.
        if explicit_fee is None and rate > Decimal("1.00"):
            fee = max(old_nightly_amount - base, ZERO)
            rate = (fee / base).quantize(Decimal("0.0001"), rounding=ROUND_HALF_UP) if base else ZERO
            item["tien_dem"] = _json_number(base)
        # Older non-peak snapshots used 1.00 as the multiplier. In the current
        # additive model a non-peak night is 0.00, not 1.00 (100%).
        elif (
            not applied_flag
            and stored_fee == ZERO
            and source_id is None
            and rate == Decimal("1.00")
        ):
            fee = ZERO
            rate = ZERO
            stats["legacy_no_peak"] += 1
        else:
            fee = _money(explicit_fee, field="phi_mua_cao_diem") if explicit_fee is not None else (
                base * rate
            ).quantize(CENT, rounding=ROUND_HALF_UP)
            item["tien_dem"] = _json_number(base)

        if rate < ZERO:
            raise ValueError(f"{table} #{row_id}, đêm {index}: hệ số phụ thu âm")
        rate = rate.quantize(Decimal("0.0001"), rounding=ROUND_HALF_UP)
        fee = fee.quantize(CENT, rounding=ROUND_HALF_UP)

        # When a stored source ID no longer identifies the same room, date
        # range, and rate, keep it for audit but do not present it as a live FK.
        if source_id is not None and not _source_matches(source_id, room_id, day, rate, peak_rows):
            try:
                old_id = int(source_id)
            except (TypeError, ValueError):
                old_id = str(source_id)
            item["mua_cao_diem_id_lich_su"] = old_id
            item["mua_cao_diem_id"] = None
            stats["stale_ids"] += 1
        else:
            item["mua_cao_diem_id"] = int(source_id) if source_id is not None else None
            # Only clear the historical marker when a live source ID is verified.
            # A null current ID with a historical marker must remain auditable.
            if source_id is not None:
                item.pop("mua_cao_diem_id_lich_su", None)

        item["he_so_gia"] = _json_number(rate)
        item["gia_co_ban"] = _json_number(base)
        item["tien_dem"] = _json_number(base)
        item["phi_mua_cao_diem"] = _json_number(fee)

        # A zero surcharge must never retain a positive factor in the additive model.
        if fee == ZERO and source_id is None:
            item["he_so_gia"] = 0
        elif fee > ZERO and base > ZERO:
            calculated_fee = (base * rate).quantize(CENT, rounding=ROUND_HALF_UP)
            if abs(calculated_fee - fee) > CENT:
                raise ValueError(
                    f"{table} #{row_id}, đêm {index}: phụ phí {fee} không khớp "
                    f"giá cơ bản {base} × hệ số {rate}"
                )

        normalized.append(item)
        stats["nights"] += 1

    # Validate the immutable per-night amounts against the persisted accounting
    # columns. Do not rewrite those columns as part of this migration.
    nights_base = sum((_money(x.get("tien_dem"), field="tien_dem") for x in normalized), ZERO)
    nights_fee = sum((_money(x.get("phi_mua_cao_diem"), field="phi_mua_cao_diem") for x in normalized), ZERO)
    if abs(nights_base - stored_base) > CENT:
        raise ValueError(
            f"{table} #{row_id}: tổng tiền phòng theo đêm {nights_base} "
            f"không khớp cột đã chốt {stored_base}"
        )
    if abs(nights_fee - stored_fee) > CENT:
        raise ValueError(
            f"{table} #{row_id}: tổng phụ phí theo đêm {nights_fee} "
            f"không khớp cột đã chốt {stored_fee}"
        )
    if bool(applied_flag) != (stored_fee > ZERO):
        raise ValueError(
            f"{table} #{row_id}: cờ áp dụng mùa cao điểm không khớp tổng phụ phí đã chốt"
        )
    return normalized, stats


def build_peak_snapshot_migration_plan(conn: sqlite3.Connection) -> SnapshotMigrationPlan:
    """Build an idempotent update plan for Booking and Pay snapshot JSON.

    Older/incomplete SQLite databases can contain placeholder tables during an
    additive schema upgrade. In that case this migration deliberately does
    nothing; it only runs after the canonical 8-table columns are available.
    """
    conn.row_factory = sqlite3.Row
    required_columns = {
        "muacaodiem": {"id", "phong_id", "tu_ngay", "den_ngay", "he_so_gia"},
        "booking": {"id", "phong_id", "tien_phong_du_kien", "tien_phu_phi_mua_cao_diem", "ap_dung_mua_cao_diem", "chi_tiet_mua_cao_diem"},
        "pay": {"id", "booking_id", "tien_phong_ap_dung", "tien_phu_phi_mua_cao_diem", "ap_dung_mua_cao_diem", "chi_tiet_mua_cao_diem"},
    }
    existing_tables = {
        row[0] for row in conn.execute(
            "SELECT name FROM sqlite_master WHERE type='table'"
        )
    }
    if not set(required_columns).issubset(existing_tables):
        return SnapshotMigrationPlan(updates=[])
    for table, required in required_columns.items():
        columns = {
            row[1] for row in conn.execute(f'PRAGMA table_info("{table}")')
        }
        if not required.issubset(columns):
            return SnapshotMigrationPlan(updates=[])

    peak_rows = {
        int(row["id"]): dict(row)
        for row in conn.execute("SELECT id, phong_id, tu_ngay, den_ngay, he_so_gia FROM muacaodiem")
    }
    rooms_by_booking = {
        int(row["id"]): int(row["phong_id"])
        for row in conn.execute("SELECT id, phong_id FROM booking")
    }
    plan = SnapshotMigrationPlan(updates=[])

    booking_rows = conn.execute(
        """SELECT id, phong_id, tien_phong_du_kien AS base_amount,
                  tien_phu_phi_mua_cao_diem AS fee_amount,
                  ap_dung_mua_cao_diem AS applied_flag,
                  chi_tiet_mua_cao_diem AS snapshot
           FROM booking ORDER BY id"""
    ).fetchall()
    for row in booking_rows:
        items = _load_snapshot(row["snapshot"], table="booking", row_id=int(row["id"]))
        if items is None:
            continue
        normalized, stats = _normalize_snapshot(
            items,
            table="booking",
            row_id=int(row["id"]),
            room_id=int(row["phong_id"]),
            applied_flag=bool(row["applied_flag"]),
            stored_base=_money(row["base_amount"], field="booking.tien_phong_du_kien"),
            stored_fee=_money(row["fee_amount"], field="booking.tien_phu_phi_mua_cao_diem"),
            peak_rows=peak_rows,
        )
        json_value = _snapshot_dump(normalized)
        if json_value != row["snapshot"]:
            plan.updates.append(SnapshotUpdate("booking", int(row["id"]), json_value, int(row["id"])))
            plan.normalized_nights += stats["nights"]
            plan.legacy_no_peak_nights += stats["legacy_no_peak"]
            plan.stale_source_ids += stats["stale_ids"]

    pay_rows = conn.execute(
        """SELECT id, booking_id, tien_phong_ap_dung AS base_amount,
                  tien_phu_phi_mua_cao_diem AS fee_amount,
                  ap_dung_mua_cao_diem AS applied_flag,
                  chi_tiet_mua_cao_diem AS snapshot
           FROM pay ORDER BY id"""
    ).fetchall()
    for row in pay_rows:
        items = _load_snapshot(row["snapshot"], table="pay", row_id=int(row["id"]))
        if items is None:
            continue
        booking_id = int(row["booking_id"])
        room_id = rooms_by_booking.get(booking_id)
        if room_id is None:
            raise ValueError(f"pay #{row['id']}: Booking #{booking_id} không tồn tại")
        normalized, stats = _normalize_snapshot(
            items,
            table="pay",
            row_id=int(row["id"]),
            room_id=room_id,
            applied_flag=bool(row["applied_flag"]),
            stored_base=_money(row["base_amount"], field="pay.tien_phong_ap_dung"),
            stored_fee=_money(row["fee_amount"], field="pay.tien_phu_phi_mua_cao_diem"),
            peak_rows=peak_rows,
        )
        json_value = _snapshot_dump(normalized)
        if json_value != row["snapshot"]:
            plan.updates.append(SnapshotUpdate("pay", int(row["id"]), json_value, booking_id))
            plan.normalized_nights += stats["nights"]
            plan.legacy_no_peak_nights += stats["legacy_no_peak"]
            plan.stale_source_ids += stats["stale_ids"]

    return plan


def apply_peak_snapshot_migration(
    conn: sqlite3.Connection,
    plan: SnapshotMigrationPlan,
    triggers_sql_path: Path | str,
) -> None:
    """Apply updates while temporarily disabling only snapshot-immutability guards."""
    if plan.is_empty:
        return
    trigger_sql = Path(triggers_sql_path).read_text(encoding="utf-8")
    conn.commit()
    conn.execute("DROP TRIGGER IF EXISTS trg_booking_bu_validate")
    conn.execute("DROP TRIGGER IF EXISTS trg_pay_bu_validate")
    conn.commit()
    try:
        conn.execute("BEGIN")
        for update in plan.updates:
            if update.table not in {"booking", "pay"}:
                raise ValueError(f"Bảng không được phép cập nhật snapshot: {update.table}")
            conn.execute(
                f"UPDATE {update.table} SET chi_tiet_mua_cao_diem=? WHERE id=?",
                (update.json_value, update.row_id),
            )
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        # Recreate the exact current business triggers even if an update failed.
        conn.executescript(trigger_sql)
        conn.commit()

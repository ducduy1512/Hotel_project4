"""Guarded SQLite UPSERT helper for reference/master data only.

Do NOT use this helper for booking, payment, invoice, or service-consumption
transactions. Those workflows have coordinated business rules and must continue
through the existing API/database services and their transactions/triggers.
"""
from __future__ import annotations

import sqlite3
from dataclasses import dataclass
from typing import Any, Mapping, Sequence


# Explicit allow-list prevents accidental generic writes to business transactions.
# Authentication columns are intentionally excluded from KHACH.
UPSERT_POLICIES: dict[str, set[str]] = {
    "loaiphong": {"ten", "gia_co_ban", "suc_chua"},
    "phong": {"so_phong", "loai_phong_id", "trang_thai"},
    "khach": {"ho_ten", "cccd", "sdt"},
    "muacaodiem": {"tu_ngay", "den_ngay", "he_so_gia", "phong_id"},
}


@dataclass(frozen=True)
class UpsertResult:
    record_id: int
    action: str  # inserted | updated | unchanged


def _quote(identifier: str) -> str:
    return '"' + identifier.replace('"', '""') + '"'


def _table_columns(connection: sqlite3.Connection, table: str) -> set[str]:
    return {
        row[1] for row in connection.execute(f"PRAGMA table_info({_quote(table)})").fetchall()
    }


def _unique_keys(connection: sqlite3.Connection, table: str) -> set[tuple[str, ...]]:
    keys: set[tuple[str, ...]] = set()
    info = connection.execute(f"PRAGMA table_info({_quote(table)})").fetchall()
    primary = tuple(row[1] for row in sorted((r for r in info if r[5]), key=lambda r: r[5]))
    if primary:
        keys.add(primary)
    for index in connection.execute(f"PRAGMA index_list({_quote(table)})").fetchall():
        if index[2]:
            index_name = index[1]
            columns = tuple(
                row[2] for row in connection.execute(
                    f"PRAGMA index_info({_quote(index_name)})"
                ).fetchall()
            )
            if columns:
                keys.add(columns)
    return keys


def upsert_reference_record(
    connection: sqlite3.Connection,
    *,
    table: str,
    values: Mapping[str, Any],
    conflict_columns: Sequence[str],
    update_columns: Sequence[str] | None = None,
) -> UpsertResult:
    """Insert or update an allow-listed reference row after validating its shape.

    Args:
        connection: An open SQLite connection with foreign keys enabled.
        table: One of loaiphong, phong, khach, muacaodiem.
        values: Values to insert. Must include all conflict columns.
        conflict_columns: A real PRIMARY KEY or UNIQUE index from the SQL schema.
        update_columns: Mutable columns on conflict. Defaults to every supplied
            non-key field. Use an empty sequence to leave an existing row intact.

    This function does not commit; the caller owns the transaction boundary.
    """
    if table not in UPSERT_POLICIES:
        raise ValueError(
            f"UPSERT bị chặn với bảng {table!r}. Chỉ dùng cho dữ liệu danh mục; "
            "Booking/Pay/HoaDon/DichVu phải qua nghiệp vụ chuyên biệt."
        )
    if not isinstance(connection, sqlite3.Connection):
        raise TypeError("upsert_reference_record chỉ hỗ trợ sqlite3.Connection.")
    if not values:
        raise ValueError("values không được rỗng.")

    supplied_columns = set(values)
    table_columns = _table_columns(connection, table)
    unknown = supplied_columns - table_columns
    if unknown:
        raise ValueError(f"Bảng {table} không có các cột: {sorted(unknown)}")
    forbidden = supplied_columns - UPSERT_POLICIES[table] - {"id"}
    if forbidden:
        raise ValueError(f"Không được Upsert các cột nhạy cảm/không cho phép: {sorted(forbidden)}")

    conflict = tuple(conflict_columns)
    if not conflict or len(set(conflict)) != len(conflict):
        raise ValueError("conflict_columns phải chứa các cột duy nhất, không trùng.")
    if not set(conflict).issubset(supplied_columns):
        raise ValueError("values phải cung cấp đủ conflict_columns.")
    if conflict not in _unique_keys(connection, table):
        raise ValueError(
            f"{conflict} không phải PRIMARY KEY/UNIQUE KEY của bảng {table}."
        )
    if any(values[column] is None for column in conflict):
        raise ValueError("Các cột dùng để đối chiếu Upsert không được NULL.")

    if update_columns is None:
        updates = [column for column in values if column not in conflict and column != "id"]
    else:
        updates = list(update_columns)
    if len(set(updates)) != len(updates):
        raise ValueError("update_columns không được trùng.")
    if not set(updates).issubset(supplied_columns):
        raise ValueError("update_columns phải nằm trong values.")
    if not set(updates).issubset(UPSERT_POLICIES[table]):
        raise ValueError("update_columns chứa cột không được phép cập nhật.")
    if set(updates) & set(conflict):
        raise ValueError("Không cập nhật lại chính cột khóa đối chiếu.")

    columns = list(values)
    column_sql = ", ".join(_quote(column) for column in columns)
    placeholders = ", ".join("?" for _ in columns)
    conflict_sql = ", ".join(_quote(column) for column in conflict)
    if updates:
        update_sql = ", ".join(
            f"{_quote(column)} = excluded.{_quote(column)}" for column in updates
        )
        action_sql = f"DO UPDATE SET {update_sql}"
    else:
        action_sql = "DO NOTHING"

    where_sql = " AND ".join(f"{_quote(column)} = ?" for column in conflict)
    selected_columns = ["id", *updates]
    existing = connection.execute(
        f"SELECT {', '.join(_quote(column) for column in selected_columns)} "
        f"FROM {_quote(table)} WHERE {where_sql} LIMIT 1",
        [values[column] for column in conflict],
    ).fetchone()

    if existing is not None and updates:
        current_values = dict(zip(selected_columns, existing))
        if all(current_values[column] == values[column] for column in updates):
            return UpsertResult(record_id=int(existing[0]), action="unchanged")

    sql = (
        f"INSERT INTO {_quote(table)} ({column_sql}) VALUES ({placeholders}) "
        f"ON CONFLICT ({conflict_sql}) {action_sql}"
    )
    connection.execute(sql, [values[column] for column in columns])
    row = connection.execute(
        f"SELECT id FROM {_quote(table)} WHERE {where_sql} LIMIT 1",
        [values[column] for column in conflict],
    ).fetchone()
    if row is None:
        raise RuntimeError("Không tìm thấy bản ghi sau thao tác Upsert.")

    action = "inserted" if existing is None else ("updated" if updates else "unchanged")
    return UpsertResult(record_id=int(row[0]), action=action)

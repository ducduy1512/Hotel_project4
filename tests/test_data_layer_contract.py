from __future__ import annotations

import sqlite3
from pathlib import Path

import pytest

from data_layer.schema_inspector import check_live_sqlite, check_source_contract
from data_layer.upsert import upsert_reference_record

ROOT = Path(__file__).resolve().parents[1]


def test_sqlite_mysql_and_api_source_contracts_are_aligned():
    result = check_source_contract(ROOT)
    assert result.ok, "\n".join(result.errors)


def test_upsert_reference_record_inserts_and_updates_room_type():
    connection = sqlite3.connect(":memory:")
    try:
        connection.executescript(
            (ROOT / "sqlite_database" / "schema.sql").read_text(encoding="utf-8")
        )
        first = upsert_reference_record(
            connection,
            table="loaiphong",
            values={"ten": "Standard", "gia_co_ban": 500000, "suc_chua": 2},
            conflict_columns=("ten",),
        )
        second = upsert_reference_record(
            connection,
            table="loaiphong",
            values={"ten": "Standard", "gia_co_ban": 550000, "suc_chua": 2},
            conflict_columns=("ten",),
        )
        row = connection.execute(
            "SELECT id, gia_co_ban FROM loaiphong WHERE ten='Standard'"
        ).fetchone()
        assert first.action == "inserted"
        assert second.action == "updated"
        assert first.record_id == second.record_id == row[0]
        assert float(row[1]) == 550000.0
    finally:
        connection.close()


def test_upsert_rejects_transaction_tables():
    connection = sqlite3.connect(":memory:")
    try:
        with pytest.raises(ValueError, match="UPSERT bị chặn"):
            upsert_reference_record(
                connection,
                table="booking",
                values={"id": 1},
                conflict_columns=("id",),
            )
    finally:
        connection.close()


def test_upsert_rejects_non_unique_conflict_columns():
    connection = sqlite3.connect(":memory:")
    try:
        connection.executescript(
            (ROOT / "sqlite_database" / "schema.sql").read_text(encoding="utf-8")
        )
        with pytest.raises(ValueError, match="không phải PRIMARY KEY/UNIQUE KEY"):
            upsert_reference_record(
                connection,
                table="loaiphong",
                values={"ten": "Standard", "gia_co_ban": 500000, "suc_chua": 2},
                conflict_columns=("gia_co_ban",),
            )
    finally:
        connection.close()


def test_live_sqlite_schema_passes_contract_check(tmp_path):
    database_path = tmp_path / "hotel_test.db"
    connection = sqlite3.connect(database_path)
    try:
        connection.executescript(
            (ROOT / "sqlite_database" / "schema.sql").read_text(encoding="utf-8")
        )
    finally:
        connection.close()

    result = check_live_sqlite(database_path, ROOT)
    assert result.ok, "\n".join(result.errors)


def test_upsert_does_not_fire_update_for_identical_reference_data():
    connection = sqlite3.connect(":memory:")
    try:
        connection.executescript(
            (ROOT / "sqlite_database" / "schema.sql").read_text(encoding="utf-8")
        )
        first = upsert_reference_record(
            connection,
            table="loaiphong",
            values={"ten": "Standard", "gia_co_ban": 500000, "suc_chua": 2},
            conflict_columns=("ten",),
        )
        second = upsert_reference_record(
            connection,
            table="loaiphong",
            values={"ten": "Standard", "gia_co_ban": 500000, "suc_chua": 2},
            conflict_columns=("ten",),
        )
        assert first.action == "inserted"
        assert second.action == "unchanged"
        assert first.record_id == second.record_id
    finally:
        connection.close()

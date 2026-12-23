"""Check that SQLite, MySQL and API schemas still agree.

The SQLite schema file is the runtime schema source for this project. The MySQL
script is maintained as a parallel deployment script. This module compares table
and column names, then verifies that API request models only expose columns that
exist in the database (except explicitly declared nested request fields).

It deliberately does not attempt to prove that SQL types or business rules are
identical across engines; those still require engine-specific tests.
"""
from __future__ import annotations

import re
import sqlite3
from dataclasses import dataclass, field
from pathlib import Path
from typing import Iterable

PROJECT_ROOT = Path(__file__).resolve().parents[1]
EXPECTED_TABLES = {
    "loaiphong", "phong", "khach", "muacaodiem",
    "booking", "dichvu", "pay", "hoadon",
}

# SQLite enforces the same one-active-payment rule with a partial UNIQUE index.
# The MySQL deployment script uses this generated column to express that rule.
# It is intentionally not a physical SQLite column.
MYSQL_ONLY_COLUMNS = {"pay": {"active_booking_id"}}

# API input models describe writable/request fields, not every database column.
# Nested `dich_vu` is a Booking payload, not a physical column on `booking`.
API_MODEL_TABLES = {
    "RoomTypeCreate": "loaiphong",
    "RoomTypeUpdate": "loaiphong",
    "RoomCreate": "phong",
    "RoomUpdate": "phong",
    "CustomerCreate": "khach",
    "CustomerUpdate": "khach",
    "BookingCreate": "booking",
    "BookingUpdate": "booking",
    "ServiceCreate": "dichvu",
    "ServiceUpdate": "dichvu",
    "PaymentCreate": "pay",
    "PaymentUpdate": "pay",
    "PeakSeasonCreate": "muacaodiem",
    "PeakSeasonUpdate": "muacaodiem",
    "PeakSeasonRoomRate": "muacaodiem",
}
NESTED_API_FIELDS = {"BookingCreate": {"dich_vu"}}


@dataclass
class ContractCheckResult:
    """Machine-readable schema validation result."""

    errors: list[str] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)
    details: list[str] = field(default_factory=list)

    @property
    def ok(self) -> bool:
        return not self.errors

    def to_dict(self) -> dict:
        return {
            "ok": self.ok,
            "errors": list(self.errors),
            "warnings": list(self.warnings),
            "details": list(self.details),
        }


def _strip_sql_comments(sql: str) -> str:
    """Remove SQL line comments while preserving quoted strings."""
    return re.sub(r"(?m)^\s*--.*$", "", sql)


def _split_top_level_commas(body: str) -> list[str]:
    """Split a CREATE TABLE body on commas outside quotes/parentheses."""
    parts: list[str] = []
    start = 0
    depth = 0
    quote: str | None = None
    index = 0
    while index < len(body):
        char = body[index]
        if quote:
            if char == quote:
                if index + 1 < len(body) and body[index + 1] == quote:
                    index += 1
                else:
                    quote = None
        else:
            if char in ("'", '"', "`"):
                quote = char
            elif char == "(":
                depth += 1
            elif char == ")":
                depth -= 1
            elif char == "," and depth == 0:
                parts.append(body[start:index].strip())
                start = index + 1
        index += 1
    tail = body[start:].strip()
    if tail:
        parts.append(tail)
    return parts


def _sqlite_schema_columns(schema_path: Path) -> dict[str, set[str]]:
    connection = sqlite3.connect(":memory:")
    try:
        connection.executescript(schema_path.read_text(encoding="utf-8"))
        tables = [
            row[0]
            for row in connection.execute(
                "SELECT name FROM sqlite_master "
                "WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name"
            )
        ]
        return {
            table: {
                row[1]
                for row in connection.execute(f'PRAGMA table_info("{table}")')
            }
            for table in tables
        }
    finally:
        connection.close()


def _mysql_schema_columns(mysql_path: Path) -> dict[str, set[str]]:
    sql = _strip_sql_comments(mysql_path.read_text(encoding="utf-8"))
    result: dict[str, set[str]] = {}
    table_pattern = re.compile(
        r"CREATE\s+TABLE\s+`?([A-Za-z_][A-Za-z0-9_]*)`?\s*\((.*?)\)\s*ENGINE\s*=",
        re.IGNORECASE | re.DOTALL,
    )
    constraint_prefix = re.compile(
        r"^(PRIMARY\s+KEY|UNIQUE\s+KEY|UNIQUE\s+INDEX|KEY\s|INDEX\s|"
        r"CONSTRAINT\s|CHECK\s*\(|FOREIGN\s+KEY)",
        re.IGNORECASE,
    )
    for match in table_pattern.finditer(sql):
        table_name, body = match.groups()
        columns: set[str] = set()
        for definition in _split_top_level_commas(body):
            definition = definition.strip()
            if not definition or constraint_prefix.match(definition):
                continue
            column_match = re.match(r"`?([A-Za-z_][A-Za-z0-9_]*)`?\s+", definition)
            if column_match:
                columns.add(column_match.group(1))
        result[table_name] = columns
    return result


def _api_model_fields() -> dict[str, set[str]]:
    # Import lazily so CLI schema checks do not make the database initialize.
    from api import schemas

    result: dict[str, set[str]] = {}
    for model_name in API_MODEL_TABLES:
        model = getattr(schemas, model_name, None)
        if model is None:
            result[model_name] = set()
            continue
        fields = set(getattr(model, "model_fields", {}).keys())
        fields -= NESTED_API_FIELDS.get(model_name, set())
        result[model_name] = fields
    return result


def check_source_contract(project_root: Path | str = PROJECT_ROOT) -> ContractCheckResult:
    """Compare checked-in SQLite/MySQL schema files and the API request models."""
    root = Path(project_root)
    result = ContractCheckResult()
    sqlite_path = root / "sqlite_database" / "schema.sql"
    mysql_path = root / "hotel_management_8_tables.sql"

    for path in (sqlite_path, mysql_path):
        if not path.is_file():
            result.errors.append(f"Thiếu file schema bắt buộc: {path.relative_to(root)}")
    if result.errors:
        return result

    try:
        sqlite_columns = _sqlite_schema_columns(sqlite_path)
        mysql_columns = _mysql_schema_columns(mysql_path)
    except Exception as exc:  # malformed SQL should be reported as a contract error
        result.errors.append(f"Không đọc được schema SQL: {exc}")
        return result

    sqlite_tables = set(sqlite_columns)
    mysql_tables = set(mysql_columns)
    if sqlite_tables != EXPECTED_TABLES:
        result.errors.append(
            "SQLite phải có đúng 8 bảng vật lý theo ERD; "
            f"thiếu={sorted(EXPECTED_TABLES - sqlite_tables)}, "
            f"thừa={sorted(sqlite_tables - EXPECTED_TABLES)}"
        )
    if mysql_tables != EXPECTED_TABLES:
        result.errors.append(
            "MySQL phải có đúng 8 bảng vật lý theo ERD; "
            f"thiếu={sorted(EXPECTED_TABLES - mysql_tables)}, "
            f"thừa={sorted(mysql_tables - EXPECTED_TABLES)}"
        )

    for table, required_columns in MYSQL_ONLY_COLUMNS.items():
        missing_special = sorted(required_columns - mysql_columns.get(table, set()))
        if missing_special:
            result.errors.append(
                f"MySQL thiếu cột đặc thù đã được quy định cho {table}: {missing_special}"
            )

    for table in sorted(EXPECTED_TABLES & sqlite_tables & mysql_tables):
        sqlite_set = sqlite_columns[table]
        mysql_set = mysql_columns[table] - MYSQL_ONLY_COLUMNS.get(table, set())
        missing_in_mysql = sorted(sqlite_set - mysql_set)
        missing_in_sqlite = sorted(mysql_set - sqlite_set)
        if missing_in_mysql or missing_in_sqlite:
            result.errors.append(
                f"Lệch cột bảng {table}: thiếu trong MySQL={missing_in_mysql}; "
                f"thiếu trong SQLite={missing_in_sqlite}"
            )

    try:
        api_fields = _api_model_fields()
        for model_name, table_name in API_MODEL_TABLES.items():
            if model_name not in api_fields or not api_fields[model_name]:
                result.errors.append(f"Không tìm thấy API schema model {model_name}")
                continue
            unknown = sorted(api_fields[model_name] - sqlite_columns.get(table_name, set()))
            if unknown:
                result.errors.append(
                    f"API model {model_name} có field không tồn tại trong bảng {table_name}: {unknown}"
                )
    except Exception as exc:
        result.errors.append(f"Không kiểm tra được API schema: {exc}")

    if not result.errors:
        result.details.append("SQLite schema và MySQL schema có cùng 8 bảng và tên cột.")
        result.details.append("Các field của API request models đều khớp với bảng SQL tương ứng.")
        result.details.append(
            "Ngoại lệ đã ghi nhận: MySQL có cột sinh active_booking_id; SQLite dùng partial UNIQUE index."
        )
    return result


def check_live_sqlite(
    database_path: Path | str,
    project_root: Path | str = PROJECT_ROOT,
) -> ContractCheckResult:
    """Ensure an existing SQLite database contains every canonical table/column.

    Extra columns are warnings, not failures, because older local databases may
    contain additive migration fields. Missing canonical columns are failures.
    """
    root = Path(project_root)
    result = ContractCheckResult()
    schema_path = root / "sqlite_database" / "schema.sql"
    if not Path(database_path).is_file():
        result.errors.append(f"Không tìm thấy SQLite database: {database_path}")
        return result
    try:
        expected = _sqlite_schema_columns(schema_path)
        connection = sqlite3.connect(str(database_path))
        try:
            live_tables = {
                row[0] for row in connection.execute(
                    "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
                )
            }
            for table in sorted(EXPECTED_TABLES):
                if table not in live_tables:
                    result.errors.append(f"Database đang chạy thiếu bảng {table}")
                    continue
                live_columns = {
                    row[1] for row in connection.execute(f'PRAGMA table_info("{table}")')
                }
                expected_columns = expected.get(table, set())
                missing = sorted(expected_columns - live_columns)
                extra = sorted(live_columns - expected_columns)
                if missing:
                    result.errors.append(f"Bảng {table} thiếu cột bắt buộc: {missing}")
                if extra:
                    result.warnings.append(f"Bảng {table} có cột bổ sung: {extra}")
            violations = connection.execute("PRAGMA foreign_key_check").fetchall()
            if violations:
                result.errors.append(f"Có lỗi khóa ngoại: {violations[:10]}")
        finally:
            connection.close()
    except Exception as exc:
        result.errors.append(f"Không kiểm tra được SQLite database: {exc}")
    if not result.errors:
        result.details.append("SQLite database hiện tại có đủ bảng/cột bắt buộc và không có lỗi khóa ngoại.")
    return result

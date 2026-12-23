#!/usr/bin/env python3
"""Run project data-contract checks from the project root."""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from data_layer.schema_inspector import check_live_sqlite, check_source_contract  # noqa: E402


def print_result(title: str, result) -> bool:
    print(f"\n=== {title} ===")
    for detail in result.details:
        print(f"[OK] {detail}")
    for warning in result.warnings:
        print(f"[WARN] {warning}")
    for error in result.errors:
        print(f"[ERROR] {error}")
    if result.ok:
        print("KẾT QUẢ: PASS")
    else:
        print("KẾT QUẢ: FAIL")
    return result.ok


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Kiểm tra đồng bộ schema SQLite, MySQL, API và SQLite database đang chạy."
    )
    parser.add_argument(
        "--database",
        type=Path,
        help="Đường dẫn SQLite database cần kiểm tra (mặc định không kiểm tra database đang chạy).",
    )
    args = parser.parse_args()

    ok = print_result("SOURCE CONTRACT", check_source_contract(ROOT))
    if args.database:
        database_path = args.database if args.database.is_absolute() else ROOT / args.database
        ok = print_result(
            "LIVE SQLITE DATABASE", check_live_sqlite(database_path, ROOT)
        ) and ok
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())

"""Persistent SePay webhook audit log stored as a JSON sidecar, not a SQL table."""
from __future__ import annotations

import json
import threading
from pathlib import Path
from typing import Any

PROJECT_DIR = Path(__file__).resolve().parents[2]
EVENTS_PATH = PROJECT_DIR / "data" / "sepay_webhook_events.json"
_LOCK = threading.RLock()


def _read() -> list[dict[str, Any]]:
    if not EVENTS_PATH.exists():
        return []
    try:
        data = json.loads(EVENTS_PATH.read_text(encoding="utf-8"))
        return data if isinstance(data, list) else []
    except (OSError, json.JSONDecodeError):
        return []


def _write(events: list[dict[str, Any]]) -> None:
    EVENTS_PATH.parent.mkdir(parents=True, exist_ok=True)
    temp = EVENTS_PATH.with_suffix(".json.tmp")
    temp.write_text(json.dumps(events, ensure_ascii=False, indent=2), encoding="utf-8")
    temp.replace(EVENTS_PATH)


def add_event(event: dict[str, Any]) -> int | None:
    """Append an event or reclaim an interrupted PROCESSING event.

    Finalized transaction IDs are immutable/idempotent. A PROCESSING row may
    be resumed after a process crash; the database payment row remains the
    source of truth and independently prevents double collection.
    """
    with _LOCK:
        events = _read()
        transaction_id = str(event.get("transaction_id") or "")
        for row in events:
            if str(row.get("transaction_id") or "") != transaction_id:
                continue
            if str(row.get("processing_result") or "") != "PROCESSING":
                return None
            row.update({
                key: value for key, value in event.items()
                if key not in {"id", "processing_result", "processed_at"}
            })
            row["retry_count"] = int(row.get("retry_count") or 0) + 1
            row["last_retry_at"] = event.get("received_at")
            _write(events)
            return int(row["id"])
        next_id = max((int(row.get("id") or 0) for row in events), default=0) + 1
        item = dict(event)
        item["id"] = next_id
        item["retry_count"] = 0
        _write(events + [item])
        return next_id


def update_event(event_id: int, **changes: Any) -> None:
    with _LOCK:
        events = _read()
        for row in events:
            if int(row.get("id") or 0) == int(event_id):
                row.update(changes)
                break
        _write(events)


def list_events(limit: int = 100) -> list[dict[str, Any]]:
    with _LOCK:
        events = _read()
        return sorted(events, key=lambda row: int(row.get("id") or 0), reverse=True)[:limit]

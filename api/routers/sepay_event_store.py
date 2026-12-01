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
    """Append one event. Return None when transaction_id was already recorded."""
    with _LOCK:
        events = _read()
        transaction_id = str(event.get("transaction_id") or "")
        if any(str(row.get("transaction_id") or "") == transaction_id for row in events):
            return None
        next_id = max((int(row.get("id") or 0) for row in events), default=0) + 1
        item = dict(event)
        item["id"] = next_id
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

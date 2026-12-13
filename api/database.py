"""FastAPI dependency for the embedded SQLite database.

Keep the project root ahead of the ``api`` directory on sys.path so that
``from database`` resolves the project-level database.py, not this module
(api/database.py) when PyCharm launches api/main.py as a script.
"""
from __future__ import annotations

import sys
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[1]
project_root_text = str(PROJECT_ROOT)

# PyCharm may put ``.../api`` before the project root when running main.py
# directly. Move the root to the front to avoid the database.py name collision.
try:
    sys.path.remove(project_root_text)
except ValueError:
    pass
sys.path.insert(0, project_root_text)

from database import get_connection  # noqa: E402


def get_db():
    connection = get_connection()
    try:
        yield connection
    finally:
        connection.close()

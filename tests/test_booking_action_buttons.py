from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def test_booking_action_matrix_contains_all_status_transitions():
    js = (ROOT / "frontend" / "app.js").read_text(encoding="utf-8")
    assert "function normalizeBookingStatus(value)" in js
    assert 'data-action="confirm"' in js and "Xác nhận" in js
    assert 'data-action="check-in"' in js and "Nhận phòng" in js
    assert 'data-action="check-out"' in js and "Trả phòng" in js
    assert 'data-action="cancel"' in js and "Hủy" in js
    assert "actions-booking" in js
    assert "actions-booking" in (ROOT / "frontend" / "styles.css").read_text(encoding="utf-8")


def test_frontend_cache_version_and_api_build_marker_match():
    html = (ROOT / "frontend" / "index.html").read_text(encoding="utf-8")
    main = (ROOT / "api" / "main.py").read_text(encoding="utf-8")
    js = (ROOT / "frontend" / "app.js").read_text(encoding="utf-8")
    token = "booking-actions-20261223-02"
    assert token in html
    assert token in main
    assert token in js

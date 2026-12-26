from __future__ import annotations

import database
from api.routers.customer_portal import my_bookings


def test_customer_booking_list_returns_service_total(monkeypatch, tmp_path):
    db_path = tmp_path / "hotel_customer_services.db"
    monkeypatch.setattr(database, "DB_PATH", db_path)
    database._initialized_path.discard(str(db_path.resolve()))
    database.initialize_database()

    conn = database.get_connection()
    try:
        # Booking #1 belongs to customer #1. Its chosen services are: 2 breakfasts
        # at 50,000 and 1 laundry service at 80,000, totaling 180,000 VND.
        result = my_bookings(current_user={"khach_id": 1}, db=conn)
        booking = next(row for row in result["bookings"] if row["booking_id"] == 1)

        assert booking["tong_tien_dich_vu"] == 180000
        assert booking["so_dich_vu"] == 4
    finally:
        conn.close()


def test_customer_booking_total_is_full_width_and_visually_emphasized():
    from pathlib import Path

    root = Path(__file__).resolve().parents[1]
    js = (root / "frontend" / "app.js").read_text(encoding="utf-8")
    css = (root / "frontend" / "styles.css").read_text(encoding="utf-8")
    assert 'class="booking-cost-total"' in js
    assert "grid-column: 1 / -1" in css
    assert "#my-bookings .booking-cost-total p b" in css
    assert "font: 800 23px/1.2 Manrope" in css
    assert "#1268aa" in css


from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP_JS = (ROOT / "frontend" / "app.js").read_text(encoding="utf-8")
CSS = (ROOT / "frontend" / "styles.css").read_text(encoding="utf-8")
HTML = (ROOT / "frontend" / "index.html").read_text(encoding="utf-8")


def test_admin_dashboard_uses_existing_operational_endpoints_and_separates_payment_states():
    dashboard = APP_JS.split("async function dashboard(){", 1)[1].split("\nfunction miniTable", 1)[0]
    for endpoint in (
        "/api/bookings/",
        "/api/rooms/",
        "/api/customers/",
        "/api/payments/",
        "/api/invoices/",
    ):
        assert endpoint in dashboard
    for label in (
        "Phòng sẵn sàng",
        "Booking đang xử lý",
        "Chờ thanh toán",
        "Thanh toán thành công",
        "Giao dịch hoàn tiền",
        "Trạng thái đặt phòng",
        "Tình trạng phòng",
        "Giao dịch gần đây",
    ):
        assert label in dashboard
    # Dashboard must not present gross successful Pay rows as verified net revenue.
    assert "Doanh thu đã thu" not in dashboard
    assert "totalRevenue" not in dashboard


def test_customer_dashboard_reads_only_customer_scoped_summary_endpoints():
    customer_home = APP_JS.split("async function customerHome()", 1)[1].split("async function chooseCustomerRoom", 1)[0]
    assert "'/api/customer/bookings'" in customer_home
    assert "'/api/customer/invoices'" in customer_home
    assert "'DA_HUY', 'HOAN_THANH'" in customer_home
    assert "customer-next-booking" in customer_home
    assert "customer-dashboard-grid" in customer_home
    assert "room-type-grid" in customer_home


def test_role_specific_navigation_and_mobile_shell_are_present():
    shell = APP_JS.split("function renderShell(){", 1)[1].split("\nfunction logout()", 1)[0]
    assert "adminGroups" in shell
    assert "customerGroups" in shell
    assert "sidebar-backdrop" in shell
    assert "data-page" in shell
    assert "@media(max-width:900px)" in CSS
    assert ".sidebar.open+.sidebar-backdrop" in CSS


def test_existing_admin_revenue_booking_search_is_preserved():
    assert "report-booking-search" in CSS
    assert ".revenue-booking-filter" in CSS
    assert "revenue-booking-search" in APP_JS


def test_frontend_asset_version_was_bumped_for_browser_cache_refresh():
    assert "customer-booking-total-admin-actions-row-20261226-05" in HTML

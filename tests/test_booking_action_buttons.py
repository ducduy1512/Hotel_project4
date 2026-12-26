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
    assert "booking_trang_thai??r.booking_status??r.status" in js
    assert "CHOXACNHAN" in js and "DAXACNHAN" in js
    # The state-transition action is deliberately shown before secondary actions.
    confirm_pos = js.index('data-action="confirm"')
    edit_pos = js.index('data-booking-edit="${id}"', confirm_pos)
    assert confirm_pos < edit_pos


def test_frontend_cache_version_and_api_build_marker_match():
    html = (ROOT / "frontend" / "index.html").read_text(encoding="utf-8")
    main = (ROOT / "api" / "main.py").read_text(encoding="utf-8")
    js = (ROOT / "frontend" / "app.js").read_text(encoding="utf-8")
    token = "customer-booking-total-admin-actions-row-20261226-05"
    assert token in html
    assert token in main
    assert token in js


def test_booking_action_renderer_shows_correct_action_for_each_admin_state():
    import shutil
    import subprocess
    import pytest

    node = shutil.which("node")
    if not node:
        pytest.skip("Node.js is not installed; static action contract assertions still run.")
    js = (ROOT / "frontend" / "app.js").read_text(encoding="utf-8")
    start = js.index("function normalizeBookingStatus(value)")
    end = js.index("function paymentActions(r)", start)
    functions = js[start:end]
    harness = f"""
const esc = value => String(value ?? '');
{functions}
const pending = bookingActions({{id: 10, trang_thai: 'CHO_XAC_NHAN'}});
const confirmed = bookingActions({{id: 11, trang_thai: 'Đã xác nhận'}});
const checkedIn = bookingActions({{id: 12, trang_thai: 'DANG_O'}});
if (!pending.includes('data-action=\"confirm\"') || !pending.includes('Xác nhận')) throw new Error('Missing confirm action');
if (!confirmed.includes('data-action=\"check-in\"') || !confirmed.includes('Nhận phòng')) throw new Error('Missing check-in action');
if (!checkedIn.includes('data-action=\"check-out\"') || !checkedIn.includes('Trả phòng')) throw new Error('Missing check-out action');
"""
    result = subprocess.run([node, "-e", harness], capture_output=True, text=True)
    assert result.returncode == 0, result.stderr or result.stdout


def test_admin_booking_actions_render_in_full_width_row_below_each_booking():
    js = (ROOT / "frontend" / "app.js").read_text(encoding="utf-8")
    css = (ROOT / "frontend" / "styles.css").read_text(encoding="utf-8")

    assert "function renderBookingTableRows(rows, columns)" in js
    assert 'class="booking-data-row"' in js
    assert 'class="booking-actions-row"' in js
    assert 'colspan="${columns.length}"' in js
    assert 'class="booking-action-strip"' in js
    assert "booking-actions-cell" not in js

    # The action controls remain the same controls and are delegated through
    # the existing event handlers after rendering.
    for selector in ("[data-action]", "[data-booking-view]", "[data-booking-edit]", "[data-booking-services-edit]"):
        assert selector in js

    assert ".booking-actions-row td" in css
    assert ".booking-action-strip" in css
    assert ".booking-table .actions-booking" in css
    assert "position: sticky" not in css[css.index("/* Admin Booking:"):css.index("@media (max-width: 1100px)")]


def test_booking_table_renderer_places_actions_row_after_data_row():
    import shutil
    import subprocess
    import pytest

    node = shutil.which("node")
    if not node:
        pytest.skip("Node.js is not installed; static table structure assertions still run.")

    js = (ROOT / "frontend" / "app.js").read_text(encoding="utf-8")
    start = js.index("function renderBookingTableRows(rows, columns)")
    end = js.index("function renderTable(key)", start)
    renderer = js[start:end]
    harness = f"""
const esc = value => String(value ?? '');
const valFmt = (key, value) => String(value ?? '');
const bookingActions = row => `<button data-action=\"check-in\" data-id=\"${{row.id}}\">Nhận phòng</button>`;
{renderer}
const rows = renderBookingTableRows(
  [{{id: 42, trang_thai: 'DA_XAC_NHAN', tong_tien_du_kien: 1230000}}],
  [['id','Booking'],['tong_tien_du_kien','Tổng dự kiến']]
);
const dataPos = rows.indexOf('booking-data-row');
const actionPos = rows.indexOf('booking-actions-row');
if (dataPos < 0 || actionPos <= dataPos) throw new Error('Action strip must follow its booking data row');
if (!rows.includes('colspan=\"2\"')) throw new Error('Action strip must span all data columns');
if (!rows.includes('Nhận phòng')) throw new Error('Booking action button was lost');
"""
    result = subprocess.run([node, "-e", harness], capture_output=True, text=True)
    assert result.returncode == 0, result.stderr or result.stdout
